#!/usr/bin/env python3
"""Generate data/stars.bin and data/catalog.lua. Standard library only.

Usage: python3 tools/build_catalog.py [folder]

Source catalogs are downloaded into the folder (default: tools/cache, about 38 MB) unless they are
already there, and checked against known hashes.

data/stars.bin holds one 32-byte record per star, brightest first, little endian:
  float32 x, y, z      unit vector, J2000 equatorial (EQJ) frame, position at 2000.0
  float32 magnitude    apparent visual magnitude
  float32 px, py, pz   proper motion, radians per year in the same frame
  uint8   r, g, b      linear RGB colour from the B-V colour index
  uint8   figure       255 if the star is part of a constellation figure, otherwise 0

data/catalog.lua holds the constellation figures, star names and deep-sky objects.
"""
import csv
import hashlib
import json
import math
import pathlib
import struct
import sys
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
GITHUB = "https://raw.githubusercontent.com/"
SOURCES = {
    "hygdata_v41.csv": (
        GITHUB + "astronexus/HYG-Database/c7f7f883fe678cc7680169a50ccd7dcc49b060ce/hyg/CURRENT/hygdata_v41.csv",
        "d9f69fd86bbf90a4e4d52b4c5c53eacfa6dfc0bfdef85bfd94f095e0bebe4ebd"),
    "constellations.json": (
        GITHUB + "Stellarium/stellarium/483a0c79af96573e8880b40ecf8dc8625989ffa9/skycultures/modern/index.json",
        "893fa01007278fd7bd0a4462307d8e5dace6496d51d1fcf3ee0db50fb1f1fc13"),
    "NGC.csv": (
        GITHUB + "mattiaverga/OpenNGC/d839b002484f4de9b3c3ead060df2bf12bc1e072/database_files/NGC.csv",
        "e78523ee0cf278d6e6baa74ea967b2e128f5a4567912d7be56620f860b93f63c"),
    "addendum.csv": (
        GITHUB + "mattiaverga/OpenNGC/d839b002484f4de9b3c3ead060df2bf12bc1e072/database_files/addendum.csv",
        "c93f983dda6780b76b7b2e9271a856a892627710148a982ee98101a54c642fdd"),
}
LIMIT = 6.5  # naked-eye limit under a very dark sky
LIGHT_YEARS_PER_PARSEC = 3.26156

GREEK = dict(zip(
    "Alp Bet Gam Del Eps Zet Eta The Iot Kap Lam Mu Nu Xi Omi Pi Rho Sig Tau Ups Phi Chi Psi Ome".split(),
    "Alpha Beta Gamma Delta Epsilon Zeta Eta Theta Iota Kappa Lambda Mu Nu Xi Omicron Pi Rho Sigma Tau Upsilon Phi Chi Psi Omega".split()))

# Star designations use the genitive: Alpha Orionis is "the alpha of Orion".
GENITIVE = dict(line.split(" ", 1) for line in """\
And Andromedae
Ant Antliae
Aps Apodis
Aql Aquilae
Aqr Aquarii
Ara Arae
Ari Arietis
Aur Aurigae
Boo Boötis
CMa Canis Majoris
CMi Canis Minoris
CVn Canum Venaticorum
Cae Caeli
Cam Camelopardalis
Cap Capricorni
Car Carinae
Cas Cassiopeiae
Cen Centauri
Cep Cephei
Cet Ceti
Cha Chamaeleontis
Cir Circini
Cnc Cancri
Col Columbae
Com Comae Berenices
CrA Coronae Australis
CrB Coronae Borealis
Crt Crateris
Cru Crucis
Crv Corvi
Cyg Cygni
Del Delphini
Dor Doradus
Dra Draconis
Equ Equulei
Eri Eridani
For Fornacis
Gem Geminorum
Gru Gruis
Her Herculis
Hor Horologii
Hya Hydrae
Hyi Hydri
Ind Indi
LMi Leonis Minoris
Lac Lacertae
Leo Leonis
Lep Leporis
Lib Librae
Lup Lupi
Lyn Lyncis
Lyr Lyrae
Men Mensae
Mic Microscopii
Mon Monocerotis
Mus Muscae
Nor Normae
Oct Octantis
Oph Ophiuchi
Ori Orionis
Pav Pavonis
Peg Pegasi
Per Persei
Phe Phoenicis
Pic Pictoris
PsA Piscis Austrini
Psc Piscium
Pup Puppis
Pyx Pyxidis
Ret Reticuli
Scl Sculptoris
Sco Scorpii
Sct Scuti
Ser Serpentis
Sex Sextantis
Sge Sagittae
Sgr Sagittarii
Tau Tauri
Tel Telescopii
TrA Trianguli Australis
Tri Trianguli
Tuc Tucanae
UMa Ursae Majoris
UMi Ursae Minoris
Vel Velorum
Vir Virginis
Vol Volantis
Vul Vulpeculae""".splitlines())

