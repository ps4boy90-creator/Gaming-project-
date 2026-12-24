"""Create the built-in voices and the test recording.

    python tools/make_presets.py --kokoro kokoro-v1.0.onnx --voices voices-v1.0.bin --speaker speaker.onnx

Every built-in voice is synthetic: it comes from the Kokoro-82M text-to-speech model
(Apache-2.0), so none of them is a recording of a particular person made for this app.

Needs: kokoro-onnx plus the app's own requirements. The results are committed, so this only
has to run when the list below changes.
"""

import argparse
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from gvc.dsp import resample  # noqa: E402
from gvc.engine import SAMPLE_RATE, SpeakerEncoder  # noqa: E402
from gvc.voices import pick_speech, write_voice  # noqa: E402

# name, note, Kokoro voice, language
# These six matched their target best when a male voice was converted into them.
VOICES = [
    ("Bella", "Bright, American", "af_bella", "en-us"),
    ("Isabella", "Soft, British", "bf_isabella", "en-gb"),
    ("Jessica", "Young, American", "af_jessica", "en-us"),
    ("Ava", "Warm, American", "af_heart", "en-us"),
    ("Sarah", "Calm, American", "af_sarah", "en-us"),
    ("Aoede", "Light, American", "af_aoede", "en-us"),
]
SCRIPT = (
    "Okay, I am heading to the north side of the map now. Stay close, watch the rooftops, and tell me if you "
    "hear any footsteps. Oh, nice shot! Did you see that? We can win this round if we keep calm and move together."
)
TEST_LINE = "Hey team, this is my normal voice. Two players are moving toward the bridge. Cover me while I heal. Good game, everyone."


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--kokoro", required=True)
    parser.add_argument("--voices", required=True)
    parser.add_argument("--speaker", type=Path, required=True)
    parser.add_argument("--out", type=Path, default=Path(__file__).resolve().parent.parent / "presets")
    parser.add_argument("--tests", type=Path, default=Path(__file__).resolve().parent.parent / "tests" / "data")
    args = parser.parse_args()

    import soundfile as sf
    from kokoro_onnx import Kokoro

    tts, encoder = Kokoro(args.kokoro, args.voices), SpeakerEncoder(args.speaker)
    for number, (name, note, voice, language) in enumerate(VOICES, 1):
        audio, rate = tts.create(SCRIPT, voice=voice, lang=language)
        speech = pick_speech(resample(audio, rate, SAMPLE_RATE))
        write_voice(args.out / f"{number:02d}-{name.lower()}", name, note, encoder.embed(speech), speech)
        print(name, round(len(speech) / SAMPLE_RATE, 1), "s", flush=True)
    args.tests.mkdir(parents=True, exist_ok=True)
    audio, rate = tts.create(TEST_LINE, voice="am_michael", lang="en-us")
    sf.write(args.tests / "male.ogg", resample(audio, rate, SAMPLE_RATE), SAMPLE_RATE, format="OGG", subtype="VORBIS")


if __name__ == "__main__":
    main()
