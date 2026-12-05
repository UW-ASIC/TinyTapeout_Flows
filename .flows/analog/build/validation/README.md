# Validation (DRC / LVS)

Run these inside the nix shell (`./env.sh`), from this folder. They use the sky130A PDK's KLayout decks and stop with an error under any other PDK. ASAP7 (OSNAP7) has no KLayout DRC/LVS decks.

| Command | What it does |
|---|---|
| `make drc` | Runs the PDK's KLayout DRC deck (`sky130A_mr.drc`, with all rule groups on) on cell `$(TOP_LAYOUT)` of `layout/$(TOP_LAYOUT).gds` and prints a summary of the violations by rule. |
| `make lvs` | Netlists `schematics/$(TOP_SCHEMATIC).sch` with xschem, converts it with `xschem2lvs.py`, runs the PDK's KLayout LVS deck (`sky130.lvs`) on cell `$(TOP_LAYOUT)` and prints a summary. |
| `make drc CELL=<cell>` / `make lvs CELL=<cell>` | The same, on another cell of `layout/$(TOP_LAYOUT).gds`, e.g. a sub-block on its own. LVS compares it with `schematics/<cell>.sch`, or with `TOP_SCHEMATIC=<name>` if you give that too. |
| `make lvs_netlist` | Only regenerates the LVS netlist (`reports/<cell>_lvs.spice`). |
| `make drc_view` / `make lvs_view` | Opens the layout in KLayout with the DRC markers or the LVS netlist browser loaded. |
| `make clean` | Deletes `reports/`. |

Both check the cell `$(TOP_LAYOUT)` (or `CELL`) and everything placed in it. Before running, they stop if the GDS has no cell of that name, and warn if the cell is empty (DRC would report 0 violations, LVS 0 devices). When the cell is a top cell, they also warn if the GDS has other top cells, which are not checked. Such cells are normal while a sub-cell is drawn but not yet placed; check one on its own with `CELL=<cell>`, or from KLayout (below).

## Settings in `../config.mk`

- `TOP_LAYOUT` names the GDS file (`layout/$(TOP_LAYOUT).gds`) and, unless you give `CELL` (below), the cell in it that DRC and LVS check.
- `TOP_SCHEMATIC` names the schematic (`schematics/$(TOP_SCHEMATIC).sch`). It can differ from `TOP_LAYOUT`. LVS pairs the layout cell with the schematic subcircuit of the same name, so `xschem2lvs.py` names the top subcircuit of the LVS netlist `$(TOP_LAYOUT)`. The `.sch` file and xschem's own netlist are not changed.
- `LVS_SUB` is the ground net in the schematic (default `VSS`). The LVS deck gives the extracted substrate this name, so it connects to the schematic's ground. Tiny Tapeout's top level calls ground `VGND`: `make init_tinytapeout` (in `build/layout`), which turns a block into that top level, sets `LVS_SUB = VGND` for you. For any other block whose ground has another name, set it by hand.

For a single run, set any of them on the command line, for example `make lvs TOP_SCHEMATIC=other`. Of the menu entries below, Project LVS: layout vs schematic uses `config.mk`, and Project LVS: choose schematic… asks.

### Checking a sub-cell: `CELL`

`CELL` is set on the command line only. It picks another cell of the same GDS file, such as a sub-block's layout cell, and defaults to `TOP_LAYOUT`:

```
make lvs CELL=nchain                        # cell nchain vs schematics/nchain.sch
make lvs CELL=nchain TOP_SCHEMATIC=chain10  # cell nchain vs schematics/chain10.sch
make drc CELL=nchain
make lvs_view CELL=nchain                   # reports are named after the cell
```

When `CELL` names a cell other than `TOP_LAYOUT`, LVS uses the schematic named after that cell, unless `TOP_SCHEMATIC` is also given on the command line; the one in `config.mk` is for the top cell. If there is no schematic of that name, it stops and asks for `TOP_SCHEMATIC`. A schematic that holds a sub-block named like the cell, typically the top schematic, also stops it ("Wrong schematic for this cell?"). Tools → LVS → choose schematic… does the same from KLayout.

