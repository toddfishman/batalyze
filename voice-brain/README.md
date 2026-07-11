# voice-brain — an always-on Claude voice assistant you actually own

A proof-of-concept for the "free Alexa" idea: instead of trying to hijack an Echo
(impossible — Amazon owns the wake word), you run **your own wake word locally** and
route **every** utterance to **Claude** as the brain. Because you own the wake word,
the assistant is always on, answers everything by default, and can **speak arbitrary
text whenever it wants** — the exact things Amazon's Skill SDK will not let you do.

```
   wake word (yours)  →  speech-to-text  →  Claude (the brain)  →  actions
   openWakeWord          faster-whisper      tool-use loop          speak / play music / …
                                                                    via Home Assistant
```

## Why this exists (the Alexa contrast)

| Capability | Alexa + Skill SDK | This project |
|---|---|---|
| Auto-on, no invocation | ❌ must say "Alexa, open …" | ✅ you own the wake word |
| Answer *every* utterance | ❌ Amazon's NLU decides | ✅ everything goes to Claude |
| Speak arbitrary text on demand | ❌ templates/notifications only | ✅ `speak()` anytime |
| Swap the brain for Claude | ❌ guest agent at best | ✅ Claude *is* the brain |
| Play music | ✅ | ✅ via Music Assistant |

## Quick start — no hardware needed

You can exercise the whole brain (Claude → tool calls) with just an API key:

```bash
cd voice-brain
python -m venv .venv && source .venv/bin/activate
pip install anthropic requests            # brain-only deps
cp .env.example .env                       # add your ANTHROPIC_API_KEY
python run.py --text --dry-run
```

Then type things like:

```
you > what's the capital of France, say it out loud
you > play some lo-fi beats
you > pause the music
```

`--dry-run` logs the Home Assistant calls instead of sending them, so you can see
exactly what `speak()` / `play_music()` would do without any HA server.

## Full voice loop

```bash
pip install -r requirements.txt            # adds whisper + wake word + mic
cp .env.example .env                        # add ANTHROPIC_API_KEY + HA_TOKEN + entities
python run.py                               # say your wake word, then talk
```

The first run downloads the Whisper and wake-word models. Latency on a modern
laptop/mini-PC is ~1–2s end to end.

## Hardware this is meant for

- **Mic/speaker:** Home Assistant **Voice PE** (~$59) or a DIY ESP32 satellite —
  anything that gets audio into the machine running this.
- **Brain host:** a Raspberry Pi 5, a mini-PC, or any always-on box.
- **Speakers for music:** route Music Assistant to a real speaker (Sonos, WiiM,
  AirPlay, or the Voice PE's 3.5mm out); the onboard speaker is fine for replies,
  modest for music.

## How to extend it

Adding a capability is two edits:

1. Add a tool schema in `src/tools.py` and a branch in `dispatch()`.
2. Implement the action (e.g. a new `HomeAssistant` method in `src/ha_client.py`,
   or any other backend — lights, timers, calendar, MCP servers, etc.).

Claude decides when to call it. Want the full Claude Code / Agent SDK experience
(MCP tools, filesystem, shell)? Swap the `Brain` in `src/brain.py` for an Agent
SDK client — the audio front-end and HA actions stay exactly the same.

## Files

```
run.py             entrypoint + text/voice loops
src/config.py      env-driven configuration
src/audio.py       wake word + capture + STT (lazy-imported)
src/brain.py       Claude tool-use loop (the brain)
src/tools.py       tool schemas + dispatcher
src/ha_client.py   Home Assistant: speak() / play_music() / media_control()
```

> This is a starting scaffold, not a finished product — it's here to make the
> "own the wake word, put Claude behind it" architecture concrete and runnable.
