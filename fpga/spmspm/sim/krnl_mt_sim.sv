import axi_vip_pkg::*;
import axi4stream_vip_pkg::*;
import axis_vip_mst_pkg::*;
import axis_vip_slv_pkg::*;
import axil_vip_mst_pkg::*;


module KrnlMTSim;
    // *************************************************************
    // create clock and reset signals
    
    localparam real CLK_CYCLE  = 3.333; // 300MHz
    localparam real RST_PERIOD = CLK_CYCLE * 2;

    reg  ap_clk = 0;
    reg  ap_rst_n;

    always #(CLK_CYCLE/2) ap_clk = ~ap_clk;

    initial begin
        ap_rst_n = 0;
        #(RST_PERIOD) ap_rst_n = 1;
    end


    // *************************************************************
    // define simulation parameters

    localparam ISEQ_LEN       = 200;
    localparam OSEQ_LEN       = 200;
    
    localparam ROW_WIDTH      = 32;
    localparam COL_WIDTH      = 32;
    localparam VAL_WIDTH      = 32;
    localparam DATA_WIDTH     = 98;
    localparam VAL_LSB        = 0;
    localparam COL_LSB        = VAL_WIDTH;
    localparam ROW_LSB        = VAL_WIDTH + COL_WIDTH;
    localparam TAIL_BIT       = VAL_WIDTH + COL_WIDTH + ROW_WIDTH;
    localparam VALID_BIT      = VAL_WIDTH + COL_WIDTH + ROW_WIDTH + 1;
    // cas pipelined = yes or no
    localparam CAS_PIPELINED  = "yes";
    // number of input sequences (ways)
    localparam N_WAYS         = 8;
    // merge fifo
    localparam MERGE_FIFO_LEN = 4;
    // credit-based flow control
    localparam MT_I_CREDIT_WIDTH = $clog2(N_WAYS + 1);
    localparam MT_O_CREDIT_WIDTH = $clog2(2 + 1);
    localparam MT_CREDIT_COUNTER_MAX = N_WAYS * MERGE_FIFO_LEN;
    ///// AXI stream
    localparam AXIS_DIN_WIDTH = 2**($clog2(DATA_WIDTH));
    localparam AXIS_DOUT_WIDTH = 2**($clog2(N_WAYS * DATA_WIDTH));
    ///// AXI lite
    localparam AXIL_ADDR_WIDTH  = 12;
    // only AXIL_DATA_WIDTH=32 is supported
    localparam AXIL_DATA_WIDTH  = 32;
    // each write strobe signal corresponds to
    // one byte of the write data bus
    // WSTRB[i] = 1 => WDATA[8*i +: 8] contains
    // valid information to be updated in memory
    localparam AXIL_WSTRB_WIDTH = AXIL_DATA_WIDTH / 8;
    // write/read response code
    //   2'b00 (OKAY): normal access success
    //   2'b01 (EXOKAY): exclusive access okay
    //   2'b10 (SLVERR): slave error
    //   2'b11 (DECERR): decode error
    localparam AXIL_RESP_WIDTH  = 2;


    // *************************************************************
    // instantiate modules

    // AXI stream interface for input sequence 0
    wire                          axis_in0_tvalid;
    wire                          axis_in0_tready;
    wire [AXIS_DIN_WIDTH-1 : 0]   axis_in0_tdata;
    // AXI stream interface for input sequence 1
    wire                          axis_in1_tvalid;
    wire                          axis_in1_tready;
    wire [AXIS_DIN_WIDTH-1 : 0]   axis_in1_tdata;
    // AXI stream interface for input sequence 2
    wire                          axis_in2_tvalid;
    wire                          axis_in2_tready;
    wire [AXIS_DIN_WIDTH-1 : 0]   axis_in2_tdata;
    // AXI stream interface for input sequence 3
    wire                          axis_in3_tvalid;
    wire                          axis_in3_tready;
    wire [AXIS_DIN_WIDTH-1 : 0]   axis_in3_tdata;
    // AXI stream interface for input sequence 4
    wire                          axis_in4_tvalid;
    wire                          axis_in4_tready;
    wire [AXIS_DIN_WIDTH-1 : 0]   axis_in4_tdata;
    // AXI stream interface for input sequence 5
    wire                          axis_in5_tvalid;
    wire                          axis_in5_tready;
    wire [AXIS_DIN_WIDTH-1 : 0]   axis_in5_tdata;
    // AXI stream interface for input sequence 6
    wire                          axis_in6_tvalid;
    wire                          axis_in6_tready;
    wire [AXIS_DIN_WIDTH-1 : 0]   axis_in6_tdata;
    // AXI stream interface for input sequence 7
    wire                          axis_in7_tvalid;
    wire                          axis_in7_tready;
    wire [AXIS_DIN_WIDTH-1 : 0]   axis_in7_tdata;
    // AXI stream interface for output sequence
    wire                          axis_out0_tvalid;
    wire                          axis_out0_tready;
    wire [AXIS_DOUT_WIDTH-1 : 0]  axis_out0_tdata;
    // AXI lite interface
    wire                          axil_awvalid;
    wire                          axil_awready;
    wire [AXIL_ADDR_WIDTH-1 : 0]  axil_awaddr;
    wire                          axil_wvalid;
    wire                          axil_wready;
    wire [AXIL_DATA_WIDTH-1 : 0]  axil_wdata;
    wire [AXIL_WSTRB_WIDTH-1 : 0] axil_wstrb;
    wire                          axil_arvalid;
    wire                          axil_arready;
    wire [AXIL_ADDR_WIDTH-1 : 0]  axil_araddr;
    wire                          axil_rvalid;
    wire                          axil_rready;
    wire [AXIL_DATA_WIDTH-1 : 0]  axil_rdata;
    wire [AXIL_RESP_WIDTH-1 : 0]  axil_rresp;
    wire                          axil_bvalid;
    wire                          axil_bready;
    wire [AXIL_RESP_WIDTH-1 : 0]  axil_bresp;


    axis_vip_mst axis_master0 (
                               .aclk(ap_clk),
                               .aresetn(ap_rst_n),
                               .m_axis_tvalid(axis_in0_tvalid),
                               .m_axis_tready(axis_in0_tready),
                               .m_axis_tdata(axis_in0_tdata));

    axis_vip_mst axis_master1 (
                               .aclk(ap_clk),
                               .aresetn(ap_rst_n),
                               .m_axis_tvalid(axis_in1_tvalid),
                               .m_axis_tready(axis_in1_tready),
                               .m_axis_tdata(axis_in1_tdata));

    axis_vip_mst axis_master2 (
                               .aclk(ap_clk),
                               .aresetn(ap_rst_n),
                               .m_axis_tvalid(axis_in2_tvalid),
                               .m_axis_tready(axis_in2_tready),
                               .m_axis_tdata(axis_in2_tdata));

    axis_vip_mst axis_master3 (
                               .aclk(ap_clk),
                               .aresetn(ap_rst_n),
                               .m_axis_tvalid(axis_in3_tvalid),
                               .m_axis_tready(axis_in3_tready),
                               .m_axis_tdata(axis_in3_tdata));

    axis_vip_mst axis_master4 (
                               .aclk(ap_clk),
                               .aresetn(ap_rst_n),
                               .m_axis_tvalid(axis_in4_tvalid),
                               .m_axis_tready(axis_in4_tready),
                               .m_axis_tdata(axis_in4_tdata));

    axis_vip_mst axis_master5 (
                               .aclk(ap_clk),
                               .aresetn(ap_rst_n),
                               .m_axis_tvalid(axis_in5_tvalid),
                               .m_axis_tready(axis_in5_tready),
                               .m_axis_tdata(axis_in5_tdata));

    axis_vip_mst axis_master6 (
                               .aclk(ap_clk),
                               .aresetn(ap_rst_n),
                               .m_axis_tvalid(axis_in6_tvalid),
                               .m_axis_tready(axis_in6_tready),
                               .m_axis_tdata(axis_in6_tdata));

    axis_vip_mst axis_master7 (
                               .aclk(ap_clk),
                               .aresetn(ap_rst_n),
                               .m_axis_tvalid(axis_in7_tvalid),
                               .m_axis_tready(axis_in7_tready),
                               .m_axis_tdata(axis_in7_tdata));

    axis_vip_slv axis_slave0 (
                              .aclk(ap_clk),
                              .aresetn(ap_rst_n),
                              .s_axis_tvalid(axis_out0_tvalid),
                              .s_axis_tready(axis_out0_tready),
                              .s_axis_tdata(axis_out0_tdata));

    axil_vip_mst axil_master (
                              .aclk(ap_clk),
                              .aresetn(ap_rst_n),
                              .m_axi_awaddr(axil_awaddr),
                              .m_axi_awvalid(axil_awvalid),
                              .m_axi_awready(axil_awready),
                              .m_axi_wdata(axil_wdata),
                              .m_axi_wstrb(axil_wstrb),
                              .m_axi_wvalid(axil_wvalid),
                              .m_axi_wready(axil_wready),
                              .m_axi_bresp(axil_bresp),
                              .m_axi_bvalid(axil_bvalid),
                              .m_axi_bready(axil_bready),
                              .m_axi_araddr(axil_araddr),
                              .m_axi_arvalid(axil_arvalid),
                              .m_axi_arready(axil_arready),
                              .m_axi_rdata(axil_rdata),
                              .m_axi_rresp(axil_rresp),
                              .m_axi_rvalid(axil_rvalid),
                              .m_axi_rready(axil_rready));

    KrnlMT #(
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
             .MT_CREDIT_COUNTER_MAX(MT_CREDIT_COUNTER_MAX),
             .AXIS_DIN_WIDTH(AXIS_DIN_WIDTH),
             .AXIS_DOUT_WIDTH(AXIS_DOUT_WIDTH),
             .AXIL_ADDR_WIDTH(AXIL_ADDR_WIDTH),
             .AXIL_DATA_WIDTH(AXIL_DATA_WIDTH),
             .AXIL_WSTRB_WIDTH(AXIL_WSTRB_WIDTH),
             .AXIL_RESP_WIDTH(AXIL_RESP_WIDTH))
    krnl_mt (
             .ap_clk(ap_clk),
             .ap_rst_n(ap_rst_n),
             // axi stream (slave) interfaces for input sequences
             .axis_slv0_tvalid(axis_in0_tvalid),
             .axis_slv0_tready(axis_in0_tready),
             .axis_slv0_tdata(axis_in0_tdata),
             .axis_slv1_tvalid(axis_in1_tvalid),
             .axis_slv1_tready(axis_in1_tready),
             .axis_slv1_tdata(axis_in1_tdata),
             .axis_slv2_tvalid(axis_in2_tvalid),
             .axis_slv2_tready(axis_in2_tready),
             .axis_slv2_tdata(axis_in2_tdata),
             .axis_slv3_tvalid(axis_in3_tvalid),
             .axis_slv3_tready(axis_in3_tready),
             .axis_slv3_tdata(axis_in3_tdata),
             .axis_slv4_tvalid(axis_in4_tvalid),
             .axis_slv4_tready(axis_in4_tready),
             .axis_slv4_tdata(axis_in4_tdata),
             .axis_slv5_tvalid(axis_in5_tvalid),
             .axis_slv5_tready(axis_in5_tready),
             .axis_slv5_tdata(axis_in5_tdata),
             .axis_slv6_tvalid(axis_in6_tvalid),
             .axis_slv6_tready(axis_in6_tready),
             .axis_slv6_tdata(axis_in6_tdata),
             .axis_slv7_tvalid(axis_in7_tvalid),
             .axis_slv7_tready(axis_in7_tready),
             .axis_slv7_tdata(axis_in7_tdata),
             // axi stream (master) interface for output sequence
             .axis_mst0_tvalid(axis_out0_tvalid),
             .axis_mst0_tready(axis_out0_tready),
             .axis_mst0_tdata(axis_out0_tdata),
             // axi lite slave interface
             .axil_slv_awvalid(axil_awvalid),
             .axil_slv_awready(axil_awready),
             .axil_slv_awaddr(axil_awaddr),
             .axil_slv_wvalid(axil_wvalid),
             .axil_slv_wready(axil_wready),
             .axil_slv_wdata(axil_wdata),
             .axil_slv_wstrb(axil_wstrb),
             .axil_slv_arvalid(axil_arvalid),
             .axil_slv_arready(axil_arready),
             .axil_slv_araddr(axil_araddr),
             .axil_slv_rvalid(axil_rvalid),
             .axil_slv_rready(axil_rready),
             .axil_slv_rdata(axil_rdata),
             .axil_slv_rresp(axil_rresp),
             .axil_slv_bvalid(axil_bvalid),
             .axil_slv_bready(axil_bready),
             .axil_slv_bresp(axil_bresp));


    // *************************************************************
    // axi stream masters/slaves for accelerator I/O and axi lite master for accelerator control
    // axis_vip_mst_mst_t is defined in vivado_ip/axis_vip_mst/sim/axis_vip_mst_pkg.sv
    // axis_vip_slv_slv_t is defined in vivado_ip/axis_vip_slv/sim/axis_vip_slv_pkg.sv
    // axil_vip_mst_mst_t is defined in vivado_ip/axil_vip_mst/sim/axil_vip_mst_pkg.sv

    axis_vip_mst_mst_t axis_in0_mst;
    axis_vip_mst_mst_t axis_in1_mst;
    axis_vip_mst_mst_t axis_in2_mst;
    axis_vip_mst_mst_t axis_in3_mst;
    axis_vip_mst_mst_t axis_in4_mst;
    axis_vip_mst_mst_t axis_in5_mst;
    axis_vip_mst_mst_t axis_in6_mst;
    axis_vip_mst_mst_t axis_in7_mst;

    axis_vip_slv_slv_t axis_out0_slv;

    axil_vip_mst_mst_t axil_ctrl_mst;


    ///// initialize VIPs
    task automatic InitVIPs();
        axi4stream_ready_gen axis_ready_rand;

        $display("starting axi stream master for accelerator input 0: axis_in0_mst");
        axis_in0_mst = new("axi_stream_master0", KrnlMTSim.axis_master0.inst.IF);
        axis_in0_mst.start_master();

        $display("starting axi stream master for accelerator input 1: axis_in1_mst");
        axis_in1_mst = new("axi_stream_master1", KrnlMTSim.axis_master1.inst.IF);
        axis_in1_mst.start_master();

        $display("starting axi stream master for accelerator input 2: axis_in2_mst");
        axis_in2_mst = new("axi_stream_master2", KrnlMTSim.axis_master2.inst.IF);
        axis_in2_mst.start_master();

        $display("starting axi stream master for accelerator input 3: axis_in3_mst");
        axis_in3_mst = new("axi_stream_master3", KrnlMTSim.axis_master3.inst.IF);
        axis_in3_mst.start_master();

        $display("starting axi stream master for accelerator input 4: axis_in4_mst");
        axis_in4_mst = new("axi_stream_master4", KrnlMTSim.axis_master4.inst.IF);
        axis_in4_mst.start_master();

        $display("starting axi stream master for accelerator input 5: axis_in5_mst");
        axis_in5_mst = new("axi_stream_master5", KrnlMTSim.axis_master5.inst.IF);
        axis_in5_mst.start_master();

        $display("starting axi stream master for accelerator input 6: axis_in6_mst");
        axis_in6_mst = new("axi_stream_master6", KrnlMTSim.axis_master6.inst.IF);
        axis_in6_mst.start_master();

        $display("starting axi stream master for accelerator input 7: axis_in7_mst");
        axis_in7_mst = new("axi_stream_master7", KrnlMTSim.axis_master7.inst.IF);
        axis_in7_mst.start_master();

        $display("starting axi stream slave for accelerator output: axis_out0_slv");
        axis_out0_slv = new("axi_stream_slave0", KrnlMTSim.axis_slave0.inst.IF);
        axis_out0_slv.start_slave();

        // random back pressure on tready for axi stream slaves
        StreamRandBackpressure(axis_out0_slv);

        $display("starting axi lite master for accelerator control: axil_ctrl_mst");
        axil_ctrl_mst = new("axi_lite_master", KrnlMTSim.axil_master.inst.IF);
        axil_ctrl_mst.start_master();
    endtask


    ///// stream data send
    // system verilog queue: https://www.chipverify.com/systemverilog/systemverilog-queues
    task automatic StreamDataSend (
                                   input  axis_vip_mst_mst_t         axis_mst,
                                   input  bit [AXIS_DIN_WIDTH-1 : 0] xfer_data[$],
                                   input  int                        xfer_data_len);
        int i;
        axi4stream_transaction mst_xfer;
        mst_xfer = axis_mst.driver.create_transaction("axis master transaction");
        for (i = 0; i < xfer_data_len; i = i + 1) begin
            mst_xfer.set_data_beat(xfer_data[i]);
            axis_mst.driver.send(mst_xfer);
        end
    endtask


    ///// stream data receive
    // system verilog queue: https://www.chipverify.com/systemverilog/systemverilog-queues
    task automatic StreamDataRecv(input  axis_vip_slv_slv_t          axis_slv,
                                  inout  bit [AXIS_DOUT_WIDTH-1 : 0] xfer_data[$],
                                  input  int                         xfer_data_len);
        int i;
        bit [AXIS_DOUT_WIDTH-1 : 0] rdata;
        axi4stream_monitor_transaction slv_xfer;
        for (i = 0; i < xfer_data_len; i= i + 1) begin
            axis_slv.monitor.item_collected_port.get(slv_xfer);
            rdata = slv_xfer.get_data_beat();
            xfer_data[i] = rdata;
        end
    endtask


    ///// apply random back pressure on tready for axi stream slaves
    task automatic StreamRandBackpressure (input axis_vip_slv_slv_t axis_slv);
        axi4stream_ready_gen backpressure_rand;
        backpressure_rand = new("axis_random_backpressure");
        backpressure_rand.set_ready_policy(XIL_AXI4STREAM_READY_GEN_RANDOM);
        backpressure_rand.set_low_time_range(0,12);
        backpressure_rand.set_high_time_range(1,12);
        backpressure_rand.set_event_count_range(3,5);
        axis_slv.driver.send_tready(backpressure_rand);
    endtask


    ///// axi lite blocking write (implemented for future use)
    // this task will return when BRESP is obtained from kernel
    task automatic WriteReg (
                             input  bit [AXIL_ADDR_WIDTH-1 : 0] waddr,
                             input  bit [AXIL_DATA_WIDTH-1 : 0] wdata);
        axi_transaction wr_xfer;
        axi_transaction wr_rsp;
        wr_xfer = axil_ctrl_mst.wr_driver.create_transaction("wr_xfer");
        wr_xfer.set_driver_return_item_policy(XIL_AXI_PAYLOAD_RETURN);
        assert(wr_xfer.randomize() with {addr == waddr;});
        wr_xfer.set_data_beat(0, wdata);
        axil_ctrl_mst.wr_driver.send(wr_xfer);
        axil_ctrl_mst.wr_driver.wait_rsp(wr_rsp);
    endtask


    ///// axi lite blocking read (implemented for future use)
    // this task will return when BRESP is obtained from kernel
    task automatic ReadReg (
                            input  bit [AXIL_ADDR_WIDTH-1 : 0] raddr,
                            output bit [AXIL_DATA_WIDTH-1 : 0] rdata);
        axi_transaction rd_xfer;
        axi_transaction rd_rsp;
        bit [AXIL_DATA_WIDTH-1 : 0] rd_value;
        rd_xfer = axil_ctrl_mst.rd_driver.create_transaction("rd_xfer");
        rd_xfer.set_addr(raddr);
        rd_xfer.set_driver_return_item_policy(XIL_AXI_PAYLOAD_RETURN);
        axil_ctrl_mst.rd_driver.send(rd_xfer);
        axil_ctrl_mst.rd_driver.wait_rsp(rd_rsp);
        rd_value = rd_rsp.get_data_beat(0);
        rdata = rd_value;
    endtask


    // *************************************************************
    // simulation logic

    bit  [AXIS_DOUT_WIDTH-1 : 0] oseq_data[0 : OSEQ_LEN-1];
    int                          oseq_file;
    int                          oseq_index;

    genvar genvar_i;


    initial begin
        InitVIPs();
    end


    generate
        for (genvar_i = 0; genvar_i < N_WAYS; genvar_i = genvar_i + 1) begin
            bit  [255:0]                filename;
            bit  [AXIS_DIN_WIDTH-1 : 0] iseq_data[0 : ISEQ_LEN-1];

            initial begin
                $sformat(filename, "datagen/mtdata/iseq_%0d.dat", genvar_i);
                $readmemh(filename, iseq_data, 0, ISEQ_LEN-1);

                @(posedge ap_rst_n);

                if (genvar_i == 0) begin
                    StreamDataSend(axis_in0_mst, iseq_data, ISEQ_LEN);
                end else if (genvar_i == 1) begin
                    StreamDataSend(axis_in1_mst, iseq_data, ISEQ_LEN);
                end else if (genvar_i == 2) begin
                    StreamDataSend(axis_in2_mst, iseq_data, ISEQ_LEN);
                end else if (genvar_i == 3) begin
                    StreamDataSend(axis_in3_mst, iseq_data, ISEQ_LEN);
                end else if (genvar_i == 4) begin
                    StreamDataSend(axis_in4_mst, iseq_data, ISEQ_LEN);
                end else if (genvar_i == 5) begin
                    StreamDataSend(axis_in5_mst, iseq_data, ISEQ_LEN);
                end else if (genvar_i == 6) begin
                    StreamDataSend(axis_in6_mst, iseq_data, ISEQ_LEN);
                end else begin
                    StreamDataSend(axis_in7_mst, iseq_data, ISEQ_LEN);
                end
            end
        end
    endgenerate


    initial begin
        @(posedge ap_rst_n);

        StreamDataRecv(axis_out0_slv, oseq_data, OSEQ_LEN);

        $display("output file: oseq_sim.bin");
        oseq_file = $fopen("oseq_sim.bin", "wb");
        for (oseq_index = 0; oseq_index < OSEQ_LEN; oseq_index = oseq_index + 1) begin
            $fwrite(oseq_file, "%u", oseq_data[oseq_index]);
        end
        $fclose(oseq_file);

        $display("simulation finished");
        $finish;
    end


    // *************************************************************
    // generate waveform (for debug)
    // ref: https://www.referencedesigner.com/tutorials/verilog/verilog_62.php
    initial begin
        $dumpfile("waveform.vcd");
        // dump all variables in current testbench module
        //      and in all other modules instantiated by it
        $dumpvars;
    end

endmodule
