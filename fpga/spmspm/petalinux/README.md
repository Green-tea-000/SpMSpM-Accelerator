## Create hardware platform (generate xsa file)
- ref:
  - web: https://github.com/Xilinx/Vitis-Tutorials/blob/2022.2/Vitis_Platform_Creation/Design_Tutorials/02-Edge-AI-ZCU104/step1.md
  - pdf: [create-hw-pfm.pdf](create-hw-pfm.pdf)
- [our platform](../platform/zcu106_vitis_pfm_20222/zcu106_vitis_pfm_20222.xpfm), which will be created based on the xsa file generated in this step, provides three clocks and six DRAM ports for user designs:
  - three clocks:
    - clk_out1: 100MHz
    - clk_out2: 200MHz
      - set as default clock for user designs
      - this is the reason why clock generator's "CONFIG.PRIM_IN_FREQ" is set to 200.000 in [gen_ip.tcl](../gen_ip.tcl)
    - clk_out2: 400MHz
  - six DRAM ports (used in [krnl_main.cfg](../krnl_main.cfg)):
    + HPC0, HPC1
    + HP0, HP1, HP2, HP3


## Build petalinux image (the file paths need to be modified appropriately)
- download petalinux bsp file from https://www.xilinx.com/support/download/index.html/content/xilinx/en/downloadNav/embedded-design-tools/2022-2.html
- `petalinux-create -t project -n zcu106_petalinux_20222 -s /home/thiem/software/xilinx/xilinx-zcu106-v2022.2-10141622.bsp`
- `cd zcu106_petalinux_20222/`
- `petalinux-build -x mrproper`
- `petalinux-config --get-hw-description=/home/thiem/petalinux/vivado_zcu106/zcu106_vitis_pfm_20222/zcu106_vitis_pfm_20222_hw.xsa`
  - "Image Packaging Configuration" &rarr; uncheck "Copy final images to tftpboot"
- `petalinux-config -c rootfs`
  - "Filesystem Packages" &rarr; "libs" &rarr; "xrt/xrt-dev/zocl/zocl-dev/opencl-clhpp/opencl-headers"
  - "Petalinux Package Groups" &rarr; "packagegroup-petalinux-vitis-acceleration" &rarr; "packagegroup-petalinux-vitis-acceleration/-dev"
  - "Image Features" &rarr; "auto-login"
- `petalinux-build`
- for building petalinux applications:
  - build SDK: `petalinux-build --sdk`
  - install SDK:
    - `rm -rf /home/thiem/petalinux/sdk_zcu106`
    - `mkdir /home/thiem/petalinux/sdk_zcu106`
    - `petalinux-package --sysroot -d /home/thiem/petalinux/sdk_zcu106`
  - use SDK: `source /home/thiem/petalinux/sdk_zcu106/environment-setup-cortexa72-cortexa53-xilinx-linux`
- `petalinux-package --boot --u-boot --pmufw --force`
- `petalinux-package --wic`
- `gzip images/linux/petalinux-sdimage.wic`
- generated petalinux image file: "zcu106_petalinux_20222/images/linux/petalinux-sdimage.wic.gz"


## Create Vitis platform for compiling xclbin file (the file paths need to be modified appropriately)
- ref:
  - ref1:
    - web: https://github.com/Xilinx/Vitis-Tutorials/blob/2022.2/Vitis_Platform_Creation/Design_Tutorials/02-Edge-AI-ZCU104/step2.md
    - pdf: [create-vitis-pfm-1.pdf](create-vitis-pfm-1.pdf)
  - ref2:
    - web: https://highlevel-synthesis.com/2022/06/13/kria-kv260-and-petalinux-2022-1-part-02-vitis-platform/?amp=1
    - pdf: [create-vitis-pfm-2.pdf](create-vitis-pfm-2.pdf)
