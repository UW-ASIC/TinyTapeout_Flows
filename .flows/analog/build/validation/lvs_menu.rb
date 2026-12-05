# Code of the two Tools > LVS menu entries in klayout/lvs/. Each entry sets
# prj_choose and prj_lib (this file), then evaluates this file inside the LVS
# engine, the same way this file then evaluates the PDK deck:
#
#   Project LVS: layout vs schematic   (project_lvs.lylvs, prj_choose = false)
#     cell TOP_LAYOUT vs schematics/(TOP_SCHEMATIC).sch, both from config.mk.
#     Same deck and settings as `make lvs`.
#   Project LVS: choose schematic...   (project_lvs_choose.lylvs, prj_choose = true)
#     the cell in the current view vs a schematic picked from schematics/*.sch.
#     The list starts on the schematic named after the cell, else TOP_SCHEMATIC.
#
# 1. Runs `make lvs_netlist` in build/validation with the cell and schematic
#    (the first entry: TOP_LAYOUT / TOP_SCHEMATIC KLayout was started with; the
#    second: CELL / TOP_SCHEMATIC, as `make lvs CELL=... TOP_SCHEMATIC=...`):
#    xschem netlists the schematic, then xschem2lvs.py converts it and names
#    its top subcircuit after the layout cell.
# 2. Runs the PDK's deck (sky130.lvs, found on KLAYOUT_PATH) on that cell of the
#    layout in memory (unsaved edits included), with LVS_SUB from config.mk
#    (passed in as -rd lvs_sub; VSS if missing) as the substrate net.
# The report is saved as build/validation/reports/(cell)_lvs.lvsdb and opens in
# the Netlist Browser.
#
# This file sits outside klayout/lvs/ because KLayout lists every script there
# under Tools > LVS. Local variables are prefixed prj_ because the PDK deck is
# evaluated in this scope. E.g. a local named `netlist` would hide the LVS
# engine's netlist method.
require "fileutils"
require "open3"

prj_cv = RBA::CellView::active
raise "Open a layout first" unless prj_cv.is_valid?

prj_deck = ENV["KLAYOUT_PATH"].to_s.split(":").map { |p| File.join(p, "lvs", "sky130.lvs") }.find { |f| File.exist?(f) }
raise "sky130.lvs not found on KLAYOUT_PATH. Start KLayout from the nix shell with make layout." unless prj_deck

prj_vdir = File.dirname(prj_lib)
prj_reports = File.join(prj_vdir, "reports")

if prj_choose
  prj_cell = prj_cv.cell_name
  if prj_cell =~ /[\s$]/
    raise "Can't pass cell #{prj_cell} to make: its name has a space or a $ " \
          "(KLayout's mark for a PCell variant). Choose the cell that places it."
  end
  prj_sch_dir = File.expand_path("../../schematics", prj_vdir)
  prj_list = Dir.glob(File.join(prj_sch_dir, "*.sch")).map { |f| File.basename(f, ".sch") }.sort
  raise "No schematics in " + prj_sch_dir if prj_list.empty?
  prj_pre = [prj_cell, $top_schematic].map { |n| prj_list.index(n) }.compact.first || 0
  prj_sch = RBA::InputDialog.ask_item("Project LVS",
                                      "Compare layout cell #{prj_cell} with schematic:",
                                      prj_list, prj_pre)
  prj_make = prj_sch && ["CELL=#{prj_cell}", "TOP_SCHEMATIC=#{prj_sch}"]   # nil: cancelled
else
  # Compare the top cell even if the view is showing a sub-cell.
  prj_cell = $top_layout || prj_cv.layout.top_cell.name
  prj_make = ["TOP_LAYOUT=#{prj_cell}"]
  prj_make << "TOP_SCHEMATIC=#{$top_schematic}" if $top_schematic
end

if prj_make
  FileUtils.mkdir_p(prj_reports)
  prj_out, prj_status = Open3.capture2e("make", "-C", prj_vdir, "--no-print-directory",
                                        "lvs_netlist", *prj_make)
  puts prj_out
  raise "make lvs_netlist failed:\n\n" + prj_out.lines.last(8).join unless prj_status.success?
  prj_netlist = File.join(prj_reports, prj_cell + "_lvs.spice")
  raise "LVS netlist not found: " + prj_netlist unless File.exist?(prj_netlist)

  source(prj_cv.layout, prj_cell)

  prj_saved = [$schematic, $report, $target_netlist, $lvs_sub]
  $schematic = prj_netlist
  $report = File.join(prj_reports, prj_cell + "_lvs.lvsdb")
  $target_netlist = File.join(prj_reports, prj_cell + "_extracted.cir")
  $lvs_sub = "VSS" if $lvs_sub.to_s.empty?

  # The PDK deck ends with exit(1) when the netlists don't match. Inside the GUI
  # that could close KLayout, so exit does nothing for this run.
  define_singleton_method(:exit) { |*args| nil }

  begin
    instance_eval(File.read(prj_deck), prj_deck)
  ensure
    $schematic, $report, $target_netlist, $lvs_sub = prj_saved
  end
end
