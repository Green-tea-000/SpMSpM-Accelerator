module Multiplier #(
                    parameter VAL_WIDTH = 32)
    (
     input  wire                   clk,
     input  wire                   i_rst,
     input  wire [VAL_WIDTH-1 : 0] i_a,
     input  wire                   i_a_valid,
     output wire                   o_a_ready,
     input  wire [VAL_WIDTH-1 : 0] i_b,
     input  wire                   i_b_valid,
     output wire                   o_b_ready,
     output wire [VAL_WIDTH-1 : 0] o_p,
     output wire                   o_p_valid,
     input  wire                   i_p_ready);


    /******************************************************************/
    // fixed point multiplication

    // localparam OFIFO_ADDR_WIDTH = 3;
    // localparam OFIFO_LEN = 2**OFIFO_ADDR_WIDTH;


    // wire                     ofifo_wen;
    // wire [VAL_WIDTH-1 : 0]   ofifo_din;
    // wire                     ofifo_ren;
    // wire [VAL_WIDTH-1 : 0]   ofifo_dout;
    // wire                     ofifo_empty;

    // reg  [VAL_WIDTH-1 : 0]   a;
    // reg  [VAL_WIDTH-1 : 0]   b;
    // reg  [2*VAL_WIDTH-1 : 0] p_full1, p_full2;
    // reg  [VAL_WIDTH-1 : 0]   p;

    // reg  [OFIFO_ADDR_WIDTH : 0] credit_counter;
    // wire                        ready;
    // wire                        valid;

    // reg                         valid1, valid2, valid3, valid4;


    // assign o_a_ready = ready;
    // assign o_b_ready = ready;
    // assign o_p = ofifo_dout;
    // assign o_p_valid = ofifo_ren;


    // assign ready = (credit_counter > 0);
    // assign valid = i_a_valid && i_b_valid && ready;


    // always @(posedge clk) begin
    //     a <= i_a;
    //     b <= i_b;

    //     p_full1 <= a * b;
    //     p_full2 <= p_full1;

    //     p <= p_full2[VAL_WIDTH-1 : 0];
    // end

    // always @(posedge clk) begin
    //     valid1 <= valid;
    //     valid2 <= valid1;
    //     valid3 <= valid2;
    //     valid4 <= valid3;
    // end

    // always @(posedge clk) begin
    //     if (i_rst) begin
    //         credit_counter <= OFIFO_LEN;
    //     end else begin
    //         if (valid && !ofifo_ren) begin
    //             credit_counter <= credit_counter - 1;
    //         end else if (!valid && ofifo_ren) begin
    //             credit_counter <= credit_counter + 1;
    //         end
    //     end
    // end


    // assign ofifo_wen = valid4;
    // assign ofifo_din = p;
    // assign ofifo_ren = !ofifo_empty && i_p_ready;

    // SyncFIFOSRL #(
    //               .DATA_WIDTH(VAL_WIDTH),
    //               .ADDR_WIDTH(OFIFO_ADDR_WIDTH))
    // ofifo (
    //        .clk(clk),
    //        .i_rst(i_rst),
    //        .i_wen(ofifo_wen),
    //        .i_data(ofifo_din),
    //        .i_ren(ofifo_ren),
    //        .o_data(ofifo_dout),
    //        .o_empty(ofifo_empty),
    //        .o_full());


    /******************************************************************/
    // floating point (32-bit single precision) multiplication
    // using xilinx floating point IP

    mulfp32_1 mul (
                   .aclk(clk),
                   .aresetn(!i_rst),
                   .s_axis_a_tvalid(i_a_valid),
                   .s_axis_a_tready(o_a_ready),
                   .s_axis_a_tdata(i_a),
                   .s_axis_b_tvalid(i_b_valid),
                   .s_axis_b_tready(o_b_ready),
                   .s_axis_b_tdata(i_b),
                   .m_axis_result_tvalid(o_p_valid),
                   .m_axis_result_tready(i_p_ready),
                   .m_axis_result_tdata(o_p));

endmodule