- `rm -rf /home/thiem/petalinux/pfm_zcu106`
- `mkdir /home/thiem/petalinux/pfm_zcu106`
- `cd /home/thiem/petalinux/pfm_zcu106`
- `mkdir boot`
- `mkdir sd_dir`
- `mkdir sw_comp`
- `cp /home/thiem/petalinux/petalinux_zcu106/zcu106_petalinux_20222/images/linux/zynqmp_fsbl.elf boot/fsbl.elf`
- `cp /home/thiem/petalinux/petalinux_zcu106/zcu106_petalinux_20222/images/linux/pmufw.elf boot/`
- `cp /home/thiem/petalinux/petalinux_zcu106/zcu106_petalinux_20222/images/linux/bl31.elf boot/`
- `cp /home/thiem/petalinux/petalinux_zcu106/zcu106_petalinux_20222/images/linux/u-boot.elf boot/`
- `cp /home/thiem/petalinux/petalinux_zcu106/zcu106_petalinux_20222/images/linux/system.dtb boot/`
- `cp /home/thiem/petalinux/petalinux_zcu106/zcu106_petalinux_20222/images/linux/boot.scr sd_dir/`
- `cp /home/thiem/petalinux/petalinux_zcu106/zcu106_petalinux_20222/images/linux/system.dtb sd_dir/`
- `cp /home/thiem/petalinux/petalinux_zcu106/zcu106_petalinux_20222/images/linux/rootfs.ext4 sw_comp/`
- `cp /home/thiem/petalinux/petalinux_zcu106/zcu106_petalinux_20222/images/linux/Image sw_comp/`
- GUI method (current platform file was created using this method): see ref1 and ref2 above
- command line method (not tested yet):
  - create [create_pfm.tcl](create_pfm.tcl)
  - `xsct create_pfm.tcl zcu106_vitis_pfm_20222 zcu106_vitis_pfm_20222 /home/thiem/petalinux/vivado_zcu106/zcu106_vitis_pfm_20222/`
  - generated Vitis platform file: "/home/thiem/petalinux/pfm_zcu106/zcu106_vitis_pfm_20222/export/zcu106_vitis_pfm_20222/zcu106_vitis_pfm_20222.xpfm"


## Use Vitis platform to compile xclbin file


## Generate DTBO overlay file (pl.dtbo) for running on device (the file paths need to be modified appropriately)
- `xsct`
- `createdts -hw /home/thiem/petalinux/vivado_zcu106/zcu106_vitis_pfm_20222/zcu106_vitis_pfm_20222_hw.xsa -zocl -platform-name my_devicetree -git-branch xlnx_rel_v2022.2 -out /home/thiem/petalinux/devicetree_zcu106 -overlay -compile`
- `exit`
- "pl.dtbo" is generated in "/home/thiem/petalinux/devicetree_zcu106/my_devicetree/psu_cortexa53_0/device_tree_domain/bsp/"


## Create [shell.json](shell.json)
```json
{
    "shell_type": "XRT_FLAT",
    "num_slots": "1"
}
```


## Write petalinux image file to sd card and boot


## Use `scp` to send xclbin file (krnl_main_hw.xclbin), pl.dtbo, and shell.json to petalinux


## [In petalinux] Create "spmspm-accel" firmware
- `rm -rf /lib/firmware/xilinx/spmspm-accel/`
- `mkdir -p /lib/firmware/xilinx/spmspm-accel/`
- copy "shell.json" to "/lib/firmware/xilinx/spmspm-accel/"
- copy "pl.dtbo" to "/lib/firmware/xilinx/spmspm-accel/" and rename it to "spmspm-accel.dtbo"
- copy xclbin file (krnl_main_hw.xclbin) to "/lib/firmware/xilinx/spmspm-accel/" and rename it to "spmspm-accel.bit.bin"


## [In petalinux] Run "spmspm-accel" firmware
- ref:
  - web: https://github.com/Xilinx/dfx-mgr
  - pdf: [run-fw-dfx-mgr.pdf](run-fw-dfx-mgr.pdf)
- `dfx-mgr-client -listPackage`
- `dfx-mgr-client -remove`
- `dfx-mgr-client -listPackage`
- `dfx-mgr-client -load spmspm-accel`
- `dfx-mgr-client -listPackage`


## Use `scp` to send host program (zynq_host_krnl_main) and input data (matrix A and matrix B) to petalinux

## [In petalinux] Run host program
- assume the run directory is "/xxx/yyy/"
- copy xclbin file (krnl_main_hw.xclbin) and host program (zynq_host_krnl_main) to "/xxx/yyy/"
- copy input data (matrix A and matrix B) to "/xxx/yyy/datagen/spmdata/"
- `cd /xxx/yyy/`
- `./zynq_host_krnl_main`
- output data (matrix C):
  - fpga_product_ptr.csv: row pointers
  - fpga_product_idxval.csv: column-value tuples
