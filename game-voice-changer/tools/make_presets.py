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

import numpy as np  # noqa: E402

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
# Synthetic people who say the practice sentences while a voice is trained (gvc/training.py).
PRACTICE = ["am_adam", "am_michael", "am_fenrir", "am_puck", "am_onyx", "am_eric", "bm_george", "bm_lewis",
            "bm_daniel", "bm_fable", "af_sky", "af_river", "af_kore", "bf_alice"]
CHECKERS = ["am_liam", "am_echo", "am_santa", "af_nova", "bf_lily"]
CHECK_LINES = [
    "I am going to check the building on the left. If you see anyone near the garage, call it out and wait for me.",
    "Sorry, I was talking to my brother. How many are left? Okay, stay together and move up slowly to the next house.",
]
# Everyday sentences with every English sound, so that a voice trained on a short recording does
# not forget the sounds that recording lacks (gvc/training.py).
SENTENCES = """
The quick brown fox jumps over the lazy dog, then naps by the fire.|Push left, there are three of them behind the red truck.
I need healing, can somebody drop a shield for me?|She usually measures the treasure with great pleasure.
How much would you charge to change these gauges?|We both thought the third path was worth the trouble.
Watch out, sniper on the roof of the yellow house!|My younger brother always sings in the kitchen on Sundays.
Joy enjoyed the noisy toys that the boys destroyed.|Could you please put the good books back on the shelf?
Ouch, that sound was loud enough to wake the whole town.|Grab the extra ammo and rotate before the zone closes.
Vivian gave five heavy velvet gloves to Steven.|Zebras graze lazily near the frozen lazy river.
Right, I will hold this angle while you plant the bomb.|Charlie chose the cheapest chair in the church hall.
Nice shot! That was unbelievable, do it again.|The weather there is rather better than it was in March.
Shall we share the fresh fish and chips she ordered?|Young engineers use unusual tools to fuse huge tubes.
Wait, wait, wait. I hear footsteps on the stairs.|A purple bird turned and heard the first word.
Okay, one more round and then I really have to go.|Our hour at the tower was over far too early.
Who knew that blue shoes could improve your mood?|Bring me the long string hanging along the wing.
He laughed after half the class had passed the glass.|Do not go in there alone, they are camping the door.
Five, four, three, two, one, zero, let us go!|Eight great apes ate grapes and played all day.
I think I saw something move in those bushes.|It is a bit chilly in the city this winter evening.
Mom made warm muffins for my friends this morning.|Get in the car, get in the car, we are leaving now.
What a wonderful view, I could stay here for a week.|Kate quickly packed the cookies back in the black bag.
""".replace("\n", "|").strip("|").split("|")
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
    others = {}
    for voice in PRACTICE:
        audio, rate = tts.create(SCRIPT, voice=voice, lang="en-us" if voice[0] == "a" else "en-gb")
        others[voice] = encoder.embed(pick_speech(resample(audio, rate, SAMPLE_RATE)))
    np.savez(args.out / "practice_voices.npz", **others)
    readers = ["am_michael", "af_sky", "bm_george", "af_river", "am_puck", "bf_alice", "am_onyx", "bm_lewis"]
    lines = []
    for i, sentence in enumerate(SENTENCES):
        voice = readers[i % len(readers)]
        audio, rate = tts.create(sentence, voice=voice, lang="en-us" if voice[0] == "a" else "en-gb")
        lines.append(pick_speech(resample(audio, rate, SAMPLE_RATE), least=0.5))
    sentences = np.concatenate(lines)
    sf.write(args.out / "sentences.ogg", sentences, SAMPLE_RATE, format="OGG", subtype="VORBIS")
    print(len(lines), "sentences,", round(len(sentences) / SAMPLE_RATE), "s")
    # Different people than any of the practice voices, to check trained voices with.
    for number, voice in enumerate(CHECKERS, 1):
        audio, rate = tts.create(CHECK_LINES[number % 2], voice=voice, lang="en-us" if voice[0] == "a" else "en-gb")
        sf.write(args.out / f"checker{number}.ogg", resample(audio, rate, SAMPLE_RATE), SAMPLE_RATE, format="OGG", subtype="VORBIS")
    args.tests.mkdir(parents=True, exist_ok=True)
    audio, rate = tts.create(TEST_LINE, voice="am_michael", lang="en-us")
    sf.write(args.tests / "male.ogg", resample(audio, rate, SAMPLE_RATE), SAMPLE_RATE, format="OGG", subtype="VORBIS")


if __name__ == "__main__":
    main()
