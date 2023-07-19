#define DEVICE_ID       0
#define MC_SIZE_MAX     2048
#define AXIS_DOUT_WIDTH 512


#include "experimental/xrt_kernel.h"
#include "experimental/xrt_uuid.h"

#include "util.h"


int main(int argc, char *argv[]) {
    std::string filepath_ma_rptr = "datagen/spmdata/randmat_ptr.csv";
    std::string filepath_ma_cv = "datagen/spmdata/randmat_idxval.csv";
    spm::SparseMatrix ma;
    std::vector<uint8_t> ma_rptr_bin;
    std::vector<uint8_t> ma_cv_bin;
    int ma_cv_last_blk_size;

    std::string filepath_mb = "datagen/spmdata/randmat";
    int mb_hbm_channels = MBL_N_HBM_CHANNELS;
    std::vector<spm::SparseMatrix> mb;
    std::vector<std::vector<uint8_t>> mb_rptr_bin;
    std::vector<std::vector<uint8_t>> mb_cv_bin;

    int mc_hbm_channels = MCS_N_HBM_CHANNELS;
    

    // load matrix A
    spm::LoadSparseMatrixFromCSV(filepath_ma_rptr, filepath_ma_cv, ma);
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
    std::string xclbin_file = "krnl_main_hw_emu.xclbin";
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
    std::vector<xrt::kernel> kernel_matrix_c;
    kernel_matrix_c.resize(mc_hbm_channels);
    for (int i = 0; i < mc_hbm_channels; i++) {
        std::string mc_krnl_name = "matrix_c:{matrix_c_" + std::to_string(i+1) + "}";
        kernel_matrix_c[i] = xrt::kernel(device, xclbin_uuid, mc_krnl_name,
                                         xrt::kernel::cu_access_mode::exclusive);
    }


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
    std::vector<xrtMemoryGroup> bank_grp_mc;
    bank_grp_mc.resize(mc_hbm_channels);
    for (int i = 0; i < mc_hbm_channels; i++) {
        bank_grp_mc[i] = kernel_matrix_c[i].group_id(1);
    }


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
    std::vector<xrt::bo> buffer_mc;
    buffer_mc.resize(mc_hbm_channels);
    for (int i = 0; i < mc_hbm_channels; i++) {
        buffer_mc[i] = xrt::bo(device, MC_SIZE_MAX, xrt::bo::flags::normal, bank_grp_mc[i]);
    }


    // create kernel runner instances
    xrt::run run_main(kernel_krnl_main);
    xrt::run run_ma_rptr(kernel_matrix_a_rptr);
    xrt::run run_ma_cv(kernel_matrix_a_cv);
    // std::vector<xrt::run> run_mb;
    // run_mb.resize(mb_hbm_channels);
    // for (int i = 0; i < mb_hbm_channels; i++) {
    //     run_mb[i] = xrt::run(kernel_matrix_b[i]);
    // }
    std::vector<xrt::run> run_mc;
    run_mc.resize(mc_hbm_channels);
    for (int i = 0; i < mc_hbm_channels; i++) {
        run_mc[i] = xrt::run(kernel_matrix_c[i]);
    }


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


    // set kernel arguments
    run_ma_rptr.set_arg(1, buffer_ma_rptr);
    run_ma_rptr.set_arg(2, ma_rptr_bin.size());
    run_ma_cv.set_arg(2, buffer_ma_cv);
    run_ma_cv.set_arg(3, ma_cv_bin.size());
    run_ma_cv.set_arg(4, ma_cv_last_blk_size);
    // for (int i = 0; i < mb_hbm_channels; i++) {
    //     run_mb[i].set_arg(2, buffer_mb_rptr[i]);
    //     run_mb[i].set_arg(3, buffer_mb_cv[i]);
    // }
    for (int i = 0; i < mc_hbm_channels; i++) {
        run_mc[i].set_arg(1, buffer_mc[i]);
    }


    // kernel execution
    std::cout << "start kernels\n";
    for (int i = 0; i < mc_hbm_channels; i++) {
        run_mc[i].start();
    }
    // for (int i = 0; i < mb_hbm_channels; i++) {
    //     run_mb[i].start();
    // }
    auto run_mb_0 = kernel_matrix_b[0](xrt::autostart{0}, nullptr, nullptr, buffer_mb_rptr[0], buffer_mb_cv[0]);
    auto run_mb_1 = kernel_matrix_b[1](xrt::autostart{0}, nullptr, nullptr, buffer_mb_rptr[1], buffer_mb_cv[1]);
    auto run_mb_2 = kernel_matrix_b[2](xrt::autostart{0}, nullptr, nullptr, buffer_mb_rptr[2], buffer_mb_cv[2]);
    auto run_mb_3 = kernel_matrix_b[3](xrt::autostart{0}, nullptr, nullptr, buffer_mb_rptr[3], buffer_mb_cv[3]);
    run_ma_rptr.start();
    run_ma_cv.start();


    std::cout << "waiting ... ";
    for (int i = 0; i < mc_hbm_channels; i++) {
        run_mc[i].wait();
    }
    std::cout << "done\n";

    run_mb_0.abort();
    run_mb_1.abort();
    run_mb_2.abort();
    run_mb_3.abort();


    // read data from device buffers
    std::cout << "transfer data from device buffers\n";
    std::cout << "---------------------------------\n";
    for (int i = 0; i < mc_hbm_channels; i++) {
        uint8_t *obuf;
        obuf = new uint8_t[MC_SIZE_MAX];
        buffer_mc[i].sync(XCL_BO_SYNC_BO_FROM_DEVICE);
        buffer_mc[i].read(obuf);

        uint8_t row[ROW_WIDTH/8];
        uint8_t col[COL_WIDTH/8];
        uint8_t val[VAL_WIDTH/8];
        uint8_t valid_tail;
        for (int j = 0; j < MC_SIZE_MAX; j++) {
            int k = j % (AXIS_DOUT_WIDTH / 8);
            if (k < (VAL_WIDTH/8)) {
                val[k] = obuf[j];
            } else if (k < ((VAL_WIDTH+COL_WIDTH)/8)) {
                col[k-(VAL_WIDTH/8)] = obuf[j];
            } else if (k < ((VAL_WIDTH+COL_WIDTH+ROW_WIDTH)/8)) {
                row[k-((VAL_WIDTH+COL_WIDTH)/8)] = obuf[j];
            } else if (k == ((VAL_WIDTH+COL_WIDTH+ROW_WIDTH)/8)) {
                valid_tail = obuf[j];
            } else if (k == ((AXIS_DOUT_WIDTH/8)-1)) {
                int row_calc, col_calc, val_calc;
                row_calc = 0;
                for (int q = 0; q < (ROW_WIDTH/8); q++) {
                    row_calc += (row[q] << (q * 8));
                }
                col_calc = 0;
                for (int q = 0; q < (COL_WIDTH/8); q++) {
                    col_calc += (col[q] << (q * 8));
                }
                val_calc = 0;
                for (int q = 0; q < (VAL_WIDTH/8); q++) {
                    val_calc += (val[q] << (q * 8));
                }
                std::cout << "way " << i << ": [" << valid_tail << "] "
                          << row_calc << "," << col_calc << "," << val_calc << "\n";
            }
        }
    }

    exit(EXIT_SUCCESS);
}
