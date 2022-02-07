// implement synchronous fifo
// using bram (read latency = 1 cycle)
module SyncFIFOBRAM #(
                      parameter INIT_FILE  = "",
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
     output wire                    o_full);

    localparam INIT_WRITE_ADDRESS = (INIT_FILE == "")? 0 : DEPTH;

    (* ram_style = "block" *)
    reg  [DATA_WIDTH-1 : 0] sfifo[(2**ADDR_WIDTH)-1 : 0];
    reg  [ADDR_WIDTH : 0]   waddr = INIT_WRITE_ADDRESS;
    reg  [ADDR_WIDTH : 0]   raddr = 0;

    reg  [DATA_WIDTH-1 : 0] data_reg;

    generate
        if (INIT_FILE != "") begin
            initial begin
                $readmemh(INIT_FILE, sfifo, 0, DEPTH-1);
            end
        end
    endgenerate

    // output signals
    assign o_data  = data_reg;
    assign o_empty = (waddr == raddr);
    assign o_full  = (waddr[ADDR_WIDTH] != raddr[ADDR_WIDTH]) &&
                     (waddr[ADDR_WIDTH-1 : 0] == raddr[ADDR_WIDTH-1 : 0]);

    // read
    always @(posedge clk) begin
        if (i_rst) begin
            data_reg <= 0;
            raddr <= 0;
        end else if (i_ren) begin
            data_reg <= sfifo[raddr[ADDR_WIDTH-1 : 0]];
            raddr <= raddr + 1;
        end
    end

    // write
    always @(posedge clk) begin
        if (i_rst) begin
            waddr <= INIT_WRITE_ADDRESS;
        end else if (i_wen) begin
            sfifo[waddr[ADDR_WIDTH-1 : 0]] <= i_data;
            waddr <= waddr + 1;
        end
    end

endmodule
