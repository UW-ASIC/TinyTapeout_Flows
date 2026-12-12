# Merge Magic's DRC and antenna results into the KLayout DRC report, so that all
# three open as one report in KLayout's Marker Browser. Run by `make drc`.
#
# The merged report has three top categories:
#   klayout  every rule of the PDK's KLayout deck (sky130A_mr.drc) with its markers,
#            copied unchanged, including the sub-cell references the deck uses for
#            markers found inside placed cells;
#   magic    one sub-category per rule Magic reported (magic_drc.tcl output), with a
#            box marker per error, in the checked cell's coordinates;
#   antenna  one sub-category per layer whose antenna rule Magic found broken
#            (magic_antenna.tcl output), with one marker per gate net: the gate,
#            the layer's shapes connected to it, and the ratio as a text.
#
# usage: klayout -b -r drc_merge.py -rd klayout=<klayout.lyrdb> -rd magic=<magic.txt> \
#                -rd antenna=<antenna.txt> -rd out=<merged.lyrdb>
# Without antenna, the report has no antenna category.
import re
import pya

antenna = globals().get("antenna")

src = pya.ReportDatabase("")
src.load(klayout)  # noqa: F821  (klayout, magic and out come from -rd)

dst = pya.ReportDatabase("")
dst.description = "SKY130 DRC: KLayout deck + Magic"
dst.top_cell_name = src.top_cell_name
dst.original_file = src.original_file
dst.generator = "drc_merge.py: " + src.generator

# Cells first, then their references (each needs its parent's new id).
cells = {}
for c in src.each_cell():
    cells[c.rdb_id()] = dst.create_cell(c.name(), c.variant(), c.layout_name())
for c in src.each_cell():
    for r in c.each_reference():
        cells[c.rdb_id()].add_reference(pya.RdbReference(r.trans, cells[r.parent_cell_id].rdb_id()))

kl_top = dst.create_category("klayout")
kl_top.description = "KLayout: the PDK deck sky130A_mr.drc (FEOL, BEOL, off-grid)"
cats = {}


def copy_categories(children, parent):
    for c in children:
        n = dst.create_category(parent, c.name())
        n.description = c.description
        cats[c.rdb_id()] = n
        copy_categories(c.each_sub_category(), n)


copy_categories(src.each_category(), kl_top)
for item in src.each_item():
    new = dst.create_item(cells[item.cell_id()].rdb_id(), cats[item.category_id()].rdb_id())
    for v in item.each_value():
        new.add_value(v)

mg_top = dst.create_category("magic")
mg_top.description = "Magic: full sky130 rule set (sky130A.tech, drc(full))"
top = dst.cell_by_qname(src.top_cell_name)
if top is None:
    top = dst.create_cell(src.top_cell_name)
mg_cats = {}
with open(magic) as f:  # noqa: F821
    for line in f:
        line = line.rstrip("\n")
        if not line or line.startswith("#"):
            continue
        coords, why = line.split("\t", 1)
        x1, y1, x2, y2 = (float(v) for v in coords.split())
        m = re.search(r"\(([^()]+)\)\s*$", why)  # rule id at the end, e.g. "(met1.1)"
        name = m.group(1) if m else why
        cat = mg_cats.get(name)
        if cat is None:
            cat = mg_cats[name] = dst.create_category(mg_top, name)
            cat.description = why
        elif why not in cat.description.split("; "):
            cat.description += "; " + why
        new = dst.create_item(top.rdb_id(), cat.rdb_id())
        new.add_value(pya.DBox(x1, y1, x2, y2))
        new.add_value(why)

if antenna:
    an_top = dst.create_category("antenna")
    an_top.description = ("Magic antennacheck: antenna rules of sky130A.tech, checked layer "
                          "by layer from li1 up (partial model)")
    an_cats = {}
    with open(antenna) as f:
        for line in f:
            line = line.rstrip("\n")
            if not line or line.startswith("#"):
                continue
            layer, ratio, limit, check, boxes = line.split("\t")
            cat = an_cats.get(layer)
            if cat is None:
                cat = an_cats[layer] = dst.create_category(an_top, layer)
                if check.endswith(" contact"):
                    cat.description = (f"{layer} cuts connected to a gate: cut area / gate area "
                                       "over the limit. Magic counts at least one cut per piece "
                                       "of a contact area, so it can count too many (see README).")
                else:
                    cat.description = (f"{layer} connected to a gate: sidewall area (perimeter x "
                                       "thickness) / gate area over the limit")
            item = dst.create_item(top.rdb_id(), cat.rdb_id())
            gate, *rest = [[float(v) for v in b.split()] for b in boxes.split(";")]
            item.add_value(pya.DBox(*gate))
            # The other tiles, merged into polygons (Magic's grid is 5 nm, so nm is exact).
            region = pya.Region()
            for x1, y1, x2, y2 in rest:
                region.insert(pya.Box(round(x1 * 1000), round(y1 * 1000),
                                      round(x2 * 1000), round(y2 * 1000)))
            for poly in region.merged().each():
                item.add_value(poly.to_dtype(0.001))
            # Magic scales every ratio to its largest limit (400) when it prints them,
            # so for li1 and the contacts only ratio / limit means anything.
            item.add_value(f"{float(ratio) / float(limit):.2f} x the allowed antenna ratio "
                           f"(Magic, plane {check}: effective antenna ratio {ratio} > limit {limit})")

dst.save(out)  # noqa: F821
