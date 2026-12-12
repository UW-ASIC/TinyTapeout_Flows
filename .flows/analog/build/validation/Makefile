include ../config.mk

# Enforce Nix Shell
ifndef IN_NIX_SHELL
  $(error This Makefile must be run inside the nix-shell environment. Run ./env.sh first to enter the nix-shell)
endif

KLAYOUT = klayout
MAGIC = magic
NETGEN = netgen
OPENLANE = openlane
NETLIST_FILE = ../schematic/spice/$(TOP_LAYOUT).spice

.PHONY: drc lvs lvs_netlist drc_view lvs_view \
        klayout_test klayout_lvs klayout_drc magic_test magic_extract magic_extract_manual magic_drc magic_lvs \
        netgen_lvs full_verification debug clean help

help:
	@echo "Available targets:"
	@echo "  drc                - DRC on cell $(CELL) of layout/$(TOP_LAYOUT).gds: KLayout deck, Magic DRC and"
	@echo "                       Magic antenna check, one report"
	@echo "  lvs                - Netlist schematics/$(TOP_SCHEMATIC).sch and run KLayout LVS against cell $(CELL)"
	@echo "  lvs_netlist        - Only regenerate the LVS netlist from schematics/$(TOP_SCHEMATIC).sch"
	@echo "  drc_view           - Open the layout in KLayout with the DRC results"
	@echo "  lvs_view           - Open the layout in KLayout with the LVS results"
	@echo "  (add CELL=<cell> to check a sub-cell of the GDS on its own; LVS then uses"
	@echo "   schematics/<cell>.sch unless TOP_SCHEMATIC=<name> is given too)"
	@echo "  (the targets below are from the original template and expect a Magic .mag layout)"
	@echo "  magic_test         - Run Magic DRC and LVS"
	@echo "  magic_extract      - Extract netlist from Magic layout"
	@echo "  magic_drc          - Run Magic DRC check"
	@echo "  magic_lvs          - Run Magic LVS check"
	@echo "  klayout_test       - Run KLayout DRC and LVS"
	@echo "  klayout_drc        - Run KLayout DRC verification"
	@echo "  klayout_lvs        - Run KLayout LVS verification"
	@echo "  netgen_lvs         - Run standalone Netgen LVS"
	@echo "  full_verification  - Run complete verification suite"
	@echo "  clean              - Clean all verification files"
	@echo "  help               - Show this help message"

