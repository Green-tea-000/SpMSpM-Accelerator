module SyncFIFOPostP #(
                       parameter DEPTH      = 32,
                       parameter DATA_WIDTH = 8,
                       parameter ADDR_WIDTH = $clog2(DEPTH))
    (
     input  wire                    clk,
     input  wire                    i_rst,
     input  wire                    i_wen,
     input  wire [DATA_WIDTH-1 : 0] i_data,
     input  wire                    i_ren,
     output wire [DATA_WIDTH-1 : 0] o_data,
     output wire                    o_empty,
     output wire                    o_full,
     output wire                    o_rvalid);

    wire                    int_fifo_wen;
    wire [DATA_WIDTH-1 : 0] int_fifo_din;
    wire                    int_fifo_ren;
    wire [DATA_WIDTH-1 : 0] int_fifo_dout;
    wire                    int_fifo_empty;
    wire                    int_fifo_full;

    reg  [DATA_WIDTH-1 : 0] dout = 0;
    reg                     dout_valid = 0;

    assign o_data = dout;
    assign o_empty = int_fifo_empty;
    assign o_full = int_fifo_full;
    assign o_rvalid = dout_valid;

    assign int_fifo_wen = (i_wen && !int_fifo_full);
    assign int_fifo_din = i_data;
    assign int_fifo_ren = (i_ren && !int_fifo_empty);

    SyncFIFOSRL #(
                  .DATA_WIDTH(DATA_WIDTH),
                  .ADDR_WIDTH(ADDR_WIDTH))
    int_fifo (
              .clk(clk),
              .i_rst(i_rst),
              .i_wen(int_fifo_wen),
              .i_data(int_fifo_din),
              .i_ren(int_fifo_ren),
              .o_data(int_fifo_dout),
              .o_empty(int_fifo_empty),
              .o_full(int_fifo_full));


    always @(posedge clk) begin
        if (int_fifo_ren) begin
            dout <= int_fifo_dout;
            dout_valid <= 1;
        end else begin
            dout <= 0;
            dout_valid <= 0;
        end
    end

endmodule
