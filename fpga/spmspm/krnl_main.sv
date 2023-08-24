module KrnlMain
  #(
    ////// HBM controller
    // data width of each HBM channel
    parameter HBM_DATA_WIDTH            = 512,
    // e.g., Alveo U55C: size of each HBM channel = 512MB (2^29B)
    //                   512-bit = 2^6B data width
    //                   => address width = 29 - 6 = 23
    //                   => HBM_ADDR_WIDTH = 1 + 23 = 24
    // HBM_ADDR_WIDTH must be a multiple of 8 (AXI stream data width)
    // addr[HBM_ADDR_WIDTH-1] = 0 => access row pointers
    //                          1 => access column-value tuples
    // addr[HBM_ADDR_WIDTH-2 : 0]: address
    parameter HBM_ADDR_WIDTH            = 24,
    ////// matrix data format
    parameter RPTR_WIDTH                = 32,
    parameter ROW_WIDTH                 = 32,
    parameter COL_WIDTH                 = 32,
    parameter VAL_WIDTH                 = 32,
    parameter CV_WIDTH                  = COL_WIDTH + VAL_WIDTH, // CV: column-value tuple
    parameter VAL_LSB                   = 0,
    parameter COL_LSB                   = VAL_WIDTH,
    ////// matrix A loader
    // CV_BLK_INFO_WIDTH must be larger (>) than $clog2(MT_N_WAYS+1)
    //   - [CV_BLK_INFO_WIDTH-1]     => last data block from HBM?
    //   - [CV_BLK_INFO_WIDTH-2 : 0] => number of CV tuples contained in data block from HBM
    //                                  (only used for the last data block)
    parameter CV_BLK_INFO_WIDTH         = 8,
    ////// matrix B loader
    // number of HBM channels
    parameter MBL_N_HBM_CHANNELS        = 4,
    // - matrix B
    //   - maximum number of nonzeros (nnz)
    //   - maximum number of nonzeros (nnz) in a row
    //   - maximum number of rows
    // - burst length max
    // - # of (column, value) tuples (CV tuples) stored in each HBM data block
    // - if the CV tuples of a row is stored in multiple HBM data blocks,
    //   then it may be necessary to send multiple requests to the matrix loader;
    //   to support this, two signals are added:
    //     - # of HBM data blocks: to determine whether more requests are required;
    //     - offset: to determine the starting HBM data block of a request
    parameter NNZ_MAX                   = 500000,
    parameter ROW_NNZ_MAX               = 180,
    parameter ROW_NUM_MAX               = 24000, // must be <= 2**ROW_WIDTH
    parameter BURST_WIDTH               = 5, // burst length max = 2**(BURST_WIDTH-1)
    parameter CV_BLK_SIZE               = HBM_DATA_WIDTH / CV_WIDTH,
    parameter int CV_BLK_IDX_WIDTH      = $clog2(CV_BLK_SIZE),
    parameter CV_BLK_NUM_MAX            = (ROW_NNZ_MAX+CV_BLK_SIZE-1)/CV_BLK_SIZE + 1,
    parameter int CV_BLK_NUM_WIDTH      = $clog2(CV_BLK_NUM_MAX + 1),
    parameter int CV_BLK_OFFSET_WIDTH   = $clog2(CV_BLK_NUM_MAX),
    parameter int CV_BLK_BASE_WIDTH     = $clog2((NNZ_MAX+CV_BLK_SIZE-1)/CV_BLK_SIZE),
    parameter RPTR_BLK_SIZE             = HBM_DATA_WIDTH / RPTR_WIDTH,
    parameter int RPTR_BLK_IDX_WIDTH    = $clog2(RPTR_BLK_SIZE),
    // row pointer cache
    parameter int RPTR_CACHE_ADDR_WIDTH = $clog2(ROW_NUM_MAX + 1),
    parameter RPTR_CACHE_INDEX_WIDTH    = 6,
    parameter RPTR_CACHE_TAG_WIDTH      = RPTR_CACHE_ADDR_WIDTH-RPTR_CACHE_INDEX_WIDTH-RPTR_BLK_IDX_WIDTH,
    parameter RPTR_CACHE_N_WAYS         = 2,
    // column-value cache
    parameter int CV_CACHE_ADDR_WIDTH   = $clog2(NNZ_MAX),
    parameter CV_CACHE_INDEX_WIDTH      = 10,
    parameter CV_CACHE_TAG_WIDTH        = CV_CACHE_ADDR_WIDTH-CV_CACHE_INDEX_WIDTH-CV_BLK_IDX_WIDTH,
    parameter CV_CACHE_N_WAYS           = 2,
    ////// PMCUs
    // FIFOs storing nonzeros from matrix A loader
    //   - length = 2^MA_FIFO_ADDR_WIDTH
    //   - let n be the maximum number of nonzeros in a row of matrix A
    //   - MA_FIFO_ADDR_WIDTH should be set so that the following condition is satisfied:
    //     (LWMT_N_WAYS + 2^MA_FIFO_ADDR_WIDTH) * MT_N_WAYS > n
    //   - ref: https://artic-hq.slack.com/archives/C01SGD9B3B3/p1692846401196419
    parameter MA_FIFO_ADDR_WIDTH        = 6,
    // lightweight merge tree (LWMT): LWMT_N_WAYS must be a power of 2
    parameter LWMT_N_WAYS               = 4,
    parameter LWMT_IFIFO_ADDR_WIDTH     = 3,
    parameter LWMT_OFIFO_ADDR_WIDTH     = 10,
    ////// high-performance merge tree (MT)
    // each merge tree way is equipped with
    // 2 input merge FIFOs of length MT_MERGE_FIFO_LEN
    // credit value returned each cycle:
    //   - two merge FIFOs are dequeued    => 2
    //   - only one merge FIFO is dequeued => 1
    //   - otherwise                       => 0
    parameter MT_DATA_WIDTH             = VAL_WIDTH + COL_WIDTH + ROW_WIDTH + 2,
    parameter MT_VAL_LSB                = 0,
    parameter MT_COL_LSB                = VAL_WIDTH,
    parameter MT_ROW_LSB                = VAL_WIDTH + COL_WIDTH,
    parameter MT_TAIL_BIT               = VAL_WIDTH + COL_WIDTH + ROW_WIDTH,
    parameter MT_VALID_BIT              = VAL_WIDTH + COL_WIDTH + ROW_WIDTH + 1,
    parameter MT_CAS_PIPELINED          = "no",
    parameter MT_N_WAYS                 = 8,
    parameter MT_MERGE_FIFO_LEN         = 8,
    parameter int MT_I_CREDIT_WIDTH     = $clog2(MT_N_WAYS + 1),
    parameter int MT_O_CREDIT_WIDTH     = $clog2(2 + 1),
    parameter MT_CREDIT_COUNTER_MAX     = MT_N_WAYS * MT_MERGE_FIFO_LEN,
    ////// post-processing unit
    parameter POSTP_VALUE_WIDTH                   = VAL_WIDTH,
    parameter POSTP_ROW_WIDTH                     = ROW_WIDTH,
    parameter POSTP_COL_WIDTH                     = COL_WIDTH,
    parameter POSTP_ISTAIL_WIDTH                  = 1,
    parameter POSTP_ISVALID_WIDTH                 = 1,
    parameter POSTP_STDATA_WIDTH                  = MT_DATA_WIDTH,
    //
    parameter POSTP_MERGE_WAYS                    = MT_N_WAYS,
    parameter POSTP_FINAL_ELEM_WIDTH              = RPTR_WIDTH,
    parameter int POSTP_VALID_DATA_CNT_WIDTH      = $clog2(MT_N_WAYS + 1),
    //
    parameter POSTP_AL_FIFO_DEPTH                 = 64,
    parameter int POSTP_AL_FIFO_CREDIT_WIDTH      = $clog2(MT_N_WAYS * POSTP_AL_FIFO_DEPTH + 1),
    parameter POSTP_AL_N_LAYERS                   = 1,
    //
    parameter POSTP_COO_FIFO_DEPTH                = MT_MERGE_FIFO_LEN * 1,
    parameter POSTP_COO_DATA_WIDTH                = MT_DATA_WIDTH,
    parameter int POSTP_COO_FIFO_CREDIT_WIDTH     = $clog2(MT_N_WAYS * POSTP_COO_FIFO_DEPTH + 1),
    //
    parameter POSTP_PIPE_LINE_STAGES              = 4, // gen_ip fp adder0 latency
    parameter POSTP_PIPE_LINE_STAGES2             = 4, // gen_ip fp adder1 latency
    parameter POSTP_CAF_FIFO_DEPTH                = 64,
    parameter int POSTP_CAF_CREDIT_WIDTH          = $clog2(MT_N_WAYS * POSTP_CAF_FIFO_DEPTH + 1),
    //
    parameter POSTP_VALUE_INDEX_FIFO_DEPTH        = 8,
    parameter int POSTP_OMI_FIFO_CREDIT_WIDTH     = $clog2(MT_N_WAYS * POSTP_VALUE_INDEX_FIFO_DEPTH + 1),
    //
    parameter POSTP_POINTER_FIFO_DEPTH            = 32,
    parameter int POSTP_OMP_FIFO_CREDIT_WIDTH     = $clog2(MT_N_WAYS * POSTP_POINTER_FIFO_DEPTH + 1),
    //
    parameter POSTP_DRLI_DEPTH                    = 8,
    parameter int POSTP_DRL_IN_FIFO_CREDIT_WIDTH  = $clog2(POSTP_DRLI_DEPTH + 1),
    parameter POSTP_DRLO_DEPTH                    = 8,
    parameter int POSTP_DRL_OUT_FIFO_CREDIT_WIDTH = $clog2(MT_N_WAYS * POSTP_DRLO_DEPTH + 1),
    ////// for measuring number of execution cycles
    parameter CYCLE_WIDTH      = 64,
    parameter CYCLE_HALF_WIDTH = CYCLE_WIDTH / 2,
    ////// AXI stream
    parameter AXIS_MAL_RPTR_WIDTH       = HBM_DATA_WIDTH,
    parameter AXIS_MAL_CV_WIDTH         = HBM_DATA_WIDTH,
    parameter AXIS_MAL_CV_INFO_WIDTH    = CV_BLK_INFO_WIDTH,
    parameter AXIS_MBL_ADDR_WIDTH       = HBM_ADDR_WIDTH,
    parameter AXIS_MBL_DATA_WIDTH       = HBM_DATA_WIDTH,
    parameter AXIS_MC_RPTR_WIDTH        = MT_N_WAYS * RPTR_WIDTH,
    parameter AXIS_MC_CV_WIDTH          = MT_N_WAYS * CV_WIDTH,
    ///// AXI lite
    parameter AXIL_ADDR_WIDTH           = 12,
    // only AXIL_DATA_WIDTH=32 is supported
    parameter AXIL_DATA_WIDTH           = 32,
    // each write strobe signal corresponds to
    // one byte of the write data bus
    // WSTRB[i] = 1 => WDATA[8*i +: 8] contains
    // valid information to be updated in memory
    parameter AXIL_WSTRB_WIDTH          = AXIL_DATA_WIDTH / 8,
    // write/read response code
    //   2'b00 (OKAY): normal access success
    //   2'b01 (EXOKAY): exclusive access okay
    //   2'b10 (SLVERR): slave error
    //   2'b11 (DECERR): decode error
    parameter AXIL_RESP_WIDTH           = 2)
    (
     // clock, reset (active-low)
     input  wire                                ap_clk,
     input  wire                                ap_rst_n,
     // AXI stream (slave) interface axis_mal_rptr (row pointers of matrix A from HBM)
     input  wire                                axis_mal_rptr_tvalid,
     output wire                                axis_mal_rptr_tready,
     input  wire [AXIS_MAL_RPTR_WIDTH-1 : 0]    axis_mal_rptr_tdata,
     // AXI stream (slave) interface axis_mal_cv (cv tuples of matrix A from HBM)
     input  wire                                axis_mal_cv_tvalid,
     output wire                                axis_mal_cv_tready,
     input  wire [AXIS_MAL_CV_WIDTH-1 : 0]      axis_mal_cv_tdata,
     // AXI stream (slave) interface axis_mal_cv_info (info of blocks of cv tuples of matrix A from HBM)
     input  wire                                axis_mal_cv_info_tvalid,
     output wire                                axis_mal_cv_info_tready,
     input  wire [AXIS_MAL_CV_INFO_WIDTH-1 : 0] axis_mal_cv_info_tdata,
     // AXI stream (master) interface axis_mbl_addr0 (address for loading cv tuples of matrix B from HBM)
     output wire                                axis_mbl_addr0_tvalid,
     input  wire                                axis_mbl_addr0_tready,
     output wire [AXIS_MBL_ADDR_WIDTH-1 : 0]    axis_mbl_addr0_tdata,
     // AXI stream (master) interface axis_mbl_addr1 (address for loading cv tuples of matrix B from HBM)
     output wire                                axis_mbl_addr1_tvalid,
     input  wire                                axis_mbl_addr1_tready,
     output wire [AXIS_MBL_ADDR_WIDTH-1 : 0]    axis_mbl_addr1_tdata,
     // AXI stream (master) interface axis_mbl_addr2 (address for loading cv tuples of matrix B from HBM)
     output wire                                axis_mbl_addr2_tvalid,
     input  wire                                axis_mbl_addr2_tready,
     output wire [AXIS_MBL_ADDR_WIDTH-1 : 0]    axis_mbl_addr2_tdata,
     // AXI stream (master) interface axis_mbl_addr3 (address for loading cv tuples of matrix B from HBM)
     output wire                                axis_mbl_addr3_tvalid,
     input  wire                                axis_mbl_addr3_tready,
     output wire [AXIS_MBL_ADDR_WIDTH-1 : 0]    axis_mbl_addr3_tdata,
     // // AXI stream (master) interface axis_mbl_addr4 (address for loading cv tuples of matrix B from HBM)
     // output wire                                axis_mbl_addr4_tvalid,
     // input  wire                                axis_mbl_addr4_tready,
     // output wire [AXIS_MBL_ADDR_WIDTH-1 : 0]    axis_mbl_addr4_tdata,
     // // AXI stream (master) interface axis_mbl_addr5 (address for loading cv tuples of matrix B from HBM)
     // output wire                                axis_mbl_addr5_tvalid,
     // input  wire                                axis_mbl_addr5_tready,
     // output wire [AXIS_MBL_ADDR_WIDTH-1 : 0]    axis_mbl_addr5_tdata,
     // // AXI stream (master) interface axis_mbl_addr6 (address for loading cv tuples of matrix B from HBM)
     // output wire                                axis_mbl_addr6_tvalid,
     // input  wire                                axis_mbl_addr6_tready,
     // output wire [AXIS_MBL_ADDR_WIDTH-1 : 0]    axis_mbl_addr6_tdata,
     // // AXI stream (master) interface axis_mbl_addr7 (address for loading cv tuples of matrix B from HBM)
     // output wire                                axis_mbl_addr7_tvalid,
     // input  wire                                axis_mbl_addr7_tready,
     // output wire [AXIS_MBL_ADDR_WIDTH-1 : 0]    axis_mbl_addr7_tdata,
     // // AXI stream (master) interface axis_mbl_addr8 (address for loading cv tuples of matrix B from HBM)
     // output wire                                axis_mbl_addr8_tvalid,
     // input  wire                                axis_mbl_addr8_tready,
     // output wire [AXIS_MBL_ADDR_WIDTH-1 : 0]    axis_mbl_addr8_tdata,
     // // AXI stream (master) interface axis_mbl_addr9 (address for loading cv tuples of matrix B from HBM)
     // output wire                                axis_mbl_addr9_tvalid,
     // input  wire                                axis_mbl_addr9_tready,
     // output wire [AXIS_MBL_ADDR_WIDTH-1 : 0]    axis_mbl_addr9_tdata,
     // // AXI stream (master) interface axis_mbl_addr10 (address for loading cv tuples of matrix B from HBM)
     // output wire                                axis_mbl_addr10_tvalid,
     // input  wire                                axis_mbl_addr10_tready,
     // output wire [AXIS_MBL_ADDR_WIDTH-1 : 0]    axis_mbl_addr10_tdata,
     // // AXI stream (master) interface axis_mbl_addr11 (address for loading cv tuples of matrix B from HBM)
     // output wire                                axis_mbl_addr11_tvalid,
     // input  wire                                axis_mbl_addr11_tready,
     // output wire [AXIS_MBL_ADDR_WIDTH-1 : 0]    axis_mbl_addr11_tdata,
     // // AXI stream (master) interface axis_mbl_addr12 (address for loading cv tuples of matrix B from HBM)
     // output wire                                axis_mbl_addr12_tvalid,
     // input  wire                                axis_mbl_addr12_tready,
     // output wire [AXIS_MBL_ADDR_WIDTH-1 : 0]    axis_mbl_addr12_tdata,
     // // AXI stream (master) interface axis_mbl_addr13 (address for loading cv tuples of matrix B from HBM)
     // output wire                                axis_mbl_addr13_tvalid,
     // input  wire                                axis_mbl_addr13_tready,
     // output wire [AXIS_MBL_ADDR_WIDTH-1 : 0]    axis_mbl_addr13_tdata,
     // // AXI stream (master) interface axis_mbl_addr14 (address for loading cv tuples of matrix B from HBM)
     // output wire                                axis_mbl_addr14_tvalid,
     // input  wire                                axis_mbl_addr14_tready,
     // output wire [AXIS_MBL_ADDR_WIDTH-1 : 0]    axis_mbl_addr14_tdata,
     // // AXI stream (master) interface axis_mbl_addr15 (address for loading cv tuples of matrix B from HBM)
     // output wire                                axis_mbl_addr15_tvalid,
     // input  wire                                axis_mbl_addr15_tready,
     // output wire [AXIS_MBL_ADDR_WIDTH-1 : 0]    axis_mbl_addr15_tdata,
     // AXI stream (slave) interface axis_mbl_data0 (cv tuples of matrix B from HBM)
     input  wire                                axis_mbl_data0_tvalid,
     output wire                                axis_mbl_data0_tready,
     input  wire [AXIS_MBL_DATA_WIDTH-1 : 0]    axis_mbl_data0_tdata,
     // AXI stream (slave) interface axis_mbl_data1 (cv tuples of matrix B from HBM)
     input  wire                                axis_mbl_data1_tvalid,
     output wire                                axis_mbl_data1_tready,
     input  wire [AXIS_MBL_DATA_WIDTH-1 : 0]    axis_mbl_data1_tdata,
     // AXI stream (slave) interface axis_mbl_data2 (cv tuples of matrix B from HBM)
     input  wire                                axis_mbl_data2_tvalid,
     output wire                                axis_mbl_data2_tready,
     input  wire [AXIS_MBL_DATA_WIDTH-1 : 0]    axis_mbl_data2_tdata,
     // AXI stream (slave) interface axis_mbl_data3 (cv tuples of matrix B from HBM)
     input  wire                                axis_mbl_data3_tvalid,
     output wire                                axis_mbl_data3_tready,
     input  wire [AXIS_MBL_DATA_WIDTH-1 : 0]    axis_mbl_data3_tdata,
     // // AXI stream (slave) interface axis_mbl_data4 (cv tuples of matrix B from HBM)
     // input  wire                                axis_mbl_data4_tvalid,
     // output wire                                axis_mbl_data4_tready,
     // input  wire [AXIS_MBL_DATA_WIDTH-1 : 0]    axis_mbl_data4_tdata,
     // // AXI stream (slave) interface axis_mbl_data5 (cv tuples of matrix B from HBM)
     // input  wire                                axis_mbl_data5_tvalid,
     // output wire                                axis_mbl_data5_tready,
     // input  wire [AXIS_MBL_DATA_WIDTH-1 : 0]    axis_mbl_data5_tdata,
     // // AXI stream (slave) interface axis_mbl_data6 (cv tuples of matrix B from HBM)
     // input  wire                                axis_mbl_data6_tvalid,
     // output wire                                axis_mbl_data6_tready,
     // input  wire [AXIS_MBL_DATA_WIDTH-1 : 0]    axis_mbl_data6_tdata,
     // // AXI stream (slave) interface axis_mbl_data7 (cv tuples of matrix B from HBM)
     // input  wire                                axis_mbl_data7_tvalid,
     // output wire                                axis_mbl_data7_tready,
     // input  wire [AXIS_MBL_DATA_WIDTH-1 : 0]    axis_mbl_data7_tdata,
     // // AXI stream (slave) interface axis_mbl_data8 (cv tuples of matrix B from HBM)
     // input  wire                                axis_mbl_data8_tvalid,
     // output wire                                axis_mbl_data8_tready,
     // input  wire [AXIS_MBL_DATA_WIDTH-1 : 0]    axis_mbl_data8_tdata,
     // // AXI stream (slave) interface axis_mbl_data9 (cv tuples of matrix B from HBM)
     // input  wire                                axis_mbl_data9_tvalid,
     // output wire                                axis_mbl_data9_tready,
     // input  wire [AXIS_MBL_DATA_WIDTH-1 : 0]    axis_mbl_data9_tdata,
     // // AXI stream (slave) interface axis_mbl_data10 (cv tuples of matrix B from HBM)
     // input  wire                                axis_mbl_data10_tvalid,
     // output wire                                axis_mbl_data10_tready,
     // input  wire [AXIS_MBL_DATA_WIDTH-1 : 0]    axis_mbl_data10_tdata,
     // // AXI stream (slave) interface axis_mbl_data11 (cv tuples of matrix B from HBM)
     // input  wire                                axis_mbl_data11_tvalid,
     // output wire                                axis_mbl_data11_tready,
     // input  wire [AXIS_MBL_DATA_WIDTH-1 : 0]    axis_mbl_data11_tdata,
     // // AXI stream (slave) interface axis_mbl_data12 (cv tuples of matrix B from HBM)
     // input  wire                                axis_mbl_data12_tvalid,
     // output wire                                axis_mbl_data12_tready,
     // input  wire [AXIS_MBL_DATA_WIDTH-1 : 0]    axis_mbl_data12_tdata,
     // // AXI stream (slave) interface axis_mbl_data13 (cv tuples of matrix B from HBM)
     // input  wire                                axis_mbl_data13_tvalid,
     // output wire                                axis_mbl_data13_tready,
     // input  wire [AXIS_MBL_DATA_WIDTH-1 : 0]    axis_mbl_data13_tdata,
     // // AXI stream (slave) interface axis_mbl_data14 (cv tuples of matrix B from HBM)
     // input  wire                                axis_mbl_data14_tvalid,
     // output wire                                axis_mbl_data14_tready,
     // input  wire [AXIS_MBL_DATA_WIDTH-1 : 0]    axis_mbl_data14_tdata,
     // // AXI stream (slave) interface axis_mbl_data15 (cv tuples of matrix B from HBM)
     // input  wire                                axis_mbl_data15_tvalid,
     // output wire                                axis_mbl_data15_tready,
     // input  wire [AXIS_MBL_DATA_WIDTH-1 : 0]    axis_mbl_data15_tdata,
     // AXI stream (master) interface axis_mc_rptr (row pointers of matrix C to HBM)
     output wire                                axis_mc_rptr_tvalid,
     input  wire                                axis_mc_rptr_tready,
     output wire [AXIS_MC_RPTR_WIDTH-1 : 0]     axis_mc_rptr_tdata,
     // AXI stream (master) interface axis_mc_rptr (cv tuples of matrix C to HBM)
     output wire                                axis_mc_cv_tvalid,
     input  wire                                axis_mc_cv_tready,
     output wire [AXIS_MC_CV_WIDTH-1 : 0]       axis_mc_cv_tdata,
     // AXI lite (slave) interface
     input  wire                                axil_slv_awvalid,
     output wire                                axil_slv_awready,
     input  wire [AXIL_ADDR_WIDTH-1 : 0]        axil_slv_awaddr,
     input  wire                                axil_slv_wvalid,
     output wire                                axil_slv_wready,
     input  wire [AXIL_DATA_WIDTH-1 : 0]        axil_slv_wdata,
     input  wire [AXIL_WSTRB_WIDTH-1 : 0]       axil_slv_wstrb,
     input  wire                                axil_slv_arvalid,
     output wire                                axil_slv_arready,
     input  wire [AXIL_ADDR_WIDTH-1 : 0]        axil_slv_araddr,
     output wire                                axil_slv_rvalid,
     input  wire                                axil_slv_rready,
     output wire [AXIL_DATA_WIDTH-1 : 0]        axil_slv_rdata,
     output wire [AXIL_RESP_WIDTH-1 : 0]        axil_slv_rresp,
     output wire                                axil_slv_bvalid,
     input  wire                                axil_slv_bready,
     output wire [AXIL_RESP_WIDTH-1 : 0]        axil_slv_bresp);


    ////// AXI stream/lite internal connection signals

    wire                                int_axis_mal_rptr_tvalid;
    wire                                int_axis_mal_rptr_tready;
    wire [AXIS_MAL_RPTR_WIDTH-1 : 0]    int_axis_mal_rptr_tdata;

    wire                                int_axis_mal_cv_tvalid;
    wire                                int_axis_mal_cv_tready;
    wire [AXIS_MAL_CV_WIDTH-1 : 0]      int_axis_mal_cv_tdata;

    wire                                int_axis_mal_cv_info_tvalid;
    wire                                int_axis_mal_cv_info_tready;
    wire [AXIS_MAL_CV_INFO_WIDTH-1 : 0] int_axis_mal_cv_info_tdata;

    wire                                int_axis_mbl_addr0_tvalid;
    wire                                int_axis_mbl_addr0_tready;
    wire [AXIS_MBL_ADDR_WIDTH-1 : 0]    int_axis_mbl_addr0_tdata;

    wire                                int_axis_mbl_addr1_tvalid;
    wire                                int_axis_mbl_addr1_tready;
    wire [AXIS_MBL_ADDR_WIDTH-1 : 0]    int_axis_mbl_addr1_tdata;

    wire                                int_axis_mbl_addr2_tvalid;
    wire                                int_axis_mbl_addr2_tready;
    wire [AXIS_MBL_ADDR_WIDTH-1 : 0]    int_axis_mbl_addr2_tdata;

    wire                                int_axis_mbl_addr3_tvalid;
    wire                                int_axis_mbl_addr3_tready;
    wire [AXIS_MBL_ADDR_WIDTH-1 : 0]    int_axis_mbl_addr3_tdata;

    // wire                                int_axis_mbl_addr4_tvalid;
    // wire                                int_axis_mbl_addr4_tready;
    // wire [AXIS_MBL_ADDR_WIDTH-1 : 0]    int_axis_mbl_addr4_tdata;

    // wire                                int_axis_mbl_addr5_tvalid;
    // wire                                int_axis_mbl_addr5_tready;
    // wire [AXIS_MBL_ADDR_WIDTH-1 : 0]    int_axis_mbl_addr5_tdata;

    // wire                                int_axis_mbl_addr6_tvalid;
    // wire                                int_axis_mbl_addr6_tready;
    // wire [AXIS_MBL_ADDR_WIDTH-1 : 0]    int_axis_mbl_addr6_tdata;

    // wire                                int_axis_mbl_addr7_tvalid;
    // wire                                int_axis_mbl_addr7_tready;
    // wire [AXIS_MBL_ADDR_WIDTH-1 : 0]    int_axis_mbl_addr7_tdata;

    // wire                                int_axis_mbl_addr8_tvalid;
    // wire                                int_axis_mbl_addr8_tready;
    // wire [AXIS_MBL_ADDR_WIDTH-1 : 0]    int_axis_mbl_addr8_tdata;

    // wire                                int_axis_mbl_addr9_tvalid;
    // wire                                int_axis_mbl_addr9_tready;
    // wire [AXIS_MBL_ADDR_WIDTH-1 : 0]    int_axis_mbl_addr9_tdata;

    // wire                                int_axis_mbl_addr10_tvalid;
    // wire                                int_axis_mbl_addr10_tready;
    // wire [AXIS_MBL_ADDR_WIDTH-1 : 0]    int_axis_mbl_addr10_tdata;

    // wire                                int_axis_mbl_addr11_tvalid;
    // wire                                int_axis_mbl_addr11_tready;
    // wire [AXIS_MBL_ADDR_WIDTH-1 : 0]    int_axis_mbl_addr11_tdata;

    // wire                                int_axis_mbl_addr12_tvalid;
    // wire                                int_axis_mbl_addr12_tready;
    // wire [AXIS_MBL_ADDR_WIDTH-1 : 0]    int_axis_mbl_addr12_tdata;

    // wire                                int_axis_mbl_addr13_tvalid;
    // wire                                int_axis_mbl_addr13_tready;
    // wire [AXIS_MBL_ADDR_WIDTH-1 : 0]    int_axis_mbl_addr13_tdata;

    // wire                                int_axis_mbl_addr14_tvalid;
    // wire                                int_axis_mbl_addr14_tready;
    // wire [AXIS_MBL_ADDR_WIDTH-1 : 0]    int_axis_mbl_addr14_tdata;

    // wire                                int_axis_mbl_addr15_tvalid;
    // wire                                int_axis_mbl_addr15_tready;
    // wire [AXIS_MBL_ADDR_WIDTH-1 : 0]    int_axis_mbl_addr15_tdata;

    wire                                int_axis_mbl_data0_tvalid;
    wire                                int_axis_mbl_data0_tready;
    wire [AXIS_MBL_DATA_WIDTH-1 : 0]    int_axis_mbl_data0_tdata;

    wire                                int_axis_mbl_data1_tvalid;
    wire                                int_axis_mbl_data1_tready;
    wire [AXIS_MBL_DATA_WIDTH-1 : 0]    int_axis_mbl_data1_tdata;

    wire                                int_axis_mbl_data2_tvalid;
    wire                                int_axis_mbl_data2_tready;
    wire [AXIS_MBL_DATA_WIDTH-1 : 0]    int_axis_mbl_data2_tdata;

    wire                                int_axis_mbl_data3_tvalid;
    wire                                int_axis_mbl_data3_tready;
    wire [AXIS_MBL_DATA_WIDTH-1 : 0]    int_axis_mbl_data3_tdata;

    // wire                                int_axis_mbl_data4_tvalid;
    // wire                                int_axis_mbl_data4_tready;
    // wire [AXIS_MBL_DATA_WIDTH-1 : 0]    int_axis_mbl_data4_tdata;

    // wire                                int_axis_mbl_data5_tvalid;
    // wire                                int_axis_mbl_data5_tready;
    // wire [AXIS_MBL_DATA_WIDTH-1 : 0]    int_axis_mbl_data5_tdata;

    // wire                                int_axis_mbl_data6_tvalid;
    // wire                                int_axis_mbl_data6_tready;
    // wire [AXIS_MBL_DATA_WIDTH-1 : 0]    int_axis_mbl_data6_tdata;

    // wire                                int_axis_mbl_data7_tvalid;
    // wire                                int_axis_mbl_data7_tready;
    // wire [AXIS_MBL_DATA_WIDTH-1 : 0]    int_axis_mbl_data7_tdata;

    // wire                                int_axis_mbl_data8_tvalid;
    // wire                                int_axis_mbl_data8_tready;
    // wire [AXIS_MBL_DATA_WIDTH-1 : 0]    int_axis_mbl_data8_tdata;

    // wire                                int_axis_mbl_data9_tvalid;
    // wire                                int_axis_mbl_data9_tready;
    // wire [AXIS_MBL_DATA_WIDTH-1 : 0]    int_axis_mbl_data9_tdata;

    // wire                                int_axis_mbl_data10_tvalid;
    // wire                                int_axis_mbl_data10_tready;
    // wire [AXIS_MBL_DATA_WIDTH-1 : 0]    int_axis_mbl_data10_tdata;

    // wire                                int_axis_mbl_data11_tvalid;
    // wire                                int_axis_mbl_data11_tready;
    // wire [AXIS_MBL_DATA_WIDTH-1 : 0]    int_axis_mbl_data11_tdata;

    // wire                                int_axis_mbl_data12_tvalid;
    // wire                                int_axis_mbl_data12_tready;
    // wire [AXIS_MBL_DATA_WIDTH-1 : 0]    int_axis_mbl_data12_tdata;

    // wire                                int_axis_mbl_data13_tvalid;
    // wire                                int_axis_mbl_data13_tready;
    // wire [AXIS_MBL_DATA_WIDTH-1 : 0]    int_axis_mbl_data13_tdata;

    // wire                                int_axis_mbl_data14_tvalid;
    // wire                                int_axis_mbl_data14_tready;
    // wire [AXIS_MBL_DATA_WIDTH-1 : 0]    int_axis_mbl_data14_tdata;

    // wire                                int_axis_mbl_data15_tvalid;
    // wire                                int_axis_mbl_data15_tready;
    // wire [AXIS_MBL_DATA_WIDTH-1 : 0]    int_axis_mbl_data15_tdata;

    wire                                int_axis_mc_rptr_tvalid;
    wire                                int_axis_mc_rptr_tready;
    wire [AXIS_MC_RPTR_WIDTH-1 : 0]     int_axis_mc_rptr_tdata;

    wire                                int_axis_mc_cv_tvalid;
    wire                                int_axis_mc_cv_tready;
    wire [AXIS_MC_CV_WIDTH-1 : 0]       int_axis_mc_cv_tdata;

    wire                                int_axil_slv_awvalid;
    wire                                int_axil_slv_awready;
    wire [AXIL_ADDR_WIDTH-1 : 0]        int_axil_slv_awaddr;
    wire                                int_axil_slv_wvalid;
    wire                                int_axil_slv_wready;
    wire [AXIL_DATA_WIDTH-1 : 0]        int_axil_slv_wdata;
    wire [AXIL_WSTRB_WIDTH-1 : 0]       int_axil_slv_wstrb;
    wire                                int_axil_slv_arvalid;
    wire                                int_axil_slv_arready;
    wire [AXIL_ADDR_WIDTH-1 : 0]        int_axil_slv_araddr;
    wire                                int_axil_slv_rvalid;
    wire                                int_axil_slv_rready;
    wire [AXIL_DATA_WIDTH-1 : 0]        int_axil_slv_rdata;
    wire [AXIL_RESP_WIDTH-1 : 0]        int_axil_slv_rresp;
    wire                                int_axil_slv_bvalid;
    wire                                int_axil_slv_bready;
    wire [AXIL_RESP_WIDTH-1 : 0]        int_axil_slv_bresp;


    ////// kernel start/done (currently not used)

    wire                          ap_start;
    wire                          ap_done;
    wire [AXIL_DATA_WIDTH-1 : 0]  max_row; // assume that ROW_WIDTH = AXIL_DATA_WIDTH
    wire [AXIL_DATA_WIDTH-1 : 0]  cycles_lsb; // assume that CYCLE_HALF_WIDTH = AXIL_DATA_WIDTH
    wire [AXIL_DATA_WIDTH-1 : 0]  cycles_msb; // assume that CYCLE_HALF_WIDTH = AXIL_DATA_WIDTH


    ////// generate clock reset signals

    wire                          ap_clk_2;
    wire                          ap_rst_n_2;
    wire                          pll_locked;
    wire                          ap_rst_n_2_async;
    reg                           ap_rst_n_2_sync1;
    reg                           ap_rst_n_2_sync2;
    reg                           ap_rst_n_2_sync3;


    clk_wiz_0 clkgen_accel (
                            .clk_in1(ap_clk),
                            .clk_out1(ap_clk_2),
                            .locked(pll_locked));

    assign ap_rst_n_2_async = ap_rst_n & pll_locked;

    always @(posedge ap_clk_2 or negedge ap_rst_n_2_async) begin
        if (!ap_rst_n_2_async) begin
            ap_rst_n_2_sync1 <= 1'b0;
            ap_rst_n_2_sync2 <= 1'b0;
            ap_rst_n_2_sync3 <= 1'b0;
        end else begin
            ap_rst_n_2_sync1 <= 1'b1;
            ap_rst_n_2_sync2 <= ap_rst_n_2_sync1;
            ap_rst_n_2_sync3 <= ap_rst_n_2_sync2;
        end
    end

    assign ap_rst_n_2 = ap_rst_n_2_sync3;


    ////// AXI stream interfaces

    axis_if #(.DATA_WIDTH(AXIS_MAL_RPTR_WIDTH)) axis_if_mal_rptr();
    axis_if #(.DATA_WIDTH(AXIS_MAL_CV_WIDTH)) axis_if_mal_cv();
    axis_if #(.DATA_WIDTH(AXIS_MAL_CV_INFO_WIDTH)) axis_if_mal_cv_info();

    axis_if #(.DATA_WIDTH(AXIS_MBL_ADDR_WIDTH)) axis_if_mbl_addr[MBL_N_HBM_CHANNELS]();
    axis_if #(.DATA_WIDTH(AXIS_MBL_DATA_WIDTH)) axis_if_mbl_data[MBL_N_HBM_CHANNELS]();

    axis_if #(.DATA_WIDTH(AXIS_MC_RPTR_WIDTH)) axis_if_mc_rptr();
    axis_if #(.DATA_WIDTH(AXIS_MC_CV_WIDTH)) axis_if_mc_cv();


    ////// synchronize AXI stream signals (cdc = clock domain crossing)

    axis_cdc_sync_mal_rptr
      axis_sync_mal_rptr (
                          // ap_clk domain
                          .s_axis_aresetn(ap_rst_n),
                          .s_axis_aclk(ap_clk),
                          .s_axis_tvalid(axis_mal_rptr_tvalid),
                          .s_axis_tready(axis_mal_rptr_tready),
                          .s_axis_tdata(axis_mal_rptr_tdata),
                          // ap_clk_2 domain
                          .m_axis_aclk(ap_clk_2),
                          .m_axis_aresetn(ap_rst_n_2),
                          .m_axis_tvalid(int_axis_mal_rptr_tvalid),
                          .m_axis_tready(int_axis_mal_rptr_tready),
                          .m_axis_tdata(int_axis_mal_rptr_tdata));

    axis_cdc_sync_mal_cv
      axis_sync_mal_cv (
                        // ap_clk domain
                        .s_axis_aresetn(ap_rst_n),
                        .s_axis_aclk(ap_clk),
                        .s_axis_tvalid(axis_mal_cv_tvalid),
                        .s_axis_tready(axis_mal_cv_tready),
                        .s_axis_tdata(axis_mal_cv_tdata),
                        // ap_clk_2 domain
                        .m_axis_aclk(ap_clk_2),
                        .m_axis_aresetn(ap_rst_n_2),
                        .m_axis_tvalid(int_axis_mal_cv_tvalid),
                        .m_axis_tready(int_axis_mal_cv_tready),
                        .m_axis_tdata(int_axis_mal_cv_tdata));

    axis_cdc_sync_mal_cv_info
      axis_sync_mal_cv_info (
                             // ap_clk domain
                             .s_axis_aresetn(ap_rst_n),
                             .s_axis_aclk(ap_clk),
                             .s_axis_tvalid(axis_mal_cv_info_tvalid),
                             .s_axis_tready(axis_mal_cv_info_tready),
                             .s_axis_tdata(axis_mal_cv_info_tdata),
                             // ap_clk_2 domain
                             .m_axis_aclk(ap_clk_2),
                             .m_axis_aresetn(ap_rst_n_2),
                             .m_axis_tvalid(int_axis_mal_cv_info_tvalid),
                             .m_axis_tready(int_axis_mal_cv_info_tready),
                             .m_axis_tdata(int_axis_mal_cv_info_tdata));

    axis_cdc_sync_mbl_addr
      axis_sync_mbl_addr0 (
                           // ap_clk_2 domain
                           .s_axis_aresetn(ap_rst_n_2),
                           .s_axis_aclk(ap_clk_2),
                           .s_axis_tvalid(int_axis_mbl_addr0_tvalid),
                           .s_axis_tready(int_axis_mbl_addr0_tready),
                           .s_axis_tdata(int_axis_mbl_addr0_tdata),
                           // ap_clk domain
                           .m_axis_aclk(ap_clk),
                           .m_axis_aresetn(ap_rst_n),
                           .m_axis_tvalid(axis_mbl_addr0_tvalid),
                           .m_axis_tready(axis_mbl_addr0_tready),
                           .m_axis_tdata(axis_mbl_addr0_tdata));

    axis_cdc_sync_mbl_addr
      axis_sync_mbl_addr1 (
                           // ap_clk_2 domain
                           .s_axis_aresetn(ap_rst_n_2),
                           .s_axis_aclk(ap_clk_2),
                           .s_axis_tvalid(int_axis_mbl_addr1_tvalid),
                           .s_axis_tready(int_axis_mbl_addr1_tready),
                           .s_axis_tdata(int_axis_mbl_addr1_tdata),
                           // ap_clk domain
                           .m_axis_aclk(ap_clk),
                           .m_axis_aresetn(ap_rst_n),
                           .m_axis_tvalid(axis_mbl_addr1_tvalid),
                           .m_axis_tready(axis_mbl_addr1_tready),
                           .m_axis_tdata(axis_mbl_addr1_tdata));

    axis_cdc_sync_mbl_addr
      axis_sync_mbl_addr2 (
                           // ap_clk_2 domain
                           .s_axis_aresetn(ap_rst_n_2),
                           .s_axis_aclk(ap_clk_2),
                           .s_axis_tvalid(int_axis_mbl_addr2_tvalid),
                           .s_axis_tready(int_axis_mbl_addr2_tready),
                           .s_axis_tdata(int_axis_mbl_addr2_tdata),
                           // ap_clk domain
                           .m_axis_aclk(ap_clk),
                           .m_axis_aresetn(ap_rst_n),
                           .m_axis_tvalid(axis_mbl_addr2_tvalid),
                           .m_axis_tready(axis_mbl_addr2_tready),
                           .m_axis_tdata(axis_mbl_addr2_tdata));

    axis_cdc_sync_mbl_addr
      axis_sync_mbl_addr3 (
                           // ap_clk_2 domain
                           .s_axis_aresetn(ap_rst_n_2),
                           .s_axis_aclk(ap_clk_2),
                           .s_axis_tvalid(int_axis_mbl_addr3_tvalid),
                           .s_axis_tready(int_axis_mbl_addr3_tready),
                           .s_axis_tdata(int_axis_mbl_addr3_tdata),
                           // ap_clk domain
                           .m_axis_aclk(ap_clk),
                           .m_axis_aresetn(ap_rst_n),
                           .m_axis_tvalid(axis_mbl_addr3_tvalid),
                           .m_axis_tready(axis_mbl_addr3_tready),
                           .m_axis_tdata(axis_mbl_addr3_tdata));

    // axis_cdc_sync_mbl_addr
    //   axis_sync_mbl_addr4 (
    //                        // ap_clk_2 domain
    //                        .s_axis_aresetn(ap_rst_n_2),
    //                        .s_axis_aclk(ap_clk_2),
    //                        .s_axis_tvalid(int_axis_mbl_addr4_tvalid),
    //                        .s_axis_tready(int_axis_mbl_addr4_tready),
    //                        .s_axis_tdata(int_axis_mbl_addr4_tdata),
    //                        // ap_clk domain
    //                        .m_axis_aclk(ap_clk),
    //                        .m_axis_aresetn(ap_rst_n),
    //                        .m_axis_tvalid(axis_mbl_addr4_tvalid),
    //                        .m_axis_tready(axis_mbl_addr4_tready),
    //                        .m_axis_tdata(axis_mbl_addr4_tdata));

    // axis_cdc_sync_mbl_addr
    //   axis_sync_mbl_addr5 (
    //                        // ap_clk_2 domain
    //                        .s_axis_aresetn(ap_rst_n_2),
    //                        .s_axis_aclk(ap_clk_2),
    //                        .s_axis_tvalid(int_axis_mbl_addr5_tvalid),
    //                        .s_axis_tready(int_axis_mbl_addr5_tready),
    //                        .s_axis_tdata(int_axis_mbl_addr5_tdata),
    //                        // ap_clk domain
    //                        .m_axis_aclk(ap_clk),
    //                        .m_axis_aresetn(ap_rst_n),
    //                        .m_axis_tvalid(axis_mbl_addr5_tvalid),
    //                        .m_axis_tready(axis_mbl_addr5_tready),
    //                        .m_axis_tdata(axis_mbl_addr5_tdata));

    // axis_cdc_sync_mbl_addr
    //   axis_sync_mbl_addr6 (
    //                        // ap_clk_2 domain
    //                        .s_axis_aresetn(ap_rst_n_2),
    //                        .s_axis_aclk(ap_clk_2),
    //                        .s_axis_tvalid(int_axis_mbl_addr6_tvalid),
    //                        .s_axis_tready(int_axis_mbl_addr6_tready),
    //                        .s_axis_tdata(int_axis_mbl_addr6_tdata),
    //                        // ap_clk domain
    //                        .m_axis_aclk(ap_clk),
    //                        .m_axis_aresetn(ap_rst_n),
    //                        .m_axis_tvalid(axis_mbl_addr6_tvalid),
    //                        .m_axis_tready(axis_mbl_addr6_tready),
    //                        .m_axis_tdata(axis_mbl_addr6_tdata));

    // axis_cdc_sync_mbl_addr
    //   axis_sync_mbl_addr7 (
    //                        // ap_clk_2 domain
    //                        .s_axis_aresetn(ap_rst_n_2),
    //                        .s_axis_aclk(ap_clk_2),
    //                        .s_axis_tvalid(int_axis_mbl_addr7_tvalid),
    //                        .s_axis_tready(int_axis_mbl_addr7_tready),
    //                        .s_axis_tdata(int_axis_mbl_addr7_tdata),
    //                        // ap_clk domain
    //                        .m_axis_aclk(ap_clk),
    //                        .m_axis_aresetn(ap_rst_n),
    //                        .m_axis_tvalid(axis_mbl_addr7_tvalid),
    //                        .m_axis_tready(axis_mbl_addr7_tready),
    //                        .m_axis_tdata(axis_mbl_addr7_tdata));

    // axis_cdc_sync_mbl_addr
    //   axis_sync_mbl_addr8 (
    //                        // ap_clk_2 domain
    //                        .s_axis_aresetn(ap_rst_n_2),
    //                        .s_axis_aclk(ap_clk_2),
    //                        .s_axis_tvalid(int_axis_mbl_addr8_tvalid),
    //                        .s_axis_tready(int_axis_mbl_addr8_tready),
    //                        .s_axis_tdata(int_axis_mbl_addr8_tdata),
    //                        // ap_clk domain
    //                        .m_axis_aclk(ap_clk),
    //                        .m_axis_aresetn(ap_rst_n),
    //                        .m_axis_tvalid(axis_mbl_addr8_tvalid),
    //                        .m_axis_tready(axis_mbl_addr8_tready),
    //                        .m_axis_tdata(axis_mbl_addr8_tdata));

    // axis_cdc_sync_mbl_addr
    //   axis_sync_mbl_addr9 (
    //                        // ap_clk_2 domain
    //                        .s_axis_aresetn(ap_rst_n_2),
    //                        .s_axis_aclk(ap_clk_2),
    //                        .s_axis_tvalid(int_axis_mbl_addr9_tvalid),
    //                        .s_axis_tready(int_axis_mbl_addr9_tready),
    //                        .s_axis_tdata(int_axis_mbl_addr9_tdata),
    //                        // ap_clk domain
    //                        .m_axis_aclk(ap_clk),
    //                        .m_axis_aresetn(ap_rst_n),
    //                        .m_axis_tvalid(axis_mbl_addr9_tvalid),
    //                        .m_axis_tready(axis_mbl_addr9_tready),
    //                        .m_axis_tdata(axis_mbl_addr9_tdata));

    // axis_cdc_sync_mbl_addr
    //   axis_sync_mbl_addr10 (
    //                         // ap_clk_2 domain
    //                         .s_axis_aresetn(ap_rst_n_2),
    //                         .s_axis_aclk(ap_clk_2),
    //                         .s_axis_tvalid(int_axis_mbl_addr10_tvalid),
    //                         .s_axis_tready(int_axis_mbl_addr10_tready),
    //                         .s_axis_tdata(int_axis_mbl_addr10_tdata),
    //                         // ap_clk domain
    //                         .m_axis_aclk(ap_clk),
    //                         .m_axis_aresetn(ap_rst_n),
    //                         .m_axis_tvalid(axis_mbl_addr10_tvalid),
    //                         .m_axis_tready(axis_mbl_addr10_tready),
    //                         .m_axis_tdata(axis_mbl_addr10_tdata));

    // axis_cdc_sync_mbl_addr
    //   axis_sync_mbl_addr11 (
    //                         // ap_clk_2 domain
    //                         .s_axis_aresetn(ap_rst_n_2),
    //                         .s_axis_aclk(ap_clk_2),
    //                         .s_axis_tvalid(int_axis_mbl_addr11_tvalid),
    //                         .s_axis_tready(int_axis_mbl_addr11_tready),
    //                         .s_axis_tdata(int_axis_mbl_addr11_tdata),
    //                         // ap_clk domain
    //                         .m_axis_aclk(ap_clk),
    //                         .m_axis_aresetn(ap_rst_n),
    //                         .m_axis_tvalid(axis_mbl_addr11_tvalid),
    //                         .m_axis_tready(axis_mbl_addr11_tready),
    //                         .m_axis_tdata(axis_mbl_addr11_tdata));

    // axis_cdc_sync_mbl_addr
    //   axis_sync_mbl_addr12 (
    //                         // ap_clk_2 domain
    //                         .s_axis_aresetn(ap_rst_n_2),
    //                         .s_axis_aclk(ap_clk_2),
    //                         .s_axis_tvalid(int_axis_mbl_addr12_tvalid),
    //                         .s_axis_tready(int_axis_mbl_addr12_tready),
    //                         .s_axis_tdata(int_axis_mbl_addr12_tdata),
    //                         // ap_clk domain
    //                         .m_axis_aclk(ap_clk),
    //                         .m_axis_aresetn(ap_rst_n),
    //                         .m_axis_tvalid(axis_mbl_addr12_tvalid),
    //                         .m_axis_tready(axis_mbl_addr12_tready),
    //                         .m_axis_tdata(axis_mbl_addr12_tdata));

    // axis_cdc_sync_mbl_addr
    //   axis_sync_mbl_addr13 (
    //                         // ap_clk_2 domain
    //                         .s_axis_aresetn(ap_rst_n_2),
    //                         .s_axis_aclk(ap_clk_2),
    //                         .s_axis_tvalid(int_axis_mbl_addr13_tvalid),
    //                         .s_axis_tready(int_axis_mbl_addr13_tready),
    //                         .s_axis_tdata(int_axis_mbl_addr13_tdata),
    //                         // ap_clk domain
    //                         .m_axis_aclk(ap_clk),
    //                         .m_axis_aresetn(ap_rst_n),
    //                         .m_axis_tvalid(axis_mbl_addr13_tvalid),
    //                         .m_axis_tready(axis_mbl_addr13_tready),
    //                         .m_axis_tdata(axis_mbl_addr13_tdata));

    // axis_cdc_sync_mbl_addr
    //   axis_sync_mbl_addr14 (
    //                         // ap_clk_2 domain
    //                         .s_axis_aresetn(ap_rst_n_2),
    //                         .s_axis_aclk(ap_clk_2),
    //                         .s_axis_tvalid(int_axis_mbl_addr14_tvalid),
    //                         .s_axis_tready(int_axis_mbl_addr14_tready),
    //                         .s_axis_tdata(int_axis_mbl_addr14_tdata),
    //                         // ap_clk domain
    //                         .m_axis_aclk(ap_clk),
    //                         .m_axis_aresetn(ap_rst_n),
    //                         .m_axis_tvalid(axis_mbl_addr14_tvalid),
    //                         .m_axis_tready(axis_mbl_addr14_tready),
    //                         .m_axis_tdata(axis_mbl_addr14_tdata));

    // axis_cdc_sync_mbl_addr
    //   axis_sync_mbl_addr15 (
    //                         // ap_clk_2 domain
    //                         .s_axis_aresetn(ap_rst_n_2),
    //                         .s_axis_aclk(ap_clk_2),
    //                         .s_axis_tvalid(int_axis_mbl_addr15_tvalid),
    //                         .s_axis_tready(int_axis_mbl_addr15_tready),
    //                         .s_axis_tdata(int_axis_mbl_addr15_tdata),
    //                         // ap_clk domain
    //                         .m_axis_aclk(ap_clk),
    //                         .m_axis_aresetn(ap_rst_n),
    //                         .m_axis_tvalid(axis_mbl_addr15_tvalid),
    //                         .m_axis_tready(axis_mbl_addr15_tready),
    //                         .m_axis_tdata(axis_mbl_addr15_tdata));

    axis_cdc_sync_mbl_data
      axis_sync_mbl_data0 (
                           // ap_clk domain
                           .s_axis_aresetn(ap_rst_n),
                           .s_axis_aclk(ap_clk),
                           .s_axis_tvalid(axis_mbl_data0_tvalid),
                           .s_axis_tready(axis_mbl_data0_tready),
                           .s_axis_tdata(axis_mbl_data0_tdata),
                           // ap_clk_2 domain
                           .m_axis_aclk(ap_clk_2),
                           .m_axis_aresetn(ap_rst_n_2),
                           .m_axis_tvalid(int_axis_mbl_data0_tvalid),
                           .m_axis_tready(int_axis_mbl_data0_tready),
                           .m_axis_tdata(int_axis_mbl_data0_tdata));

    axis_cdc_sync_mbl_data
      axis_sync_mbl_data1 (
                           // ap_clk domain
                           .s_axis_aresetn(ap_rst_n),
                           .s_axis_aclk(ap_clk),
                           .s_axis_tvalid(axis_mbl_data1_tvalid),
                           .s_axis_tready(axis_mbl_data1_tready),
                           .s_axis_tdata(axis_mbl_data1_tdata),
                           // ap_clk_2 domain
                           .m_axis_aclk(ap_clk_2),
                           .m_axis_aresetn(ap_rst_n_2),
                           .m_axis_tvalid(int_axis_mbl_data1_tvalid),
                           .m_axis_tready(int_axis_mbl_data1_tready),
                           .m_axis_tdata(int_axis_mbl_data1_tdata));

    axis_cdc_sync_mbl_data
      axis_sync_mbl_data2 (
                           // ap_clk domain
                           .s_axis_aresetn(ap_rst_n),
                           .s_axis_aclk(ap_clk),
                           .s_axis_tvalid(axis_mbl_data2_tvalid),
                           .s_axis_tready(axis_mbl_data2_tready),
                           .s_axis_tdata(axis_mbl_data2_tdata),
                           // ap_clk_2 domain
                           .m_axis_aclk(ap_clk_2),
                           .m_axis_aresetn(ap_rst_n_2),
                           .m_axis_tvalid(int_axis_mbl_data2_tvalid),
                           .m_axis_tready(int_axis_mbl_data2_tready),
                           .m_axis_tdata(int_axis_mbl_data2_tdata));

    axis_cdc_sync_mbl_data
      axis_sync_mbl_data3 (
                           // ap_clk domain
                           .s_axis_aresetn(ap_rst_n),
                           .s_axis_aclk(ap_clk),
                           .s_axis_tvalid(axis_mbl_data3_tvalid),
                           .s_axis_tready(axis_mbl_data3_tready),
                           .s_axis_tdata(axis_mbl_data3_tdata),
                           // ap_clk_2 domain
                           .m_axis_aclk(ap_clk_2),
                           .m_axis_aresetn(ap_rst_n_2),
                           .m_axis_tvalid(int_axis_mbl_data3_tvalid),
                           .m_axis_tready(int_axis_mbl_data3_tready),
                           .m_axis_tdata(int_axis_mbl_data3_tdata));

    // axis_cdc_sync_mbl_data
    //   axis_sync_mbl_data4 (
    //                        // ap_clk domain
    //                        .s_axis_aresetn(ap_rst_n),
    //                        .s_axis_aclk(ap_clk),
    //                        .s_axis_tvalid(axis_mbl_data4_tvalid),
    //                        .s_axis_tready(axis_mbl_data4_tready),
    //                        .s_axis_tdata(axis_mbl_data4_tdata),
    //                        // ap_clk_2 domain
    //                        .m_axis_aclk(ap_clk_2),
    //                        .m_axis_aresetn(ap_rst_n_2),
    //                        .m_axis_tvalid(int_axis_mbl_data4_tvalid),
    //                        .m_axis_tready(int_axis_mbl_data4_tready),
    //                        .m_axis_tdata(int_axis_mbl_data4_tdata));

    // axis_cdc_sync_mbl_data
    //   axis_sync_mbl_data5 (
    //                        // ap_clk domain
    //                        .s_axis_aresetn(ap_rst_n),
    //                        .s_axis_aclk(ap_clk),
    //                        .s_axis_tvalid(axis_mbl_data5_tvalid),
    //                        .s_axis_tready(axis_mbl_data5_tready),
    //                        .s_axis_tdata(axis_mbl_data5_tdata),
    //                        // ap_clk_2 domain
    //                        .m_axis_aclk(ap_clk_2),
    //                        .m_axis_aresetn(ap_rst_n_2),
    //                        .m_axis_tvalid(int_axis_mbl_data5_tvalid),
    //                        .m_axis_tready(int_axis_mbl_data5_tready),
    //                        .m_axis_tdata(int_axis_mbl_data5_tdata));

    // axis_cdc_sync_mbl_data
    //   axis_sync_mbl_data6 (
    //                        // ap_clk domain
    //                        .s_axis_aresetn(ap_rst_n),
    //                        .s_axis_aclk(ap_clk),
    //                        .s_axis_tvalid(axis_mbl_data6_tvalid),
    //                        .s_axis_tready(axis_mbl_data6_tready),
    //                        .s_axis_tdata(axis_mbl_data6_tdata),
    //                        // ap_clk_2 domain
    //                        .m_axis_aclk(ap_clk_2),
    //                        .m_axis_aresetn(ap_rst_n_2),
    //                        .m_axis_tvalid(int_axis_mbl_data6_tvalid),
    //                        .m_axis_tready(int_axis_mbl_data6_tready),
    //                        .m_axis_tdata(int_axis_mbl_data6_tdata));

    // axis_cdc_sync_mbl_data
    //   axis_sync_mbl_data7 (
    //                        // ap_clk domain
    //                        .s_axis_aresetn(ap_rst_n),
    //                        .s_axis_aclk(ap_clk),
    //                        .s_axis_tvalid(axis_mbl_data7_tvalid),
    //                        .s_axis_tready(axis_mbl_data7_tready),
    //                        .s_axis_tdata(axis_mbl_data7_tdata),
    //                        // ap_clk_2 domain
    //                        .m_axis_aclk(ap_clk_2),
    //                        .m_axis_aresetn(ap_rst_n_2),
    //                        .m_axis_tvalid(int_axis_mbl_data7_tvalid),
    //                        .m_axis_tready(int_axis_mbl_data7_tready),
    //                        .m_axis_tdata(int_axis_mbl_data7_tdata));

    // axis_cdc_sync_mbl_data
    //   axis_sync_mbl_data8 (
    //                        // ap_clk domain
    //                        .s_axis_aresetn(ap_rst_n),
    //                        .s_axis_aclk(ap_clk),
    //                        .s_axis_tvalid(axis_mbl_data8_tvalid),
    //                        .s_axis_tready(axis_mbl_data8_tready),
    //                        .s_axis_tdata(axis_mbl_data8_tdata),
    //                        // ap_clk_2 domain
    //                        .m_axis_aclk(ap_clk_2),
    //                        .m_axis_aresetn(ap_rst_n_2),
    //                        .m_axis_tvalid(int_axis_mbl_data8_tvalid),
    //                        .m_axis_tready(int_axis_mbl_data8_tready),
    //                        .m_axis_tdata(int_axis_mbl_data8_tdata));

    // axis_cdc_sync_mbl_data
    //   axis_sync_mbl_data9 (
    //                        // ap_clk domain
    //                        .s_axis_aresetn(ap_rst_n),
    //                        .s_axis_aclk(ap_clk),
    //                        .s_axis_tvalid(axis_mbl_data9_tvalid),
    //                        .s_axis_tready(axis_mbl_data9_tready),
    //                        .s_axis_tdata(axis_mbl_data9_tdata),
    //                        // ap_clk_2 domain
    //                        .m_axis_aclk(ap_clk_2),
    //                        .m_axis_aresetn(ap_rst_n_2),
    //                        .m_axis_tvalid(int_axis_mbl_data9_tvalid),
    //                        .m_axis_tready(int_axis_mbl_data9_tready),
    //                        .m_axis_tdata(int_axis_mbl_data9_tdata));

    // axis_cdc_sync_mbl_data
    //   axis_sync_mbl_data10 (
    //                         // ap_clk domain
    //                         .s_axis_aresetn(ap_rst_n),
    //                         .s_axis_aclk(ap_clk),
    //                         .s_axis_tvalid(axis_mbl_data10_tvalid),
    //                         .s_axis_tready(axis_mbl_data10_tready),
    //                         .s_axis_tdata(axis_mbl_data10_tdata),
    //                         // ap_clk_2 domain
    //                         .m_axis_aclk(ap_clk_2),
    //                         .m_axis_aresetn(ap_rst_n_2),
    //                         .m_axis_tvalid(int_axis_mbl_data10_tvalid),
    //                         .m_axis_tready(int_axis_mbl_data10_tready),
    //                         .m_axis_tdata(int_axis_mbl_data10_tdata));

    // axis_cdc_sync_mbl_data
    //   axis_sync_mbl_data11 (
    //                         // ap_clk domain
    //                         .s_axis_aresetn(ap_rst_n),
    //                         .s_axis_aclk(ap_clk),
    //                         .s_axis_tvalid(axis_mbl_data11_tvalid),
    //                         .s_axis_tready(axis_mbl_data11_tready),
    //                         .s_axis_tdata(axis_mbl_data11_tdata),
    //                         // ap_clk_2 domain
    //                         .m_axis_aclk(ap_clk_2),
    //                         .m_axis_aresetn(ap_rst_n_2),
    //                         .m_axis_tvalid(int_axis_mbl_data11_tvalid),
    //                         .m_axis_tready(int_axis_mbl_data11_tready),
    //                         .m_axis_tdata(int_axis_mbl_data11_tdata));

    // axis_cdc_sync_mbl_data
    //   axis_sync_mbl_data12 (
    //                         // ap_clk domain
    //                         .s_axis_aresetn(ap_rst_n),
    //                         .s_axis_aclk(ap_clk),
    //                         .s_axis_tvalid(axis_mbl_data12_tvalid),
    //                         .s_axis_tready(axis_mbl_data12_tready),
    //                         .s_axis_tdata(axis_mbl_data12_tdata),
    //                         // ap_clk_2 domain
    //                         .m_axis_aclk(ap_clk_2),
    //                         .m_axis_aresetn(ap_rst_n_2),
    //                         .m_axis_tvalid(int_axis_mbl_data12_tvalid),
    //                         .m_axis_tready(int_axis_mbl_data12_tready),
    //                         .m_axis_tdata(int_axis_mbl_data12_tdata));

    // axis_cdc_sync_mbl_data
    //   axis_sync_mbl_data13 (
    //                         // ap_clk domain
    //                         .s_axis_aresetn(ap_rst_n),
    //                         .s_axis_aclk(ap_clk),
    //                         .s_axis_tvalid(axis_mbl_data13_tvalid),
    //                         .s_axis_tready(axis_mbl_data13_tready),
    //                         .s_axis_tdata(axis_mbl_data13_tdata),
    //                         // ap_clk_2 domain
    //                         .m_axis_aclk(ap_clk_2),
    //                         .m_axis_aresetn(ap_rst_n_2),
    //                         .m_axis_tvalid(int_axis_mbl_data13_tvalid),
    //                         .m_axis_tready(int_axis_mbl_data13_tready),
    //                         .m_axis_tdata(int_axis_mbl_data13_tdata));

    // axis_cdc_sync_mbl_data
    //   axis_sync_mbl_data14 (
    //                         // ap_clk domain
    //                         .s_axis_aresetn(ap_rst_n),
    //                         .s_axis_aclk(ap_clk),
    //                         .s_axis_tvalid(axis_mbl_data14_tvalid),
    //                         .s_axis_tready(axis_mbl_data14_tready),
    //                         .s_axis_tdata(axis_mbl_data14_tdata),
    //                         // ap_clk_2 domain
    //                         .m_axis_aclk(ap_clk_2),
    //                         .m_axis_aresetn(ap_rst_n_2),
    //                         .m_axis_tvalid(int_axis_mbl_data14_tvalid),
    //                         .m_axis_tready(int_axis_mbl_data14_tready),
    //                         .m_axis_tdata(int_axis_mbl_data14_tdata));

    // axis_cdc_sync_mbl_data
    //   axis_sync_mbl_data15 (
    //                         // ap_clk domain
    //                         .s_axis_aresetn(ap_rst_n),
    //                         .s_axis_aclk(ap_clk),
    //                         .s_axis_tvalid(axis_mbl_data15_tvalid),
    //                         .s_axis_tready(axis_mbl_data15_tready),
    //                         .s_axis_tdata(axis_mbl_data15_tdata),
    //                         // ap_clk_2 domain
    //                         .m_axis_aclk(ap_clk_2),
    //                         .m_axis_aresetn(ap_rst_n_2),
    //                         .m_axis_tvalid(int_axis_mbl_data15_tvalid),
    //                         .m_axis_tready(int_axis_mbl_data15_tready),
    //                         .m_axis_tdata(int_axis_mbl_data15_tdata));

    axis_cdc_sync_mc_rptr
      axis_sync_mc_rptr (
                         // ap_clk_2 domain
                         .s_axis_aresetn(ap_rst_n_2),
                         .s_axis_aclk(ap_clk_2),
                         .s_axis_tvalid(int_axis_mc_rptr_tvalid),
                         .s_axis_tready(int_axis_mc_rptr_tready),
                         .s_axis_tdata(int_axis_mc_rptr_tdata),
                         // ap_clk domain
                         .m_axis_aclk(ap_clk),
                         .m_axis_aresetn(ap_rst_n),
                         .m_axis_tvalid(axis_mc_rptr_tvalid),
                         .m_axis_tready(axis_mc_rptr_tready),
                         .m_axis_tdata(axis_mc_rptr_tdata));

    axis_cdc_sync_mc_cv
      axis_sync_mc_cv (
                       // ap_clk_2 domain
                       .s_axis_aresetn(ap_rst_n_2),
                       .s_axis_aclk(ap_clk_2),
                       .s_axis_tvalid(int_axis_mc_cv_tvalid),
                       .s_axis_tready(int_axis_mc_cv_tready),
                       .s_axis_tdata(int_axis_mc_cv_tdata),
                       // ap_clk domain
                       .m_axis_aclk(ap_clk),
                       .m_axis_aresetn(ap_rst_n),
                       .m_axis_tvalid(axis_mc_cv_tvalid),
                       .m_axis_tready(axis_mc_cv_tready),
                       .m_axis_tdata(axis_mc_cv_tdata));


    ////// synchronize AXI lite signals

    axil_cdc_sync
      axil_sync (
                 // ap_clk domain
                 .s_axi_aclk(ap_clk),
                 .s_axi_aresetn(ap_rst_n),
                 .s_axi_awaddr(axil_slv_awaddr),
                 .s_axi_awprot(3'b0),
                 .s_axi_awvalid(axil_slv_awvalid),
                 .s_axi_awready(axil_slv_awready),
                 .s_axi_wdata(axil_slv_wdata),
                 .s_axi_wstrb(axil_slv_wstrb),
                 .s_axi_wvalid(axil_slv_wvalid),
                 .s_axi_wready(axil_slv_wready),
                 .s_axi_bresp(axil_slv_bresp),
                 .s_axi_bvalid(axil_slv_bvalid),
                 .s_axi_bready(axil_slv_bready),
                 .s_axi_araddr(axil_slv_araddr),
                 .s_axi_arprot(3'b0),
                 .s_axi_arvalid(axil_slv_arvalid),
                 .s_axi_arready(axil_slv_arready),
                 .s_axi_rdata(axil_slv_rdata),
                 .s_axi_rresp(axil_slv_rresp),
                 .s_axi_rvalid(axil_slv_rvalid),
                 .s_axi_rready(axil_slv_rready),
                 // ap_clk_2 domain
                 .m_axi_aclk(ap_clk_2),
                 .m_axi_aresetn(ap_rst_n_2),
                 .m_axi_awaddr(int_axil_slv_awaddr),
                 .m_axi_awprot(),
                 .m_axi_awvalid(int_axil_slv_awvalid),
                 .m_axi_awready(int_axil_slv_awready),
                 .m_axi_wdata(int_axil_slv_wdata),
                 .m_axi_wstrb(int_axil_slv_wstrb),
                 .m_axi_wvalid(int_axil_slv_wvalid),
                 .m_axi_wready(int_axil_slv_wready),
                 .m_axi_bresp(int_axil_slv_bresp),
                 .m_axi_bvalid(int_axil_slv_bvalid),
                 .m_axi_bready(int_axil_slv_bready),
                 .m_axi_araddr(int_axil_slv_araddr),
                 .m_axi_arprot(),
                 .m_axi_arvalid(int_axil_slv_arvalid),
                 .m_axi_arready(int_axil_slv_arready),
                 .m_axi_rdata(int_axil_slv_rdata),
                 .m_axi_rresp(int_axil_slv_rresp),
                 .m_axi_rvalid(int_axil_slv_rvalid),
                 .m_axi_rready(int_axil_slv_rready));


    ////// AXI lite slave interface

    assign ap_done = 1;

    KrnlMainAXILSlave #(
                        .ADDR_WIDTH(AXIL_ADDR_WIDTH),
                        .DATA_WIDTH(AXIL_DATA_WIDTH),
                        .WSTRB_WIDTH(AXIL_WSTRB_WIDTH),
                        .RESP_WIDTH(AXIL_RESP_WIDTH))
    krnl_main_axil_slave (
                          .ACLK(ap_clk_2),
                          .ARESETn(ap_rst_n_2),
                          // AXI lite signals
                          .AWVALID(int_axil_slv_awvalid),
                          .AWREADY(int_axil_slv_awready),
                          .AWADDR(int_axil_slv_awaddr),
                          .WVALID(int_axil_slv_wvalid),
                          .WREADY(int_axil_slv_wready),
                          .WDATA(int_axil_slv_wdata),
                          .WSTRB(int_axil_slv_wstrb),
                          .ARVALID(int_axil_slv_arvalid),
                          .ARREADY(int_axil_slv_arready),
                          .ARADDR(int_axil_slv_araddr),
                          .RVALID(int_axil_slv_rvalid),
                          .RREADY(int_axil_slv_rready),
                          .RDATA(int_axil_slv_rdata),
                          .RRESP(int_axil_slv_rresp),
                          .BVALID(int_axil_slv_bvalid),
                          .BREADY(int_axil_slv_bready),
                          .BRESP(int_axil_slv_bresp),
                          // control signals
                          .ap_start(ap_start),
                          .ap_done(ap_done),
                          .max_row(max_row),
                          .cycles_lsb(cycles_lsb),
                          .cycles_msb(cycles_msb));


    ////// main

    assign axis_if_mal_rptr.tvalid = int_axis_mal_rptr_tvalid;
    assign axis_if_mal_rptr.tdata = int_axis_mal_rptr_tdata;
    assign int_axis_mal_rptr_tready = axis_if_mal_rptr.tready;

    assign axis_if_mal_cv.tvalid = int_axis_mal_cv_tvalid;
    assign axis_if_mal_cv.tdata = int_axis_mal_cv_tdata;
    assign int_axis_mal_cv_tready = axis_if_mal_cv.tready;

    assign axis_if_mal_cv_info.tvalid = int_axis_mal_cv_info_tvalid;
    assign axis_if_mal_cv_info.tdata = int_axis_mal_cv_info_tdata;
    assign int_axis_mal_cv_info_tready = axis_if_mal_cv_info.tready;

    assign int_axis_mbl_addr0_tvalid = axis_if_mbl_addr[0].tvalid;
    assign int_axis_mbl_addr0_tdata = axis_if_mbl_addr[0].tdata;
    assign axis_if_mbl_addr[0].tready = int_axis_mbl_addr0_tready;

    assign int_axis_mbl_addr1_tvalid = axis_if_mbl_addr[1].tvalid;
    assign int_axis_mbl_addr1_tdata = axis_if_mbl_addr[1].tdata;
    assign axis_if_mbl_addr[1].tready = int_axis_mbl_addr1_tready;

    assign int_axis_mbl_addr2_tvalid = axis_if_mbl_addr[2].tvalid;
    assign int_axis_mbl_addr2_tdata = axis_if_mbl_addr[2].tdata;
    assign axis_if_mbl_addr[2].tready = int_axis_mbl_addr2_tready;

    assign int_axis_mbl_addr3_tvalid = axis_if_mbl_addr[3].tvalid;
    assign int_axis_mbl_addr3_tdata = axis_if_mbl_addr[3].tdata;
    assign axis_if_mbl_addr[3].tready = int_axis_mbl_addr3_tready;

    // assign int_axis_mbl_addr4_tvalid = axis_if_mbl_addr[4].tvalid;
    // assign int_axis_mbl_addr4_tdata = axis_if_mbl_addr[4].tdata;
    // assign axis_if_mbl_addr[4].tready = int_axis_mbl_addr4_tready;

    // assign int_axis_mbl_addr5_tvalid = axis_if_mbl_addr[5].tvalid;
    // assign int_axis_mbl_addr5_tdata = axis_if_mbl_addr[5].tdata;
    // assign axis_if_mbl_addr[5].tready = int_axis_mbl_addr5_tready;

    // assign int_axis_mbl_addr6_tvalid = axis_if_mbl_addr[6].tvalid;
    // assign int_axis_mbl_addr6_tdata = axis_if_mbl_addr[6].tdata;
    // assign axis_if_mbl_addr[6].tready = int_axis_mbl_addr6_tready;

    // assign int_axis_mbl_addr7_tvalid = axis_if_mbl_addr[7].tvalid;
    // assign int_axis_mbl_addr7_tdata = axis_if_mbl_addr[7].tdata;
    // assign axis_if_mbl_addr[7].tready = int_axis_mbl_addr7_tready;

    // assign int_axis_mbl_addr8_tvalid = axis_if_mbl_addr[8].tvalid;
    // assign int_axis_mbl_addr8_tdata = axis_if_mbl_addr[8].tdata;
    // assign axis_if_mbl_addr[8].tready = int_axis_mbl_addr8_tready;

    // assign int_axis_mbl_addr9_tvalid = axis_if_mbl_addr[9].tvalid;
    // assign int_axis_mbl_addr9_tdata = axis_if_mbl_addr[9].tdata;
    // assign axis_if_mbl_addr[9].tready = int_axis_mbl_addr9_tready;

    // assign int_axis_mbl_addr10_tvalid = axis_if_mbl_addr[10].tvalid;
    // assign int_axis_mbl_addr10_tdata = axis_if_mbl_addr[10].tdata;
    // assign axis_if_mbl_addr[10].tready = int_axis_mbl_addr10_tready;

    // assign int_axis_mbl_addr11_tvalid = axis_if_mbl_addr[11].tvalid;
    // assign int_axis_mbl_addr11_tdata = axis_if_mbl_addr[11].tdata;
    // assign axis_if_mbl_addr[11].tready = int_axis_mbl_addr11_tready;

    // assign int_axis_mbl_addr12_tvalid = axis_if_mbl_addr[12].tvalid;
    // assign int_axis_mbl_addr12_tdata = axis_if_mbl_addr[12].tdata;
    // assign axis_if_mbl_addr[12].tready = int_axis_mbl_addr12_tready;

    // assign int_axis_mbl_addr13_tvalid = axis_if_mbl_addr[13].tvalid;
    // assign int_axis_mbl_addr13_tdata = axis_if_mbl_addr[13].tdata;
    // assign axis_if_mbl_addr[13].tready = int_axis_mbl_addr13_tready;

    // assign int_axis_mbl_addr14_tvalid = axis_if_mbl_addr[14].tvalid;
    // assign int_axis_mbl_addr14_tdata = axis_if_mbl_addr[14].tdata;
    // assign axis_if_mbl_addr[14].tready = int_axis_mbl_addr14_tready;

    // assign int_axis_mbl_addr15_tvalid = axis_if_mbl_addr[15].tvalid;
    // assign int_axis_mbl_addr15_tdata = axis_if_mbl_addr[15].tdata;
    // assign axis_if_mbl_addr[15].tready = int_axis_mbl_addr15_tready;

    assign axis_if_mbl_data[0].tvalid = int_axis_mbl_data0_tvalid;
    assign axis_if_mbl_data[0].tdata = int_axis_mbl_data0_tdata;
    assign int_axis_mbl_data0_tready = axis_if_mbl_data[0].tready;

    assign axis_if_mbl_data[1].tvalid = int_axis_mbl_data1_tvalid;
    assign axis_if_mbl_data[1].tdata = int_axis_mbl_data1_tdata;
    assign int_axis_mbl_data1_tready = axis_if_mbl_data[1].tready;

    assign axis_if_mbl_data[2].tvalid = int_axis_mbl_data2_tvalid;
    assign axis_if_mbl_data[2].tdata = int_axis_mbl_data2_tdata;
    assign int_axis_mbl_data2_tready = axis_if_mbl_data[2].tready;

    assign axis_if_mbl_data[3].tvalid = int_axis_mbl_data3_tvalid;
    assign axis_if_mbl_data[3].tdata = int_axis_mbl_data3_tdata;
    assign int_axis_mbl_data3_tready = axis_if_mbl_data[3].tready;

    // assign axis_if_mbl_data[4].tvalid = int_axis_mbl_data4_tvalid;
    // assign axis_if_mbl_data[4].tdata = int_axis_mbl_data4_tdata;
    // assign int_axis_mbl_data4_tready = axis_if_mbl_data[4].tready;

    // assign axis_if_mbl_data[5].tvalid = int_axis_mbl_data5_tvalid;
    // assign axis_if_mbl_data[5].tdata = int_axis_mbl_data5_tdata;
    // assign int_axis_mbl_data5_tready = axis_if_mbl_data[5].tready;

    // assign axis_if_mbl_data[6].tvalid = int_axis_mbl_data6_tvalid;
    // assign axis_if_mbl_data[6].tdata = int_axis_mbl_data6_tdata;
    // assign int_axis_mbl_data6_tready = axis_if_mbl_data[6].tready;

    // assign axis_if_mbl_data[7].tvalid = int_axis_mbl_data7_tvalid;
    // assign axis_if_mbl_data[7].tdata = int_axis_mbl_data7_tdata;
    // assign int_axis_mbl_data7_tready = axis_if_mbl_data[7].tready;

    // assign axis_if_mbl_data[8].tvalid = int_axis_mbl_data8_tvalid;
    // assign axis_if_mbl_data[8].tdata = int_axis_mbl_data8_tdata;
    // assign int_axis_mbl_data8_tready = axis_if_mbl_data[8].tready;

    // assign axis_if_mbl_data[9].tvalid = int_axis_mbl_data9_tvalid;
    // assign axis_if_mbl_data[9].tdata = int_axis_mbl_data9_tdata;
    // assign int_axis_mbl_data9_tready = axis_if_mbl_data[9].tready;

    // assign axis_if_mbl_data[10].tvalid = int_axis_mbl_data10_tvalid;
    // assign axis_if_mbl_data[10].tdata = int_axis_mbl_data10_tdata;
    // assign int_axis_mbl_data10_tready = axis_if_mbl_data[10].tready;

    // assign axis_if_mbl_data[11].tvalid = int_axis_mbl_data11_tvalid;
    // assign axis_if_mbl_data[11].tdata = int_axis_mbl_data11_tdata;
    // assign int_axis_mbl_data11_tready = axis_if_mbl_data[11].tready;

    // assign axis_if_mbl_data[12].tvalid = int_axis_mbl_data12_tvalid;
    // assign axis_if_mbl_data[12].tdata = int_axis_mbl_data12_tdata;
    // assign int_axis_mbl_data12_tready = axis_if_mbl_data[12].tready;

    // assign axis_if_mbl_data[13].tvalid = int_axis_mbl_data13_tvalid;
    // assign axis_if_mbl_data[13].tdata = int_axis_mbl_data13_tdata;
    // assign int_axis_mbl_data13_tready = axis_if_mbl_data[13].tready;

    // assign axis_if_mbl_data[14].tvalid = int_axis_mbl_data14_tvalid;
    // assign axis_if_mbl_data[14].tdata = int_axis_mbl_data14_tdata;
    // assign int_axis_mbl_data14_tready = axis_if_mbl_data[14].tready;

    // assign axis_if_mbl_data[15].tvalid = int_axis_mbl_data15_tvalid;
    // assign axis_if_mbl_data[15].tdata = int_axis_mbl_data15_tdata;
    // assign int_axis_mbl_data15_tready = axis_if_mbl_data[15].tready;

    assign int_axis_mc_rptr_tvalid = axis_if_mc_rptr.tvalid;
    assign int_axis_mc_rptr_tdata = axis_if_mc_rptr.tdata;
    assign axis_if_mc_rptr.tready = int_axis_mc_rptr_tready;

    assign int_axis_mc_cv_tvalid = axis_if_mc_cv.tvalid;
    assign int_axis_mc_cv_tdata = axis_if_mc_cv.tdata;
    assign axis_if_mc_cv.tready = int_axis_mc_cv_tready;


    MainWrapper #(
                  .HBM_DATA_WIDTH(HBM_DATA_WIDTH),
                  .HBM_ADDR_WIDTH(HBM_ADDR_WIDTH),
                  .RPTR_WIDTH(RPTR_WIDTH),
                  .ROW_WIDTH(ROW_WIDTH),
                  .COL_WIDTH(COL_WIDTH),
                  .VAL_WIDTH(VAL_WIDTH),
                  .CV_WIDTH(CV_WIDTH),
                  .VAL_LSB(VAL_LSB),
                  .COL_LSB(COL_LSB),
                  .CV_BLK_INFO_WIDTH(CV_BLK_INFO_WIDTH),
                  .MBL_N_HBM_CHANNELS(MBL_N_HBM_CHANNELS),
                  .NNZ_MAX(NNZ_MAX),
                  .ROW_NNZ_MAX(ROW_NNZ_MAX),
                  .ROW_NUM_MAX(ROW_NUM_MAX),
                  .BURST_WIDTH(BURST_WIDTH),
                  .CV_BLK_SIZE(CV_BLK_SIZE),
                  .CV_BLK_IDX_WIDTH(CV_BLK_IDX_WIDTH),
                  .CV_BLK_NUM_MAX(CV_BLK_NUM_MAX),
                  .CV_BLK_NUM_WIDTH(CV_BLK_NUM_WIDTH),
                  .CV_BLK_OFFSET_WIDTH(CV_BLK_OFFSET_WIDTH),
                  .CV_BLK_BASE_WIDTH(CV_BLK_BASE_WIDTH),
                  .RPTR_BLK_SIZE(RPTR_BLK_SIZE),
                  .RPTR_BLK_IDX_WIDTH(RPTR_BLK_IDX_WIDTH),
                  .RPTR_CACHE_ADDR_WIDTH(RPTR_CACHE_ADDR_WIDTH),
                  .RPTR_CACHE_INDEX_WIDTH(RPTR_CACHE_INDEX_WIDTH),
                  .RPTR_CACHE_TAG_WIDTH(RPTR_CACHE_TAG_WIDTH),
                  .RPTR_CACHE_N_WAYS(RPTR_CACHE_N_WAYS),
                  .CV_CACHE_ADDR_WIDTH(CV_CACHE_ADDR_WIDTH),
                  .CV_CACHE_INDEX_WIDTH(CV_CACHE_INDEX_WIDTH),
                  .CV_CACHE_TAG_WIDTH(CV_CACHE_TAG_WIDTH),
                  .CV_CACHE_N_WAYS(CV_CACHE_N_WAYS),
                  .MA_FIFO_ADDR_WIDTH(MA_FIFO_ADDR_WIDTH),
                  .LWMT_N_WAYS(LWMT_N_WAYS),
                  .LWMT_IFIFO_ADDR_WIDTH(LWMT_IFIFO_ADDR_WIDTH),
                  .LWMT_OFIFO_ADDR_WIDTH(LWMT_OFIFO_ADDR_WIDTH),
                  .MT_DATA_WIDTH(MT_DATA_WIDTH),
                  .MT_VAL_LSB(MT_VAL_LSB),
                  .MT_COL_LSB(MT_COL_LSB),
                  .MT_ROW_LSB(MT_ROW_LSB),
                  .MT_TAIL_BIT(MT_TAIL_BIT),
                  .MT_VALID_BIT(MT_VALID_BIT),
                  .MT_CAS_PIPELINED(MT_CAS_PIPELINED),
                  .MT_N_WAYS(MT_N_WAYS),
                  .MT_MERGE_FIFO_LEN(MT_MERGE_FIFO_LEN),
                  .MT_I_CREDIT_WIDTH(MT_I_CREDIT_WIDTH),
                  .MT_O_CREDIT_WIDTH(MT_O_CREDIT_WIDTH),
                  .MT_CREDIT_COUNTER_MAX(MT_CREDIT_COUNTER_MAX),
                  .POSTP_VALUE_WIDTH(POSTP_VALUE_WIDTH),
                  .POSTP_ROW_WIDTH(POSTP_ROW_WIDTH),
                  .POSTP_COL_WIDTH(POSTP_COL_WIDTH),
                  .POSTP_ISTAIL_WIDTH(POSTP_ISTAIL_WIDTH),
                  .POSTP_ISVALID_WIDTH(POSTP_ISVALID_WIDTH),
                  .POSTP_STDATA_WIDTH(POSTP_STDATA_WIDTH),
                  .POSTP_MERGE_WAYS(POSTP_MERGE_WAYS),
                  .POSTP_FINAL_ELEM_WIDTH(POSTP_FINAL_ELEM_WIDTH),
                  .POSTP_VALID_DATA_CNT_WIDTH(POSTP_VALID_DATA_CNT_WIDTH),
                  .POSTP_AL_FIFO_DEPTH(POSTP_AL_FIFO_DEPTH),
                  .POSTP_AL_FIFO_CREDIT_WIDTH(POSTP_AL_FIFO_CREDIT_WIDTH),
                  .POSTP_AL_N_LAYERS(POSTP_AL_N_LAYERS),
                  .POSTP_COO_FIFO_DEPTH(POSTP_COO_FIFO_DEPTH),
                  .POSTP_COO_DATA_WIDTH(POSTP_COO_DATA_WIDTH),
                  .POSTP_COO_FIFO_CREDIT_WIDTH(POSTP_COO_FIFO_CREDIT_WIDTH),
                  .POSTP_PIPE_LINE_STAGES(POSTP_PIPE_LINE_STAGES),
                  .POSTP_PIPE_LINE_STAGES2(POSTP_PIPE_LINE_STAGES2),
                  .POSTP_CAF_FIFO_DEPTH(POSTP_CAF_FIFO_DEPTH),
                  .POSTP_CAF_CREDIT_WIDTH(POSTP_CAF_CREDIT_WIDTH),
                  .POSTP_VALUE_INDEX_FIFO_DEPTH(POSTP_VALUE_INDEX_FIFO_DEPTH),
                  .POSTP_OMI_FIFO_CREDIT_WIDTH(POSTP_OMI_FIFO_CREDIT_WIDTH),
                  .POSTP_POINTER_FIFO_DEPTH(POSTP_POINTER_FIFO_DEPTH),
                  .POSTP_OMP_FIFO_CREDIT_WIDTH(POSTP_OMP_FIFO_CREDIT_WIDTH),
                  .POSTP_DRLI_DEPTH(POSTP_DRLI_DEPTH),
                  .POSTP_DRL_IN_FIFO_CREDIT_WIDTH(POSTP_DRL_IN_FIFO_CREDIT_WIDTH),
                  .POSTP_DRLO_DEPTH(POSTP_DRLO_DEPTH),
                  .POSTP_DRL_OUT_FIFO_CREDIT_WIDTH(POSTP_DRL_OUT_FIFO_CREDIT_WIDTH),
                  .CYCLE_WIDTH(CYCLE_WIDTH),
                  .CYCLE_HALF_WIDTH(CYCLE_HALF_WIDTH))
    main_wrapper (
                  .clk(ap_clk_2),
                  .i_rst(!ap_rst_n_2),
                  .i_max_row(max_row),
                  .o_cycles_lsb(cycles_lsb),
                  .o_cycles_msb(cycles_msb),
                  .axis_if_mal_rptr(axis_if_mal_rptr),
                  .axis_if_mal_cv(axis_if_mal_cv),
                  .axis_if_mal_cv_info(axis_if_mal_cv_info),
                  .axis_if_mbl_addr(axis_if_mbl_addr),
                  .axis_if_mbl_data(axis_if_mbl_data),
                  .axis_if_mc_rptr(axis_if_mc_rptr),
                  .axis_if_mc_cv(axis_if_mc_cv));


    // initial begin
    //     $dumpfile("waveform.vcd");
    //     // dump all variables in the current testbench module
    //     //      and in all other modules instantiated by it
    //     $dumpvars;
    // end

endmodule
