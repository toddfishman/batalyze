"""Configuration for the always-on voice brain.

Secrets and endpoints come from environment variables (optionally loaded from a
`.env` file in the project root). See `.env.example` for the full list.
"""
from __future__ import annotations

import os
from dataclasses import dataclass, field
from pathlib import Path


def _load_dotenv() -> None:
    """Minimal .env loader so we don't pull in python-dotenv as a dependency."""
    env_path = Path(__file__).resolve().parent.parent / ".env"
    if not env_path.exists():
        return
    for raw in env_path.read_text().splitlines():
        line = raw.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, _, value = line.partition("=")
        key = key.strip()
        value = value.strip().strip('"').strip("'")
        # Don't clobber values already exported in the real environment.
        os.environ.setdefault(key, value)


def _get(key: str, default: str | None = None) -> str | None:
    val = os.environ.get(key, default)
    return val if val not in ("", None) else default


@dataclass
class Config:
    # --- The brain (Claude) ---
    anthropic_api_key: str | None = field(
        default_factory=lambda: _get("ANTHROPIC_API_KEY")
    )
    model: str = field(default_factory=lambda: _get("BRAIN_MODEL", "claude-sonnet-5"))
    max_tokens: int = field(default_factory=lambda: int(_get("BRAIN_MAX_TOKENS", "1024")))

    # --- Wake word ---
    # Name of an openWakeWord model, e.g. "hey_jarvis", "alexa", "hey_mycroft".
    wake_word: str = field(default_factory=lambda: _get("WAKE_WORD", "hey_jarvis"))
    wake_threshold: float = field(
        default_factory=lambda: float(_get("WAKE_THRESHOLD", "0.5"))
    )

    # --- Speech-to-text (faster-whisper) ---
    whisper_model: str = field(default_factory=lambda: _get("WHISPER_MODEL", "base.en"))
    # Seconds of trailing silence that ends an utterance capture.
    utterance_silence: float = field(
        default_factory=lambda: float(_get("UTTERANCE_SILENCE", "1.2"))
    )
    max_utterance: float = field(
        default_factory=lambda: float(_get("MAX_UTTERANCE_SECONDS", "12"))
    )

    # --- Home Assistant ---
    ha_base_url: str = field(
        default_factory=lambda: _get("HA_BASE_URL", "http://homeassistant.local:8123")
    )
    ha_token: str | None = field(default_factory=lambda: _get("HA_TOKEN"))
    # The TTS engine entity (e.g. Piper) and the speaker to play it on.
    tts_entity: str = field(default_factory=lambda: _get("TTS_ENTITY", "tts.piper"))
    media_player: str = field(
        default_factory=lambda: _get("MEDIA_PLAYER", "media_player.voice_assistant")
    )
    # Music Assistant player + entity used for the play_music tool.
    music_player: str = field(
        default_factory=lambda: _get("MUSIC_PLAYER", "media_player.living_room")
    )

    def require_brain(self) -> None:
        if not self.anthropic_api_key:
            raise SystemExit(
                "ANTHROPIC_API_KEY is not set. Copy .env.example to .env and fill it in."
            )


def load_config() -> Config:
    _load_dotenv()
    return Config()