# DRC / LVS on cell $(CELL) of the GDS layout (layout/$(TOP_LAYOUT).gds)
#
# Uses the PDK's own rule decks in $(PDK_ROOT)/$(PDK)/libs.tech/klayout. Reports
# go to ./reports/, named after the cell, and open in KLayout with
# `make drc_view` / `make lvs_view`.
#
# DRC runs three checks and merges their results into one report: the KLayout
# deck (sky130A_mr.drc), which covers only part of the sky130 rules, then Magic
# with its full rule set (magic_drc.tcl, using the PDK's sky130A.tech), then
# Magic's antenna check (magic_antenna.tcl, with the antenna rules of the same
# file). Magic adds e.g. the latch-up tap distance and the contact, poly and
# implant rules; KLayout checks the GDS file as written (off-grid coordinates,
# angles), which Magic reads onto its own grid. Magic gets the cell flattened by
# KLayout (check_cell.py writes it, with flat=), because it reads the layers
# of each cell of a GDS file on their own: an n-well drawn in a parent cell
# would be missing in the cells placed under it. drc_merge.py combines the
# results (categories klayout.*, magic.* and antenna.*). GDS=<file> checks
# another GDS file; the Tools > DRC menu entry passes a temporary copy of the
# layout in memory that way.
#
# Both check the cell $(CELL) and everything placed in it, so the GDS may hold
# other top cells (check_cell.py names them). DRC passes the cell to the deck as
# top_cell; LVS runs the deck through lvs_cell.lvs, which loads the cell first.
# CELL is TOP_LAYOUT unless set on the command line, e.g. `make lvs CELL=nchain`
# to check a sub-cell on its own. For such a cell the compared schematic is the
# one named the same (schematics/$(CELL).sch), unless TOP_SCHEMATIC is set on
# the command line too.
#
# The LVS netlist is regenerated from the schematic on every run: xschem writes
# the netlist, then xschem2lvs.py converts it into the form the LVS deck reads.
# Its top subcircuit is named $(CELL), so the schematic can have any name.
#
# RES_DL=<um> adds a length offset to every poly resistor in the LVS netlist, for
# when KLayout's extracted resistor length differs from the schematic L.
#
# LVS_SUB (config.mk) is the schematic's ground net; the deck names the extracted
# substrate after it.
#
# The decks are sky130A's: ASAP7 (OSNAP7) has no KLayout DRC/LVS decks yet.
LVS_SUB      ?= VSS
CELL         ?= $(TOP_LAYOUT)
ifneq ($(CELL),$(TOP_LAYOUT))
ifneq ($(origin TOP_SCHEMATIC),command line)
TOP_SCHEMATIC := $(CELL)
endif
endif
CHECK_PDK     = test "$(PDK)" = sky130A || { echo "KLayout DRC/LVS is set up for sky130A only, not PDK=$(PDK)"; exit 1; }
XSCHEM        = xschem
KLAYOUT_DECKS = $(PDK_ROOT)/$(PDK)/libs.tech/klayout
GDS           = $(abspath ../../layout/$(TOP_LAYOUT).gds)
SCHEMATIC     = $(abspath ../../schematics/$(TOP_SCHEMATIC).sch)
REPORTS       = $(CURDIR)/reports
DRC_REPORT    = $(REPORTS)/$(CELL)_drc.lyrdb
DRC_KLAYOUT   = $(REPORTS)/$(CELL)_drc_klayout.lyrdb
DRC_MAGIC     = $(REPORTS)/$(CELL)_drc_magic.txt
DRC_ANTENNA   = $(REPORTS)/$(CELL)_drc_antenna.txt
DRC_FLAT      = $(REPORTS)/$(CELL)_drc_flat.gds
MAGICRC       = $(PDK_ROOT)/$(PDK)/libs.tech/magic/$(PDK).magicrc
LVS_REPORT    = $(REPORTS)/$(CELL)_lvs.lvsdb
LVS_NETLIST   = $(REPORTS)/$(CELL)_lvs.spice
RES_DL       ?= 0
CHECK_CELL    = $(KLAYOUT) -b -r check_cell.py -rd gds="$(GDS)" -rd cell="$(CELL)"

drc:
	@$(CHECK_PDK)
	@test -f "$(GDS)" || { echo "Layout not found: $(GDS)"; exit 1; }
	@mkdir -p $(REPORTS)
	@rm -f "$(DRC_REPORT)" "$(DRC_KLAYOUT)" "$(DRC_MAGIC)" "$(DRC_ANTENNA)" "$(DRC_FLAT)"
	@$(CHECK_CELL) -rd flat="$(DRC_FLAT)"
	@echo "Running KLayout DRC on cell $(CELL) of $(GDS) ..."
	@$(KLAYOUT) -b -r $(KLAYOUT_DECKS)/drc/sky130A_mr.drc \
		-rd input="$(GDS)" -rd top_cell="$(CELL)" -rd report="$(DRC_KLAYOUT)" \
		-rd feol=true -rd beol=true -rd offgrid=true \
		> $(REPORTS)/$(CELL)_drc.log 2>&1 \
		|| { echo "KLayout DRC run failed, see $(REPORTS)/$(CELL)_drc.log"; exit 1; }
	@echo "Running Magic DRC on cell $(CELL) ..."
	@cd $(REPORTS) && GDS="$(DRC_FLAT)" CELL="$(CELL)" OUT="$(DRC_MAGIC)" \
		$(MAGIC) -dnull -noconsole -rcfile $(MAGICRC) $(CURDIR)/magic_drc.tcl \
		< /dev/null > $(REPORTS)/$(CELL)_drc_magic.log 2>&1 && test -f "$(DRC_MAGIC)" \
		|| { echo "Magic DRC run failed, see $(REPORTS)/$(CELL)_drc_magic.log"; exit 1; }
	@echo "Running Magic antenna check on cell $(CELL) ..."
	@cd $(REPORTS) && GDS="$(DRC_FLAT)" CELL="$(CELL)" OUT="$(DRC_ANTENNA)" \
		$(MAGIC) -dnull -noconsole -rcfile $(MAGICRC) $(CURDIR)/magic_antenna.tcl \
		< /dev/null > $(REPORTS)/$(CELL)_drc_antenna.log 2>&1 && test -f "$(DRC_ANTENNA)" \
		|| { echo "Magic antenna check failed, see $(REPORTS)/$(CELL)_drc_antenna.log"; exit 1; }
	@$(KLAYOUT) -b -r drc_merge.py -rd klayout="$(DRC_KLAYOUT)" -rd magic="$(DRC_MAGIC)" \
		-rd antenna="$(DRC_ANTENNA)" -rd out="$(DRC_REPORT)"
	@rm -f "$(DRC_KLAYOUT)" "$(DRC_MAGIC)" "$(DRC_ANTENNA)" "$(DRC_FLAT)"
	@python3 drc_summary.py "$(DRC_REPORT)"

