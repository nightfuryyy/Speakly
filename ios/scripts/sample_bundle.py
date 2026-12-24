"""Check the exact local recordings copied by the SampleAudio folder reference."""
from hashlib import sha256
import json
import re


def assets(folder):
    manifest = folder / "index.json"
    if folder.is_symlink() or manifest.is_symlink() or manifest.stat().st_size > 1_000_000:
        raise ValueError("Invalid recording index")
    index = json.loads(manifest.read_bytes())
    if not isinstance(index, dict) or not index:
        raise ValueError("Expected a recording index")
    expected = {"index.json"}
    for line, digest in index.items():
        if (not line.strip() or line != line.strip() or not isinstance(digest, str)
                or not re.fullmatch("[a-f0-9]{64}", digest)):
            raise ValueError("Invalid sample entry")
        name = digest + ".m4a"
        clip = folder / name
        if clip.is_symlink() or not clip.is_file() or not 0 < clip.stat().st_size <= 1_000_000:
            raise ValueError("Missing or oversized recording")
        data = clip.read_bytes()
        if data[4:8] != b"ftyp" or sha256(data).hexdigest() != digest:
            raise ValueError("Invalid recording")
        expected.add(name)
    if {p.name for p in folder.iterdir()} != expected:
        raise ValueError("Unexpected recording resource")
    return expected
