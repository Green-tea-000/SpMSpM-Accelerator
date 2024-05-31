module AdderCell #(
                   parameter VAL_WIDTH = 32)
    (
     input  wire                   clk,
     input  wire                   i_rst,
     // a_ctrl = 1 => dout_a = 0, dout_b = a + b
     // a_ctrl = 0 => dout_a = a, dout_b = b
     input  wire [VAL_WIDTH-1 : 0] i_a,
     input  wire                   i_a_ctrl,
     input  wire                   i_a_valid,
     output wire                   o_a_ready,
     input  wire [VAL_WIDTH-1 : 0] i_b,
     input  wire                   i_b_ctrl,
     input  wire                   i_b_valid,
     output wire                   o_b_ready,
     output wire [VAL_WIDTH-1 : 0] o_dout_a,
     output wire                   o_dout_ctrl_a,
     output wire [VAL_WIDTH-1 : 0] o_dout_b,
     output wire                   o_dout_ctrl_b,
     output wire                   o_dout_valid,
     input  wire                   i_dout_ready);


    localparam CTRL_FIFO_ADDR_WIDTH = 3;


    wire [VAL_WIDTH-1 : 0] a;
    wire [VAL_WIDTH-1 : 0] b;

    wire                   a_ctrl_fifo_wen;
    wire [VAL_WIDTH : 0]   a_ctrl_fifo_din;
    wire                   a_ctrl_fifo_ren;
    wire [VAL_WIDTH : 0]   a_ctrl_fifo_dout;
    wire                   a_ctrl_fifo_empty;
    wire                   a_ctrl_fifo_full;

    wire                   b_ctrl_fifo_wen;
    wire                   b_ctrl_fifo_din;
    wire                   b_ctrl_fifo_ren;
    wire                   b_ctrl_fifo_dout;
    wire                   b_ctrl_fifo_empty;
    wire                   b_ctrl_fifo_full;

    wire                   add_a_tvalid;
    wire                   add_a_tready;
    wire [VAL_WIDTH-1 : 0] add_a_tdata;
    wire                   add_b_tvalid;
    wire                   add_b_tready;
    wire [VAL_WIDTH-1 : 0] add_b_tdata;
    wire                   add_s_tvalid;
    wire                   add_s_tready;
    wire [VAL_WIDTH-1 : 0] add_s_tdata;


    assign o_a_ready = !a_ctrl_fifo_full && add_a_tready;
    assign o_b_ready = !b_ctrl_fifo_full && add_b_tready;

    assign o_dout_a = a_ctrl_fifo_dout[VAL_WIDTH-1 : 0];
    assign o_dout_ctrl_a = a_ctrl_fifo_dout[VAL_WIDTH];

    assign o_dout_b = add_s_tdata;
    assign o_dout_ctrl_b = b_ctrl_fifo_dout;

    // logically, it is guaranteed that when add_s_tvalid = 1,
    // both a_ctrl_fifo_empty and b_ctrl_fifo_empty are zero;
    // thus, "&& !a_ctrl_fifo_empty && !b_ctrl_fifo_empty" can be safely eliminated
    // assign o_dout_valid = add_s_tvalid && !a_ctrl_fifo_empty && !b_ctrl_fifo_empty;
    assign o_dout_valid = add_s_tvalid;


    assign a = (i_a_ctrl)? i_a : 0;
    assign b = i_b;


    assign a_ctrl_fifo_wen = i_a_valid && o_a_ready;
    assign a_ctrl_fifo_din = (i_a_ctrl)? {1'b1, {(VAL_WIDTH){1'b0}}} : {1'b0, i_a};
    assign a_ctrl_fifo_ren = o_dout_valid && i_dout_ready;

    SyncFIFOSRL #(
                  .DATA_WIDTH(1+VAL_WIDTH),
                  .ADDR_WIDTH(CTRL_FIFO_ADDR_WIDTH))
    a_ctrl_fifo (
                 .clk(clk),
                 .i_rst(i_rst),
                 .i_wen(a_ctrl_fifo_wen),
                 .i_data(a_ctrl_fifo_din),
                 .i_ren(a_ctrl_fifo_ren),
                 .o_data(a_ctrl_fifo_dout),
                 .o_empty(a_ctrl_fifo_empty),
                 .o_full(a_ctrl_fifo_full));


    assign b_ctrl_fifo_wen = i_b_valid && o_b_ready;
    assign b_ctrl_fifo_din = i_b_ctrl;
    assign b_ctrl_fifo_ren = a_ctrl_fifo_ren;

    SyncFIFOSRL #(
                  .DATA_WIDTH(1),
                  .ADDR_WIDTH(CTRL_FIFO_ADDR_WIDTH))
    b_ctrl_fifo (
                 .clk(clk),
                 .i_rst(i_rst),
                 .i_wen(b_ctrl_fifo_wen),
                 .i_data(b_ctrl_fifo_din),
                 .i_ren(b_ctrl_fifo_ren),
                 .o_data(b_ctrl_fifo_dout),
                 .o_empty(b_ctrl_fifo_empty),
                 .o_full(b_ctrl_fifo_full));


    assign add_a_tvalid = i_a_valid && !a_ctrl_fifo_full;
    assign add_a_tdata = a;
    assign add_b_tvalid = i_b_valid && !b_ctrl_fifo_full;
    assign add_b_tdata = b;
    assign add_s_tready = i_dout_ready;

    addfp32_0 add (
                   .aclk(clk),
                   .aresetn(!i_rst),
                   .s_axis_a_tvalid(add_a_tvalid),
                   .s_axis_a_tready(add_a_tready),
                   .s_axis_a_tdata(add_a_tdata),
                   .s_axis_b_tvalid(add_b_tvalid),
                   .s_axis_b_tready(add_b_tready),
                   .s_axis_b_tdata(add_b_tdata),
                   .m_axis_result_tvalid(add_s_tvalid),
                   .m_axis_result_tready(add_s_tready),
                   .m_axis_result_tdata(add_s_tdata));

endmodule
