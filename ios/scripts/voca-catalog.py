"""Check bundled text without network access. --generate requires Dizione and its local English data."""
import json
import sys
import re
from functools import lru_cache
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "MicroVoca"


def load(path):
    return json.loads(path.read_text(encoding="utf8"))


def texts():
    catalog = load(ROOT / "Generated/Pronunciation/catalog.json")
    learning = load(ROOT / "Generated/Learning/library.json")
    lines = {card["text"] for deck in learning["decks"] for card in deck["cards"]}
    lines.update(row["english"] for row in load(ROOT / "Generated/Lesson/lesson.json")["lines"])
    for pair in catalog["pairs"]:
        for trial in pair["rounds"]:
            lines.update(trial["words"])
    for entry in [*catalog["words"], *catalog["guides"].values(), *catalog["drills"]]:
        lines.update(entry.get(field) for field in ("word", "phrase", "sentence", "focusText"))
    lines = {line.strip() for line in lines if line and line.strip()}
    # Mirror PracticeWordToken.spoken, preserving spelling, case and contractions.
    words = {re.sub(r"^[^a-zA-Z0-9]+|[^a-zA-Z0-9]+$", "", word)
             for line in lines for word in line.split()}
    return lines | {word for word in words if len(word.encode()) <= 80
                    and re.fullmatch(r"[A-Za-z]+(?:['’‐‑-][A-Za-z]+)*", word)}


@lru_cache(maxsize=8192)
def encode(text):
    import dizione
    result = dizione.phonemize(text)
    if result.unknown:
        raise ValueError("Unknown phoneme")
    return [list(result.ids), list(result.stress)]


def divide(text):
    # Allow either voice to retry long utterances with phrase boundaries. Prefer
    # balanced sections ending in punctuation or starting with a conjunction.
    words = text.split()
    options = []
    for i in range(1, len(words)):
        left, right = " ".join(words[:i]), " ".join(words[i:])
        boundary = 0 if left[-1] in ".?!,;:" else 1 if words[i].lower() in {
            "and", "but", "before", "after", "when", "if", "that", "because", "or", "so", "while"
        } else 2
        options.append((abs(len(left) - len(right)) + 10 * boundary, left, right))
    if not options:
        raise ValueError("Cannot divide long word")
    _, left, right = min(options)
    parts = []
    for part in (left, right):
        encoded = encode(part)
        parts.extend([encoded] if len(encoded[0]) <= 40 else divide(part))
    return parts


def valid(pair, limit):
    ids, stress = pair
    return (3 <= len(ids) == len(stress) <= limit and ids[0] == 1 and ids[-1] == 2
            and any(i >= 17 for i in ids) and all(type(i) is int and 0 < i < 76 and i != 4 for i in ids)
            and all(type(i) is int and 0 <= i <= 2 for i in stress))


def main():
    lines = texts()
    if "--generate" in sys.argv:
        phones = {line: encode(line) for line in sorted(lines)}
        splits = {line: divide(line) for line, pair in phones.items() if len(pair[0]) > 40}
    else:
        phones, splits = (load(SOURCE / name) for name in ("phones.json", "splits.json"))
    if lines != set(phones) or set(splits) != {k for k, v in phones.items() if len(v[0]) > 40}:
        raise ValueError("Catalog changed. Regenerate the offline phonemes.")
    if not all(valid(pair, 512) for pair in phones.values()) or not all(
            2 <= len(parts) <= 16 and all(valid(pair, 40) for pair in parts) for parts in splits.values()):
        raise ValueError("Malformed offline phoneme data")
    if "--generate" in sys.argv:
        for name, data in (("phones", phones), ("splits", splits)):
            (SOURCE / (name + ".json")).write_text(json.dumps(data, ensure_ascii=False, separators=(",", ":")) + "\n")
    print(f"Micro Voca: {len(lines)} unique prompts, {len(splits)} phrase fallback plans")


if __name__ == "__main__":
    main()
