#include <hls_stream.h>
#include <ap_int.h>
#include <ap_axi_sdata.h>


#define _XF_SYNTHESIS_ 1

// AXI stream data width
// ref: https://docs.xilinx.com/r/en-US/ug1399-vitis-hls/Overview-of-Arbitrary-Precision-Integer-Data-Types

#define MT_N_WAYS          4
#define RPTR_WIDTH         32
#define AXIS_MC_RPTR_WIDTH (MT_N_WAYS * RPTR_WIDTH)

#define LAST_RPTR_MSB      (AXIS_MC_RPTR_WIDTH-1)
#define LAST_RPTR_LSB      (AXIS_MC_RPTR_WIDTH-RPTR_WIDTH)

// #define BURST_LENGTH       8
// #define STREAM_COUNT_DEPTH 8
// #define STREAM_BUF_DEPTH   (STREAM_COUNT_DEPTH * BURST_LENGTH)


extern "C" {
    void matrix_c_rptr (hls::stream<ap_axiu<AXIS_MC_RPTR_WIDTH, 0, 0, 0>>& stream_from_accel,
                        ap_uint<AXIS_MC_RPTR_WIDTH> *mem, unsigned long long& n) {
        unsigned long long i = 0;
        bool end_flag = false;

        do {
#pragma HLS PIPELINE II = 1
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


//     typedef struct matrix_c_rptr_data {
//         ap_uint<AXIS_MC_RPTR_WIDTH> data;
//         ap_uint<1> last;
//     } matrix_c_rptr_data_t;

//     void matrix_c_rptr_stream_buf(hls::stream<ap_axiu<AXIS_MC_RPTR_WIDTH, 0, 0, 0>>& stream_from_accel,
//                                   hls::stream<matrix_c_rptr_data_t>& stream_buf,
//                                   hls::stream<unsigned int>& stream_count) {
//         unsigned int count = 0;
//         ap_axiu<AXIS_MC_RPTR_WIDTH, 0, 0, 0> stream_data;
//         ap_uint<1> last = 0;

//         do {
// #pragma HLS PIPELINE
//             stream_data = stream_from_accel.read();
//             last = (stream_data.data.range(LAST_RPTR_MSB, LAST_RPTR_LSB) == 0xFFFFFFFF)? 1 : 0;
//             matrix_c_rptr_data_t data = {stream_data.data, last};
//             stream_buf.write(data);
//             count++;

//             if (count >= BURST_LENGTH || last == 1) {
//                 stream_count.write(count);
//                 count = 0;
//             }
//         } while (last == 0);
//     }

//     void matrix_c_rptr_mem_write(hls::stream<matrix_c_rptr_data_t>& stream_buf,
//                                  hls::stream<unsigned int>& stream_count,
//                                  ap_uint<AXIS_MC_RPTR_WIDTH> *mem,
//                                  unsigned long long& n) {
//         matrix_c_rptr_data_t data;

//         n = 0;

//         do {
//             unsigned int count = stream_count.read();
//             for (unsigned int i = 0; i < count; i++) {
// #pragma HLS PIPELINE
//                 data = stream_buf.read();
//                 mem[i] = data.data;
//             }
//             mem += count;
//             n += count;
//         } while (data.last == 0);
//     }

//     void matrix_c_rptr(hls::stream<ap_axiu<AXIS_MC_RPTR_WIDTH, 0, 0, 0>>& stream_from_accel,
//                        ap_uint<AXIS_MC_RPTR_WIDTH> *mem, unsigned long long& n) {
// #pragma HLS DATAFLOW

//         hls::stream<matrix_c_rptr_data_t, STREAM_BUF_DEPTH> stream_buf;
//         hls::stream<unsigned int, STREAM_COUNT_DEPTH> stream_count;

//         matrix_c_rptr_stream_buf(stream_from_accel, stream_buf, stream_count);
//         matrix_c_rptr_mem_write(stream_buf, stream_count, mem, n);
//     }
}
