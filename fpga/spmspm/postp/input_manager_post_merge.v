module InputManagerPostMerge #(
                               parameter MATRIX_FORMAT         = "CSR",
                               parameter VALUE_WIDTH           = 8,
                               parameter ROW_WIDTH             = 32,
                               parameter COL_WIDTH             = 32,
                               parameter MERGE_WAYS            = 8,
                               parameter VALID_DATA_CNT_WIDTH  = $clog2(MERGE_WAYS+1),

                               parameter COO_FIFO_DEPTH        = 16,
                               parameter COO_DATA_WIDTH        = VALUE_WIDTH+ROW_WIDTH+COL_WIDTH+2,
                               parameter COO_FIFO_CREDIT_WIDTH = $clog2(MERGE_WAYS*COO_FIFO_DEPTH+1))
    (
     input  wire                                   clk,
     input  wire                                   rst,

     input  wire                                   impm_input_ren,
     input  wire                                   impm_input_wen,

     input  wire [MERGE_WAYS*COO_DATA_WIDTH-1 : 0] impm_input_coo_data, 

     output wire [MERGE_WAYS*VALUE_WIDTH-1 : 0]    impm_output_value,
     output wire [MERGE_WAYS*ROW_WIDTH-1 : 0]      impm_output_row,
     output wire [MERGE_WAYS*COL_WIDTH-1 : 0]      impm_output_col,
     output wire [MERGE_WAYS-1 : 0]                impm_output_istail,
     output wire [MERGE_WAYS-1 : 0]                impm_output_isvalid,

     output wire                                   impm_output_empty,
     output wire                                   impm_output_full,

     output wire [VALID_DATA_CNT_WIDTH -1 : 0]     impm_output_credit_out,
     output wire                                   impm_output_rvalid);


    localparam COO_VALID_BIT = 0;
    localparam COO_TAIL_BIT = 1;
    localparam COO_COL_LSB = 2;
    localparam COO_ROW_LSB = 2 + COL_WIDTH;
    localparam COO_VAL_LSB = 2 + COL_WIDTH + ROW_WIDTH;

    localparam IFIFO_ADDR_WIDTH = $clog2(COO_FIFO_DEPTH);


    wire                                   ififo_wen;
    wire [MERGE_WAYS*COO_DATA_WIDTH-1 : 0] ififo_din;
    wire                                   ififo_ren;
    wire [MERGE_WAYS*COO_DATA_WIDTH-1 : 0] ififo_dout;
    wire                                   ififo_empty;
    wire                                   ififo_full;

    reg  [VALID_DATA_CNT_WIDTH-1 : 0]      credit_out_reg;
    reg                                    valid_reg;

    genvar genvar_i;


    generate
        for (genvar_i = 0; genvar_i < MERGE_WAYS; genvar_i = genvar_i + 1) begin
            wire [COO_DATA_WIDTH-1 : 0] dout_coo;

            assign dout_coo = ififo_dout[genvar_i*COO_DATA_WIDTH +: COO_DATA_WIDTH];

            assign impm_output_value[genvar_i*VALUE_WIDTH +: VALUE_WIDTH] = dout_coo[COO_VAL_LSB +: VALUE_WIDTH];
            assign impm_output_row[genvar_i*ROW_WIDTH +: ROW_WIDTH] = dout_coo[COO_ROW_LSB +: ROW_WIDTH];
            assign impm_output_col[genvar_i*COL_WIDTH +: COL_WIDTH] = dout_coo[COO_COL_LSB +: COL_WIDTH];
            assign impm_output_istail[genvar_i] = dout_coo[COO_TAIL_BIT];
            assign impm_output_isvalid[genvar_i] = impm_input_ren;
        end
    endgenerate

    assign impm_output_empty = ififo_empty;
    assign impm_output_full = ififo_full;

    assign impm_output_credit_out = credit_out_reg;
    assign impm_output_rvalid = valid_reg;


    always @(posedge clk) begin
        if (rst) begin
            credit_out_reg <= 0;
            valid_reg <= 0;
        end else begin
            credit_out_reg <= (!impm_output_istail[0] && impm_input_ren)? MERGE_WAYS : 0;
            valid_reg <= impm_input_ren;
        end
    end


    assign ififo_wen = impm_input_wen;
    assign ififo_din = impm_input_coo_data;
    assign ififo_ren = impm_input_ren;

    SyncFIFOSRL #(
                  .DATA_WIDTH(MERGE_WAYS*COO_DATA_WIDTH),
                  .ADDR_WIDTH(IFIFO_ADDR_WIDTH))
    ififo (
           .clk(clk),
           .i_rst(rst),
           .i_wen(ififo_wen),
           .i_data(ififo_din),
           .i_ren(ififo_ren),
           .o_data(ififo_dout),
           .o_empty(ififo_empty),
           .o_full(ififo_full));

endmodule
