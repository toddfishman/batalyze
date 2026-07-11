#!/usr/bin/env python3
"""Always-on voice brain — entrypoint.

    wake word (yours)  ->  speech-to-text  ->  Claude (the brain)  ->  actions
                                                                       (speak / music / ...)

Modes:
    python run.py                 # full voice loop (needs mic + audio deps)
    python run.py --text          # type utterances instead of speaking (no mic needed)
    python run.py --dry-run       # don't call Home Assistant; log actions instead
    python run.py --text --dry-run  # pure brain test, zero hardware, zero HA

The wake word runs locally, so unlike an Amazon skill this answers *every*
utterance by default and can speak arbitrary text whenever it wants.
"""
from __future__ import annotations

import argparse
import logging
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent / "src"))

from brain import Brain  # noqa: E402
from config import load_config  # noqa: E402
from ha_client import HomeAssistant  # noqa: E402


def main() -> None:
    parser = argparse.ArgumentParser(description="Always-on Claude voice brain")
    parser.add_argument(
        "--text", action="store_true", help="Type utterances instead of using the mic."
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Log Home Assistant actions instead of sending them.",
    )
    parser.add_argument("-v", "--verbose", action="store_true")
    args = parser.parse_args()

    logging.basicConfig(
        level=logging.DEBUG if args.verbose else logging.INFO,
        format="%(asctime)s %(name)s %(levelname)s %(message)s",
        datefmt="%H:%M:%S",
    )

    cfg = load_config()
    cfg.require_brain()
    ha = HomeAssistant(cfg, dry_run=args.dry_run)
    brain = Brain(cfg, ha)

    if args.text:
        run_text_loop(brain)
    else:
        run_voice_loop(brain, cfg)


def run_text_loop(brain: Brain) -> None:
    print("Text mode. Type an utterance and press enter (Ctrl-C to quit).\n")
    try:
        while True:
            transcript = input("you > ").strip()
            if not transcript:
                continue
            brain.handle(transcript)
    except (KeyboardInterrupt, EOFError):
        print("\nbye.")


def run_voice_loop(brain: Brain, cfg) -> None:
    # Imported here so text mode never needs audio libraries installed.
    from audio import Ears  # noqa: PLC0415

    ears = Ears(cfg)
    log = logging.getLogger("loop")
    log.info("Voice brain online. Say '%s' to start.", cfg.wake_word)
    while True:
        ears.wait_for_wake()
        audio = ears.capture_utterance()
        transcript = ears.transcribe(audio)
        if not transcript:
            log.info("(heard nothing)")
            continue
        log.info("heard: %s", transcript)
        brain.handle(transcript)


if __name__ == "__main__":
    main()
