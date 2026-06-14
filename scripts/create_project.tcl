set proj_name hdmi_controller

set script_dir [file dirname [file normalize [info script]]]
set repo_dir   [file normalize [file join $script_dir ..]]

set proj_dir [file join $repo_dir vivado $proj_name]

set fpga_part xc7a35ticsg324-1L

puts "FPGA_PART = $fpga_part"

if {[file exists $proj_dir]} {
    close_project -quiet
    file delete -force $proj_dir
}

puts "SCRIPT_DIR = $script_dir"
puts "REPO_DIR   = $repo_dir"
puts "PROJ_DIR   = $proj_dir"

create_project $proj_name $proj_dir \
    -part $fpga_part

# set_property board_part \
#     digilentinc.com:arty-a7-35:part0:1.1 \
#     [current_project]

#
# RTL
#

source [file join $repo_dir scripts rtl_files.tcl]
foreach file $rtl_files {
    add_files [file join $repo_dir rtl $file]
}

#
# Constraints
#
add_files -fileset constrs_1 \
    [file join $repo_dir constraints hdmi_arty_a7.xdc]

#
# IP
#
read_ip [file join $repo_dir ip clk_wiz_0 clk_wiz_0.xci]
read_ip [file join $repo_dir ip text_buf_bram text_buf_bram.xci]
read_ip [file join $repo_dir ip font_glyph_rom font_glyph_rom.xci]
read_ip [file join $repo_dir ip fifo_memory_bram fifo_memory_bram.xci]

upgrade_ip [get_ips]
generate_target all [get_ips]

#
# Top module
#
set_property top hdmi_480p [current_fileset]

update_compile_order -fileset sources_1