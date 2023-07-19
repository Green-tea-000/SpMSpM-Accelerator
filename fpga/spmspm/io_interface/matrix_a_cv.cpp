#include <hls_stream.h>
#include <ap_int.h>
#include <ap_axi_sdata.h>


#define _XF_SYNTHESIS_ 1

// AXI stream data width
// ref: https://docs.xilinx.com/r/en-US/ug1399-vitis-hls/Overview-of-Arbitrary-Precision-Integer-Data-Types

#define HBM_DATA_WIDTH    512
#define CV_BLK_INFO_WIDTH 8
#define CV_BLK_SIZE       8


extern "C" {
    // data_size in bytes
    // last_blk_size: number of column-value tuples contained in last data block from HBM
    void matrix_a_cv (hls::stream<ap_axiu<HBM_DATA_WIDTH, 0, 0, 0>>& stream_to_accel_cv,
                      hls::stream<ap_axiu<CV_BLK_INFO_WIDTH, 0, 0, 0>>& stream_to_accel_cv_info,
                      ap_uint<HBM_DATA_WIDTH> *mem,
                      int data_size, int last_blk_size) {
        int n = (data_size * 8) / HBM_DATA_WIDTH;

        for (int i = 0; i < n; i++) {
#pragma HLS PIPELINE II = 1
            ap_uint<HBM_DATA_WIDTH> mem_data;
            ap_uint<CV_BLK_INFO_WIDTH> mem_data_info;
            ap_axiu<HBM_DATA_WIDTH, 0, 0, 0> axis_data;
            ap_axiu<CV_BLK_INFO_WIDTH, 0, 0, 0> axis_data_info;
            mem_data = mem[i];
            mem_data_info[CV_BLK_INFO_WIDTH] = (i == n-1)? 1 : 0;
            mem_data_info.range(CV_BLK_INFO_WIDTH-2, 0) = (i == n-1)? last_blk_size : CV_BLK_SIZE;
            axis_data.data = mem_data;
            axis_data_info.data = mem_data_info;
            stream_to_accel_cv.write(axis_data);
            stream_to_accel_cv_info.write(axis_data_info);
        }
    }
}
