#!/usr/bin/env python3
"""Narration script + placeholder voice files for "Harlan Road".

narration/lines.json is the source of truth. This writes:
  narration/script.md            the full script, grouped by act, for a voice session
  narration/audio/<LINE_ID>.wav  one silent placeholder per spoken line

    python3 tools/gen_narration.py           # regenerate both
    python3 tools/gen_narration.py --check   # verify they match lines.json, write nothing

A placeholder is a quarter second of silence: too short to count as a recording, so the
game times the subtitle from the length of the text. Drop a real take over the file (same
name, any length over half a second) and the game uses its length instead.
Recordings are never overwritten: a file longer than a placeholder is left alone.
"""
import json
import os
import sys
import wave

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LINES = os.path.join(ROOT, "narration", "lines.json")
SCRIPT = os.path.join(ROOT, "narration", "script.md")
AUDIO = os.path.join(ROOT, "narration", "audio")
SPOKEN = {"NARRATOR", "WALT", "RUTH", "JUNE", "RADIO"}
RATE = 8000
PLACEHOLDER_FRAMES = RATE // 4

ACTS = {
    0: "Opening cards",
    1: "Act 1 — Ordinary Evening",
    2: "Act 2 — First Contact",
    3: "Act 3 — Siege",
    4: "Act 4 — The Road",
    5: "Endings",
    6: "Failure fragments (played over black before a checkpoint reloads)",
}
WHO = {
    "NARRATOR": "Narrator (Eli, years later)",
    "WALT": "Walt",
    "RUTH": "Ruth",
    "JUNE": "June",
}
ENDINGS = {"best": "Best — dawn", "partial": "Partial — two of us", "worst": "Worst — Eli alone"}


def estimate(text: str) -> float:
    """Same rule as Narration.duration_of() in the game."""
    return max(2.5, min(12.0, 2.0 + len(text) * 0.055))


def speaker_label(e: dict) -> str:
    s = e["speaker"]
    if s == "RADIO":
        v = e.get("voice", "")
        return "Radio (%s)" % v if v else "Radio"
    if s == "PHONE":
        d = e.get("dir", "in")
        who = e.get("from", "")
        if d == "in":
            return "Text from %s" % who
        return "Text to %s%s" % (who, " — not delivered" if d == "failed" else "")
    if s == "CARD":
        return "Card (text on black)"
    return WHO.get(s, s.title())


def build_script(lines: dict) -> str:
    out = ["# Harlan Road — narration and dialogue script", ""]
    out.append("Generated from `narration/lines.json` by `tools/gen_narration.py`. Do not edit by hand.")
    out.append("")
    out.append("Every spoken line has a placeholder at `narration/audio/<LINE ID>.wav`. Record over the")
    out.append("file with the same name; the game picks up the new length by itself.")
    out.append("")
    out.append("**Voices.** *Narrator* — Eli in his thirties, recorded close and dry, as if across a")
    out.append("kitchen table: unhurried, plain, never performing. His tone in the three endings differs:")
    out.append("steady and almost warm (best), careful and grieving (partial), flat and clipped (worst).")
    out.append("*Walt* 48, practical, dismissive until he isn't. *Ruth* 45, level, quick. *June* 9,")
    out.append("matter-of-fact; she is never frightened in the way the adults are. *Radio* lines are")
    out.append("played through the radio filter.")
    out.append("")
    spoken = [k for k, e in lines.items() if e["speaker"] in SPOKEN]
    total = sum(estimate(lines[k]["text"]) for k in spoken)
    out.append("%d lines in all, %d spoken (about %d min %02d s at the placeholder timing)."
               % (len(lines), len(spoken), int(total // 60), int(total % 60)))
    out.append("")
    for act in sorted(ACTS):
        ids = [k for k, e in lines.items() if int(e.get("act", 0)) == act]
        if not ids:
            continue
        out.append("## " + ACTS[act])
        out.append("")
        last_end = None
        for k in ids:
            e = lines[k]
            end = e.get("ending")
            if end != last_end and end:
                out.append("### " + ENDINGS.get(end, end))
                out.append("")
            last_end = end
            text = e["text"].replace("\n", " / ")
            out.append("**`%s`** — *%s*  " % (k, speaker_label(e)))
            out.append(text)
            out.append("")
    return "\n".join(out).rstrip() + "\n"


def write_placeholder(path: str) -> None:
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(1)
        w.setframerate(RATE)
        w.writeframes(bytes([128]) * PLACEHOLDER_FRAMES)


def is_placeholder(path: str) -> bool:
    try:
        with wave.open(path, "rb") as w:
            return w.getnframes() / float(w.getframerate()) <= 0.5
    except (wave.Error, EOFError, OSError):
        return False


def main() -> int:
    check = "--check" in sys.argv[1:]
    with open(LINES, encoding="utf-8") as f:
        lines = json.load(f)
    problems = []
    for k, e in lines.items():
        if "speaker" not in e or "text" not in e or "act" not in e:
            problems.append("%s: needs speaker, text and act" % k)
    script = build_script(lines)
    spoken = [k for k, e in lines.items() if e.get("speaker") in SPOKEN]
    os.makedirs(AUDIO, exist_ok=True)
    have = {f[:-4] for f in os.listdir(AUDIO) if f.endswith(".wav")}
    if check:
        if not os.path.exists(SCRIPT) or open(SCRIPT, encoding="utf-8").read() != script:
            problems.append("narration/script.md is out of date")
        for k in spoken:
            if k not in have:
                problems.append("missing narration/audio/%s.wav" % k)
        for k in sorted(have - set(spoken)):
            problems.append("narration/audio/%s.wav has no line" % k)
    else:
        with open(SCRIPT, "w", encoding="utf-8") as f:
            f.write(script)
        made = 0
        for k in spoken:
            p = os.path.join(AUDIO, k + ".wav")
            if not os.path.exists(p):
                write_placeholder(p)
                made += 1
        removed = 0
        for k in sorted(have - set(spoken)):
            p = os.path.join(AUDIO, k + ".wav")
            if is_placeholder(p):
                os.remove(p)
                for ext in (".import",):
                    if os.path.exists(p + ext):
                        os.remove(p + ext)
                removed += 1
            else:
                problems.append("narration/audio/%s.wav is a recording with no line (left in place)" % k)
        print("script.md written: %d lines, %d spoken; %d placeholders made, %d removed"
              % (len(lines), len(spoken), made, removed))
    for p in problems:
        print("PROBLEM:", p)
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
