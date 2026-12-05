"""Generate content/locales/pseudo_bm.json from en.json.

This is NOT Bahasa Melayu. It is a pseudo-locale for layout testing: accented glyphs plus
~45% extra length (Malay UI strings often run longer than English), with {placeholders} intact.
Usage (from repo root):  python -I scripts/tools/make_pseudo_locale.py
"""
import json
import pathlib
import re

ROOT = pathlib.Path(__file__).resolve().parents[2]
SRC = ROOT / "content" / "locales" / "en.json"
DST = ROOT / "content" / "locales" / "pseudo_bm.json"

ACCENTS = str.maketrans({
    "a": "à", "e": "é", "i": "ì", "o": "ö", "u": "ü", "c": "ç", "n": "ñ", "s": "ŝ", "g": "ĝ", "k": "ķ",
    "A": "À", "E": "É", "I": "Ì", "O": "Ö", "U": "Ü", "C": "Ç", "N": "Ñ", "S": "Ŝ", "G": "Ĝ", "K": "Ķ",
})
FILLER = ["ďéñĝàñ", "ķéţìķà", "ŝéþéŕţì", "ķépàďà", "ŝéñàñĝ", "ţéŕŝéñďìŕì", "ŝàñĝàţ", "ķàñ"]
TOKEN = re.compile(r"(\{[a-z_]+\})")
EXPANSION = 1.45


def pseudo(text: str) -> str:
    parts = TOKEN.split(text)
    out = "".join(p if TOKEN.fullmatch(p) else p.translate(ACCENTS) for p in parts)
    target = int(len(text) * EXPANSION)
    i = 0
    extra = []
    while len(out) + len(" ".join(extra)) + 1 < target:
        extra.append(FILLER[i % len(FILLER)])
        i += 1
    if extra:
        out = out + " " + " ".join(extra)
    return "[" + out + "]"


def main() -> None:
    src = json.loads(SRC.read_text(encoding="utf-8"))
    out = {k: (v if k.startswith("dev.") else pseudo(v)) for k, v in src.items()}
    DST.write_text(json.dumps(out, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"wrote {DST} ({len(out)} keys)")


if __name__ == "__main__":
    main()
