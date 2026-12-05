# Check the cell that `make drc` / `make lvs` are about to run on:
#   - stop (exit 1) if the GDS has no cell of that name, and list the top cells it has;
#   - warn if the cell is empty: DRC would report 0 violations and LVS 0 devices;
#   - warn about other top cells, i.e. cells not placed in it, which are not checked
#     (only if the cell is a top cell itself: for a sub-cell, e.g. `make lvs CELL=...`,
#     the rest of the layout is left out on purpose).
#
# usage: klayout -b -r check_cell.py -rd gds=<file.gds> -rd cell=<cell name>
import sys
import pya

ly = pya.Layout()
ly.read(gds)  # noqa: F821  (gds and cell come from -rd)
others = [c.name for c in ly.top_cells() if c.name != cell]  # noqa: F821

if not ly.has_cell(cell):  # noqa: F821
    print(f"Cell {cell} not found in {gds}. Its top cells: {', '.join(others)}")  # noqa: F821
    print("Set TOP_LAYOUT in config.mk to its top cell, or CELL=<cell> on the command line for a sub-cell.")
    sys.exit(1)

if ly.cell(cell).bbox().empty():  # noqa: F821
    print(f"WARNING: cell {cell} is empty, so there is nothing to check.")  # noqa: F821
if others and ly.cell(cell).is_top():  # noqa: F821
    print(f"WARNING: not checked, as they are not placed in {cell}: {', '.join(others)}")  # noqa: F821
