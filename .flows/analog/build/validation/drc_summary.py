#!/usr/bin/env python3
"""Print a short summary of a KLayout DRC report (.lyrdb): how many rule
categories ran and how many violations each failing rule has.
Exits with status 1 if there are any violations.

usage: drc_summary.py <report.lyrdb>
"""
import collections
import sys
import xml.etree.ElementTree as ET

if len(sys.argv) != 2:
    sys.exit(__doc__)

root = ET.parse(sys.argv[1]).getroot()
categories = root.find('categories')
n_rules = len(list(categories)) if categories is not None else 0

counts = collections.Counter()
items = root.find('items')
for item in (items if items is not None else []):
    cat = (item.findtext('category') or '?').strip().strip("'")
    counts[cat] += 1

print(f"DRC: {n_rules} rule categories checked, {sum(counts.values())} violations")
if n_rules == 0:
    print("  No rules ran. Check that feol=true and beol=true were passed to the deck.")
    sys.exit(1)
for cat, n in counts.most_common():
    print(f"  {n:5d}  {cat}")
sys.exit(1 if counts else 0)
