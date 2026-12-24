import argparse
import os
import sys
from pathlib import Path

# The converter does its own work on one thread; stop numpy from starting a pool of its own.
os.environ.setdefault("OPENBLAS_NUM_THREADS", "1")


def main() -> int:
    parser = argparse.ArgumentParser(prog="GameVoiceChanger")
    parser.add_argument("--self-test", type=Path, metavar="REPORT")
    parser.add_argument("--speech", type=Path)
    parser.add_argument("--feed")
    parser.add_argument("--mic")
    args = parser.parse_args()
    if args.self_test:
        from gvc import selftest

        return selftest.main(args.self_test, args.speech, args.feed, args.mic)
    from gvc import ui

    return ui.run()


if __name__ == "__main__":
    sys.exit(main())
