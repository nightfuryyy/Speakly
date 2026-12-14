"""Run with pronunciada==1.3.1 (no model or API required)."""
import json
import pathlib
import subprocess
from pronunciada.core import phones_for

root = pathlib.Path(__file__).resolve().parent.parent
source = subprocess.check_output(
    ["node", "--input-type=module", "-e", "import {passages} from './src/passages.js'; console.log(JSON.stringify(passages.flatMap(p => p.lines)))"],
    cwd=root, text=True,
)
targets = {text: phones_for(text, "en") for text in json.loads(source)}
(root / "src/pronunciation-targets.json").write_text(
    json.dumps(targets, ensure_ascii=False, separators=(",", ":")) + "\n", encoding="utf-8",
)
