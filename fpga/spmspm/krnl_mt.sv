module KrnlMT #(
                parameter ROW_WIDTH      = 32,
                parameter COL_WIDTH      = 32,
                parameter VAL_WIDTH      = 32,
                parameter DATA_WIDTH     = 98,
                parameter VAL_LSB        = 0,
                parameter COL_LSB        = VAL_WIDTH,
                parameter ROW_LSB        = VAL_WIDTH + COL_WIDTH,
                parameter TAIL_BIT       = VAL_WIDTH + COL_WIDTH + ROW_WIDTH,
                parameter VALID_BIT      = VAL_WIDTH + COL_WIDTH + ROW_WIDTH + 1,
                // cas pipelined = yes or no
                parameter CAS_PIPELINED  = "yes",
                // number of input sequences (ways)
                parameter N_WAYS         = 8,
                // merge fifo
                parameter MERGE_FIFO_LEN = 4,
                // credit-based flow control
                parameter MT_I_CREDIT_WIDTH = $clog2(N_WAYS + 1),
                parameter MT_O_CREDIT_WIDTH = $clog2(2 + 1),
                parameter MT_CREDIT_COUNTER_MAX = N_WAYS * MERGE_FIFO_LEN,
                ///// AXI stream
                // parameter AXIS_DIN_WIDTH = ((DATA_WIDTH + 7) / 8) * 8,
                // parameter AXIS_DOUT_WIDTH = ((N_WAYS * DATA_WIDTH + 7) / 8) * 8,
                parameter AXIS_DIN_WIDTH = 2**($clog2(DATA_WIDTH)),
                parameter AXIS_DOUT_WIDTH = 2**($clog2(N_WAYS * DATA_WIDTH)),
                ///// AXI lite
                parameter AXIL_ADDR_WIDTH  = 12,
                // only AXIL_DATA_WIDTH=32 is supported
                parameter AXIL_DATA_WIDTH  = 32,
                // each write strobe signal corresponds to
                // one byte of the write data bus
                // WSTRB[i] = 1 => WDATA[8*i +: 8] contains
                // valid information to be updated in memory
                parameter AXIL_WSTRB_WIDTH = AXIL_DATA_WIDTH / 8,
                // write/read response code
                //   2'b00 (OKAY): normal access success
                //   2'b01 (EXOKAY): exclusive access okay
                //   2'b10 (SLVERR): slave error
                //   2'b11 (DECERR): decode error
                parameter AXIL_RESP_WIDTH  = 2)
    (
     // clock, reset (active-low)
     input  wire                          ap_clk,
     input  wire                          ap_rst_n,
     // AXI stream (slave) interface axis_slv0 (input sequence 0)
     input  wire                          axis_slv0_tvalid,
     output wire                          axis_slv0_tready,
     input  wire [AXIS_DIN_WIDTH-1 : 0]   axis_slv0_tdata,
     // AXI stream (slave) interface axis_slv1 (input sequence 1)
     input  wire                          axis_slv1_tvalid,
     output wire                          axis_slv1_tready,
     input  wire [AXIS_DIN_WIDTH-1 : 0]   axis_slv1_tdata,
     // AXI stream (slave) interface axis_slv2 (input sequence 2)
     input  wire                          axis_slv2_tvalid,
     output wire                          axis_slv2_tready,
     input  wire [AXIS_DIN_WIDTH-1 : 0]   axis_slv2_tdata,
     // AXI stream (slave) interface axis_slv3 (input sequence 3)
     input  wire                          axis_slv3_tvalid,
     output wire                          axis_slv3_tready,
     input  wire [AXIS_DIN_WIDTH-1 : 0]   axis_slv3_tdata,
     // AXI stream (slave) interface axis_slv4 (input sequence 4)
     input  wire                          axis_slv4_tvalid,
     output wire                          axis_slv4_tready,
     input  wire [AXIS_DIN_WIDTH-1 : 0]   axis_slv4_tdata,
     // AXI stream (slave) interface axis_slv5 (input sequence 5)
     input  wire                          axis_slv5_tvalid,
     output wire                          axis_slv5_tready,
     input  wire [AXIS_DIN_WIDTH-1 : 0]   axis_slv5_tdata,
     // AXI stream (slave) interface axis_slv6 (input sequence 6)
     input  wire                          axis_slv6_tvalid,
     output wire                          axis_slv6_tready,
     input  wire [AXIS_DIN_WIDTH-1 : 0]   axis_slv6_tdata,
     // AXI stream (slave) interface axis_slv7 (input sequence 7)
     input  wire                          axis_slv7_tvalid,
     output wire                          axis_slv7_tready,
     input  wire [AXIS_DIN_WIDTH-1 : 0]   axis_slv7_tdata,
     // AXI stream (master) interface axis_mst0 (output sequence)
     output wire                          axis_mst0_tvalid,
     input  wire                          axis_mst0_tready,
     output wire [AXIS_DOUT_WIDTH-1 : 0]  axis_mst0_tdata,
     // AXI lite slave interface
     input  wire                          axil_slv_awvalid,
     output wire                          axil_slv_awready,
     input  wire [AXIL_ADDR_WIDTH-1 : 0]  axil_slv_awaddr,
     input  wire                          axil_slv_wvalid,
     output wire                          axil_slv_wready,
     input  wire [AXIL_DATA_WIDTH-1 : 0]  axil_slv_wdata,
     input  wire [AXIL_WSTRB_WIDTH-1 : 0] axil_slv_wstrb,
     input  wire                          axil_slv_arvalid,
     output wire                          axil_slv_arready,
     input  wire [AXIL_ADDR_WIDTH-1 : 0]  axil_slv_araddr,
     output wire                          axil_slv_rvalid,
     input  wire                          axil_slv_rready,
     output wire [AXIL_DATA_WIDTH-1 : 0]  axil_slv_rdata,
     output wire [AXIL_RESP_WIDTH-1 : 0]  axil_slv_rresp,
     output wire                          axil_slv_bvalid,
     input  wire                          axil_slv_bready,
     output wire [AXIL_RESP_WIDTH-1 : 0]  axil_slv_bresp);


    // AXI lite internal connection signals
    wire                          int_axil_slv_awvalid;
    wire                          int_axil_slv_awready;
    wire [AXIL_ADDR_WIDTH-1 : 0]  int_axil_slv_awaddr;
    wire                          int_axil_slv_wvalid;
    wire                          int_axil_slv_wready;
    wire [AXIL_DATA_WIDTH-1 : 0]  int_axil_slv_wdata;
    wire [AXIL_WSTRB_WIDTH-1 : 0] int_axil_slv_wstrb;
    wire                          int_axil_slv_arvalid;
    wire                          int_axil_slv_arready;
    wire [AXIL_ADDR_WIDTH-1 : 0]  int_axil_slv_araddr;
    wire                          int_axil_slv_rvalid;
    wire                          int_axil_slv_rready;
    wire [AXIL_DATA_WIDTH-1 : 0]  int_axil_slv_rdata;
    wire [AXIL_RESP_WIDTH-1 : 0]  int_axil_slv_rresp;
    wire                          int_axil_slv_bvalid;
    wire                          int_axil_slv_bready;
    wire [AXIL_RESP_WIDTH-1 : 0]  int_axil_slv_bresp;

    wire                          int_axis_slv0_tvalid;
    wire                          int_axis_slv0_tready;
    wire [AXIS_DIN_WIDTH-1 : 0]   int_axis_slv0_tdata;

    wire                          int_axis_slv1_tvalid;
    wire                          int_axis_slv1_tready;
    wire [AXIS_DIN_WIDTH-1 : 0]   int_axis_slv1_tdata;

    wire                          int_axis_slv2_tvalid;
    wire                          int_axis_slv2_tready;
    wire [AXIS_DIN_WIDTH-1 : 0]   int_axis_slv2_tdata;

    wire                          int_axis_slv3_tvalid;
    wire                          int_axis_slv3_tready;
    wire [AXIS_DIN_WIDTH-1 : 0]   int_axis_slv3_tdata;

    wire                          int_axis_slv4_tvalid;
    wire                          int_axis_slv4_tready;
    wire [AXIS_DIN_WIDTH-1 : 0]   int_axis_slv4_tdata;

    wire                          int_axis_slv5_tvalid;
    wire                          int_axis_slv5_tready;
    wire [AXIS_DIN_WIDTH-1 : 0]   int_axis_slv5_tdata;

    wire                          int_axis_slv6_tvalid;
    wire                          int_axis_slv6_tready;
    wire [AXIS_DIN_WIDTH-1 : 0]   int_axis_slv6_tdata;

    wire                          int_axis_slv7_tvalid;
    wire                          int_axis_slv7_tready;
    wire [AXIS_DIN_WIDTH-1 : 0]   int_axis_slv7_tdata;

    wire                          int_axis_mst0_tvalid;
    wire                          int_axis_mst0_tready;
    wire [AXIS_DOUT_WIDTH-1 : 0]  int_axis_mst0_tdata;

    wire                          ap_start;
    wire                          ap_done;
    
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


    // axi stream interface
    axis_if #(.DATA_WIDTH(AXIS_DIN_WIDTH)) axis_if_slave[N_WAYS]();
    axis_if #(.DATA_WIDTH(AXIS_DOUT_WIDTH)) axis_if_master[1]();


    // synchronize AXI lite signals
    axil_clk_converter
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


    // synchronize AXI stream signals (axis_slv0 - input sequence 0)
    axis_clk_converter_slv
      axis_sync_slv0 (
                      // ap_clk domain
                      .s_axis_aresetn(ap_rst_n),
                      .s_axis_aclk(ap_clk),
                      .s_axis_tvalid(axis_slv0_tvalid),
                      .s_axis_tready(axis_slv0_tready),
                      .s_axis_tdata(axis_slv0_tdata),
                      // ap_clk_2 domain
                      .m_axis_aclk(ap_clk_2),
                      .m_axis_aresetn(ap_rst_n_2),
                      .m_axis_tvalid(int_axis_slv0_tvalid),
                      .m_axis_tready(int_axis_slv0_tready),
                      .m_axis_tdata(int_axis_slv0_tdata));

    // synchronize AXI stream signals (axis_slv1 - input sequence 1)
    axis_clk_converter_slv
      axis_sync_slv1 (
                      // ap_clk domain
                      .s_axis_aresetn(ap_rst_n),
                      .s_axis_aclk(ap_clk),
                      .s_axis_tvalid(axis_slv1_tvalid),
                      .s_axis_tready(axis_slv1_tready),
                      .s_axis_tdata(axis_slv1_tdata),
                      // ap_clk_2 domain
                      .m_axis_aclk(ap_clk_2),
                      .m_axis_aresetn(ap_rst_n_2),
                      .m_axis_tvalid(int_axis_slv1_tvalid),
                      .m_axis_tready(int_axis_slv1_tready),
                      .m_axis_tdata(int_axis_slv1_tdata));

    // synchronize AXI stream signals (axis_slv2 - input sequence 2)
    axis_clk_converter_slv
      axis_sync_slv2 (
                      // ap_clk domain
                      .s_axis_aresetn(ap_rst_n),
                      .s_axis_aclk(ap_clk),
                      .s_axis_tvalid(axis_slv2_tvalid),
                      .s_axis_tready(axis_slv2_tready),
                      .s_axis_tdata(axis_slv2_tdata),
                      // ap_clk_2 domain
                      .m_axis_aclk(ap_clk_2),
                      .m_axis_aresetn(ap_rst_n_2),
                      .m_axis_tvalid(int_axis_slv2_tvalid),
                      .m_axis_tready(int_axis_slv2_tready),
                      .m_axis_tdata(int_axis_slv2_tdata));

    // synchronize AXI stream signals (axis_slv3 - input sequence 3)
    axis_clk_converter_slv
      axis_sync_slv3 (
                      // ap_clk domain
                      .s_axis_aresetn(ap_rst_n),
                      .s_axis_aclk(ap_clk),
                      .s_axis_tvalid(axis_slv3_tvalid),
                      .s_axis_tready(axis_slv3_tready),
                      .s_axis_tdata(axis_slv3_tdata),
                      // ap_clk_2 domain
                      .m_axis_aclk(ap_clk_2),
                      .m_axis_aresetn(ap_rst_n_2),
                      .m_axis_tvalid(int_axis_slv3_tvalid),
                      .m_axis_tready(int_axis_slv3_tready),
                      .m_axis_tdata(int_axis_slv3_tdata));

    // synchronize AXI stream signals (axis_slv4 - input sequence 4)
    axis_clk_converter_slv
      axis_sync_slv4 (
                      // ap_clk domain
                      .s_axis_aresetn(ap_rst_n),
                      .s_axis_aclk(ap_clk),
                      .s_axis_tvalid(axis_slv4_tvalid),
                      .s_axis_tready(axis_slv4_tready),
                      .s_axis_tdata(axis_slv4_tdata),
                      // ap_clk_2 domain
                      .m_axis_aclk(ap_clk_2),
                      .m_axis_aresetn(ap_rst_n_2),
                      .m_axis_tvalid(int_axis_slv4_tvalid),
                      .m_axis_tready(int_axis_slv4_tready),
                      .m_axis_tdata(int_axis_slv4_tdata));

    // synchronize AXI stream signals (axis_slv5 - input sequence 5)
    axis_clk_converter_slv
      axis_sync_slv5 (
                      // ap_clk domain
                      .s_axis_aresetn(ap_rst_n),
                      .s_axis_aclk(ap_clk),
                      .s_axis_tvalid(axis_slv5_tvalid),
                      .s_axis_tready(axis_slv5_tready),
                      .s_axis_tdata(axis_slv5_tdata),
                      // ap_clk_2 domain
                      .m_axis_aclk(ap_clk_2),
                      .m_axis_aresetn(ap_rst_n_2),
                      .m_axis_tvalid(int_axis_slv5_tvalid),
                      .m_axis_tready(int_axis_slv5_tready),
                      .m_axis_tdata(int_axis_slv5_tdata));

    // synchronize AXI stream signals (axis_slv6 - input sequence 6)
    axis_clk_converter_slv
      axis_sync_slv6 (
                      // ap_clk domain
                      .s_axis_aresetn(ap_rst_n),
                      .s_axis_aclk(ap_clk),
                      .s_axis_tvalid(axis_slv6_tvalid),
                      .s_axis_tready(axis_slv6_tready),
                      .s_axis_tdata(axis_slv6_tdata),
                      // ap_clk_2 domain
                      .m_axis_aclk(ap_clk_2),
                      .m_axis_aresetn(ap_rst_n_2),
                      .m_axis_tvalid(int_axis_slv6_tvalid),
                      .m_axis_tready(int_axis_slv6_tready),
                      .m_axis_tdata(int_axis_slv6_tdata));

    // synchronize AXI stream signals (axis_slv7 - input sequence 7)
    axis_clk_converter_slv
      axis_sync_slv7 (
                      // ap_clk domain
                      .s_axis_aresetn(ap_rst_n),
                      .s_axis_aclk(ap_clk),
                      .s_axis_tvalid(axis_slv7_tvalid),
                      .s_axis_tready(axis_slv7_tready),
                      .s_axis_tdata(axis_slv7_tdata),
                      // ap_clk_2 domain
                      .m_axis_aclk(ap_clk_2),
                      .m_axis_aresetn(ap_rst_n_2),
                      .m_axis_tvalid(int_axis_slv7_tvalid),
                      .m_axis_tready(int_axis_slv7_tready),
                      .m_axis_tdata(int_axis_slv7_tdata));


    // synchronize AXI stream signals (axis_mst0 - output sequence)
    axis_clk_converter_mst
      axis_sync_mst0 (
                      // ap_clk_2 domain
                      .s_axis_aresetn(ap_rst_n_2),
                      .s_axis_aclk(ap_clk_2),
                      .s_axis_tvalid(int_axis_mst0_tvalid),
                      .s_axis_tready(int_axis_mst0_tready),
                      .s_axis_tdata(int_axis_mst0_tdata),
                      // ap_clk domain
                      .m_axis_aclk(ap_clk),
                      .m_axis_aresetn(ap_rst_n),
                      .m_axis_tvalid(axis_mst0_tvalid),
                      .m_axis_tready(axis_mst0_tready),
                      .m_axis_tdata(axis_mst0_tdata));


    // AXI lite slave interface    
    assign ap_done = 1'b1;

    KrnlMTAXILSlave #(
                      .ADDR_WIDTH(AXIL_ADDR_WIDTH),
                      .DATA_WIDTH(AXIL_DATA_WIDTH),
                      .WSTRB_WIDTH(AXIL_WSTRB_WIDTH),
                      .RESP_WIDTH(AXIL_RESP_WIDTH))
    krnl_mt_axil_slave (
                        .ACLK(ap_clk_2),
                        .ARESETn(ap_rst_n_2),
                        // AXI signals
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


    // merge tree
    assign axis_if_slave[0].tvalid = int_axis_slv0_tvalid;
    assign axis_if_slave[0].tdata = int_axis_slv0_tdata;
    assign int_axis_slv0_tready = axis_if_slave[0].tready;

    assign axis_if_slave[1].tvalid = int_axis_slv1_tvalid;
    assign axis_if_slave[1].tdata = int_axis_slv1_tdata;
    assign int_axis_slv1_tready = axis_if_slave[1].tready;

    assign axis_if_slave[2].tvalid = int_axis_slv2_tvalid;
    assign axis_if_slave[2].tdata = int_axis_slv2_tdata;
    assign int_axis_slv2_tready = axis_if_slave[2].tready;

    assign axis_if_slave[3].tvalid = int_axis_slv3_tvalid;
    assign axis_if_slave[3].tdata = int_axis_slv3_tdata;
    assign int_axis_slv3_tready = axis_if_slave[3].tready;

    assign axis_if_slave[4].tvalid = int_axis_slv4_tvalid;
    assign axis_if_slave[4].tdata = int_axis_slv4_tdata;
    assign int_axis_slv4_tready = axis_if_slave[4].tready;

    assign axis_if_slave[5].tvalid = int_axis_slv5_tvalid;
    assign axis_if_slave[5].tdata = int_axis_slv5_tdata;
    assign int_axis_slv5_tready = axis_if_slave[5].tready;

    assign axis_if_slave[6].tvalid = int_axis_slv6_tvalid;
    assign axis_if_slave[6].tdata = int_axis_slv6_tdata;
    assign int_axis_slv6_tready = axis_if_slave[6].tready;

    assign axis_if_slave[7].tvalid = int_axis_slv7_tvalid;
    assign axis_if_slave[7].tdata = int_axis_slv7_tdata;
    assign int_axis_slv7_tready = axis_if_slave[7].tready;

    assign int_axis_mst0_tvalid = axis_if_master[0].tvalid;
    assign int_axis_mst0_tdata = axis_if_master[0].tdata;
    assign axis_if_master[0].tready = int_axis_mst0_tready;

    MergeTreeWrapper #(
                       .ROW_WIDTH(ROW_WIDTH),
                       .COL_WIDTH(COL_WIDTH),
                       .VAL_WIDTH(VAL_WIDTH),
                       .DATA_WIDTH(DATA_WIDTH),
                       .VAL_LSB(VAL_LSB),
                       .COL_LSB(COL_LSB),
                       .ROW_LSB(ROW_LSB),
                       .TAIL_BIT(TAIL_BIT),
                       .VALID_BIT(VALID_BIT),
                       .CAS_PIPELINED(CAS_PIPELINED),
                       .N_WAYS(N_WAYS),
                       .MERGE_FIFO_LEN(MERGE_FIFO_LEN),
                       .MT_I_CREDIT_WIDTH(MT_I_CREDIT_WIDTH),
                       .MT_O_CREDIT_WIDTH(MT_O_CREDIT_WIDTH),
                       .MT_CREDIT_COUNTER_MAX(MT_CREDIT_COUNTER_MAX))
    mt_wrapper (
                .clk(ap_clk_2),
                .i_rst(!ap_rst_n_2),
                .axis_if_slave(axis_if_slave),
                .axis_if_master(axis_if_master));

endmodule
