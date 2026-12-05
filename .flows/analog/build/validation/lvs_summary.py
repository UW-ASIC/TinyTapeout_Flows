# Print a short summary of a KLayout LVS report (.lvsdb): whether layout and
# schematic match, device counts on each side, and any nets, pins or devices
# that did not pair up. For the full picture open the report in the KLayout
# Netlist Browser (make lvs_view).
#
# usage: klayout -b -r lvs_summary.py -rd path=<report.lvsdb>
import collections
import os
import sys
import pya

db = pya.LayoutVsSchematic()
db.read(path)  # noqa: F821  (path comes from -rd)
xref = db.xref()

OK = (pya.NetlistCrossReference.Match, pya.NetlistCrossReference.MatchWithWarning)


def dev_counts(circuit):
    c = collections.Counter()
    if circuit is not None:
        for d in circuit.each_device():
            # Upper case: the schematic side spells device classes in upper case
            # and the layout side in lower case. LVS treats them as the same.
            c[d.device_class().name.upper()] += 1
    return c


def label(obj, kind):
    if obj is None:
        return '(missing)'
    if kind == 'pin':
        return obj.name()
    if kind == 'net':
        return obj.expanded_name()
    return f"{obj.expanded_name()} [{obj.device_class().name}]"


all_ok = True
for cp in xref.each_circuit_pair():
    lay, sch = cp.first(), cp.second()
    ok = cp.status() in OK
    all_ok &= ok
    print(f"circuit  layout {lay.name if lay else '(none)'}  <->  schematic {sch.name if sch else '(none)'}:"
          f"  {'MATCH' if ok else 'MISMATCH'}")

    lc, sc = dev_counts(lay), dev_counts(sch)
    print(f"  {'device':40s} {'layout':>7s} {'schematic':>10s}")
    for cls in sorted(set(lc) | set(sc)):
        flag = '' if lc[cls] == sc[cls] else '   <-- differs'
        print(f"  {cls:40s} {lc[cls]:7d} {sc[cls]:10d}{flag}")
    if lay is not None and sch is not None:
        print(f"  nets: layout {len(list(lay.each_net()))}, schematic {len(list(sch.each_net()))}")

    for kind, it in (('pin', xref.each_pin_pair), ('net', xref.each_net_pair),
                     ('device', xref.each_device_pair)):
        bad = [p for p in it(cp) if p.status() not in OK]
        if bad:
            print(f"  unmatched {kind}s ({len(bad)}):")
            for p in bad[:15]:
                print(f"    layout {label(p.first(), kind):30s} schematic {label(p.second(), kind)}")
            if len(bad) > 15:
                print(f"    ... {len(bad) - 15} more (see make lvs_view)")

print("LVS RESULT:", "MATCH" if all_ok and xref.circuit_count() > 0 else "MISMATCH")

# Exit at once. With KLayout 0.30.12, after reading a report that has devices in it,
# KLayout's normal shutdown deadlocks and the process never ends, so `make lvs`
# would hang after printing the result. Nothing is left to save at this point.
sys.stdout.flush()
os._exit(0)
