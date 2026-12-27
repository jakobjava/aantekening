"""Makes the app's icons, for every platform, from its one picture.

The picture, packaging/icon/aantekening.png, is 512 pixels square. From it
come Windows's icon, at the sizes Explorer and the taskbar ask for, and
Android's launcher icons at each screen density: whole, and the letters
alone, which the system lays on the app's own dark and cuts to its own shape,
or tints in one colour (mipmap-anydpi-v26/ic_launcher.xml). Linux takes the
picture as it is (packaging/arch/PKGBUILD). Run with Pillow, from the
repository:

    python3 tool/app_icons.py
"""

from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
APP = ROOT / "app" / "aantekening"
PICTURE = ROOT / "packaging" / "icon" / "aantekening.png"

WINDOWS_SIZES = [16, 20, 24, 32, 40, 48, 64, 128, 256]
ANDROID_SIZES = {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}

# Android's layered icon is 108 units across, of which only a circle of 66 in
# the middle is sure to be seen.
LAYER = 108
SEEN = 66

# White a little off, as chalk is: the picture's own.
BRIGHT = (0xE6, 0xE4, 0xDC)


def letters(picture, size):
    """The picture's white letters alone, in the middle of a layer of size."""
    shape = picture.convert("L")
    shape = shape.crop(shape.getbbox())
    diagonal = (shape.width**2 + shape.height**2) ** 0.5
    scale = size * SEEN / LAYER / diagonal
    shape = shape.resize(
        (round(shape.width * scale), round(shape.height * scale)), Image.LANCZOS
    )
    layer = Image.new("RGBA", (size, size), (*BRIGHT, 0))
    alpha = Image.new("L", (size, size), 0)
    alpha.paste(shape, ((size - shape.width) // 2, (size - shape.height) // 2))
    layer.putalpha(alpha)
    return layer


def main():
    picture = Image.open(PICTURE).convert("RGBA")
    picture.save(
        APP / "windows" / "runner" / "resources" / "app_icon.ico",
        sizes=[(size, size) for size in WINDOWS_SIZES],
    )
    for density, size in ANDROID_SIZES.items():
        folder = (
            APP / "android" / "app" / "src" / "main" / "res" / f"mipmap-{density}"
        )
        picture.resize((size, size), Image.LANCZOS).save(
            folder / "ic_launcher.png", optimize=True
        )
        letters(picture, size * LAYER // 48).save(
            folder / "ic_launcher_letters.png", optimize=True
        )


if __name__ == "__main__":
    main()
