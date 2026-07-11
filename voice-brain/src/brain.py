"""The brain: a Claude tool-use loop that turns a transcript into actions.

This is the piece that replaces Amazon's NLU. It owns the conversation, decides
which tools to call (speak / play music / ...), and keeps short-term context
across turns within a session.
"""
from __future__ import annotations

import logging

import anthropic

from config import Config
from ha_client import HomeAssistant
from tools import TOOLS, dispatch

log = logging.getLogger("brain")

SYSTEM_PROMPT = """You are a helpful, concise voice assistant running on a device the user fully owns.
You are ALWAYS on and answer every request directly — there is no wake-skill and no session to open.

Rules:
- To say anything back to the user, you MUST call the `speak` tool. Plain text is not heard.
- Keep spoken replies short and natural, the way a good voice assistant talks.
- For music requests, call `play_music` (and optionally confirm briefly with `speak`).
- Prefer doing the thing over describing it. Don't narrate your tool calls."""


class Brain:
    def __init__(self, cfg: Config, ha: HomeAssistant):
        self.cfg = cfg
        self.ha = ha
        self.client = anthropic.Anthropic(api_key=cfg.anthropic_api_key)
        # Rolling conversation history for multi-turn context.
        self.messages: list[dict] = []

    def handle(self, transcript: str) -> None:
        """Run one user utterance to completion (possibly several tool calls)."""
        self.messages.append({"role": "user", "content": transcript})

        while True:
            resp = self.client.messages.create(
                model=self.cfg.model,
                max_tokens=self.cfg.max_tokens,
                system=SYSTEM_PROMPT,
                tools=TOOLS,
                messages=self.messages,
            )
            self.messages.append({"role": "assistant", "content": resp.content})

            if resp.stop_reason != "tool_use":
                # No tool was called. Speak any stray text so the user hears something.
                text = "".join(
                    b.text for b in resp.content if getattr(b, "type", None) == "text"
                ).strip()
                if text:
                    self.ha.speak(text)
                break

            tool_results = []
            for block in resp.content:
                if getattr(block, "type", None) != "tool_use":
                    continue
                log.info("tool_use: %s(%s)", block.name, block.input)
                try:
                    result = dispatch(block.name, block.input, self.ha)
                except Exception as exc:  # keep the loop alive on backend errors
                    log.exception("tool %s failed", block.name)
                    result = f"Error running {block.name}: {exc}"
                tool_results.append(
                    {
                        "type": "tool_result",
                        "tool_use_id": block.id,
                        "content": result,
                    }
                )

            self.messages.append({"role": "user", "content": tool_results})

        # Keep history from growing without bound over a long-running session.
        if len(self.messages) > 40:
            self.messages = self.messages[-40:]
