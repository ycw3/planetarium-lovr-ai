#!/usr/bin/env python3
"""Generate data/stars.bin from the HYG star catalog (v4.1). Standard library only.

Usage: python3 tools/build_stars.py [path/to/hygdata_v41.csv]

Downloads the catalog (about 34 MB) if no path is given. Each star is 32 bytes, little endian:
  float32 x, y, z      unit vector, J2000 equatorial (EQJ) frame, position at 2000.0
  float32 magnitude    apparent visual magnitude
  float32 px, py, pz   proper motion, radians per year in the same frame
  uint8   r, g, b, a   linear RGB colour from the B-V colour index; a is 255
Stars are sorted from brightest to faintest.
"""
import csv
import hashlib
import io
import math
import pathlib
import struct
import sys
import urllib.request

URL = "https://raw.githubusercontent.com/astronexus/HYG-Database/main/hyg/CURRENT/hygdata_v41.csv"
SHA256 = "d9f69fd86bbf90a4e4d52b4c5c53eacfa6dfc0bfdef85bfd94f095e0bebe4ebd"
LIMIT = 6.5  # naked-eye limit under a very dark sky
OUT = pathlib.Path(__file__).resolve().parent.parent / "data/stars.bin"


def color(bv):
    """Linear RGB, brightest channel 1, for a B-V colour index."""
    bv = max(-0.4, min(2.0, bv))
    t = 4600 * (1 / (0.92 * bv + 1.7) + 1 / (0.92 * bv + 0.62))  # Ballesteros 2012, kelvin
    # Blackbody chromaticity (Kim et al. 2002 cubic fit), then CIE xy to linear sRGB.
    t = max(1667.0, min(25000.0, t))
    if t < 4000:
        x = -0.2661239e9 / t**3 - 0.2343589e6 / t**2 + 0.8776956e3 / t + 0.179910
    else:
        x = -3.0258469e9 / t**3 + 2.1070379e6 / t**2 + 0.2226347e3 / t + 0.240390
    if t < 2222:
        y = -1.1063814 * x**3 - 1.34811020 * x**2 + 2.18555832 * x - 0.20219683
    elif t < 4000:
        y = -0.9549476 * x**3 - 1.37418593 * x**2 + 2.09137015 * x - 0.16748867
    else:
        y = 3.0817580 * x**3 - 5.87338670 * x**2 + 3.75112997 * x - 0.37001483
    X, Z = x / y, (1 - x - y) / y
    rgb = (3.2406 * X - 1.5372 - 0.4986 * Z, -0.9689 * X + 1.8758 + 0.0415 * Z, 0.0557 * X - 0.2040 + 1.0570 * Z)
    rgb = [max(0.0, c) for c in rgb]
    return [c / max(rgb) for c in rgb]


def main():
    raw = pathlib.Path(sys.argv[1]).read_bytes() if len(sys.argv) > 1 else urllib.request.urlopen(URL).read()
    if hashlib.sha256(raw).hexdigest() != SHA256:
        sys.exit("Catalog does not match the expected version (sha256 mismatch)")

    stars = []
    for row in csv.DictReader(io.StringIO(raw.decode("utf-8"))):
        mag = float(row["mag"])
        if row["proper"] == "Sol" or mag > LIMIT:
            continue
        ra, dec = float(row["rarad"]), float(row["decrad"])
        pmra, pmdec = float(row["pmrarad"] or 0), float(row["pmdecrad"] or 0)  # pmra includes cos(dec)
        sr, cr, sd, cd = math.sin(ra), math.cos(ra), math.sin(dec), math.cos(dec)
        motion = (-sr * pmra - sd * cr * pmdec, cr * pmra - sd * sr * pmdec, cd * pmdec)
        rgb = color(float(row["ci"]) if row["ci"] else 0.6)
        stars.append((mag, struct.pack("<7f4B", cd * cr, cd * sr, sd, mag, *motion, *(round(c * 255) for c in rgb), 255)))

    stars.sort(key=lambda s: s[0])
    OUT.parent.mkdir(exist_ok=True)
    OUT.write_bytes(b"".join(s[1] for s in stars))
    print(f"{OUT}: {len(stars)} stars, {OUT.stat().st_size} bytes")


if __name__ == "__main__":
    main()
