#include <hls_stream.h>
#include <ap_int.h>
#include <ap_axi_sdata.h>


#define _XF_SYNTHESIS_ 1

// AXI stream data width
// ref: https://docs.xilinx.com/r/en-US/ug1399-vitis-hls/Overview-of-Arbitrary-Precision-Integer-Data-Types

#define MT_N_WAYS          8
#define RPTR_WIDTH         32
#define AXIS_MC_RPTR_WIDTH (MT_N_WAYS * RPTR_WIDTH)

#define LAST_RPTR_MSB      (AXIS_MC_RPTR_WIDTH-1)
#define LAST_RPTR_LSB      (AXIS_MC_RPTR_WIDTH-RPTR_WIDTH)

extern "C" {
    void matrix_c_rptr (hls::stream<ap_axiu<AXIS_MC_RPTR_WIDTH, 0, 0, 0>>& stream_from_accel,
                        ap_uint<AXIS_MC_RPTR_WIDTH> *mem, unsigned long long& n) {
        unsigned long long i = 0;
        bool end_flag = false;

        do {
// #pragma HLS PIPELINE II = 1
            ap_axiu<AXIS_MC_RPTR_WIDTH, 0, 0, 0> axis_data = stream_from_accel.read();
            ap_uint<AXIS_MC_RPTR_WIDTH> data = axis_data.data;

            mem[i] = data;
            i++;

            if (data.range(LAST_RPTR_MSB, LAST_RPTR_LSB) == 0xFFFFFFFF) {
                end_flag = true;
            }
        } while (end_flag == false);

        n = i;
    }
}
