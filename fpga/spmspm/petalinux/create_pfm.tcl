# ref: https://github.com/Xilinx/Vitis-Tutorials/blob/2022.2/Vitis_Platform_Creation/Design_Tutorials/02-Edge-AI-ZCU104/ref_files/step2_pfm/xsct_create_pfm.tcl

puts "usage: xsct create_pfm.tcl <platform name> <xsa name> <xsa path>"

set platform_name [lindex $argv 0]
puts "platform name: $platform_name"
set xsa_name [lindex $argv 1]
puts "xsa name (<xsa name>_hw/_hwemu.xsa): $xsa_name"
set xsa_path [lindex $argv 2]
puts "xsa path: $xsa_path"

# set the current directory as output directory
# if "setws" is not executed, it will be necessary to specify "-out" in the "platform" command
setws .

puts "create a Vitis platform"
platform create -name $platform_name \
    -desc "a custom ZCU106 platform" \
    -hw ${xsa_path}/${xsa_name}_hw.xsa \
    -hw_emu ${xsa_path}/${xsa_name}_hwemu.xsa \
    -no-boot-bsp
    # -out ./${OUTPUT}

domain create -name xrt \
    -proc psu_cortexa53 \
    -os linux \
    -arch {64-bit} \
    -runtime {ocl} \
    -sd-dir {./sd_dir} \
    -bootmode {sd}
domain config -boot {./boot}
domain config -generate-bif
domain config -qemu-data ./boot
platform write
platform generate
