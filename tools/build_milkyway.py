#!/usr/bin/env python3
"""Generate data/milkyway/*.png, a cube map of the Milky Way in J2000 equatorial (EQJ) coordinates.

Usage: pip install numpy scipy pillow OpenEXR && python3 tools/build_milkyway.py [milkyway_2020_4k.exr]

The source is the Milky Way layer of NASA's Deep Star Maps 2020 (https://svs.gsfc.nasa.gov/4851),
about 35 MB, which is downloaded if no path is given. It holds the light of the stars too faint to
see one by one, so it adds to the stars drawn from data/stars.bin without repeating them.
"""
import hashlib
import pathlib
import sys
import tempfile
import urllib.request

import numpy as np
import OpenEXR
from PIL import Image
from scipy.ndimage import gaussian_filter1d, map_coordinates

URL = "https://svs.gsfc.nasa.gov/vis/a000000/a004800/a004851/milkyway_2020_4k.exr"
SHA256 = "2eb802d6e68d170b410f766c7fec07f7518619f6b6708fdc81e9302d93e74fdb"
OUT = pathlib.Path(__file__).resolve().parent.parent / "data/milkyway"
FACE = 512  # cube map pixels
BLUR = .3  # degrees: hides the grain, and about as much detail as the eye sees in the dark
BACKGROUND = .006  # light spread over the whole sky, which would only make it grey
CONTRAST = .75  # below 1 brings out the fainter parts next to the centre of the galaxy
SATURATION = .4  # the eye sees hardly any colour in light this faint


def blur(sky):
    """Blur by the same angle everywhere, which takes more pixels near the poles."""
    height = sky.shape[0]
    pixels = BLUR * height / 180
    sky = gaussian_filter1d(sky, pixels, axis=0, mode="nearest")
    for row in range(height):
        stretch = max(np.sin(np.pi * (row + .5) / height), .005)
        sky[row] = gaussian_filter1d(sky[row], pixels / stretch, axis=0, mode="wrap")
    return sky


def sample(sky, x, y, z):
    """Look up directions. The map has 0h in the middle and right ascension increasing to the left."""
    height, width = sky.shape[:2]
    column = (.5 - np.arctan2(y, x) / (2 * np.pi)) % 1 * width - .5
    row = np.arccos(z / np.sqrt(x * x + y * y + z * z)) / np.pi * height - .5
    return np.stack([map_coordinates(sky[..., c], [row, column], order=1, mode="grid-wrap") for c in range(3)], -1)


def main():
    raw = pathlib.Path(sys.argv[1]).read_bytes() if len(sys.argv) > 1 else urllib.request.urlopen(URL).read()
    if hashlib.sha256(raw).hexdigest() != SHA256:
        sys.exit("Source is not the expected version (sha256 mismatch)")
    with tempfile.NamedTemporaryFile(suffix=".exr") as file:
        file.write(raw)
        file.flush()
        sky = OpenEXR.File(file.name).channels()["RGB"].pixels.astype(np.float32)

    sky = np.maximum(blur(sky) - BACKGROUND, 0)
    grey = sky @ [.2126, .7152, .0722]
    sky = grey[..., None] + SATURATION * (sky - grey[..., None])
    tone = (grey / np.percentile(grey, 99.8) + 1e-9) ** CONTRAST / (grey + 1e-9)
    sky = np.clip(sky * tone[..., None], 0, 1)

    # The usual cube map layout: v runs down each face
    v, u = np.mgrid[0:FACE, 0:FACE] * 2 / FACE + 1 / FACE - 1
    one = np.ones_like(u)
    faces = {"px": (one, -v, -u), "nx": (-one, -v, u), "py": (u, one, v), "ny": (u, -one, -v), "pz": (u, -v, one), "nz": (-u, -v, -one)}
    OUT.mkdir(parents=True, exist_ok=True)
    for name, direction in faces.items():
        light = sample(sky, *direction)
        encoded = np.where(light <= .0031308, light * 12.92, 1.055 * light ** (1 / 2.4) - .055)  # sRGB
        Image.fromarray(np.uint8(np.clip(encoded, 0, 1) * 255 + .5)).save(OUT / f"{name}.png", optimize=True)
    print(f"{OUT}: {sum(p.stat().st_size for p in OUT.glob('*.png'))} bytes")


if __name__ == "__main__":
    main()
