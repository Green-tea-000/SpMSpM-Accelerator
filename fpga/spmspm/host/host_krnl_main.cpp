#define DEVICE_ID        0


#include "experimental/xrt_kernel.h"
#include "experimental/xrt_uuid.h"

#include "util.h"
#include <thread>


int main(int argc, char *argv[]) {
    if (argc != 3) {
        std::cout << "usage: " << argv[0] << " <xclbin file> <benchmark matrix name>\n";
        std::cout << "    benchmark matrices:\n";
        std::cout << "        poisson3Da\n"
                  << "        raefsky1\n"
                  << "        crystk01\n"
                  << "        s3rmt3m3\n"
                  << "        t2dah_a\n"
                  << "        nasa2910\n"
                  << "        bcsstk24\n"
                  << "        cavity26\n"
                  << "        ex9\n"
                  << "        af23560\n";
        exit(EXIT_FAILURE);
    }

    // std::string xclbin_file = "krnl_main_hw.xclbin";

    // std::string filepath_ma_rptr = "datagen/spmdata/randmat_ptr.csv";
    // std::string filepath_ma_cv = "datagen/spmdata/randmat_idxval.csv";
    // std::string filepath_mb = "datagen/spmdata/randmat";

    // std::string filepath_ma_rptr = "datagen/spmdata/af23560_ptr.csv";
    // std::string filepath_ma_cv = "datagen/spmdata/af23560_idxval.csv";
    // std::string filepath_mb = "datagen/spmdata/af23560";

    std::string xclbin_file(argv[1]);

    std::string benchmark_name(argv[2]);
    std::string filepath_ma_rptr = "datagen/spmdata/" + benchmark_name + "_ptr.csv";
    std::string filepath_ma_cv = "datagen/spmdata/" + benchmark_name + "_idxval.csv";
    std::string filepath_mb = "datagen/spmdata/" + benchmark_name;

    spm::SparseMatrix ma;
    uint32_t ma_row_num;
    std::vector<uint8_t> ma_rptr_bin;
    std::vector<uint8_t> ma_cv_bin;
    int ma_cv_last_blk_size;

    int mb_hbm_channels = MBL_N_HBM_CHANNELS;
    std::vector<spm::SparseMatrix> mb;
    std::vector<std::vector<uint8_t>> mb_rptr_bin;
    std::vector<std::vector<uint8_t>> mb_cv_bin;


    // load matrix A
    spm::LoadSparseMatrixFromCSV(filepath_ma_rptr, filepath_ma_cv, ma);
    ma_row_num = ma.pointer_array.size() - 1;
    std::cout << "number of rows of matrix A = " << ma_row_num << "\n";
    spm::ConvertSparseMatrixToBinary(ma, ma_rptr_bin, ma_cv_bin);
    ma_cv_last_blk_size = (ma.value_index_array.size() % CV_BLK_SIZE == 0)?
        CV_BLK_SIZE : (ma.value_index_array.size() % CV_BLK_SIZE);


    // load matrix B
    mb.resize(mb_hbm_channels);
    mb_rptr_bin.resize(mb_hbm_channels);
    mb_cv_bin.resize(mb_hbm_channels);
    for (int i = 0; i < mb_hbm_channels; i++) {
        std::string filepath_mb_rptr = filepath_mb + std::to_string(i) + "_ptr.csv";
        std::string filepath_mb_cv = filepath_mb + std::to_string(i) + "_idxval.csv";
        spm::LoadSparseMatrixFromCSV(filepath_mb_rptr, filepath_mb_cv, mb[i]);
        spm::ConvertSparseMatrixToBinary(mb[i], mb_rptr_bin[i], mb_cv_bin[i]);
    }


    // load xclbin file
    std::cout << "load " << xclbin_file << "\n";
    xrt::device device = xrt::device(DEVICE_ID);
    xrt::uuid xclbin_uuid = device.load_xclbin(xclbin_file);


    // create kernel objects
    std::cout << "create kernels\n";
    xrt::kernel kernel_krnl_main = xrt::kernel(device, xclbin_uuid, "krnl_main",
                                               xrt::kernel::cu_access_mode::exclusive);
    xrt::kernel kernel_matrix_a_rptr = xrt::kernel(device, xclbin_uuid, "matrix_a_rptr",
                                                   xrt::kernel::cu_access_mode::exclusive);
    xrt::kernel kernel_matrix_a_cv = xrt::kernel(device, xclbin_uuid, "matrix_a_cv",
                                                 xrt::kernel::cu_access_mode::exclusive);
    std::vector<xrt::kernel> kernel_matrix_b;
    kernel_matrix_b.resize(mb_hbm_channels);
    for (int i = 0; i < mb_hbm_channels; i++) {
        std::string mb_krnl_name = "matrix_b:{matrix_b_" + std::to_string(i+1) + "}";
        kernel_matrix_b[i] = xrt::kernel(device, xclbin_uuid, mb_krnl_name,
                                         xrt::kernel::cu_access_mode::exclusive);
    }
    xrt::kernel kernel_matrix_c_rptr = xrt::kernel(device, xclbin_uuid, "matrix_c_rptr",
                                                   xrt::kernel::cu_access_mode::exclusive);
    xrt::kernel kernel_matrix_c_cv = xrt::kernel(device, xclbin_uuid, "matrix_c_cv",
                                                 xrt::kernel::cu_access_mode::exclusive);


    // get memory bank groups
    xrtMemoryGroup bank_grp_ma_rptr = kernel_matrix_a_rptr.group_id(1);
    xrtMemoryGroup bank_grp_ma_cv = kernel_matrix_a_cv.group_id(2);
    std::vector<xrtMemoryGroup> bank_grp_mb_rptr;
    std::vector<xrtMemoryGroup> bank_grp_mb_cv;
    bank_grp_mb_rptr.resize(mb_hbm_channels);
    bank_grp_mb_cv.resize(mb_hbm_channels);
    for (int i = 0; i < mb_hbm_channels; i++) {
        bank_grp_mb_rptr[i] = kernel_matrix_b[i].group_id(2);
        bank_grp_mb_cv[i] = kernel_matrix_b[i].group_id(3);
    }
    xrtMemoryGroup bank_grp_mc_rptr = kernel_matrix_c_rptr.group_id(1);
    xrtMemoryGroup bank_grp_mc_cv = kernel_matrix_c_cv.group_id(1);


    // create device buffer objects
    std::cout << "create input and output device buffers\n";
    xrt::bo buffer_ma_rptr;
    xrt::bo buffer_ma_cv;
    buffer_ma_rptr = xrt::bo(device, ma_rptr_bin.size(), xrt::bo::flags::normal, bank_grp_ma_rptr);
    buffer_ma_cv = xrt::bo(device, ma_cv_bin.size(), xrt::bo::flags::normal, bank_grp_ma_cv);
    std::vector<xrt::bo> buffer_mb_rptr;
    std::vector<xrt::bo> buffer_mb_cv;
    buffer_mb_rptr.resize(mb_hbm_channels);
    buffer_mb_cv.resize(mb_hbm_channels);
    for (int i = 0; i < mb_hbm_channels; i++) {
        buffer_mb_rptr[i] = xrt::bo(device, mb_rptr_bin[i].size(), xrt::bo::flags::normal, bank_grp_mb_rptr[i]);
        buffer_mb_cv[i] = xrt::bo(device, mb_cv_bin[i].size(), xrt::bo::flags::normal, bank_grp_mb_cv[i]);
    }
    xrt::bo buffer_mc_rptr = xrt::bo(device, MC_RPTR_SIZE_MAX, xrt::bo::flags::normal, bank_grp_mc_rptr);
    xrt::bo buffer_mc_cv = xrt::bo(device, MC_CV_SIZE_MAX, xrt::bo::flags::normal, bank_grp_mc_cv);


    uint8_t* obuf_rptr = buffer_mc_rptr.map<uint8_t*>();
    uint8_t* obuf_cv = buffer_mc_cv.map<uint8_t*>();


    // write data into device buffers
    std::cout << "transfer data into device buffers\n";
    buffer_ma_rptr.write(ma_rptr_bin.data());
    buffer_ma_rptr.sync(XCL_BO_SYNC_BO_TO_DEVICE);
    buffer_ma_cv.write(ma_cv_bin.data());
    buffer_ma_cv.sync(XCL_BO_SYNC_BO_TO_DEVICE);
    for (int i = 0; i < mb_hbm_channels; i++) {
        buffer_mb_rptr[i].write(mb_rptr_bin[i].data());
        buffer_mb_rptr[i].sync(XCL_BO_SYNC_BO_TO_DEVICE);
        buffer_mb_cv[i].write(mb_cv_bin[i].data());
        buffer_mb_cv[i].sync(XCL_BO_SYNC_BO_TO_DEVICE);
    }


    // create kernel runner instances (matrix A)
    xrt::run run_ma_rptr(kernel_matrix_a_rptr);
    xrt::run run_ma_cv(kernel_matrix_a_cv);

    // create kernel runner instances (matrix C)
    xrt::run run_mc_rptr(kernel_matrix_c_rptr);
    xrt::run run_mc_cv(kernel_matrix_c_cv);

    // create kernel runner instances (main)
    xrt::run run_main(kernel_krnl_main);


    // set kernel arguments (matrix A)
    run_ma_rptr.set_arg(1, buffer_ma_rptr);
    run_ma_rptr.set_arg(2, ma_rptr_bin.size());
    run_ma_cv.set_arg(2, buffer_ma_cv);
    run_ma_cv.set_arg(3, ma_cv_bin.size());
    run_ma_cv.set_arg(4, ma_cv_last_blk_size);

    // set kernel arguments (matrix C)
    run_mc_rptr.set_arg(1, buffer_mc_rptr);
    run_mc_cv.set_arg(1, buffer_mc_cv);

    // set kernel arguments (main)
    run_main.set_arg(0, ma_row_num);


    std::cout << "start kernels\n";


    // create kernel runner instances + set kernel arguments + start kernels (matrix B)
    // [auto-restarting kernels]
    std::vector<xrt::run> run_mb;
    run_mb.resize(mb_hbm_channels);
    for (int i = 0; i < mb_hbm_channels; i++) {
        run_mb[i] = kernel_matrix_b[i](xrt::autostart{0}, nullptr, nullptr, buffer_mb_rptr[i], buffer_mb_cv[i]);
    }


    run_main.start();

    run_mc_rptr.start();
    run_mc_cv.start();

    // for measuring execution time (start timestamp)
    std::chrono::steady_clock::time_point start_timestamp = std::chrono::steady_clock::now();

    run_ma_rptr.start();
    run_ma_cv.start();

    run_mc_rptr.wait();
    run_mc_cv.wait();

    // for measuring execution time (end timestamp)
    std::chrono::steady_clock::time_point end_timestamp = std::chrono::steady_clock::now();


    std::cout << "[done]\n";
    std::cout << "============================================================\n";
    std::chrono::nanoseconds exe_time;
    exe_time = std::chrono::duration_cast<std::chrono::nanoseconds>(end_timestamp - start_timestamp);
    std::cout << "execution time = " << (exe_time.count() / 1000000000.0) << " seconds\n";
    std::cout << "============================================================\n";


    uint64_t mc_rptr_blk_num = kernel_matrix_c_rptr.read_register(kernel_matrix_c_rptr.offset(2));
    uint64_t mc_cv_blk_num = kernel_matrix_c_cv.read_register(kernel_matrix_c_cv.offset(2));

    uint64_t mc_rptr_bytes = mc_rptr_blk_num * (AXIS_MC_RPTR_WIDTH / 8);
    uint64_t mc_cv_bytes = mc_cv_blk_num * (AXIS_MC_CV_WIDTH / 8);


    uint64_t exe_cycles_lsb = kernel_krnl_main.read_register(kernel_krnl_main.offset(1));
    uint64_t exe_cycles_msb = kernel_krnl_main.read_register(kernel_krnl_main.offset(2));
    uint64_t exe_cycles = (exe_cycles_msb << 32) + exe_cycles_lsb;

    std::cout << "number of clock cycles = " << exe_cycles << "\n";
    std::cout << "============================================================\n";


    // read output data from device buffers
    std::cout << "transfer data from device buffers\n";
    std::cout << "number of row pointers (incl tails) of matrix C = "
              << (mc_rptr_blk_num * MT_N_WAYS) << "\n";
    std::cout << "number of colum-value tuples (incl tails) of matrix C = "
              << (mc_cv_blk_num * MT_N_WAYS) << "\n";
    buffer_mc_rptr.sync(XCL_BO_SYNC_BO_FROM_DEVICE, (size_t) mc_rptr_bytes, 0);
    buffer_mc_cv.sync(XCL_BO_SYNC_BO_FROM_DEVICE, (size_t) mc_cv_bytes, 0);


    // write output data to files

    std::string rptr_file_name = "fpga_product_ptr.csv";
    std::string cv_file_name = "fpga_product_idxval.csv";
    std::ofstream rptr_file;
    std::ofstream cv_file;

    rptr_file.open(rptr_file_name, std::ios::out | std::ios::trunc);
    cv_file.open(cv_file_name, std::ios::out | std::ios::trunc);

    if (!rptr_file.is_open() || !cv_file.is_open()) {
        std::cout << "file open error\n";
        exit(EXIT_FAILURE);
    }

    for (uint64_t i = 0; i < mc_rptr_bytes; i++) {
        int j = i % (RPTR_WIDTH / 8);

        if (j == (RPTR_WIDTH / 8) - 1) {
            int rp_si = i - j;

            uint32_t rp = 0;
            std::memcpy(&rp, &obuf_rptr[rp_si], RPTR_WIDTH/8);
            
            rptr_file << rp << "\n";
        }
    }

    for (uint64_t i = 0; i < mc_cv_bytes; i++) {
        int j = i % (CV_WIDTH / 8);

        if (j == (CV_WIDTH / 8) - 1) {
            int v_si = i - j;
            int c_si = v_si + (VAL_WIDTH / 8);

            // value
            float v = 0;
            std::memcpy(&v, &obuf_cv[v_si], VAL_WIDTH/8);
            
            // column index
            uint32_t c = 0;
            std::memcpy(&c, &obuf_cv[c_si], COL_WIDTH/8);

            cv_file << c << ",";
            cv_file << std::scientific << std::setprecision(FP_PRECISION)
                    << v << "\n";
        }
    }

    rptr_file.close();
    cv_file.close();

    exit(EXIT_SUCCESS);
}
