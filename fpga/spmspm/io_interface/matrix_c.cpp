#include <hls_stream.h>
#include <ap_int.h>
#include <ap_axi_sdata.h>


#define _XF_SYNTHESIS_ 1

// AXI stream data width
// ref: https://docs.xilinx.com/r/en-US/ug1399-vitis-hls/Overview-of-Arbitrary-Precision-Integer-Data-Types

#define AXIS_DOUT_WIDTH 512
#define MT_TAIL_BIT     96

extern "C" {
    void matrix_c (hls::stream<ap_axiu<AXIS_DOUT_WIDTH, 0, 0, 0>>& stream_from_accel,
                   ap_uint<AXIS_DOUT_WIDTH> *mem) {
        int i = 0;
        bool end_flag = false;

        do {
#pragma HLS PIPELINE II = 1
            ap_axiu<AXIS_DOUT_WIDTH, 0, 0, 0> axis_data = stream_from_accel.read();
            ap_uint<AXIS_DOUT_WIDTH> data = axis_data.data;

            mem[i] = data;
            i++;

            if (data[MT_TAIL_BIT] == 1) {
                end_flag = true;
            }
        } while (end_flag == false);
    }
}
