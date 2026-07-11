"""Thin Home Assistant REST client.

This is the whole point of the project: because *we* own the wake word, we can
make our device say arbitrary text or play music at any time — no Amazon skill,
no invocation, no session timeout. Both actions are plain HA service calls.

Docs: https://developers.home-assistant.io/docs/api/rest/
"""
from __future__ import annotations

import logging

import requests

from config import Config

log = logging.getLogger("ha")


class HomeAssistant:
    def __init__(self, cfg: Config, dry_run: bool = False):
        self.cfg = cfg
        self.dry_run = dry_run or not cfg.ha_token
        if self.dry_run:
            log.warning("Home Assistant in DRY-RUN mode (no HA_TOKEN) — calls are logged, not sent.")

    def _call_service(self, domain: str, service: str, data: dict) -> None:
        if self.dry_run:
            log.info("[dry-run] %s.%s %s", domain, service, data)
            return
        url = f"{self.cfg.ha_base_url}/api/services/{domain}/{service}"
        headers = {
            "Authorization": f"Bearer {self.cfg.ha_token}",
            "Content-Type": "application/json",
        }
        resp = requests.post(url, headers=headers, json=data, timeout=15)
        resp.raise_for_status()
        log.info("%s.%s -> %s", domain, service, resp.status_code)

    def speak(self, message: str) -> str:
        """Say arbitrary text out loud, right now. The capability Alexa withholds."""
        self._call_service(
            "tts",
            "speak",
            {
                "entity_id": self.cfg.tts_entity,
                "media_player_entity_id": self.cfg.media_player,
                "message": message,
            },
        )
        return f"Spoke: {message!r}"

    def play_music(self, query: str) -> str:
        """Search + play music via Music Assistant on the configured player."""
        self._call_service(
            "music_assistant",
            "play_media",
            {
                "entity_id": self.cfg.music_player,
                "media_id": query,
                "media_type": "track",
            },
        )
        return f"Playing music matching: {query!r}"

    def media_control(self, action: str) -> str:
        """pause / resume / next / previous / stop on the music player."""
        service = {
            "pause": "media_pause",
            "resume": "media_play",
            "play": "media_play",
            "next": "media_next_track",
            "previous": "media_previous_track",
            "stop": "media_stop",
        }.get(action)
        if not service:
            return f"Unknown media action: {action}"
        self._call_service("media_player", service, {"entity_id": self.cfg.music_player})
        return f"Media: {action}"
