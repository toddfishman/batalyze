"""Tool schemas exposed to Claude, plus a dispatcher that runs them.

Adding a capability to the assistant = adding one entry here and one method on
HomeAssistant (or any other backend). Claude decides when to call them.
"""
from __future__ import annotations

from ha_client import HomeAssistant

TOOLS = [
    {
        "name": "speak",
        "description": (
            "Say something out loud to the user through the speaker, immediately. "
            "Use this for any spoken reply, announcement, reminder, or answer."
        ),
        "input_schema": {
            "type": "object",
            "properties": {
                "message": {
                    "type": "string",
                    "description": "The exact words to speak aloud.",
                }
            },
            "required": ["message"],
        },
    },
    {
        "name": "play_music",
        "description": (
            "Play music. Pass a natural-language query such as an artist, song, "
            "album, playlist, or genre (e.g. 'Radiohead', 'lo-fi beats')."
        ),
        "input_schema": {
            "type": "object",
            "properties": {
                "query": {
                    "type": "string",
                    "description": "What to play — artist, song, album, playlist or genre.",
                }
            },
            "required": ["query"],
        },
    },
    {
        "name": "media_control",
        "description": "Control current playback: pause, resume, next, previous, or stop.",
        "input_schema": {
            "type": "object",
            "properties": {
                "action": {
                    "type": "string",
                    "enum": ["pause", "resume", "next", "previous", "stop"],
                }
            },
            "required": ["action"],
        },
    },
]


def dispatch(name: str, args: dict, ha: HomeAssistant) -> str:
    """Execute a tool call and return a short result string for the model."""
    if name == "speak":
        return ha.speak(args["message"])
    if name == "play_music":
        return ha.play_music(args["query"])
    if name == "media_control":
        return ha.media_control(args["action"])
    return f"Unknown tool: {name}"
