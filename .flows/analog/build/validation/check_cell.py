# Check the cell that `make drc` / `make lvs` are about to run on:
#   - stop (exit 1) if the GDS has no cell of that name, and list the top cells it has;
#   - warn if the cell is empty: DRC would report 0 violations and LVS 0 devices;
#   - warn about other top cells, i.e. cells not placed in it, which are not checked
#     (only if the cell is a top cell itself: for a sub-cell, e.g. `make lvs CELL=...`,
#     the rest of the layout is left out on purpose).
# With flat=<file> (given by `make drc`), it then writes the cell, flattened, into
# a GDS file of its own, which Magic DRC (magic_drc.tcl) and the antenna check
# (magic_antenna.tcl) read instead of the layout. Doing it here saves `make drc`
# a KLayout start (about 2 s).
#
# Magic can't take the hierarchy as drawn: it interprets the GDS layers of each
# cell on its own when it reads the file, and only part of the result passes up
# to the cells it is placed in. An n-well drawn in a parent cell, over a pmos18
# PCell (which draws no n-well) and an n-tap cell, is then missing in those
# sub-cells. Magic reports false n-well, tap and latch-up errors there, and its
# extraction doesn't see the pfet, so the antenna check skips its gate. With
# every shape in one cell, Magic reads the layout as drawn. (Magic's own `gds
# flatglob *` is no fix: a sub-cell flattened that way reads as empty, so `make
# drc CELL=<sub-cell>` reports no errors.)
#
# usage: klayout -b -r check_cell.py -rd gds=<file.gds> -rd cell=<cell name> [-rd flat=<flat.gds>]
import sys
import pya

ly = pya.Layout()
ly.read(gds)  # noqa: F821  (gds, cell and flat come from -rd)
others = [c.name for c in ly.top_cells() if c.name != cell]  # noqa: F821

if not ly.has_cell(cell):  # noqa: F821
    print(f"Cell {cell} not found in {gds}. Its top cells: {', '.join(others)}")  # noqa: F821
    print("Set TOP_LAYOUT in config.mk to its top cell, or CELL=<cell> on the command line for a sub-cell.")
    sys.exit(1)

if ly.cell(cell).bbox().empty():  # noqa: F821
    print(f"WARNING: cell {cell} is empty, so there is nothing to check.")  # noqa: F821
if others and ly.cell(cell).is_top():  # noqa: F821
    print(f"WARNING: not checked, as they are not placed in {cell}: {', '.join(others)}")  # noqa: F821

flat = globals().get("flat")
if flat:
    c = ly.cell(cell)  # noqa: F821
    c.flatten(-1, True)
    opt = pya.SaveLayoutOptions()
    opt.format = "GDS2"
    opt.clear_cells()
    opt.add_this_cell(c.cell_index())
    ly.write(flat, opt)