# Deep-sky objects to include besides Messier's: the best of the rest, especially in the far south.
SHOWPIECES = """C014 C041 C099 ESO056-115 NGC0292 NGC5139 NGC0104 NGC3372 NGC2070 NGC2237 NGC7000 NGC6960 NGC6992
NGC7293 NGC5128 NGC0253 NGC4755 Cl399 Mel111 B033 NGC2392 IC2602 NGC1499 IC1805 IC1848 NGC6543 NGC7662 NGC2024
NGC3242 NGC7009""".split()

# Everyday English names, where the catalog has none or lists a less familiar one first.
NAMES = {
    "M7": "Ptolemy Cluster", "M11": "Wild Duck Cluster", "M13": "Hercules Cluster", "M17": "Omega Nebula",
    "M22": "Sagittarius Cluster", "M24": "Sagittarius Star Cloud", "M33": "Triangulum Galaxy", "M42": "Orion Nebula",
    "M44": "Beehive Cluster", "M64": "Black Eye Galaxy", "M76": "Little Dumbbell Nebula", "M99": None,
    "M101": "Pinwheel Galaxy", "NGC 104": "47 Tucanae", "NGC 253": "Sculptor Galaxy", "NGC 2070": "Tarantula Nebula",
    "NGC 2237": "Rosette Nebula", "NGC 3242": "Ghost of Jupiter", "NGC 3372": "Carina Nebula", "NGC 4755": "Jewel Box",
    "NGC 6960": "Western Veil Nebula", "NGC 6992": "Eastern Veil Nebula", "NGC 7662": "Blue Snowball",
    "IC 1805": "Heart Nebula", "IC 1848": "Soul Nebula", "IC 2602": "Southern Pleiades", "Collinder 399": "Coathanger",
}

# Commonly published values where OpenNGC has none, or one that is clearly off (NGC 253 is listed at 11.1).
MAGNITUDES = {"Caldwell 14": 3.7, "Caldwell 41": 0.5, "Melotte 111": 1.8, "IC 2602": 1.9, "NGC 4755": 4.2, "NGC 253": 7.2, "NGC 2237": 9.0}
# Major and minor axis in arcminutes. OpenNGC gives NGC 6960 the size of the whole Veil.
SIZES = {"Caldwell 99": (400, 300), "NGC 6960": (70, 6)}

KINDS = {  # OpenNGC type: description, group (which sets the marker colour)
    "G": ("galaxy", "galaxy"), "GCl": ("globular cluster", "cluster"), "OCl": ("open cluster", "cluster"),
    "*Ass": ("star cluster", "cluster"), "**": ("double star", "cluster"), "Other": ("group of stars", "cluster"),
    "PN": ("planetary nebula", "nebula"), "SNR": ("supernova remnant", "nebula"), "Neb": ("nebula", "nebula"),
    "HII": ("nebula", "nebula"), "RfN": ("reflection nebula", "nebula"), "Cl+N": ("nebula with star cluster", "nebula"),
    "DrkN": ("dark nebula", "nebula"),
}
LABEL_SPACING = 3.0  # degrees between the names of deep-sky objects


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