lvs_netlist:
	@$(CHECK_PDK)
	@test -f "$(SCHEMATIC)" || { echo "Schematic not found: $(SCHEMATIC)"; \
		echo "Name the schematic to compare with TOP_SCHEMATIC=<name> (config.mk or the command line)."; exit 1; }
	@mkdir -p $(REPORTS)
	@cd ../schematic && $(XSCHEM) --rcfile xschemrc -q -x -n -o $(REPORTS) -s "$(SCHEMATIC)" \
		> $(REPORTS)/xschem_netlist.log 2>&1 \
		|| { echo "xschem netlisting failed, see $(REPORTS)/xschem_netlist.log"; exit 1; }
	@python3 xschem2lvs.py $(REPORTS)/$(TOP_SCHEMATIC).spice "$(LVS_NETLIST)" \
		--top "$(CELL)" --res-dl $(RES_DL)

lvs: lvs_netlist
	@test -f "$(GDS)" || { echo "Layout not found: $(GDS)"; exit 1; }
	@$(CHECK_CELL)
	@echo "Running KLayout LVS: cell $(CELL) of $(GDS) vs schematics/$(TOP_SCHEMATIC).sch ..."
	@rm -f "$(LVS_REPORT)"
	@$(KLAYOUT) -b -r lvs_cell.lvs -rd lvs_deck=$(KLAYOUT_DECKS)/lvs/sky130.lvs \
		-rd input="$(GDS)" -rd top_cell="$(CELL)" \
		-rd schematic="$(LVS_NETLIST)" -rd report="$(LVS_REPORT)" \
		-rd target_netlist="$(REPORTS)/$(CELL)_extracted.cir" -rd lvs_sub=$(LVS_SUB) \
		> $(REPORTS)/$(CELL)_lvs.log 2>&1; \
	rc=$$?; \
	if [ -f "$(LVS_REPORT)" ]; then \
		$(KLAYOUT) -b -r lvs_summary.py -rd path="$(LVS_REPORT)"; \
	else \
		echo "LVS did not finish, see $(REPORTS)/$(CELL)_lvs.log:"; \
		grep -m 3 "ERROR" $(REPORTS)/$(CELL)_lvs.log; \
	fi; \
	exit $$rc

# The view targets start KLayout with the project's Tools > DRC / Tools > LVS
# menu entries too (klayout/drc/project_drc.lydrc, klayout/lvs/project_lvs*.lylvs,
# whose code is in lvs_menu.rb).
KLAYOUT_GUI = KLAYOUT_PATH="$$KLAYOUT_PATH:$(CURDIR)/klayout" $(KLAYOUT) \
	-rd validation_dir=$(CURDIR) -rd top_layout=$(TOP_LAYOUT) \
	-rd top_schematic=$(TOP_SCHEMATIC) -rd lvs_sub=$(LVS_SUB)

drc_view:
	@test -f "$(DRC_REPORT)" || { echo "No DRC report yet, run make drc first"; exit 1; }
	$(KLAYOUT_GUI) -e "$(GDS)" -m "$(DRC_REPORT)"

