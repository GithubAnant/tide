#!/usr/bin/env python3
"""Regenerate the website and social images from raw/ and wallpapers/.

Run with Python 3 and Pillow: python3 marketing/compose.py
"""

from io import BytesIO
from pathlib import Path

from PIL import Image, ImageCms, ImageDraw, ImageFilter, ImageOps

ROOT = Path(__file__).resolve().parent
DESKTOP = (2880, 1800)
SOCIAL = (1600, 900)
BEZEL_HEIGHT = 29
MENU_BAR_HEIGHT = 38
SRGB = ImageCms.ImageCmsProfile(ImageCms.createProfile("sRGB"))
RESAMPLE = Image.Resampling.LANCZOS

# Name, wallpaper, attachment edge, visual scale relative to app points.
SCENES = (
    ("hero", "ocean", "top", 1.85),
    ("notch-music", "ridge", "top", 1.85),
    ("notch-live", "moonrise", "top", 2.10),
    ("edge-rail", "ridge", "right", 1.90),
    ("edge-focus", "ocean", "right", 1.85),
    ("edge-sleep", "moonrise", "right", 1.85),
)


def load_capture(name):
    with Image.open(ROOT / "raw" / f"{name}.png") as raw:
        capture = raw.convert("RGBA")
        if profile := raw.info.get("icc_profile"):
            capture = ImageCms.profileToProfile(
                capture, BytesIO(profile), SRGB, outputMode="RGBA"
            )
    return capture.crop(capture.getchannel("A").getbbox())


def vignette():
    # Feather a broad ellipse at reduced resolution to avoid a hard mask edge.
    mask = Image.new("L", (360, 225), 61)
    ImageDraw.Draw(mask).ellipse((6, -21, 353, 247), fill=0)
    return mask.filter(ImageFilter.GaussianBlur(35)).resize(DESKTOP, RESAMPLE)


def draw_top_edge(scene):
    width = scene.width
    bezel = ImageDraw.Draw(scene)
    bezel.rectangle((0, 0, width - 1, BEZEL_HEIGHT - 1), fill="#050607")
    bezel.line((0, 0, width - 1, 0), fill="#303236")
    bezel.line((0, 1, width - 1, 1), fill="#141619")
    strip = Image.new("RGBA", (width, MENU_BAR_HEIGHT), (2, 3, 5, 145))
    scene.alpha_composite(strip, (0, BEZEL_HEIGHT))


def draw_camera_notch(scene, scale):
    # The capture's display lacked a hardware notch. Align its centered
    # stand-in with a slim camera housing drawn over the app's black header.
    center = scene.width // 2
    half_width = round(48 * scale)
    bottom = BEZEL_HEIGHT + round(25 * scale) - 2
    bezel = ImageDraw.Draw(scene)
    bezel.rounded_rectangle(
        (center - half_width, BEZEL_HEIGHT - 12, center + half_width, bottom),
        radius=17,
        fill="#08090b",
        outline="#111216",
        width=1,
    )
    bezel.rectangle(
        (center - half_width, BEZEL_HEIGHT - 12, center + half_width, BEZEL_HEIGHT),
        fill="#050607",
    )
    lens_y = BEZEL_HEIGHT + round(10 * scale)
    bezel.ellipse((center - 7, lens_y - 7, center + 7, lens_y + 7), fill="#181b20")
    bezel.ellipse((center - 5, lens_y - 5, center + 5, lens_y + 5), fill="#030509")
    bezel.ellipse((center - 3, lens_y - 3, center + 1, lens_y), fill="#222d46")


def compose(name, wallpaper, edge, scale, mask):
    with Image.open(ROOT / "wallpapers" / f"{wallpaper}.jpg") as source:
        background = ImageOps.fit(source.convert("RGB"), DESKTOP, RESAMPLE).convert("RGBA")
    scene = Image.composite(Image.new("RGBA", DESKTOP, "#000000"), background, mask)
    capture = load_capture(name)
    capture = capture.resize(tuple(round(length * scale) for length in capture.size), RESAMPLE)
    width, height = scene.size

    if edge == "top":
        draw_top_edge(scene)
        x = (width - capture.width) // 2
        y = BEZEL_HEIGHT
    else:
        x = width - capture.width
        y = (height - capture.height) // 2

    shadow_alpha = Image.new("L", DESKTOP)
    shadow_alpha.paste(capture.getchannel("A"), (x - 4, y + 16))
    shadow_alpha = shadow_alpha.filter(ImageFilter.GaussianBlur(29)).point(lambda a: a * 0.39)
    shadow = Image.new("RGBA", DESKTOP)
    shadow.putalpha(shadow_alpha)
    scene.alpha_composite(shadow)
    scene.alpha_composite(capture, (x, y))
    if edge == "top":
        draw_camera_notch(scene, scale)
    return scene.convert("RGB")


def main():
    mask = vignette()
    crop_height = DESKTOP[0] * SOCIAL[1] // SOCIAL[0]
    jpeg = dict(quality=94, subsampling=0, optimize=True)
    for name, wallpaper, edge, scale in SCENES:
        scene = compose(name, wallpaper, edge, scale, mask)
        scene.save(ROOT / f"{name}.jpg", **jpeg)
        crop_y = 0 if edge == "top" else (DESKTOP[1] - crop_height) // 2
        crop = scene.crop((0, crop_y, DESKTOP[0], crop_y + crop_height))
        crop.resize(SOCIAL, RESAMPLE).save(ROOT / f"{name}-social.jpg", **jpeg)


if __name__ == "__main__":
    main()
