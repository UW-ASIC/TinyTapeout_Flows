# Magic antenna check on one cell of a GDS file, with the antenna rules of the
# PDK's sky130A.tech (its "antenna" lines). Run by `make drc` after Magic DRC;
# drc_merge.py then adds the results to the DRC report.
#
# usage: GDS holds the cell flattened (check_cell.py), as for magic_drc.tcl.
# Run it from reports/: it writes two scratch files into the current directory,
# <cell>_drc_antenna_flat.ext (the extracted netlist) and
# <cell>_drc_antenna_feedback.txt, and deletes them when it is done. Give it
# stdin from /dev/null: after an error in the script, Magic would otherwise wait
# for commands from the terminal.
#   GDS=<flat.gds> CELL=<cell> OUT=<antenna.txt> magic -dnull -noconsole \
#       -rcfile $PDK_ROOT/sky130A/libs.tech/magic/sky130A.magicrc magic_antenna.tcl < /dev/null
#
# OUT gets one line per violation, i.e. per gate net and layer over its limit:
#   <layer><TAB><ratio><TAB><limit><TAB><check><TAB><x1 y1 x2 y2>;<x1 y1 x2 y2>;...
#   <layer>  the sky130 layer whose rule fails: li1, mcon, met1, via, met2, via2, ...
#   <ratio>, <limit>  as Magic prints them ("Effective antenna ratio ... > limit ...")
#   <check>  Magic's name for it: the plane (e.g. "metal1"), or "locali contact"
#            for the contacts on a plane (here mcon)
#   boxes    in microns, in the coordinates of CELL: the gate first, then the
#            other tiles Magic marked (the net's other gates, and the shapes of
#            the failing layer connected to the gate)
# The last line is "# total <n>". A cell with nothing to extract passes (OUT is
# just "# total 0"). If the GDS has no cell CELL, or extraction or the check
# fails, Magic exits 1 and writes no OUT.
set gds  $::env(GDS)
set cell $::env(CELL)
set out  $::env(OUT)

gds readonly true
# As in magic_drc.tcl: gds read doesn't fail on a broken file, and `load` of a
# missing cell would create an empty one, so check the cell is there.
catch {gds read $gds}
if {[lsearch -exact [cellname list allcells] $cell] < 0} {
    puts stderr "Magic found no cell $cell in $gds"
    exit 1
}
load $cell
# Extract a copy of the cell, not the cell read from the GDS file. The copy's
# name, and with it the .ext file's, is unique per cell, so that checks of
# different cells running at the same time don't overwrite each other's files.
set flat ${cell}_drc_antenna_flat
set fbfile ${cell}_drc_antenna_feedback.txt
flatten $flat
load $flat
select top cell
extract do local
# A cell with nothing Magic extracts (no paint: text, and layers Magic doesn't
# read, don't count) gets no .ext file, only the warning "There is nothing here
# to extract." It has no transistor gate, so it passes. Magic prints through the
# Tcl command puts (see below), so a wrapper around puts catches the warning.
set nothing 0
rename puts magic_antenna_puts
proc puts {args} {
    global nothing
    if {[string match "*There is nothing here to extract.*" [lindex $args end]]} {
        set nothing 1
    }
    uplevel 1 [list magic_antenna_puts {*}$args]
}
extract all
rename puts {}
rename magic_antenna_puts puts
if {![file exists $flat.ext]} {
    if {!$nothing} {
        puts stderr "Magic extraction of $cell failed"
        exit 1
    }
    set f [open $out w]
    puts $f "# total 0"
    close $f
    puts "Magic antenna check on $cell: nothing to extract, 0 violations"
    exit 0
}
# Extraction reports its own warnings as feedback entries; drop them, so that
# only the antenna check's entries are left.
feedback clear

# antennacheck marks each violation with feedback entries, one per tile (the
# gate's, then those of the failing layer), all with the same text ("Antenna
# error at plane metal1"). The ratio and the gate's position are printed only
# in debug mode. Magic prints through the Tcl command puts, so a wrapper around
# puts collects each violation as it is printed, with the number of feedback
# entries made before it: the entries made after it, up to the next violation,
# are its tiles. "antennacheck finished." tells a completed check from one that
# stopped early, e.g. on an unreadable .ext file (it raises no error then).
set viols {}
set cur {}
set finished 0
rename puts magic_antenna_puts
proc puts {args} {
    global viols cur finished
    set msg [string trim [lindex $args end]]
    if {[regexp {^Antenna violation detected at plane (\S+( contact)?)$} $msg -> check]} {
        set cur [list $check [feedback count]]
    } elseif {[regexp {^Effective antenna ratio (\S+) > limit (\S+)$} $msg -> ratio limit] && $cur ne {}} {
        lappend cur $ratio $limit
    } elseif {[regexp {^Gate rect \((-?\d+) (-?\d+)\) to \((-?\d+) (-?\d+)\)$} $msg -> x1 y1 x2 y2]
              && [llength $cur] == 4} {
        lappend viols [concat $cur [list [list $x1 $y1 $x2 $y2]]]
        set cur {}
    } elseif {$msg eq "antennacheck finished."} {
        set finished 1
    }
    uplevel 1 [list magic_antenna_puts {*}$args]
}
antennacheck debug
antennacheck
rename puts {}
rename magic_antenna_puts puts
if {!$finished} {
    puts stderr "Magic antennacheck did not finish on $cell"
    exit 1
}

# All feedback entries in the order they were made, as boxes in internal units.
feedback save $fbfile
set fd [open $fbfile]
set fb {}
foreach {- x1 y1 x2 y2} [regexp -all -line -inline {^box (-?\d+) (-?\d+) (-?\d+) (-?\d+)$} [read $fd]] {
    lappend fb [list $x1 $y1 $x2 $y2]
}
close $fd
set nfb [llength $fb]

# Magic's plane names -> the sky130 layer whose rule failed. The contacts on a
# plane are the ones to the plane above (mcon on locali, via on metal1, ...).
array set layer {
    locali li1  metal1 met1  metal2 met2  metal3 met3  metal4 met4  metal5 met5
    {locali contact} mcon  {metal1 contact} via  {metal2 contact} via2
    {metal3 contact} via3  {metal4 contact} via4
}
set scale [cif scale out]
proc um {box} {
    global scale
    set c {}
    foreach v $box { lappend c [format %.4f [expr {$v * $scale}]] }
    return [join $c { }]
}

set f [open $out w]
set n [llength $viols]
for {set k 0} {$k < $n} {incr k} {
    lassign [lindex $viols $k] check first ratio limit gate
    # This violation's entries run from `first` up to the next violation's.
    # A gate net can fail both checks of one plane at once (the layer and its
    # contacts); the two then share one set of entries.
    set last $nfb
    for {set j [expr {$k + 1}]} {$j < $n} {incr j} {
        set next [lindex $viols $j 1]
        if {$next > $first} { set last $next; break }
    }
    set gate [um $gate]
    set boxes [list $gate]
    foreach b [lrange $fb $first [expr {$last - 1}]] {
        set b [um $b]
        if {$b ne $gate} { lappend boxes $b }
    }
    set lay [expr {[info exists layer($check)] ? $layer($check) : $check}]
    puts $f "$lay\t$ratio\t$limit\t$check\t[join $boxes {;}]"
}
puts $f "# total $n"
close $f
file delete -- $flat.ext $fbfile
puts "Magic antenna check on $cell: $n violation[expr {$n == 1 ? {} : {s}}]"
quit -noprompt
