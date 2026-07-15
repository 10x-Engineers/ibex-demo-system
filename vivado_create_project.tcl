# ══════════════════════════════════════════════════════════════════════════════
# vivado_create_project.tcl — Create Vivado project for Ibex Demo System
#
# Usage (from ibex-demo-system directory):
#   vivado -mode batch -source vivado_create_project.tcl
#   vivado -mode batch -source vivado_create_project.tcl -tclargs --build
# ══════════════════════════════════════════════════════════════════════════════

set PROJ_NAME  "ibex_demo_system"
set PROJ_DIR   "vivado_project"
set PART       "xc7a100tcsg324-1"
set TOP_MODULE "top_artya7"
set IBEX_ROOT  [file dirname [file normalize [info script]]]

# ── Helper: recursively find .sv files, excluding test/sim directories ───────
proc find_sv_files {base_dir} {
  set results [list]
  set exclude_dirs {dv tb fpv sva lint sim pre_dv doc unused}
  foreach f [glob -nocomplain -directory $base_dir *] {
    if {[file isdirectory $f]} {
      set dirname [file tail $f]
      if {[lsearch -exact $exclude_dirs $dirname] == -1} {
        set results [concat $results [find_sv_files $f]]
      }
    } elseif {[string match "*.sv" $f] || [string match "*.svh" $f]} {
      lappend results $f
    }
  }
  return $results
}

# ── Create Project ───────────────────────────────────────────────────────────
file mkdir $PROJ_DIR
create_project $PROJ_NAME $IBEX_ROOT/$PROJ_DIR -part $PART -force

# ── Auto-discover all synthesis RTL ──────────────────────────────────────────
set all_sv_files [list]

# 1. Ibex Core RTL
set all_sv_files [concat $all_sv_files [find_sv_files "$IBEX_ROOT/vendor/lowrisc_ibex/rtl"]]

# 2. Ibex Shared RTL (bus, RAM, timer, clock gen)
set all_sv_files [concat $all_sv_files [find_sv_files "$IBEX_ROOT/vendor/lowrisc_ibex/shared/rtl"]]

# 3. PULP Debug Module (only src/ and debug_rom/)
set all_sv_files [concat $all_sv_files [find_sv_files "$IBEX_ROOT/vendor/pulp_riscv_dbg/src"]]
set all_sv_files [concat $all_sv_files [find_sv_files "$IBEX_ROOT/vendor/pulp_riscv_dbg/debug_rom"]]

# 4. lowRISC IP prim library (prim, prim_xilinx, prim_generic)
set all_sv_files [concat $all_sv_files [find_sv_files "$IBEX_ROOT/vendor/lowrisc_ip/ip/prim/rtl"]]
set all_sv_files [concat $all_sv_files [find_sv_files "$IBEX_ROOT/vendor/lowrisc_ip/ip/prim_xilinx/rtl"]]
set all_sv_files [concat $all_sv_files [find_sv_files "$IBEX_ROOT/vendor/lowrisc_ip/ip/prim_generic/rtl"]]

# 5. Demo System SoC RTL
set all_sv_files [concat $all_sv_files [find_sv_files "$IBEX_ROOT/rtl/system"]]

# 6. FPGA top-level (only the Arty A7 target)
lappend all_sv_files "$IBEX_ROOT/rtl/fpga/top_artya7.sv"

# ── Report what was found ────────────────────────────────────────────────────
puts ""
puts "═══ Found [llength $all_sv_files] SV/SVH files ═══"
foreach f $all_sv_files {
  puts "  [file tail $f]"
}
puts ""

# ── Verify all files exist before adding ─────────────────────────────────────
set missing_files [list]
foreach f $all_sv_files {
  if {![file exists $f]} {
    lappend missing_files $f
  }
}
if {[llength $missing_files] > 0} {
  puts "ERROR: The following files were not found:"
  foreach f $missing_files {
    puts "  MISSING: $f"
  }
  error "Aborting — [llength $missing_files] file(s) not found."
}

# ── Add files to project ────────────────────────────────────────────────────
add_files -norecurse $all_sv_files
set_property file_type SystemVerilog [get_files *.sv]

# ── Set include directories ─────────────────────────────────────────────────
set_property include_dirs [list \
  "$IBEX_ROOT/vendor/lowrisc_ibex/rtl" \
  "$IBEX_ROOT/vendor/lowrisc_ibex/shared/rtl" \
  "$IBEX_ROOT/vendor/lowrisc_ip/ip/prim/rtl" \
  "$IBEX_ROOT/vendor/pulp_riscv_dbg/src" \
] [current_fileset]

# ── Set Verilog defines (disable DV coverage macros for synthesis) ───────────
set_property verilog_define {SYNTHESIS PRIM_DEFAULT_IMPL=prim_pkg::ImplXilinx} [current_fileset]

# ── Add constraints ─────────────────────────────────────────────────────────
add_files -fileset constrs_1 "$IBEX_ROOT/data/pins_artya7.xdc"

# ── Set top module ───────────────────────────────────────────────────────────
set_property top $TOP_MODULE [current_fileset]

# ── Set SRAMInitFile parameter ───────────────────────────────────────────────
set vmem_path "$IBEX_ROOT/sw/c/build/blank/blank.vmem"
if {[file exists $vmem_path]} {
  set_property generic "SRAMInitFile=$vmem_path" [current_fileset]
  puts "INFO: Using SRAMInitFile = $vmem_path"
} else {
  puts "WARNING: blank.vmem not found — SRAM will be uninitialized."
  puts "         Programs can be loaded via OpenOCD/JTAG after programming."
}

# ── Update compile order ────────────────────────────────────────────────────
update_compile_order -fileset sources_1

puts ""
puts "═══════════════════════════════════════════════════════════════"
puts " Project created: $IBEX_ROOT/$PROJ_DIR/$PROJ_NAME.xpr"
puts " Part:            $PART"
puts " Top:             $TOP_MODULE"
puts " Files:           [llength $all_sv_files]"
puts "═══════════════════════════════════════════════════════════════"

# ── Optionally run full build flow ───────────────────────────────────────────
if {[lsearch $argv "--build"] >= 0} {
  puts "\nRunning full synthesis flow..."

  launch_runs synth_1 -jobs 4
  wait_on_run synth_1
  puts "Synthesis complete."

  launch_runs impl_1 -jobs 4
  wait_on_run impl_1
  puts "Implementation complete."

  launch_runs impl_1 -to_step write_bitstream -jobs 4
  wait_on_run impl_1
  puts "Bitstream generated at: $IBEX_ROOT/$PROJ_DIR/$PROJ_NAME.runs/impl_1/top_artya7.bit"
}
