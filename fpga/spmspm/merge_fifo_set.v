module MergeFIFOSet #(
                      parameter N_FIFOS    = 2,
                      parameter DATA_WIDTH = 98,
                      parameter ADDR_WIDTH = 8)
    (
     input  wire                                clk,
     input  wire                                i_rst,
     input  wire                                i_wen,
     // i_sel = 0 => write i_data to fifos from 0 to N_FIFOS/2-1
     // i_sel = 1 => write i_data to fifos from N_FIFOS/2 to N_FIFOS-1
     input  wire                                i_sel,
     input  wire [(N_FIFOS/2)*DATA_WIDTH-1 : 0] i_data,
     input  wire [N_FIFOS-1 : 0]                i_ren,
     output wire [N_FIFOS*DATA_WIDTH-1 : 0]     o_data,
     output wire [N_FIFOS-1 : 0]                o_empty);

    wire [N_FIFOS-1 : 0]    sfifo_wen;
    wire [DATA_WIDTH-1 : 0] sfifo_din[N_FIFOS-1 : 0];
    wire [N_FIFOS-1 : 0]    sfifo_ren;
    wire [DATA_WIDTH-1 : 0] sfifo_dout[N_FIFOS-1 : 0];
    wire [N_FIFOS-1 : 0]    sfifo_empty;

    genvar genvar_i;

    generate
        for (genvar_i = 0; genvar_i < N_FIFOS; genvar_i = genvar_i + 1) begin
            assign o_data[genvar_i*DATA_WIDTH +: DATA_WIDTH] = sfifo_dout[genvar_i];
            assign o_empty[genvar_i] = sfifo_empty[genvar_i];
        end
    endgenerate

    generate
        for (genvar_i = 0; genvar_i < N_FIFOS; genvar_i = genvar_i + 1) begin
            if (genvar_i < N_FIFOS/2) begin
                assign sfifo_wen[genvar_i] = i_wen && !i_sel;
                assign sfifo_din[genvar_i] = i_data[genvar_i*DATA_WIDTH +: DATA_WIDTH];
            end else begin
                assign sfifo_wen[genvar_i] = i_wen && i_sel;
                assign sfifo_din[genvar_i] = i_data[(genvar_i-N_FIFOS/2)*DATA_WIDTH +: DATA_WIDTH];
            end
        end
    endgenerate

    generate
        for (genvar_i = 0; genvar_i < N_FIFOS; genvar_i = genvar_i + 1) begin
            // assign sfifo_wen[genvar_i] = (genvar_i < N_FIFOS/2)?
            //                              (i_wen && !i_sel) : (i_wen && i_sel);
            // assign sfifo_din[genvar_i] = (genvar_i < N_FIFOS/2)?
            //                              i_data[genvar_i*DATA_WIDTH +: DATA_WIDTH] :
            //                              i_data[(genvar_i-N_FIFOS/2)*DATA_WIDTH +: DATA_WIDTH];
            assign sfifo_ren[genvar_i] = i_ren[genvar_i];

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
