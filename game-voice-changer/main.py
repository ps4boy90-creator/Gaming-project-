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
    parser.add_argument("--card", action="store_true", help="with --self-test: set up and test the graphics card")
    parser.add_argument("--train", type=Path, metavar="VOICE_FOLDER")
    parser.add_argument("--parent", type=int, help=argparse.SUPPRESS)
    args = parser.parse_args()
    if args.train:
        del os.environ["OPENBLAS_NUM_THREADS"]
        from gvc import gpu

        if gpu.activate():      # decides which PyTorch is loaded
            try:
                import torch  # noqa: F401
            except (ImportError, OSError):
                import traceback

                traceback.print_exc()
                return gpu.train_without(args.train)
        from gvc import training

        return training.main(args.train, args.parent)
    if args.self_test:
        from gvc import selftest

        return selftest.main(args.self_test, args.speech, args.feed, args.mic, args.card)
    from gvc import ui

    return ui.run()


if __name__ == "__main__":
    sys.exit(main())
