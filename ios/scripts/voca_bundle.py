"""Validate only expected compiled iOS 17 Micro Voca files before copying or signing."""
from pathlib import Path
import re
import json

MODELS = ("Encoder", "Decoder", "Vocoder")
RESOURCES = {"phones.json", "splits.json", "NOTICE", "LICENSE", "LICENSE.cmudict", "LICENSE.homograph-data"}
REQUIRED = {"model.mil", "coremldata.bin", "weights/weight.bin"}
OPTIONAL = {"analytics/coremldata.bin", "metadata.json"}
MACH = {bytes.fromhex(magic) for magic in ("feedface", "cefaedfe", "feedfacf", "cffaedfe",
                                           "cafebabe", "bebafeca", "cafebabf", "bfbafeca")}


def assets(root):
    if root.is_symlink() or not root.is_dir():
        raise ValueError("Missing Micro Voca directory")
    expected = set(RESOURCES)
    for name in MODELS:
        folder = root / (name + ".mlmodelc")
        if folder.is_symlink() or not folder.is_dir():
            raise ValueError("Missing compiled Micro Voca model")
        members = set()
        for item in folder.rglob("*"):
            leaf = item.relative_to(folder).as_posix()
            if item.is_symlink():
                raise ValueError("Unexpected link in model")
            if item.is_dir() and leaf in {"weights", "analytics"}:
                continue
            if leaf not in REQUIRED | OPTIONAL or not item.is_file() or not 0 < item.stat().st_size <= 10_000_000:
                raise ValueError("Unexpected Micro Voca resource")
            with item.open("rb") as stream:
                if stream.read(4) in MACH:
                    raise ValueError("Executable in Micro Voca model")
            if leaf.endswith(".json"):
                json.loads(item.read_bytes())
            members.add(leaf)
            expected.add(item.relative_to(root).as_posix())
        if not REQUIRED <= members:
            raise ValueError("Incomplete Micro Voca model")
        mil = (folder / "model.mil").read_bytes()
        if re.findall(rb"\bfunc\s+\w+<([^>]+)>", mil) != [b"ios17"]:
            raise ValueError("Expected a single iOS 17 Core ML function")
    if any(path.is_symlink() for path in root.rglob("*")) or expected != {
            path.relative_to(root).as_posix() for path in root.rglob("*") if path.is_file()}:
        raise ValueError("Unexpected or missing Micro Voca files")
    return expected


if __name__ == "__main__":
    import sys
    print("Verified Micro Voca resources", len(assets(Path(sys.argv[1]))))
