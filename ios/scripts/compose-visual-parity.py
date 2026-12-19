"""Create side-by-side contact sheets from actual captures; no pixel-equality threshold or cropping."""
import argparse
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

NAMES = ("today", "library", "review", "progress", "advanced", "assistant")
LAYOUT = {"compact": (375, 667, 2), "standard": (402, 874, 3), "large": (440, 956, 3)}


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--viewport", choices=LAYOUT, required=True)
    p.add_argument("--web", required=True, type=Path, help="Directory of six clean Chromium viewport captures")
    p.add_argument("--ios", required=True, type=Path, help="Six fresh candidate Simulator windows")
    p.add_argument("--before", type=Path, help="Optional six old native windows on the identical Simulator")
    p.add_argument("--out", required=True, type=Path, help="New output directory")
    args = p.parse_args()
    width, height, scale = LAYOUT[args.viewport]
    subject = [("Mobile web", args.web, 1)]
    if args.before:
        subject.append(("iOS / before", args.before, scale))
    subject.append(("iOS / candidate", args.ios, scale))
    # Validate entire input set before emitting anything. Do not stretch a mock, compare
    # across different phones or hide a changed user-visible region by masking/cropping.
    for _, folder, dpr in subject:
        for name in NAMES:
            with Image.open(folder / (name + ".png")) as img:
                if img.size != (width * dpr, height * dpr) or img.format != "PNG":
                    raise ValueError(f"{name}: unexpected native pixel dimensions; choose matched viewport")
    args.out.mkdir(parents=True, exist_ok=False)
    font = ImageFont.load_default()
    for name in NAMES:
        board = Image.new("RGB", ((width + 12) * len(subject) + 12, height + 64), "white")
        draw = ImageDraw.Draw(board)
        draw.text((12, 7), f"SPEAKLY    {name.upper()}    |    {width} x {height} logical pts/CSS px", fill="#342e28", font=font)
        for i, (label, folder, dpr) in enumerate(subject):
            x = 12 + i * (width + 12)
            draw.text((x, 29), label, fill="#7f3d2c", font=font)
            with Image.open(folder / (name + ".png")) as im:
                board.paste(im.convert("RGB").resize((width, height), Image.Resampling.LANCZOS), (x, 51))
        board.save(args.out / (name + ".png"))


if __name__ == "__main__":
    main()