def vector(ra, dec):
    """Unit vector in the EQJ frame, angles in radians."""
    return math.cos(dec) * math.cos(ra), math.cos(dec) * math.sin(ra), math.sin(dec)


def separation(a, b):
    return math.degrees(math.acos(max(-1, min(1, sum(p * q for p, q in zip(a, b))))))


def read(folder, name):
    path = folder / name
    url, digest = SOURCES[name]
    if not path.exists():
        folder.mkdir(parents=True, exist_ok=True)
        print("Downloading", url)
        path.write_bytes(urllib.request.urlopen(url).read())
    data = path.read_bytes()
    if hashlib.sha256(data).hexdigest() != digest:
        sys.exit(f"{path} is not the expected version (sha256 mismatch)")
    return data.decode("utf-8")


def lua(value):
    if value is None:
        return "false"
    if isinstance(value, bool):
        return str(value).lower()
    if isinstance(value, str):
        return "'" + value.replace("'", "\\'") + "'"
    if isinstance(value, float):
        return f"{value:.7g}"
    if isinstance(value, dict):
        return "{ " + ", ".join(f"{k} = {lua(v)}" for k, v in value.items()) + " }"
    if isinstance(value, (list, tuple)):
        return "{ " + ", ".join(lua(v) for v in value) + " }"
    return str(value)


def load_stars(text, figure_stars):
    """Rows for all naked-eye stars and every star in a constellation figure, brightest first."""
    rows = [r for r in csv.DictReader(text.splitlines()) if r["proper"] != "Sol"
            and (float(r["mag"]) <= LIMIT or (r["hip"] and int(r["hip"]) in figure_stars))]
    rows.sort(key=lambda r: float(r["mag"]))
    return rows


def pack_star(row, figure):
    ra, dec = float(row["rarad"]), float(row["decrad"])
    pmra, pmdec = float(row["pmrarad"] or 0), float(row["pmdecrad"] or 0)  # pmra includes cos(dec)
    sr, cr, sd, cd = math.sin(ra), math.cos(ra), math.sin(dec), math.cos(dec)
    motion = (-sr * pmra - sd * cr * pmdec, cr * pmra - sd * sr * pmdec, cd * pmdec)
    rgb = color(float(row["ci"]) if row["ci"] else 0.6)
    return struct.pack("<7f4B", *vector(ra, dec), float(row["mag"]), *motion,
                       *(round(c * 255) for c in rgb), 255 if figure else 0)


def star_info(row):
    """Name, designation and distance in light years; None for stars with nothing but a catalog number."""
    designation = None
    if row["bayer"]:
        letter, _, number = row["bayer"].partition("-")
        designation = f"{GREEK[letter]}{number} {GENITIVE[row['con']]}"
    elif row["flam"]:
        designation = f"{row['flam']} {GENITIVE[row['con']]}"
    if not (row["proper"] or designation):
        return None
    parsecs = float(row["dist"])
    distance = float(f"{parsecs * LIGHT_YEARS_PER_PARSEC:.3g}") if parsecs < 100000 else None
    return row["proper"] or None, designation, distance


def load_constellations(text, index):
    """`index` maps Hipparcos numbers to positions in stars.bin, from 1."""
    result = []
    for item in json.loads(text)["constellations"]:
        name = item["common_name"]
        meaning = name.get("byname") or name["english"]
        lines = [[index[hip] for hip in line] for line in item["lines"]]
        labels = [vector(math.radians(ra * 15), math.radians(dec)) for ra, dec in item.get("label_positions", [])]
        result.append({
            "code": item["id"].split()[-1],
            "name": name["native"],
            "meaning": {"Bernice's Hair": "Berenice's Hair"}.get(meaning, meaning),
            "labels": labels,
            "lines": lines,
        })
    assert len(result) == 88 and {c["code"] for c in result} == set(GENITIVE)
    return sorted(result, key=lambda c: c["name"])


