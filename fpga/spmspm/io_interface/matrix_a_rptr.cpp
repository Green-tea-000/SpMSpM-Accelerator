#include <hls_stream.h>
#include <ap_int.h>
#include <ap_axi_sdata.h>


#define _XF_SYNTHESIS_ 1

// AXI stream data width
// ref: https://docs.xilinx.com/r/en-US/ug1399-vitis-hls/Overview-of-Arbitrary-Precision-Integer-Data-Types

#define HBM_DATA_WIDTH 512


extern "C" {
    // data_size in bytes
    void matrix_a_rptr (hls::stream<ap_axiu<HBM_DATA_WIDTH, 0, 0, 0>>& stream_to_accel,
                        ap_uint<HBM_DATA_WIDTH> *mem,
                        int data_size) {
        int n = (data_size * 8) / HBM_DATA_WIDTH;

        for (int i = 0; i < n; i++) {
#pragma HLS PIPELINE II = 1
            ap_uint<HBM_DATA_WIDTH> mem_data;
            ap_axiu<HBM_DATA_WIDTH, 0, 0, 0> axis_data;
            mem_data = mem[i];
            axis_data.data = mem_data;
            stream_to_accel.write(axis_data);
        }
    }
}