lvs_view:
	@test -f "$(LVS_REPORT)" || { echo "No LVS report yet, run make lvs first"; exit 1; }
	$(KLAYOUT_GUI) -e "$(GDS)" -mn "$(LVS_REPORT)"

# Magic-based verification flow
magic_extract:
	@echo "Extracting netlist from Magic layout..."
	@mkdir -p ./magic ./reports
	cp $(PDK_ROOT)/$(PDK)/libs.tech/magic/sky130A.magicrc .
	@if [ -f "../../layout/$(TOP_LAYOUT).mag" ]; then \
		cd ../../layout && echo "load $(TOP_LAYOUT); extract all; ext2spice lvs; ext2spice short resistor; ext2spice; quit -noprompt" | \
		$(MAGIC) -dnull -noconsole -rcfile ../build/verification/sky130A.magicrc; \
		echo "Files created in layout directory:"; \
		ls -la $(TOP_LAYOUT).* 2>/dev/null || echo "No extracted files found"; \
		echo "Moving extracted files..."; \
		mv $(TOP_LAYOUT).ext ../build/verification/magic/ 2>/dev/null || echo "No .ext file to move"; \
		mv $(TOP_LAYOUT).spice ../build/verification/magic/ 2>/dev/null || echo "No .spice file to move"; \
		echo "Files now in magic directory:"; \
		ls -la ../build/verification/magic/ 2>/dev/null || echo "Magic directory empty"; \
	else \
		echo "Error: Layout file ../../layout/$(TOP_LAYOUT).mag not found"; \
		exit 1; \
	fi
	@echo "Cleaning up temporary files..."
	@rm -f *.log *.out *.txt magic_*.* .magic_*.* core.* 2>/dev/null || true
	@rm -f sky130A.magicrc

magic_drc:
	@echo "Running Magic DRC check..."
	@mkdir -p ./reports
	cp $(PDK_ROOT)/$(PDK)/libs.tech/magic/sky130A.magicrc .
	@if [ -f "../../layout/$(TOP_LAYOUT).mag" ]; then \
		cd ../../layout && echo "load $(TOP_LAYOUT); drc check; drc count; quit -noprompt" | \
		$(MAGIC) -dnull -noconsole -rcfile ../build/verification/sky130A.magicrc > ../build/verification/reports/magic_drc.log 2>&1; \
	fi
	@echo "Magic DRC report saved to reports/magic_drc.log"
	@echo "Cleaning up temporary files..."
	@rm -f *.log *.out *.txt magic_*.* .magic_*.* core.* 2>/dev/null || true
	@rm -f sky130A.magicrc

magic_lvs: magic_extract
	@echo "Running Magic-based LVS check..."
	@mkdir -p ./reports
	@echo "Checking for files:"
	@echo "  Layout netlist: ./magic/$(TOP_LAYOUT).spice"
	@ls -la ./magic/$(TOP_LAYOUT).spice 2>/dev/null || echo "  ✗ Layout netlist not found"
	@echo "  Schematic netlist: $(NETLIST_FILE)"
	@ls -la $(NETLIST_FILE) 2>/dev/null || echo "  ✗ Schematic netlist not found"
	@if [ -f "./magic/$(TOP_LAYOUT).spice" ] && [ -f "$(NETLIST_FILE)" ]; then \
		echo "Running LVS comparison..."; \
		$(NETGEN) -batch lvs "./magic/$(TOP_LAYOUT).spice $(TOP_LAYOUT)" \
		"$(NETLIST_FILE) $(TOP_LAYOUT)" > ./reports/magic_lvs.log 2>&1; \
		echo "Magic LVS report saved to reports/magic_lvs.log"; \
	elif [ -f "./magic/$(TOP_LAYOUT).spice" ]; then \
		echo "Warning: Schematic netlist $(NETLIST_FILE) not found, skipping LVS"; \
	elif [ -f "$(NETLIST_FILE)" ]; then \
		echo "Warning: Layout netlist ./magic/$(TOP_LAYOUT).spice not found, skipping LVS"; \
	else \
		echo "Warning: Both netlists missing, skipping LVS"; \
	fi

magic_test: magic_drc magic_lvs
	@echo "Magic verification suite completed"

