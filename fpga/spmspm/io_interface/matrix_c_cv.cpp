#include <hls_stream.h>
#include <ap_int.h>
#include <ap_axi_sdata.h>


#define _XF_SYNTHESIS_ 1

// AXI stream data width
// ref: https://docs.xilinx.com/r/en-US/ug1399-vitis-hls/Overview-of-Arbitrary-Precision-Integer-Data-Types

#define MT_N_WAYS        8
#define COL_WIDTH        32
#define VAL_WIDTH        32
#define CV_WIDTH         (COL_WIDTH + VAL_WIDTH)
#define AXIS_MC_CV_WIDTH (MT_N_WAYS * CV_WIDTH)

#define LAST_COL_MSB     (AXIS_MC_CV_WIDTH-1)
#define LAST_COL_LSB     (AXIS_MC_CV_WIDTH-COL_WIDTH)

extern "C" {
    void matrix_c_cv (hls::stream<ap_axiu<AXIS_MC_CV_WIDTH, 0, 0, 0>>& stream_from_accel,
                      ap_uint<AXIS_MC_CV_WIDTH> *mem, unsigned long long& n) {
        unsigned long long i = 0;
        bool end_flag = false;

        do {
// #pragma HLS PIPELINE II = 1
            ap_axiu<AXIS_MC_CV_WIDTH, 0, 0, 0> axis_data = stream_from_accel.read();
            ap_uint<AXIS_MC_CV_WIDTH> data = axis_data.data;

            mem[i] = data;
            i++;

            if (data.range(LAST_COL_MSB, LAST_COL_LSB) == 0xFFFFFFFF) {
                end_flag = true;
            }
        } while (end_flag == false);

        n = i;
    }
}
