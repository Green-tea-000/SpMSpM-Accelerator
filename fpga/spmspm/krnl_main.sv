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
    parameter NNZ_MAX                   = 16000000,
    parameter ROW_NNZ_MAX               = 20000,
    parameter ROW_NUM_MAX               = 5000000, // must be <= 2**ROW_WIDTH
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
    parameter RPTR_CACHE_INDEX_WIDTH    = 8,
    parameter RPTR_CACHE_TAG_WIDTH      = RPTR_CACHE_ADDR_WIDTH-RPTR_CACHE_INDEX_WIDTH-RPTR_BLK_IDX_WIDTH,
    parameter RPTR_CACHE_N_WAYS         = 2,
    // column-value cache
    parameter int CV_CACHE_ADDR_WIDTH   = $clog2(NNZ_MAX),
    parameter CV_CACHE_INDEX_WIDTH      = 8,
    parameter CV_CACHE_TAG_WIDTH        = CV_CACHE_ADDR_WIDTH-CV_CACHE_INDEX_WIDTH-CV_BLK_IDX_WIDTH,
    parameter CV_CACHE_N_WAYS           = 2,
    ////// PMCUs
    // lightweight merge tree (LWMT): LWMT_N_WAYS must be a power of 2
    parameter LWMT_N_WAYS               = 4,
    parameter LWMT_IFIFO_ADDR_WIDTH     = 3,
    parameter LWMT_OFIFO_ADDR_WIDTH     = 12,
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
    parameter MT_CAS_PIPELINED          = "yes",
    parameter MT_N_WAYS                 = 8,
    parameter MT_MERGE_FIFO_LEN         = 4,
    parameter int MT_I_CREDIT_WIDTH     = $clog2(MT_N_WAYS + 1),
    parameter int MT_O_CREDIT_WIDTH     = $clog2(2 + 1),
    parameter MT_CREDIT_COUNTER_MAX     = MT_N_WAYS * MT_MERGE_FIFO_LEN,
    ////// AXI stream
    parameter AXIS_MAL_RPTR_WIDTH       = HBM_DATA_WIDTH,
    parameter AXIS_MAL_CV_WIDTH         = HBM_DATA_WIDTH,
    parameter AXIS_MAL_CV_INFO_WIDTH    = CV_BLK_INFO_WIDTH,
    parameter AXIS_MBL_ADDR_WIDTH       = HBM_ADDR_WIDTH,
    parameter AXIS_MBL_DATA_WIDTH       = HBM_DATA_WIDTH,
    parameter int AXIS_DOUT_WIDTH       = HBM_DATA_WIDTH,//2**($clog2(MT_DATA_WIDTH)),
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
     // AXI stream (master) interface axis_dout0 (data output to HBM)
     output wire                                axis_dout0_tvalid,
     input  wire                                axis_dout0_tready,
     output wire [AXIS_DOUT_WIDTH-1 : 0]        axis_dout0_tdata,
     // AXI stream (master) interface axis_dout1 (data output to HBM)
     output wire                                axis_dout1_tvalid,
     input  wire                                axis_dout1_tready,
     output wire [AXIS_DOUT_WIDTH-1 : 0]        axis_dout1_tdata,
     // AXI stream (master) interface axis_dout2 (data output to HBM)
     output wire                                axis_dout2_tvalid,
     input  wire                                axis_dout2_tready,
     output wire [AXIS_DOUT_WIDTH-1 : 0]        axis_dout2_tdata,
     // AXI stream (master) interface axis_dout3 (data output to HBM)
     output wire                                axis_dout3_tvalid,
     input  wire                                axis_dout3_tready,
     output wire [AXIS_DOUT_WIDTH-1 : 0]        axis_dout3_tdata,
     // AXI stream (master) interface axis_dout4 (data output to HBM)
     output wire                                axis_dout4_tvalid,
     input  wire                                axis_dout4_tready,
     output wire [AXIS_DOUT_WIDTH-1 : 0]        axis_dout4_tdata,
     // AXI stream (master) interface axis_dout5 (data output to HBM)
     output wire                                axis_dout5_tvalid,
     input  wire                                axis_dout5_tready,
     output wire [AXIS_DOUT_WIDTH-1 : 0]        axis_dout5_tdata,
     // AXI stream (master) interface axis_dout6 (data output to HBM)
     output wire                                axis_dout6_tvalid,
     input  wire                                axis_dout6_tready,
     output wire [AXIS_DOUT_WIDTH-1 : 0]        axis_dout6_tdata,
     // AXI stream (master) interface axis_dout7 (data output to HBM)
     output wire                                axis_dout7_tvalid,
     input  wire                                axis_dout7_tready,
     output wire [AXIS_DOUT_WIDTH-1 : 0]        axis_dout7_tdata,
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

    wire                                int_axis_dout0_tvalid;
    wire                                int_axis_dout0_tready;
    wire [AXIS_DOUT_WIDTH-1 : 0]        int_axis_dout0_tdata;

    wire                                int_axis_dout1_tvalid;
    wire                                int_axis_dout1_tready;
    wire [AXIS_DOUT_WIDTH-1 : 0]        int_axis_dout1_tdata;

    wire                                int_axis_dout2_tvalid;
    wire                                int_axis_dout2_tready;
    wire [AXIS_DOUT_WIDTH-1 : 0]        int_axis_dout2_tdata;

    wire                                int_axis_dout3_tvalid;
    wire                                int_axis_dout3_tready;
    wire [AXIS_DOUT_WIDTH-1 : 0]        int_axis_dout3_tdata;

    wire                                int_axis_dout4_tvalid;
    wire                                int_axis_dout4_tready;
    wire [AXIS_DOUT_WIDTH-1 : 0]        int_axis_dout4_tdata;

    wire                                int_axis_dout5_tvalid;
    wire                                int_axis_dout5_tready;
    wire [AXIS_DOUT_WIDTH-1 : 0]        int_axis_dout5_tdata;

    wire                                int_axis_dout6_tvalid;
    wire                                int_axis_dout6_tready;
    wire [AXIS_DOUT_WIDTH-1 : 0]        int_axis_dout6_tdata;

    wire                                int_axis_dout7_tvalid;
    wire                                int_axis_dout7_tready;
    wire [AXIS_DOUT_WIDTH-1 : 0]        int_axis_dout7_tdata;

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

    axis_if #(.DATA_WIDTH(AXIS_DOUT_WIDTH)) axis_if_dout[MT_N_WAYS]();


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

    axis_cdc_sync_dout
      axis_sync_dout0 (
                       // ap_clk_2 domain
                       .s_axis_aresetn(ap_rst_n_2),
                       .s_axis_aclk(ap_clk_2),
                       .s_axis_tvalid(int_axis_dout0_tvalid),
                       .s_axis_tready(int_axis_dout0_tready),
                       .s_axis_tdata(int_axis_dout0_tdata),
                       // ap_clk domain
                       .m_axis_aclk(ap_clk),
                       .m_axis_aresetn(ap_rst_n),
                       .m_axis_tvalid(axis_dout0_tvalid),
                       .m_axis_tready(axis_dout0_tready),
                       .m_axis_tdata(axis_dout0_tdata));

    axis_cdc_sync_dout
      axis_sync_dout1 (
                       // ap_clk_2 domain
                       .s_axis_aresetn(ap_rst_n_2),
                       .s_axis_aclk(ap_clk_2),
                       .s_axis_tvalid(int_axis_dout1_tvalid),
                       .s_axis_tready(int_axis_dout1_tready),
                       .s_axis_tdata(int_axis_dout1_tdata),
                       // ap_clk domain
                       .m_axis_aclk(ap_clk),
                       .m_axis_aresetn(ap_rst_n),
                       .m_axis_tvalid(axis_dout1_tvalid),
                       .m_axis_tready(axis_dout1_tready),
                       .m_axis_tdata(axis_dout1_tdata));

    axis_cdc_sync_dout
      axis_sync_dout2 (
                       // ap_clk_2 domain
                       .s_axis_aresetn(ap_rst_n_2),
                       .s_axis_aclk(ap_clk_2),
                       .s_axis_tvalid(int_axis_dout2_tvalid),
                       .s_axis_tready(int_axis_dout2_tready),
                       .s_axis_tdata(int_axis_dout2_tdata),
                       // ap_clk domain
                       .m_axis_aclk(ap_clk),
                       .m_axis_aresetn(ap_rst_n),
                       .m_axis_tvalid(axis_dout2_tvalid),
                       .m_axis_tready(axis_dout2_tready),
                       .m_axis_tdata(axis_dout2_tdata));

    axis_cdc_sync_dout
      axis_sync_dout3 (
                       // ap_clk_2 domain
                       .s_axis_aresetn(ap_rst_n_2),
                       .s_axis_aclk(ap_clk_2),
                       .s_axis_tvalid(int_axis_dout3_tvalid),
                       .s_axis_tready(int_axis_dout3_tready),
                       .s_axis_tdata(int_axis_dout3_tdata),
                       // ap_clk domain
                       .m_axis_aclk(ap_clk),
                       .m_axis_aresetn(ap_rst_n),
                       .m_axis_tvalid(axis_dout3_tvalid),
                       .m_axis_tready(axis_dout3_tready),
                       .m_axis_tdata(axis_dout3_tdata));

    axis_cdc_sync_dout
      axis_sync_dout4 (
                       // ap_clk_2 domain
                       .s_axis_aresetn(ap_rst_n_2),
                       .s_axis_aclk(ap_clk_2),
                       .s_axis_tvalid(int_axis_dout4_tvalid),
                       .s_axis_tready(int_axis_dout4_tready),
                       .s_axis_tdata(int_axis_dout4_tdata),
                       // ap_clk domain
                       .m_axis_aclk(ap_clk),
                       .m_axis_aresetn(ap_rst_n),
                       .m_axis_tvalid(axis_dout4_tvalid),
                       .m_axis_tready(axis_dout4_tready),
                       .m_axis_tdata(axis_dout4_tdata));

    axis_cdc_sync_dout
      axis_sync_dout5 (
                       // ap_clk_2 domain
                       .s_axis_aresetn(ap_rst_n_2),
                       .s_axis_aclk(ap_clk_2),
                       .s_axis_tvalid(int_axis_dout5_tvalid),
                       .s_axis_tready(int_axis_dout5_tready),
                       .s_axis_tdata(int_axis_dout5_tdata),
                       // ap_clk domain
                       .m_axis_aclk(ap_clk),
                       .m_axis_aresetn(ap_rst_n),
                       .m_axis_tvalid(axis_dout5_tvalid),
                       .m_axis_tready(axis_dout5_tready),
                       .m_axis_tdata(axis_dout5_tdata));

    axis_cdc_sync_dout
      axis_sync_dout6 (
                       // ap_clk_2 domain
                       .s_axis_aresetn(ap_rst_n_2),
                       .s_axis_aclk(ap_clk_2),
                       .s_axis_tvalid(int_axis_dout6_tvalid),
                       .s_axis_tready(int_axis_dout6_tready),
                       .s_axis_tdata(int_axis_dout6_tdata),
                       // ap_clk domain
                       .m_axis_aclk(ap_clk),
                       .m_axis_aresetn(ap_rst_n),
                       .m_axis_tvalid(axis_dout6_tvalid),
                       .m_axis_tready(axis_dout6_tready),
                       .m_axis_tdata(axis_dout6_tdata));

    axis_cdc_sync_dout
      axis_sync_dout7 (
                       // ap_clk_2 domain
                       .s_axis_aresetn(ap_rst_n_2),
                       .s_axis_aclk(ap_clk_2),
                       .s_axis_tvalid(int_axis_dout7_tvalid),
                       .s_axis_tready(int_axis_dout7_tready),
                       .s_axis_tdata(int_axis_dout7_tdata),
                       // ap_clk domain
                       .m_axis_aclk(ap_clk),
                       .m_axis_aresetn(ap_rst_n),
                       .m_axis_tvalid(axis_dout7_tvalid),
                       .m_axis_tready(axis_dout7_tready),
                       .m_axis_tdata(axis_dout7_tdata));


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
                          .ap_done(ap_done));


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

    assign int_axis_dout0_tvalid = axis_if_dout[0].tvalid;
    assign int_axis_dout0_tdata = axis_if_dout[0].tdata;
    assign axis_if_dout[0].tready = int_axis_dout0_tready;

    assign int_axis_dout1_tvalid = axis_if_dout[1].tvalid;
    assign int_axis_dout1_tdata = axis_if_dout[1].tdata;
    assign axis_if_dout[1].tready = int_axis_dout1_tready;

    assign int_axis_dout2_tvalid = axis_if_dout[2].tvalid;
    assign int_axis_dout2_tdata = axis_if_dout[2].tdata;
    assign axis_if_dout[2].tready = int_axis_dout2_tready;

    assign int_axis_dout3_tvalid = axis_if_dout[3].tvalid;
    assign int_axis_dout3_tdata = axis_if_dout[3].tdata;
    assign axis_if_dout[3].tready = int_axis_dout3_tready;

    assign int_axis_dout4_tvalid = axis_if_dout[4].tvalid;
    assign int_axis_dout4_tdata = axis_if_dout[4].tdata;
    assign axis_if_dout[4].tready = int_axis_dout4_tready;

    assign int_axis_dout5_tvalid = axis_if_dout[5].tvalid;
    assign int_axis_dout5_tdata = axis_if_dout[5].tdata;
    assign axis_if_dout[5].tready = int_axis_dout5_tready;

    assign int_axis_dout6_tvalid = axis_if_dout[6].tvalid;
    assign int_axis_dout6_tdata = axis_if_dout[6].tdata;
    assign axis_if_dout[6].tready = int_axis_dout6_tready;

    assign int_axis_dout7_tvalid = axis_if_dout[7].tvalid;
    assign int_axis_dout7_tdata = axis_if_dout[7].tdata;
    assign axis_if_dout[7].tready = int_axis_dout7_tready;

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
                  .MT_CREDIT_COUNTER_MAX(MT_CREDIT_COUNTER_MAX))
    main_wrapper (
                  .clk(ap_clk_2),
                  .i_rst(!ap_rst_n_2),
                  .axis_if_mal_rptr(axis_if_mal_rptr),
                  .axis_if_mal_cv(axis_if_mal_cv),
                  .axis_if_mal_cv_info(axis_if_mal_cv_info),
                  .axis_if_mbl_addr(axis_if_mbl_addr),
                  .axis_if_mbl_data(axis_if_mbl_data),
                  .axis_if_dout(axis_if_dout));

endmodule
