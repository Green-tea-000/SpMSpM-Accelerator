module CAS #(
             parameter ROW_WIDTH  = 32,
             parameter COL_WIDTH  = 32,
             parameter VAL_WIDTH  = 32,
             // data = <valid bit, tail bit, row index, column index, value>
             parameter DATA_WIDTH = 2 + ROW_WIDTH + COL_WIDTH + VAL_WIDTH,
             parameter VAL_LSB    = 0,
             parameter COL_LSB    = VAL_WIDTH,
             parameter ROW_LSB    = VAL_WIDTH + COL_WIDTH,
             parameter TAIL_BIT   = VAL_WIDTH + COL_WIDTH + ROW_WIDTH,
             parameter VALID_BIT  = VAL_WIDTH + COL_WIDTH + ROW_WIDTH + 1,
             // pipelined = yes or no
             parameter PIPELINED  = "yes")
    (
     input  wire                    clk,
     input  wire                    i_rst,
     input  wire [DATA_WIDTH-1 : 0] i_in1,
     input  wire [DATA_WIDTH-1 : 0] i_in2,
     output wire [DATA_WIDTH-1 : 0] o_out1,
     output wire [DATA_WIDTH-1 : 0] o_out2);

    wire                    is_valid1, is_tail1;
    wire [ROW_WIDTH-1 : 0]  row_index1;
    wire [COL_WIDTH-1 : 0]  col_index1;

    wire                    is_valid2, is_tail2;
    wire [ROW_WIDTH-1 : 0]  row_index2;
    wire [COL_WIDTH-1 : 0]  col_index2;

    reg                     sel;

    wire [DATA_WIDTH-1 : 0] mux1_in1;
    wire [DATA_WIDTH-1 : 0] mux1_in2;
    wire                    mux1_sel;
    wire [DATA_WIDTH-1 : 0] mux1_out;

    wire [DATA_WIDTH-1 : 0] mux2_in1;
    wire [DATA_WIDTH-1 : 0] mux2_in2;
    wire                    mux2_sel;
    wire [DATA_WIDTH-1 : 0] mux2_out;

    assign o_out1 = mux1_out;
    assign o_out2 = mux2_out;

    assign is_valid1  = i_in1[VALID_BIT];
    assign is_tail1   = i_in1[TAIL_BIT];
    assign row_index1 = i_in1[ROW_LSB +: ROW_WIDTH];
    assign col_index1 = i_in1[COL_LSB +: COL_WIDTH];

    assign is_valid2  = i_in2[VALID_BIT];
    assign is_tail2   = i_in2[TAIL_BIT];
    assign row_index2 = i_in2[ROW_LSB +: ROW_WIDTH];
    assign col_index2 = i_in2[COL_LSB +: COL_WIDTH];

    always @(*) begin
        if (is_tail1 && is_tail2) begin
            sel = 0;
        end else if (is_tail1) begin
            sel = 1;
        end else if (is_tail2) begin
            sel = 0;
        end else begin
            if (is_valid1 && is_valid2) begin
                sel = ((row_index1 < row_index2) ||
                       (row_index1 == row_index2 && col_index1 <= col_index2))? 0 : 1;
            end else if (is_valid1) begin
                sel = 1;
            end else if (is_valid2) begin
                sel = 0;
            end else begin
                sel = 0;
            end
        end
    end

    generate
        if (PIPELINED == "yes") begin
            reg  [DATA_WIDTH-1 : 0] preg_in1;
            reg  [DATA_WIDTH-1 : 0] preg_in2;
            reg                     preg_sel;

            always @(clk) begin
                if (i_rst) begin
                    preg_in1 <= 0;
                    preg_in2 <= 0;
                    preg_sel <= 0;
                end else begin
                    preg_in1 <= i_in1;
                    preg_in2 <= i_in2;
                    preg_sel <= sel;
                end
            end

            assign mux1_in1 = preg_in1;
            assign mux1_in2 = preg_in2;
            assign mux1_sel = preg_sel;

            assign mux2_in1 = preg_in2;
            assign mux2_in2 = preg_in1;
            assign mux2_sel = preg_sel;
        end else begin
            assign mux1_in1 = i_in1;
            assign mux1_in2 = i_in2;
            assign mux1_sel = sel;

            assign mux2_in1 = i_in2;
            assign mux2_in2 = i_in1;
            assign mux2_sel = sel;
        end
    endgenerate

    Mux2to1 #(
              .DATA_WIDTH(DATA_WIDTH))
    mux1 (
          .i_in1(mux1_in1),
          .i_in2(mux1_in2),
          .i_sel(mux1_sel),
          .o_out(mux1_out));

    Mux2to1 #(
              .DATA_WIDTH(DATA_WIDTH))
    mux2 (
          .i_in1(mux2_in1),
          .i_in2(mux2_in2),
          .i_sel(mux2_sel),
          .o_out(mux2_out));

endmodule
