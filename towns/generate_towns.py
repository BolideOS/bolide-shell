#!/usr/bin/env python3
"""Writes towns.tsv, the list behind the town search of the time zone page.

usage: generate_towns.py SOURCE_DIR

SOURCE_DIR holds, unpacked, from https://download.geonames.org/export/dump/
cities1000.txt, admin1CodesASCII.txt, countryInfo.txt and alternateNamesV2.txt
(GeoNames, CC BY 4.0), and zone.tab of the tz database. Needs Python's babel
for the English names of the zones.

Lines of towns.tsv, biggest town first:
  Z zone
  R region <tab> searchable region names
  T keys <tab> region <tab> zone <tab> population <tab> names <tab> latitude
    <tab> longitude
Region and zone are line numbers within R and Z. Names and keys are lists
joined by "|", the usual name first; keys are the names in plain letters
without spaces, each word starting with a capital.
"""
import datetime
import re
import sys
import unicodedata
import zoneinfo
from pathlib import Path

from babel.dates import get_timezone_name

UNSET = 1000  # the watch's "no location"
PLAIN = str.maketrans({
    "ß": "ss", "æ": "ae", "Æ": "Ae", "œ": "oe", "Œ": "Oe", "ø": "o", "Ø": "O",
    "đ": "d", "Đ": "D", "ð": "d", "Ð": "D", "þ": "th", "Þ": "Th", "ł": "l",
    "Ł": "L", "ı": "i", "ħ": "h", "Ħ": "H", "ə": "e", "Ə": "E",
    "'": "", "’": "", "‘": "", "ʻ": "", "`": "", "ʼ": ""})
SHORT = {"St": "Saint", "Ste": "Sainte", "Ft": "Fort", "Mt": "Mount"}


def keys(name):
    plain = unicodedata.normalize("NFKD", name.translate(PLAIN))
    plain = "".join(c for c in plain if not unicodedata.combining(c))
    if any(c.isalpha() and not c.isascii() for c in plain):
        return ""
    return "".join(w[0].upper() + w[1:].lower()
                   for w in re.findall(r"[A-Za-z0-9]+", plain))


def zone_names(zone):
    """"Pacific Time", "PST", … for a zone; nothing for bare offsets."""
    names = []
    for variant in ("generic", "standard", "daylight"):
        names.append(get_timezone_name(zone, width="long", locale="en_US",
                                       zone_variant=variant))
    for month in (1, 7):
        names.append(datetime.datetime(
            2026, month, 1, tzinfo=zoneinfo.ZoneInfo(zone)).tzname())
    return [n for n in names if n[0].isalpha() and "(" not in n]


def read(path):
    for line in path.read_text(encoding="utf-8").splitlines():
        if line and line[0] != "#":
            yield line.split("\t")


def main():
    source = Path(sys.argv[1])
    countries = {r[0]: r[4] for r in read(source / "countryInfo.txt")}
    states = {r[0]: r[1] for r in read(source / "admin1CodesASCII.txt")}

    towns = {}
    for r in read(source / "cities1000.txt"):
        # Places nobody lives in any more.
        if r[7] in ("PPLQ", "PPLH", "PPLW"):
            continue
        towns[r[0]] = {
            "names": [r[1]], "ascii": r[2], "country": r[8],
            "state": r[8] + "." + r[10], "lat": float(r[4]),
            "lon": float(r[5]), "pop": int(r[14]), "zone": r[17]}

    with open(source / "alternateNamesV2.txt", encoding="utf-8") as names:
        for line in names:
            r = line.rstrip("\n").split("\t")
            if r[2] in ("en", "abbr") and r[1] in towns:
                # The name English speakers use comes right after the usual.
                town = towns[r[1]]["names"]
                town.insert(1 if r[4] == "1" else len(town), r[3])
    towns = sorted(towns.values(), key=lambda t: -t["pop"])

    lived_in = {t["zone"] for t in towns}
    for country, where, zone, *_ in read(source / "zone.tab"):
        if zone in lived_in:
            continue
        lat, lon = re.match(r"([+-]\d+)([+-]\d+)", where).groups()
        degrees = [int(v[0] + "1") * (int(v[1:1 + d]) + int(v[1 + d:3 + d]) / 60)
                   for v, d in ((lat, 2), (lon, 3))]
        towns.append({
            "names": [zone.split("/")[-1].replace("_", " ")], "ascii": "",
            "country": country, "state": "", "lat": degrees[0],
            "lon": degrees[1], "pop": 0, "zone": zone})

    named = set()
    for town in towns:
        if town["zone"] not in named:
            named.add(town["zone"])
            town["names"] += zone_names(town["zone"])
    towns.insert(0, {
        "names": ["UTC", "GMT", "Zulu", "Coordinated Universal Time",
                  "Greenwich Mean Time"],
        "ascii": "", "country": "", "state": "", "lat": UNSET, "lon": UNSET,
        "pop": 1000000, "zone": "UTC"})
    towns.sort(key=lambda t: -t["pop"])

    zones, regions, lines = {}, {}, []
    for town in towns:
        names, found = [], []
        for i, name in enumerate(town["names"]):
            name = name.replace("|", " ").replace("\t", " ").strip()
            key = keys(name) or (keys(town["ascii"]) if i == 0 else "")
            if key and key not in found and len(key) < 64:
                names.append(name)
                found.append(key)
        if not names:
            continue
        for key in list(found):
            words = re.findall(r"[A-Z0-9][a-z0-9]*", key)
            full = "".join(SHORT.get(w, w) for w in words)
            if full not in found:
                names.append(names[found.index(key)])
                found.append(full)

        country = countries.get(town["country"], "")
        state = states.get(town["state"], "")
        region = ", ".join(dict.fromkeys(n for n in (state, country) if n))
        code = town["state"].split(".")[-1]
        search = [keys(state), keys(code) if code.isalpha() else "",
                  keys(country), keys(town["country"])]
        if country == "United States":
            search.append("Usa")
        elif country == "United Kingdom":
            search.append("Uk")
        search = "|".join(dict.fromkeys(s for s in search if s))
        zone = zones.setdefault(town["zone"], len(zones))
        region = regions.setdefault((region, search), len(regions))
        lines.append("T%s\t%d\t%d\t%d\t%s\t%.3f\t%.3f\n" % (
            "|".join(found), region, zone, town["pop"], "|".join(names),
            town["lat"], town["lon"]))

    with open(Path(__file__).with_name("towns.tsv"), "w", encoding="utf-8",
              newline="\n") as out:
        out.write("# Towns: GeoNames (www.geonames.org), CC BY 4.0. "
                  "Made by generate_towns.py.\n")
        out.writelines("Z%s\n" % z for z in zones)
        out.writelines("R%s\t%s\n" % r for r in regions)
        out.writelines(lines)


main()
