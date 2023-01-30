module FIFOSet #(
                 parameter N_FIFOS    = 2,
                 parameter DATA_WIDTH = 98,
                 parameter ADDR_WIDTH = 8)
    (
     input  wire                            clk,
     input  wire                            i_rst,
     input  wire                            i_wen,
     input  wire [N_FIFOS*DATA_WIDTH-1 : 0] i_data,
     input  wire                            i_ren,
     output wire [N_FIFOS*DATA_WIDTH-1 : 0] o_data,
     output wire                            o_empty);

    wire [N_FIFOS-1 : 0]    sfifo_wen;
    wire [DATA_WIDTH-1 : 0] sfifo_din[N_FIFOS-1 : 0];
    wire [N_FIFOS-1 : 0]    sfifo_ren;
    wire [DATA_WIDTH-1 : 0] sfifo_dout[N_FIFOS-1 : 0];
    wire [N_FIFOS-1 : 0]    sfifo_empty;

    genvar genvar_i;

    generate
        for (genvar_i = 0; genvar_i < N_FIFOS; genvar_i = genvar_i + 1) begin
            assign o_data[genvar_i*DATA_WIDTH +: DATA_WIDTH] = sfifo_dout[genvar_i];
        end
    endgenerate
    assign o_empty = sfifo_empty[0];

    generate
        for (genvar_i = 0; genvar_i < N_FIFOS; genvar_i = genvar_i + 1) begin
            assign sfifo_wen[genvar_i] = i_wen;
            assign sfifo_din[genvar_i] = i_data[genvar_i*DATA_WIDTH +: DATA_WIDTH];
            assign sfifo_ren[genvar_i] = i_ren;

            SyncFIFO #(
                       .DATA_WIDTH(DATA_WIDTH),
                       .ADDR_WIDTH(ADDR_WIDTH))
            sfifo (
                   .clk(clk),
                   .i_rst(i_rst),
                   .i_wen(sfifo_wen[genvar_i]),
                   .i_data(sfifo_din[genvar_i]),
                   .i_ren(sfifo_ren[genvar_i]),
                   .o_data(sfifo_dout[genvar_i]),
                   .o_empty(sfifo_empty[genvar_i]),
                   .o_full());
        end
    endgenerate

endmodule
