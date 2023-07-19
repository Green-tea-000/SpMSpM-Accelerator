#include <hls_stream.h>
#include <ap_int.h>
#include <ap_axi_sdata.h>


#define _XF_SYNTHESIS_ 1

// auto-restarting kernel
// ref 1: https://docs.xilinx.com/r/2022.1-English/ug1393-vitis-application-acceleration/Enabling-Auto-Restart
// ref 2: https://github.com/Xilinx/Vitis_Accel_Examples/tree/master/host_xrt/mailbox_auto_restart_xrt

// AXI stream data width
// ref: https://docs.xilinx.com/r/en-US/ug1399-vitis-hls/Overview-of-Arbitrary-Precision-Integer-Data-Types

#define HBM_DATA_WIDTH 512
#define HBM_ADDR_WIDTH 24


extern "C" {
    void matrix_b (hls::stream<ap_axiu<HBM_DATA_WIDTH, 0, 0, 0>>& stream_to_accel,
                   hls::stream<ap_axiu<HBM_ADDR_WIDTH, 0, 0, 0>>& stream_from_accel,
                   ap_uint<HBM_DATA_WIDTH> *mem_rptr,
                   ap_uint<HBM_DATA_WIDTH> *mem_cv) {
#pragma HLS interface ap_ctrl_chain port=return

        ap_axiu<HBM_ADDR_WIDTH, 0, 0, 0> axis_addr = stream_from_accel.read();
        ap_uint<HBM_ADDR_WIDTH> addr = axis_addr.data;

        ap_uint<HBM_DATA_WIDTH> data;

        if (addr[HBM_ADDR_WIDTH-1] == 0) {
            data = mem_rptr[addr.range(HBM_ADDR_WIDTH-2, 0)];
        } else {
            data = mem_cv[addr.range(HBM_ADDR_WIDTH-2, 0)];
        }

        ap_axiu<HBM_DATA_WIDTH, 0, 0, 0> axis_data;
        axis_data.data = data;
        stream_to_accel.write(axis_data);
    }
}
