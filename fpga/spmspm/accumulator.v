module Accumulator #(
                     parameter PMCU_ID    = 0,
                     parameter DATA_WIDTH = 32)
    (
     input  wire                    clk,
     input  wire                    i_rst,
     input  wire [DATA_WIDTH-1 : 0] i_din,
     input  wire                    i_din_valid,
     input  wire                    i_din_last,
     output wire                    o_din_ready,
     output wire [DATA_WIDTH-1 : 0] o_dout,
     output wire                    o_dout_valid,
     output wire                    o_dout_last,
     input  wire                    i_dout_ready);


    /******************************************************************/
    // fixed point accumulation

    // localparam IFIFO_ADDR_WIDTH = 3;
    // localparam IFIFO_DATA_WIDTH = DATA_WIDTH + 1;

    // wire                          ififo_wen;
    // wire [IFIFO_DATA_WIDTH-1 : 0] ififo_din;
    // wire                          ififo_ren;
    // wire [IFIFO_DATA_WIDTH-1 : 0] ififo_dout;
    // wire                          ififo_empty;
    // wire                          ififo_full;

    // wire                          ififo_ready;
    // wire                          ififo_valid;
    // wire [DATA_WIDTH-1 : 0]       ififo_dout_data;
    // wire                          ififo_dout_last;

    // reg  [DATA_WIDTH-1 : 0]       reg_data;
    // reg                           reg_data_valid;
    // reg                           reg_data_last;


    // assign o_din_ready = ififo_ready;
    // assign o_dout = reg_data;
    // assign o_dout_valid = reg_data_valid && reg_data_last;
    // assign o_dout_last = reg_data_last;


    // assign ififo_ready = !ififo_full;
    // assign ififo_valid = !ififo_empty;

    // assign ififo_wen = i_din_valid && ififo_ready;
    // assign ififo_din = {i_din, i_din_last};
    // assign ififo_ren = ififo_valid && (!reg_data_valid || i_dout_ready);

    // assign {ififo_dout_data, ififo_dout_last} = ififo_dout;

    // SyncFIFOSRL #(
    //               .DATA_WIDTH(IFIFO_DATA_WIDTH),
    //               .ADDR_WIDTH(IFIFO_ADDR_WIDTH))
    // ififo (
    //        .clk(clk),
    //        .i_rst(i_rst),
    //        .i_wen(ififo_wen),
    //        .i_data(ififo_din),
    //        .i_ren(ififo_ren),
    //        .o_data(ififo_dout),
    //        .o_empty(ififo_empty),
    //        .o_full(ififo_full));

    // always @(posedge clk) begin
    //     if (i_rst) begin
    //         reg_data <= 0;
    //         reg_data_valid <= 0;
    //         reg_data_last <= 0;
    //     end else begin
    //         if (ififo_valid && (!reg_data_valid || i_dout_ready)) begin
    //             reg_data_valid <= 1;
    //             reg_data_last <= ififo_dout_last;
    //             if (!reg_data_valid || reg_data_last) begin
    //                 reg_data <= ififo_dout_data;
    //             end else begin
    //                 reg_data <= reg_data + ififo_dout_data;
    //             end
    //         end else if (reg_data_valid && reg_data_last && i_dout_ready) begin
    //             reg_data_valid <= 0;
    //         end
    //     end
    // end


    // // reg  [31:0] debug_counter = 0;
    // // always @(posedge clk) begin
    // //     if (PMCU_ID == 0) begin
    // //         if (ififo_wen) begin
    // //             $display("[accumulator.v] incoming data (PMCU %0d)", PMCU_ID);
    // //             $display("  value = %0d", i_din);
    // //             $display("  last  = %0d", i_din_last);

    // //             debug_counter <= debug_counter + 1;
    // //             if (debug_counter == 9) begin
    // //                 $finish;
    // //             end
    // //         end
    // //     end
    // // end


    // // reg  [31:0] debug_counter = 0;
    // // always @(posedge clk) begin
    // //     if (PMCU_ID == 0) begin
    // //         if (reg_data_valid && reg_data_last) begin
    // //             $display("[accumulator.v] outcoming data (PMCU %0d)", PMCU_ID);
    // //             $display("  value = %0d", reg_data);
    // //             $display("  last  = %0d", reg_data_last);

    // //             debug_counter <= debug_counter + 1;
    // //             if (debug_counter == 9) begin
    // //                 $finish;
    // //             end
    // //         end
    // //     end
    // // end


    /******************************************************************/
    // floating point (32-bit single precision) accumulation
    // using xilinx floating point IP

    accfp32_1 acc (
                   .aclk(clk),
                   .aresetn(!i_rst),
                   .s_axis_a_tvalid(i_din_valid),
                   .s_axis_a_tready(o_din_ready),
                   .s_axis_a_tdata(i_din),
                   .s_axis_a_tlast(i_din_last),
                   .m_axis_result_tvalid(o_dout_valid),
                   .m_axis_result_tready(i_dout_ready),
                   .m_axis_result_tdata(o_dout),
                   .m_axis_result_tlast(o_dout_last));

endmodule
