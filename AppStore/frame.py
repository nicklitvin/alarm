#!/usr/bin/env python3
"""Puts each plain screenshot under a caption, at the exact size the App Store wants.

    python3 frame.py <folder with iphone/ and ipad/> <output folder>

The result is the same size as the screenshot it's made from, plus iphone-medium/: the iPhone ones for
6.1" and 6.3" displays, which have a place of their own on the App Store. Needs: pip install pillow
"""
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageOps

# File name (without .png): headline, line under it.
CAPTIONS = {
    "01-skip": ("Skip your alarm\nbefore it rings", "Up early? Let everyone else sleep."),
    "02-skipped": ("Just that one ring", "Your alarm stays on for its other days."),
    "03-timers": ("Timers in one tap", "Plus a stopwatch with laps."),
    "04-todos": ("To-dos that\nremind you", "Pick a deadline in one tap."),
    "05-note": ("Quick notes\nand checklists", "Type, or just talk."),
    "06-calculator": ("A calculator too", "Everything in one simple app."),
}
MEDIUM = (1206, 2622)
TOP, BOTTOM = (255, 160, 10), (255, 94, 58)  # the app icon's orange
FONTS = ["/System/Library/Fonts/SFNS.ttf", "C:/Windows/Fonts/segoeui.ttf",
         "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"]


def font(size, bold):
    path = next(f for f in FONTS if Path(f).exists())
    if not path.endswith("SFNS.ttf"):
        heavy = Path(path.replace("segoeui", "segoeuib").replace("DejaVuSans.", "DejaVuSans-Bold."))
        return ImageFont.truetype(str(heavy) if bold else path, size)
    f = ImageFont.truetype(path, size)
    f.set_variation_by_name("Bold" if bold else "Medium")
    return f


def rounded(size, radius):
    # Drawn at 4x and scaled down, for smooth corners.
    mask = Image.new("L", (size[0] * 4, size[1] * 4), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, size[0] * 4 - 1, size[1] * 4 - 1), radius * 4, fill=255)
    return mask.resize(size, Image.LANCZOS)


def frame(shot, headline, line, ipad):
    w, h = shot.size
    canvas = Image.new("RGB", (1, h))
    for y in range(h):
        t = y / (h - 1)
        canvas.putpixel((0, y), tuple(round(a + (b - a) * t) for a, b in zip(TOP, BOTTOM)))
    canvas = canvas.resize((w, h))
    draw = ImageDraw.Draw(canvas)

    big, small = font(round(w * (0.075 if ipad else 0.105)), True), font(round(w * (0.034 if ipad else 0.047)), False)
    # One headline height for all, so the screens line up from one picture to the next.
    center = round(h * (0.096 if ipad else 0.108))
    draw.multiline_text((w / 2, center), headline, font=big, fill="white", anchor="mm", align="center", spacing=round(w * 0.012))
    draw.text((w / 2, round(h * (0.2 if ipad else 0.205))), line, font=small, fill="white", anchor="mm")

    # The device runs off the bottom edge.
    sw = round(w * 0.82)
    sh = round(h * sw / w)
    left, top = (w - sw) // 2, round(h * 0.245)
    bezel, radius = round(w * 0.014), round(w * (0.03 if ipad else 0.115))
    outer = rounded((sw + 2 * bezel, sh + 2 * bezel), radius + bezel)
    shadow = Image.new("L", (w, h), 0)
    shadow.paste(outer.point(lambda v: v * 90 // 255), (left - bezel, top - bezel + round(h * 0.008)))
    canvas.paste((120, 30, 0), (0, 0), shadow.filter(ImageFilter.GaussianBlur(w * 0.025)))
    canvas.paste((18, 18, 20), (left - bezel, top - bezel), outer)
    canvas.paste(shot.convert("RGB").resize((sw, sh), Image.LANCZOS), (left, top), rounded((sw, sh), radius))
    return canvas


def main():
    source, out = Path(sys.argv[1]), Path(sys.argv[2])
    for device in ("iphone", "ipad"):
        (out / device).mkdir(parents=True, exist_ok=True)
        for name, (headline, line) in CAPTIONS.items():
            with Image.open(source / device / f"{name}.png") as shot:
                picture = frame(shot, headline, line, device == "ipad")
            picture.save(out / device / f"{name}.png")
            if device == "iphone":
                (out / "iphone-medium").mkdir(exist_ok=True)
                ImageOps.fit(picture, MEDIUM, Image.LANCZOS).save(out / "iphone-medium" / f"{name}.png")
            print(f"{device}/{name}.png")


if __name__ == "__main__":
    main()