## From the KLayout GUI

Open the layout with `make layout` (in `build/layout`) or with `make drc_view` / `make lvs_view`. These commands start KLayout with three extra menu entries:

- **Tools → DRC → Project DRC: sky130, all rule groups.** Runs the same deck and settings as `make drc` on the cell in the current view, including unsaved edits. The markers open in the Marker Browser.
- **Tools → LVS → Project LVS: layout vs schematic.** Regenerates the LVS netlist from the saved schematic (`make lvs_netlist`), then runs the same deck and `LVS_SUB` as `make lvs` on the cell `$(TOP_LAYOUT)`, whichever cell you are viewing, including unsaved edits. The result opens in the Netlist Browser.
- **Tools → LVS → Project LVS: choose schematic…** Compares the cell you are viewing with a schematic you pick from a list of `schematics/*.sch`. The list starts on the schematic named after the cell, or on `$(TOP_SCHEMATIC)` if there is none. Use it to check a sub-block on its own: view its layout cell (e.g. `nchain`) and pick its schematic (`nchain.sch`). It runs the same steps as `make lvs CELL=<cell> TOP_SCHEMATIC=<pick>`, on the layout in memory, so a cell you have just drawn needs no saving. Cancel does nothing.

All of them save their reports to `reports/`, named after the cell, the same files the command-line targets write. If the netlist step fails, for example because the schematic picked doesn't fit the cell, the error dialog shows the end of its output. The entries come from `klayout/drc/project_drc.lydrc` and `klayout/lvs/project_lvs*.lylvs`. Each one sets the deck options and then runs the unchanged PDK deck; the code of the two LVS entries is in `lvs_menu.rb`. KLayout finds them because the launch commands add `build/validation/klayout` to `KLAYOUT_PATH`. If you start `klayout` by hand, the entries don't appear.

Ignore the PDK's own Tools → LVS entry (`sky130`): it has no schematic path set.

## What `xschem2lvs.py` converts

The script handles only the devices listed below and sub-blocks (next section). Any other line stops it with an error, so a device can't silently drop out of LVS. If your design uses something else, extend the script.

| Device | How it is converted | Tested with |
|---|---|---|
| MOSFETs (sky130 `nfet` / `pfet` models) | Recognised by the model, whatever the instance is called. Rewritten as an `M` line with W/L in µm. | `nfet_01v8`, `pfet_01v8` |
| MIM capacitors (`cap_mim*`) | Every `cap_mim` model becomes `sky130_fd_pr__model__cap_mim` with area `A` and perimeter `P`. | `cap_mim_m3_1` only |
| Poly resistors (`res_xhigh_po_*`, `res_high_po_*`) | The width comes from the model name (`_0p69` → 0.69 µm). `L` is offset by `RES_DL`. | `res_xhigh_po_0p69` only |

### Hierarchical schematics

A schematic can place the symbols of other schematics: its own sub-blocks, or blocks listed in `DEPENDS`. xschem writes each of them into the netlist as a `.subckt`, and the script keeps them along with the lines that call them.

- The LVS deck compares a sub-block with the layout cell of the same name, as a circuit of its own, and reports it as a separate pair (`layout nchain <-> schematic NCHAIN`). If the layout has no cell of that name, the deck flattens the sub-block into its parent and compares its devices there. So the layout doesn't have to follow the schematic's hierarchy, but naming a sub-block's layout cell after its schematic makes a mismatch easier to locate, and lets you check that cell on its own with `make lvs CELL=<name>` or Tools → LVS → choose schematic.
- `m=N` on a sub-block instance becomes N parallel copies.
- Global nets from `gnd.sym` / `vdd.sym` (xschem writes a `.GLOBAL` line for them) stay joined to the top level, so a sub-block's ground symbol labelled `VSS` connects to the top's `VSS`.

The script stops with an error on sub-blocks that take parameters (`.subckt name … W=2`) or calls that pass them, since it can't evaluate them. It also stops on calls of a subcircuit whose definition isn't in the netlist, such as one pulled in with `.include`. Diodes, BJTs and other resistor types are not handled either.

