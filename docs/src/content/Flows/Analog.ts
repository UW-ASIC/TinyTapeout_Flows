export const metadata = {
    title: "Analog Flow",
    order: 3
}

export const content = `
# Analog Flow

**Schematic. Layout. Simulate.**

## 1. Create Project
Initialize the analog workspace.

\`\`\`bash
make CreateProject PROJECT_NAME=my_amp PROJECT_TYPE=analog
\`\`\`

## 2. Structure
*   \`schematics/\`: **Circuit Design**. XSchem files (\`.sch\`).
*   \`layout/\`: **Physical Design**. KLayout/Magic files (\`.gds\`, \`.mag\`).
*   \`build/\`: **Work Area**. Makefiles for tools.

## 3. Schematic Design
Draw your circuit in XSchem.

\`\`\`bash
cd .flows/analog/build/schematic
make schematic
\`\`\`

*   **Simulate**: \`make spice\` (Runs Ngspice on your netlist).

## 4. Layout Design
Draw your layout in KLayout.

\`\`\`bash
cd .flows/analog/build/layout
make layout
\`\`\`

*   **Initialize**: \`make init_tinytapeout\` (Creates a TinyTapeout-compatible template, and sets \`LVS_SUB = VGND\`, Tiny Tapeout's ground net, for LVS).
*   **Convert**: \`make mag2gds\` (Converts Magic files to GDSII).

## 5. Validation
Run DRC and LVS to ensure your layout matches your schematic and rules.

\`\`\`bash
cd .flows/analog/build/validation
make drc
make lvs
\`\`\`

*   **DRC runs three checks**: the PDK's KLayout deck, which covers only part of the sky130 rules, Magic with its full rule set (latch-up tap distance, contact, poly and implant rules), and Magic's antenna check (how much wiring may connect to a transistor gate, layer by layer). All three go into one report, \`reports/<cell>_drc.lyrdb\`, with the categories \`klayout\`, \`magic\` and \`antenna\`.
*   **A sub-cell on its own**: \`make lvs CELL=nchain\` compares layout cell \`nchain\` with \`schematics/nchain.sch\` (or add \`TOP_SCHEMATIC=<name>\`); \`make drc CELL=nchain\` works too.
*   **From KLayout**: \`make layout\` opens the layout with Tools → DRC and Tools → LVS entries that run the same checks on the layout as it is in KLayout, unsaved edits included. **Project LVS: choose schematic…** compares the cell you are viewing with a schematic you pick, e.g. a sub-block on its own.
*   **Details**: the settings (\`TOP_LAYOUT\`, \`TOP_SCHEMATIC\`, \`LVS_SUB\` in \`build/config.mk\`), hierarchical schematics and what the checks miss are in \`build/validation/README.md\`.

## ASAP7 (7 nm, schematics and simulation)
The shell uses SkyWater sky130 by default. For learning FinFET design, a project can switch to [ASAP7](https://github.com/The-OpenROAD-Project/asap7_pdk_r1p7), a predictive 7 nm PDK, through [OSNAP7](https://github.com/sunezh/OSNAP7). The shell fetches OSNAP7 itself, on Linux and in the macOS container alike.

\`\`\`bash
echo "PDK=asap7" > project.cfg   # once, at the project root; commit it with the project
./env.sh                         # or, for one run without the file: ./env.sh analog asap7
\`\`\`

*   **Symbols**: place transistors from \`asap7/\` (e.g. \`asap7/nmos_rvt.sym\`) and exactly one \`asap7/corner.sym\` per testbench; examples are in \`asap7_tests/\`.
*   **Hand-written netlists** for \`make spice\`: \`.lib "$ASAP7_MODELS/asap7.lib" tt\`, with \`N\`-prefixed transistors, e.g. \`N1 out in 0 0 nmos_rvt l=20n nfin=2\`.
*   **What works**: schematics, Xschem's Simulate, and \`make spice\`.
*   **What doesn't**: layout, DRC, LVS and TinyTapeout submission (ASAP7 cannot be fabricated), the digital flow, and \`make sim\` while SpiceRack is unavailable. A mixed project gets a warning, and a digital-only one is refused.
*   **Back to sky130**: remove the line from \`project.cfg\`, or run \`./env.sh analog sky130A\`. sky130 stays installed.

Details, devices and limitations: the [OSNAP7 README](https://github.com/sunezh/OSNAP7#readme).
`
