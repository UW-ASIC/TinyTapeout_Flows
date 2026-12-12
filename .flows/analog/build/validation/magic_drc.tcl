# Magic DRC on one cell of a GDS file, with Magic's full sky130 rule set
# (drc style drc(full) in sky130A.tech). Run by `make drc` after the KLayout deck;
# drc_merge.py then adds the results to the KLayout report.
#
# usage: GDS holds the cell flattened, as check_cell.py writes it: Magic reads
# the layers of each cell of a GDS file on their own, which gives false errors
# when e.g. the n-well is drawn in a parent cell (see check_cell.py). Magic may
# leave files in the current directory, so run it from reports/. Give it stdin
# from /dev/null: after an error in the script, Magic would otherwise wait for
# commands from the terminal.
#   GDS=<flat.gds> CELL=<cell> OUT=<errors.txt> magic -dnull -noconsole \
#       -rcfile $PDK_ROOT/sky130A/libs.tech/magic/sky130A.magicrc magic_drc.tcl < /dev/null
#
# OUT gets one line per error box, in microns, in the coordinates of CELL:
#   x1 y1 x2 y2<TAB>rule text
# The last line is "# total <n>". If the GDS has no cell CELL after reading,
# e.g. because the file couldn't be read, Magic exits 1 and writes no OUT.
set gds  $::env(GDS)
set cell $::env(CELL)
set out  $::env(OUT)

gds readonly true
# gds read reports a broken file but doesn't fail, and `load` of a missing cell
# would create an empty one and report 0 errors. So check the cell is there.
catch {gds read $gds}
if {[lsearch -exact [cellname list allcells] $cell] < 0} {
    puts stderr "Magic found no cell $cell in $gds"
    exit 1
}
load $cell
# Check a flat copy of the cell. The GDS is flat already; flattening here too
# keeps every error box if the script is given a hierarchical file: `drc listall
# why` keys its results by rule text, so when one rule fails in several cells of
# a hierarchy only one cell's boxes come back.
flatten magic_drc_flat
load magic_drc_flat
# `drc check` only keeps errors inside the box. Grow it past the cell outline,
# or an error that lies outside the drawn shapes (e.g. the missing part of a
# too-narrow box on the cell's edge) is dropped.
select top cell
box grow c 5um
drc euclidean on
drc style drc(full)
drc check
drc catchup

set scale [cif scale out]
set f [open $out w]
set total 0
foreach {why boxes} [drc listall why] {
    foreach b $boxes {
        set c {}
        foreach v $b { lappend c [format %.4f [expr {$v * $scale}]] }
        puts $f "[join $c { }]\t$why"
        incr total
    }
}
puts $f "# total $total"
close $f
puts "Magic DRC on $cell: $total errors"
quit -noprompt