# Netgen standalone LVS
netgen_lvs: magic_extract
	@echo "Running standalone Netgen LVS..."
	@mkdir -p ./reports
	@echo "Checking for files:"
	@echo "  Schematic netlist: $(NETLIST_FILE)"
	@ls -la $(NETLIST_FILE) 2>/dev/null || echo "  ✗ Schematic netlist not found"
	@echo "  Layout netlist: ./magic/$(TOP_LAYOUT).spice"
	@ls -la ./magic/$(TOP_LAYOUT).spice 2>/dev/null || echo "  ✗ Layout netlist not found"
	@if [ -f "$(NETLIST_FILE)" ] && [ -f "./magic/$(TOP_LAYOUT).spice" ]; then \
		echo "Running Netgen LVS..."; \
		$(NETGEN) -batch lvs "$(NETLIST_FILE) $(TOP_LAYOUT)" \
		"./magic/$(TOP_LAYOUT).spice $(TOP_LAYOUT)" \
		$(PDK_ROOT)/$(PDK)/libs.tech/netgen/$(PDK)_setup.tcl \
		./reports/netgen_lvs_report.out; \
	else \
		echo "Warning: Netlist files not found, skipping Netgen LVS"; \
	fi

# internal, DO NOT USE
magic_to_gds:
	@echo "Converting all Magic layouts to GDS..."
	@mkdir -p ./gds_output
	@echo "Copying magicrc file..."
	cp $(PDK_ROOT)/$(PDK)/libs.tech/magic/sky130A.magicrc .
	@for magfile in ../../layout/*.mag; do \
		if [ -f "$$magfile" ]; then \
			basename=$$(basename "$$magfile" .mag); \
			echo "Converting $$basename.mag..."; \
			cd ../../layout && echo "load $$basename; gds write ../build/verification/gds_output/$$basename.gds; quit -noprompt" | $(MAGIC) -dnull -noconsole -rcfile ../build/verification/sky130A.magicrc; \
		fi; \
	done
	@echo "Cleaning up temporary files..."
	@rm -f *.log *.out *.txt magic_*.* .magic_*.* core.* 2>/dev/null || true
	@rm -f *.ext *.sim *.spice 2>/dev/null || true
	@rm -f sky130A.magicrc

klayout_test: klayout_drc klayout_lvs

klayout_drc: magic_to_gds
	@echo "Running KLayout DRC verification..."
	@mkdir -p ./reports
	$(KLAYOUT) -b -rd input="./gds_output/$(TOP_LAYOUT).gds" \
		-rd report="$(CURDIR)/reports/drc_report.txt" \
		-r $(PDK_ROOT)/$(PDK)/libs.tech/klayout/drc/$(PDK).lydrc

klayout_lvs: magic_to_gds  
	@echo "Running KLayout LVS verification..."
	@mkdir -p ./reports
	$(KLAYOUT) -b -rd input="./gds_output/$(TOP_LAYOUT).gds" \
		-rd schematic="$(abspath $(NETLIST_FILE))" \
		-rd report="$(CURDIR)/reports/lvs_report.txt" \
		-rd verbose=true \
		-r $(PDK_ROOT)/$(PDK)/libs.tech/klayout/lvs/sky130.lvs

# Comprehensive verification suite
full_verification: magic_test klayout_test netgen_lvs
	@echo "=== FULL VERIFICATION SUMMARY ==="
	@echo "Local reports in ./reports/:"
	@ls -la ./reports/ 2>/dev/null || echo "No local reports found"
	@echo "GDS files in ./gds_output/:"
	@ls -la ./gds_output/ 2>/dev/null || echo "No GDS files found"
	@echo "Extracted netlists in ./magic/:"
	@ls -la ./magic/ 2>/dev/null || echo "No extracted netlists found"
	@echo "================================="

clean:
	@echo "Cleaning verification files..."
	rm -rf ./gds_output ./reports ./magic
	rm -rf ./*_lvs.lyrdb ./*_drc.lyrdb ./*_netgen_lvs.out
	find . -name "*.log" -delete
	find . -name "*.bak" -delete
	@echo "Verification clean complete"
