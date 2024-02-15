# Simulation using Synopsys VCS
1. Generate input data
   - cd datagen
   - make sim_mt
   - ./merge_tree_sim
   - Input data files (iseq_xx.dat) are generated in mtdata/
   - Notes:
     - Number of ways can be adjusted by modifying line 7 in merge_tree_sim.cc
     - Number COO tuples per input sequence can be adjusted be modifying line 36 in merge_tree_sim.cc
       - E.g., n_bundles[i] = 100: 200 COO tuples per input sequence
     - TODO: pass the above parameters through argv
2. Compile
   - Stay at the same directory of this README file
   - Run "make gen_ip" if IPs have not been generated yet
   - make
3. Run
   - Stay at the same directory of this README file
   - make run
   - Output results are stored in oseq_sim.bin

# Alveo board implementation
1. Generate input data
   - cd datagen
   - make alveo_mt
   - ./merge_tree_alveo
   - Input data files (iseq_xx.bin) are generated in mtdata/
   - Notes:
     - Number of ways can be adjusted by modifying line 7 in merge_tree_alveo.cc
     - Number COO tuples per input sequence can be adjusted be modifying line 36 in merge_tree_alveo.cc
       - E.g., n_bundles[i] = 100: 200 COO tuples per input sequence
     - TODO: pass the above parameters through argv
 
2. Hardware emulation mode
   - Compile
       - Stay at the same directory of this README file
       - FPGA:
         - make xclbin TARGET=hw_emu
         - Compilation result: krnl_mt_hw_emu.xclbin
       - Host program (host/host_krnl_mt.cpp):
         - make build_sw
         - Notes:
           - xclbin_file (line 59 in host_krnl_mt.cpp) must be set to "krnl_mt_hw_emu.xclbin"
             - TODO: pass this parameter through argv
           - ISEQ_LEN (line 14 in host_krnl_mt.cpp) is the number of COO tuples per input sequence
           - The number of output COO tuples is OSEQ_LEN * N_WAYS
           - With the current parameters:
             - The size of each COO tuple is 98-bit. This is rounded to 128 bits (16 bytes, ISEQ_DATA_SIZE) to fit the bitwidth of data from HBM (additional verification required).
             - The size of each output (a bundle of N_WAYS=8 COO tuples) is 784-bit. This is rounded to 1024 bits (128 bytes, OSEQ_DATA_SIZE) to fit the bitwidth of data from HBM (additional verification required).
   - Run (at any server with development environment for Alveo U55C installed)
       - Stay at the same directory of this README file
       - source setup_emu.sh -s on -p xilinx_u55c_gen3x16_xdma_3_202210_1
       - ./host_krnl_mt
       - Output results are stored in oseq.bin

3. Hardware mode
   - Compile
       - Stay at the same directory of this README file
       - FPGA:
         - make xclbin TARGET=hw
         - Compilation result: krnl_mt_hw.xclbin
       - Host program (host/host_krnl_mt.cpp):
         - make build_sw
         - Notes:
           - xclbin_file (line 59 in host_krnl_mt.cpp) must be set to "krnl_mt_hw.xclbin"
             - TODO: pass this parameter through argv
           - ISEQ_LEN (line 14 in host_krnl_mt.cpp) is the number of COO tuples per input sequence
           - The number of output COO tuples is OSEQ_LEN * N_WAYS
           - With the current parameters:
             - The size of each COO tuple is 98-bit. This is rounded to 128 bits (16 bytes, ISEQ_DATA_SIZE) to fit the bitwidth of data from HBM (additional verification required).
             - The size of each output (a bundle of N_WAYS=8 COO tuples) is 784-bit. This is rounded to 1024 bits (128 bytes, OSEQ_DATA_SIZE) to fit the bitwidth of data from HBM (additional verification required).
   - Run (at a server containing an Alveo U55C board)
       - Stay at the same directory of this README file
       - source setup_emu.sh -s off -p xilinx_u55c_gen3x16_xdma_3_202210_1
       - ./host_krnl_mt
       - Output results are stored in oseq.bin
