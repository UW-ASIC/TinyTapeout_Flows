#!/usr/bin/env python3
"""Print a short summary of a DRC report (.lyrdb): how many rules ran and how many
violations each failing rule has. Reads the merged report `make drc` writes
(categories klayout.*, magic.* and antenna.*, see drc_merge.py) as well as a plain
KLayout one. Exits with status 1 if there are any violations, or if no KLayout
rules ran.

usage: drc_summary.py <report.lyrdb>
"""
import collections
import sys
import xml.etree.ElementTree as ET

if len(sys.argv) != 2:
    sys.exit(__doc__)


def count(n, word):
    return f"{n} {word}" + ("" if n == 1 else "s")


def sub_categories(elem):
    cats = elem.find('categories')
    return list(cats) if cats is not None else []


root = ET.parse(sys.argv[1]).getroot()
top = {(c.findtext('name') or '').strip("'"): c for c in sub_categories(root)}
merged = 'klayout' in top and 'magic' in top
n_rules = len(sub_categories(top['klayout'])) if merged else len(top)

counts = collections.defaultdict(collections.Counter)
items = root.find('items')
for item in (items if items is not None else []):
    path = (item.findtext('category') or '?').strip()
    checker, rule = path.partition('.')[::2] if merged else ('klayout', path)
    counts[checker.strip("'")][rule.strip("'")] += 1

print(f"DRC KLayout: {n_rules} rule categories checked, {count(sum(counts['klayout'].values()), 'violation')}")
for cat, n in counts['klayout'].most_common():
    print(f"  {n:5d}  {cat}")
if merged:
    print(f"DRC Magic:   full sky130 rule set, {count(sum(counts['magic'].values()), 'error')}")
    for cat, n in counts['magic'].most_common():
        print(f"  {n:5d}  {cat}")
if 'antenna' in top:
    print(f"DRC Antenna: Magic antennacheck (sky130A.tech rules), "
          f"{count(sum(counts['antenna'].values()), 'violation')}")
    for cat, n in counts['antenna'].most_common():
        print(f"  {n:5d}  {cat}")
if n_rules == 0:
    print("  No KLayout rules ran. Check that feol=true and beol=true were passed to the deck.")
    sys.exit(1)
sys.exit(1 if any(counts.values()) else 0)
