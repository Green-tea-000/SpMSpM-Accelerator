#include <hls_stream.h>
#include <ap_int.h>
#include <ap_axi_sdata.h>


#define _XF_SYNTHESIS_ 1

// AXI stream data width
// ref: https://docs.xilinx.com/r/en-US/ug1399-vitis-hls/Overview-of-Arbitrary-Precision-Integer-Data-Types
// #define PTR_WIDTH 784
#define PTR_WIDTH 1024


extern "C" {
    void strm_dump (hls::stream<ap_axiu<PTR_WIDTH, 0, 0, 0>>& data_input,
                    ap_uint<PTR_WIDTH> *data_output,
                    int byte_size) {
        for (int i = 0; i < (byte_size * 8 / PTR_WIDTH); i++) {
#pragma HLS PIPELINE II = 1
            ap_axiu<PTR_WIDTH, 0, 0, 0> temp = data_input.read();
            ap_uint<PTR_WIDTH> data_in, data_out;
            data_in = temp.data;
            data_out = data_in;
            data_output[i] = data_out;
        }
    }
}
