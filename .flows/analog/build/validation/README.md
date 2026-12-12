# Validation (DRC / LVS)

Run these inside the nix shell (`./env.sh`), from this folder. They use the sky130A PDK's KLayout decks and Magic rules, and stop with an error under any other PDK. ASAP7 (OSNAP7) has no KLayout DRC/LVS decks.

| Command | What it does |
|---|---|
| `make drc` | Runs three checks on cell `$(TOP_LAYOUT)` of `layout/$(TOP_LAYOUT).gds`: the PDK's KLayout deck (`sky130A_mr.drc`, with all rule groups on), then Magic with its full sky130 rule set, then Magic's antenna check. Merges them into one report and prints a summary of the violations by rule for each (see [DRC: KLayout deck + Magic](#drc-klayout-deck--magic)). |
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

- **Tools → DRC → Project DRC: sky130, KLayout deck + Magic.** Runs `make drc` on the cell in the current view, including unsaved edits: it writes the layout in memory to a temporary GDS file and passes it as `make drc CELL=<cell> GDS=<temp file>`. The merged report opens in the Marker Browser, replacing the one from the previous run. KLayout is busy until all three checks finish (about 10 s for a block of 20 transistors).
- **Tools → LVS → Project LVS: layout vs schematic.** Regenerates the LVS netlist from the saved schematic (`make lvs_netlist`), then runs the same deck and `LVS_SUB` as `make lvs` on the cell `$(TOP_LAYOUT)`, whichever cell you are viewing, including unsaved edits. The result opens in the Netlist Browser.
- **Tools → LVS → Project LVS: choose schematic…** Compares the cell you are viewing with a schematic you pick from a list of `schematics/*.sch`. The list starts on the schematic named after the cell, or on `$(TOP_SCHEMATIC)` if there is none. Use it to check a sub-block on its own: view its layout cell (e.g. `nchain`) and pick its schematic (`nchain.sch`). It runs the same steps as `make lvs CELL=<cell> TOP_SCHEMATIC=<pick>`, on the layout in memory, so a cell you have just drawn needs no saving. Cancel does nothing.

All of them save their reports to `reports/`, named after the cell, the same files the command-line targets write. If the netlist step or a DRC checker fails, for example because the schematic picked doesn't fit the cell, the error dialog shows the end of its output. The entries come from `klayout/drc/project_drc.lydrc` and `klayout/lvs/project_lvs*.lylvs`. The DRC entry runs `make drc`; the LVS entries set the deck options and then run the unchanged PDK deck, and their code is in `lvs_menu.rb`. KLayout finds them because the launch commands add `build/validation/klayout` to `KLAYOUT_PATH`. If you start `klayout` by hand, the entries don't appear.

Ignore the PDK's own Tools → LVS entry (`sky130`): it has no schematic path set.

## DRC: KLayout deck + Magic

The PDK ships two independent DRC rule sets, both written from the SkyWater design-rule manual: the KLayout deck (`sky130A_mr.drc`) and the DRC section of Magic's technology file (`sky130A.tech`). The KLayout deck covers only part of the rules. It checks metal, via and well widths and spacings, but not, for example, the latch-up tap distance (`LU.2`/`LU.3`: every diffusion within 15 µm of a tap), most contact rules (`licon.*`: spacing, enclosure by diffusion, tap and poly, distance to the gate, every tap contacted), most poly rules (`poly.3`–`poly.13`: endcaps, spacing to diffusion), implant enclosure (`nsd.5`/`psd.5`), the n-well tap rule (`nwell.4`) or some MIM cap rules (`capm.7`/`capm.8`). Magic checks all of these. The KLayout deck in turn checks the GDS file as it is written, which Magic doesn't: Magic first reads the shapes onto its own grid, so it won't flag off-grid coordinates or angles.

`make drc` therefore runs both on the same cell, then Magic's antenna check ([below](#antenna-check)), and merges the results into `reports/<cell>_drc.lyrdb`, which has three top categories in the Marker Browser:

- `klayout`: every rule of the KLayout deck (all of them listed, green when clean), with its markers.
- `magic`: one sub-category per rule Magic reported, named by the rule ID at the end of Magic's message (e.g. `LU.2`), with one box per error. Each marker also carries Magic's message as text.
- `antenna`: one sub-category per layer whose antenna rule Magic found broken (`li1`, `mcon`, `met1`, `via`, `met2`, …), with one marker per gate net.

The terminal summary prints the three separately:

```
DRC KLayout: 205 rule categories checked, 0 violations
DRC Magic:   full sky130 rule set, 22 errors
     22  LU.2
DRC Antenna: Magic antennacheck (sky130A.tech rules), 0 violations
```

Both Magic checks read a flattened copy of the cell, which `check_cell.py` writes before the KLayout deck runs. Magic reads the layers of each cell of a GDS file on their own, and only part of what it makes of them passes up to the cells it is placed in. Given the hierarchy, it loses e.g. an n-well drawn in a parent cell over a `pmos18` PCell (which draws no n-well) and an n-tap cell: it reports false `nwell.1`, `nwell.2a`, `nwell.4`, `diff/tap.8`, `diff/tap.10` and `LU.3` errors in them, and doesn't see the pfet, so the antenna check skips its gate.

The counts don't always agree for the same mistake. The KLayout deck checks hierarchically and reports a violation inside a placed cell once, in that cell. Magic checks the flattened copy and reports it once per placement, in the checked cell's coordinates. Magic also marks the area where a rule fails (e.g. the strip missing from a too-narrow wire), KLayout the offending edges. Magic's area comes as rectangles, one box each, so one too-narrow wire beside other shapes can count as several errors.

Files the run leaves in `reports/`: `<cell>_drc.lyrdb` (the merged report), `<cell>_drc.log` (the KLayout deck's log), `<cell>_drc_magic.log` and `<cell>_drc_antenna.log` (Magic's logs). The flattened copy and the intermediate per-checker results are deleted once merged, or left for inspection if a step fails.

### Antenna check

While a layer is being etched, the wiring of that layer connected to a transistor gate collects charge, which can damage the gate oxide. The antenna rules therefore limit, layer by layer, how much wiring may connect to a gate. The PDK's KLayout decks have no antenna rules. Magic's are the `antenna` lines of `sky130A.tech`; `magic_antenna.tcl` extracts the flattened cell and runs Magic's `antennacheck` on it.

Magic checks each gate net from li1 up to met5. At each layer it counts only what is connected to the gate through that layer and the ones below, and compares it with the gate area of the net:

- the layer's sidewall area (perimeter × the layer's thickness): at most 75 × the gate area for li1, 400 × for met1 to met5;
- the cut area of the contacts from that layer up: at most 3 × the gate area for mcon (on li1) and via (on met1), 6 × for via2 to via4.

A diffusion on the net, such as a transistor's drain or source or a diode, raises the limit but doesn't lift it: for met1 to met5 it becomes 3000 + 400 × the diffusion area in µm², for li1 75 + 450 × the area, for mcon and via 3 + 18 × the area, for via2 to via4 6 + 36 × the area. So a gate tied to a drain can still fail if its wiring is long enough.

A marker shows the gate and the shapes of the failing layer connected to it. Its text says how far over the limit the net is, e.g. `12.01 x the allowed antenna ratio`, followed by Magic's own figures (`effective antenna ratio 4805.52 > limit 400`). Magic scales every ratio to its largest limit, 400, when it prints them, so for li1 and the contacts only the factor means anything: an `mcon` marker with `428.148 > limit 400` is 1.07 × the mcon limit of 3. What the check misses is listed under [What these checks miss](#what-these-checks-miss).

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
| `check_cell.py` | template | Run by `make drc` / `make lvs` before the deck: stops if the cell is missing from the GDS, warns if it is empty, and, for a top cell, if other top cells are not checked. For `make drc` it then writes the cell, flattened, into a GDS file of its own (`reports/<cell>_drc_flat.gds`), which both Magic checks read: Magic would misread the hierarchy (see [DRC: KLayout deck + Magic](#drc-klayout-deck--magic)). |
| `lvs_cell.lvs` | template | Used by `make lvs`: loads the cell `$(TOP_LAYOUT)` from the GDS, then runs the unchanged PDK LVS deck, which on its own takes the file's only top cell and stops if there are several. It sits outside `klayout/` because KLayout lists every script in `klayout/lvs/` under Tools → LVS. |
| `magic_drc.tcl` | template | Run by `make drc` after the KLayout deck: Magic reads the flattened cell, runs its full sky130 rule set (`drc(full)`) and writes one line per error box, in µm. |
| `magic_antenna.tcl` | template | Run by `make drc` after Magic DRC: Magic reads the flattened cell, extracts it, runs `antennacheck` and writes one line per violation: the layer, Magic's ratio and limit, and the gate and wiring as boxes in µm. Magic gives a violation's ratio and gate only as printed text, so the script catches that text, through a wrapper around Tcl's `puts`, to tell which marked shapes belong to which violation. |
| `drc_merge.py` | template | Run by `make drc`: merges the KLayout report and Magic's results into one `.lyrdb` (categories `klayout.*`, `magic.*` and `antenna.*`). |
| `drc_summary.py` | template | Counts violations per rule in a `.lyrdb` report, for each checker of a merged report. Exits 1 if there are violations, or if no KLayout rules ran. |
| `lvs_summary.py` | template | Prints match status, device counts and unmatched nets/pins/devices from a `.lvsdb` report (run through `klayout -b -r`). It ends the process itself, because KLayout 0.30.12 can hang on exit after reading a report with devices in it (0.30.4, the nix shell's version, does not). |
| `klayout/drc/project_drc.lydrc` | template | The Tools → DRC menu entry: writes the layout in memory to a temporary GDS file, runs `make drc` on the current cell, opens the merged report. |
| `klayout/lvs/project_lvs.lylvs` | template | The Tools → LVS → layout vs schematic menu entry. A few lines that run `lvs_menu.rb`. |
| `klayout/lvs/project_lvs_choose.lylvs` | template | The Tools → LVS → choose schematic… menu entry. The same few lines, with the schematic picked from a list. |
| `lvs_menu.rb` | template | The code of both LVS menu entries: shows the list (choose entry), runs `make lvs_netlist`, sets the schematic/report paths and `lvs_sub` (from `LVS_SUB`), runs the PDK LVS deck on the cell. It catches the deck's `exit(1)` on a mismatch so that it doesn't close KLayout. Like `lvs_cell.lvs`, it sits outside `klayout/lvs/`. |
| `$(PDK_ROOT)/sky130A/libs.tech/klayout/drc/sky130A_mr.drc` | sky130 PDK | The KLayout DRC rule deck. Without `feol=true beol=true` it checks nothing. The Makefile passes both. |
| `$(PDK_ROOT)/sky130A/libs.tech/magic/sky130A.tech`, `sky130A.magicrc` | sky130 PDK | Magic's sky130 technology file, whose DRC section is Magic's rule set and whose `antenna` lines are the antenna rules, and the startup file that loads it. |
| `$(PDK_ROOT)/sky130A/libs.tech/klayout/lvs/sky130.lvs` | sky130 PDK | The LVS deck. `lvs_sub=$(LVS_SUB)` sets the name of the substrate net. |

## What these checks miss

- MIM capacitor plate orientation: LVS still matches a cap whose plates are swapped. Check by eye that each cap's bottom plate (met3) is on the intended net.
- Resistor length offset: if KLayout extracts a resistor longer than drawn, run `make lvs RES_DL=<offset in um>`.
- Antenna rules for poly and licon: Magic doesn't apply them. Its check starts one layer above the gate's own, at li1, so a long poly wire on a gate isn't flagged (a 200 µm poly wire on a 0.15 µm² gate passed; the poly limit is 50 ×).
- Antenna violations of a gate joined to other gates only through a higher layer: Magic adds up the areas of all gates of a net at every layer, so a small gate's long wire is compared with the larger total gate area. With two equal gates joined through met2, one with a long met1 wire, Magic found half the ratio of the gate alone (2407 instead of 4805); a smaller excess, or a larger second gate, can hide the violation.
- Wiring outside the checked cell: the antenna check counts only the wiring in the cell, so a gate on a pin gets the wiring the pin receives in the cells above (or outside the layout) on top of it.

False antenna markers: Magic counts at least one contact cut per rectangle of a contact area, and splits an mcon area into rectangles where licons sit under it. On a minimum-size gate this counts too many cuts: a default `nmos18` (W 0.42 µm, L 0.15 µm) gets an `mcon` marker (Magic's ratio 3.21, limit 3) even with nothing connected, though its 4 cuts give 1.83. W 0.5 µm or L 0.18 µm already passes. To check a contact marker by hand, divide the area of the cuts drawn (0.17 × 0.17 µm each for mcon, 0.15 × 0.15 µm for via) by the gate area.

The template's older `magic_*`, `klayout_*` and `netgen_lvs` targets expect a Magic `.mag` layout and are not used in this flow. `make drc` runs Magic on the GDS itself (a flattened copy of the cell).

Tested with KLayout 0.30.4, xschem 3.4.7 and sky130A PDK version `fa87f8f4`: `make drc`, `make lvs` and all three menu entries, with flat schematics and with a two-level schematic (with and without a global `VSS`), against a flat layout and against one whose sub-block cell has the schematic's name (that cell also on its own, with `CELL=` and with the choose entry, including Cancel, a missing schematic and one that doesn't fit). The cell selection, the top-subcircuit renaming and the `lvs_summary.py` exit were also tested with KLayout 0.30.12. Not yet tested: MIM caps or resistors inside a sub-block. The Magic half of `make drc` (Magic 8.3.573) and the DRC menu entry's code were tested on a flat cell and on errors inside a cell placed twice, an error on the cell's outer edge, an off-grid shape, an unreadable GDS file, an unsaved edit, a re-run (the old report is replaced) and a failing Magic run; the menu entry itself in KLayout's hidden-GUI mode (`klayout -z`), not yet from the menu. Magic's reading of a flattened copy was tested on a PMOS current mirror whose n-well is drawn in the parent cell (false n-well, tap and latch-up errors before, none after), and again on all the cases above. The antenna check was tested on gates with long li1, met1 and met2 wires, with and without a drain or an n+ area on the net; on minimum-size gates; on two gates joined through met2; on a violation in a cell placed twice, once mirrored; on a pfet under an n-well drawn in the parent cell; on empty cells; on a 20-transistor block (no violations); on a failing antenna run and an error in its script (Magic stops instead of waiting for input); and through the menu entry's code, with an unsaved edit and a re-run.