## Files

| File | Origin | Purpose |
|---|---|---|
| `xschem2lvs.py` | template | Converts the xschem netlist into the form the LVS deck reads: `M` lines instead of `XM` subcircuit calls, explicit `u` units, MIM caps as `sky130_fd_pr__model__cap_mim A=… P=…`, and resistors with W and L. Keeps sub-blocks and `.GLOBAL` lines. Names the top subcircuit after the layout cell (`--top`). The comments at the top of the script explain why each change is needed. |
| `check_cell.py` | template | Run by `make drc` / `make lvs` before the deck: stops if the cell is missing from the GDS, warns if it is empty, and, for a top cell, if other top cells are not checked. |
| `lvs_cell.lvs` | template | Used by `make lvs`: loads the cell `$(TOP_LAYOUT)` from the GDS, then runs the unchanged PDK LVS deck, which on its own takes the file's only top cell and stops if there are several. It sits outside `klayout/` because KLayout lists every script in `klayout/lvs/` under Tools → LVS. |
| `drc_summary.py` | template | Counts violations per rule in a `.lyrdb` report. Exits 1 if there are violations, or if no rules ran. |
| `lvs_summary.py` | template | Prints match status, device counts and unmatched nets/pins/devices from a `.lvsdb` report (run through `klayout -b -r`). It ends the process itself, because KLayout 0.30.12 can hang on exit after reading a report with devices in it (0.30.4, the nix shell's version, does not). |
| `klayout/drc/project_drc.lydrc` | template | The Tools → DRC menu entry: turns on FEOL/BEOL/off-grid, sets the report path, runs the PDK DRC deck. |
| `klayout/lvs/project_lvs.lylvs` | template | The Tools → LVS → layout vs schematic menu entry. A few lines that run `lvs_menu.rb`. |
| `klayout/lvs/project_lvs_choose.lylvs` | template | The Tools → LVS → choose schematic… menu entry. The same few lines, with the schematic picked from a list. |
| `lvs_menu.rb` | template | The code of both LVS menu entries: shows the list (choose entry), runs `make lvs_netlist`, sets the schematic/report paths and `lvs_sub` (from `LVS_SUB`), runs the PDK LVS deck on the cell. It catches the deck's `exit(1)` on a mismatch so that it doesn't close KLayout. Like `lvs_cell.lvs`, it sits outside `klayout/lvs/`. |
| `$(PDK_ROOT)/sky130A/libs.tech/klayout/drc/sky130A_mr.drc` | sky130 PDK | The DRC rule deck. Without `feol=true beol=true` it checks nothing. The Makefile and the menu entry pass both. |
| `$(PDK_ROOT)/sky130A/libs.tech/klayout/lvs/sky130.lvs` | sky130 PDK | The LVS deck. `lvs_sub=$(LVS_SUB)` sets the name of the substrate net. |

## What these checks miss

- MIM capacitor plate orientation: LVS still matches a cap whose plates are swapped. Check by eye that each cap's bottom plate (met3) is on the intended net.
- The KLayout DRC deck has no latch-up (tap distance) or antenna rules.
- Resistor length offset: if KLayout extracts a resistor longer than drawn, run `make lvs RES_DL=<offset in um>`.

The template's older `magic_*`, `klayout_*` and `netgen_lvs` targets expect a Magic `.mag` layout and are not used in this flow.

Tested with KLayout 0.30.4, xschem 3.4.7 and sky130A PDK version `fa87f8f4`: `make drc`, `make lvs` and all three menu entries, with flat schematics and with a two-level schematic (with and without a global `VSS`), against a flat layout and against one whose sub-block cell has the schematic's name (that cell also on its own, with `CELL=` and with the choose entry, including Cancel, a missing schematic and one that doesn't fit). The cell selection, the top-subcircuit renaming and the `lvs_summary.py` exit were also tested with KLayout 0.30.12. Not yet tested: MIM caps or resistors inside a sub-block.