def catalog_name(row):
    if row["M"]:
        return "M" + str(int(row["M"]))
    if row["Name"] == "ESO056-115":
        return "LMC"
    prefix = row["Name"].rstrip("0123456789")
    catalog = {"B": "Barnard", "C": "Caldwell", "Cl": "Collinder", "Mel": "Melotte"}.get(prefix, prefix)
    return f"{catalog} {int(row['Name'][len(prefix):])}"


def load_deep_sky(*texts):
    result = []
    for row in (r for text in texts for r in csv.DictReader(text.splitlines(), delimiter=";")):
        if row["Type"] == "Dup" or not (row["M"] or row["Name"] in SHOWPIECES):
            continue
        code = catalog_name(row)
        h, m, s = map(float, row["RA"].split(":"))
        d, dm, ds = map(float, row["Dec"].lstrip("+-").split(":"))
        ra = math.radians((h + m / 60 + s / 3600) * 15)
        dec = math.radians(d + dm / 60 + ds / 3600) * (-1 if row["Dec"][0] == "-" else 1)
        kind, group = KINDS[row["Type"]]
        magnitude = MAGNITUDES.get(code) or next((float(row[k]) for k in ("V-Mag", "B-Mag") if row[k]), None)
        major = float(row["MajAx"] or 3)
        minor = float(row["MinAx"] or major)
        major, minor = SIZES.get(code, (major, minor))
        if not row["PosAng"]:  # direction unknown: a circle of the same area, rather than a made-up angle
            major = minor = round(math.sqrt(major * minor), 2)
        result.append({
            "code": code,
            "name": NAMES[code] if code in NAMES else row["Common names"].split(",")[0] or None,
            "kind": kind,
            "group": group,
            "position": vector(ra, dec),
            "magnitude": magnitude,
            "major": float(major), "minor": float(minor),  # arcminutes
            "angle": float(row["PosAng"] or 0),  # of the major axis, degrees from north through east
        })

    # Name the well-known ones first, then bright ones, as long as the names have room.
    result.sort(key=lambda o: (o["name"] is None, o["magnitude"] if o["magnitude"] is not None else 5))
    labelled = []
    for o in result:
        o["label"] = all(separation(o["position"], p) > LABEL_SPACING for p in labelled)
        if o["label"]:
            labelled.append(o["position"])
    return result


def main():
    folder = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "tools/cache"
    hyg, figures, ngc, addendum = (read(folder, name) for name in SOURCES)

    figure_stars = {hip for c in json.loads(figures)["constellations"] for line in c["lines"] for hip in line}
    stars = load_stars(hyg, figure_stars)
    index = {int(r["hip"]): i for i, r in enumerate(stars, 1) if r["hip"]}
    out = ROOT / "data/stars.bin"
    out.write_bytes(b"".join(pack_star(r, bool(r["hip"]) and int(r["hip"]) in figure_stars) for r in stars))
    print(f"{out}: {len(stars)} stars, {len(figure_stars)} in constellation figures")

    constellations = load_constellations(figures, index)
    deep_sky = load_deep_sky(ngc, addendum)
    named = [(i, info) for i, info in ((i, star_info(r)) for i, r in enumerate(stars, 1)) if info]
    lines = ["-- GENERATED by tools/build_catalog.py. Do not edit. See data/README.md for sources and licences.",
             "return {", "  constellations = {"]
    lines += [f"    {lua(c)}," for c in constellations]
    lines += ["  },", "  -- [position in stars.bin] = { name, designation, distance in light years }", "  stars = {"]
    lines += [f"    [{i}] = {lua(info)}," for i, info in named]
    lines += ["  },", "  deepsky = {"]
    lines += [f"    {lua(o)}," for o in deep_sky]
    lines += ["  }", "}", ""]
    out = ROOT / "data/catalog.lua"
    out.write_text("\n".join(lines), encoding="utf-8")
    print(f"{out}: {len(constellations)} constellations, {len(named)} named stars, "
          f"{len(deep_sky)} deep-sky objects ({sum(o['label'] for o in deep_sky)} labelled)")


if __name__ == "__main__":
    main()
