// implement synchronous fifo
// using bram (read latency = 1 cycle)
module SyncFIFOBRAM_2 #(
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
     output wire                    o_full,
     output wire                    o_rvalid);

    localparam INIT_WRITE_ADDRESS = (INIT_FILE == "")? 0 : DEPTH;

    // (* ram_style = "block" *)
    (* ram_style = "auto" *)
    reg  [DATA_WIDTH-1 : 0] sfifo[(2**ADDR_WIDTH)-1 : 0];
    reg  [ADDR_WIDTH : 0]   waddr = INIT_WRITE_ADDRESS;
    reg  [ADDR_WIDTH : 0]   raddr = 0;

    reg  [DATA_WIDTH-1 : 0] data_reg;
    reg                     read_valid;

    generate
        if (INIT_FILE != "") begin
            initial begin
                $readmemh(INIT_FILE, sfifo, 0, DEPTH-1);
            end
        end
    endgenerate

    // output signals
    assign o_data   = data_reg;
    assign o_empty  = (waddr == raddr);
    assign o_full   = (waddr[ADDR_WIDTH] != raddr[ADDR_WIDTH]) &&
                      (waddr[ADDR_WIDTH-1 : 0] == raddr[ADDR_WIDTH-1 : 0]);
    assign o_rvalid = read_valid;

    // read
    always @(posedge clk) begin
        if (i_rst) begin
            data_reg   <= 0;
            raddr      <= 0;
            read_valid <= 0;
        end 
        
        else begin 
            if (i_ren && ~o_empty) begin
                data_reg   <= sfifo[raddr[ADDR_WIDTH-1 : 0]];
                raddr      <= raddr + 1;
                read_valid <= 1;
            end

            else begin
                data_reg   <= {DATA_WIDTH{1'b0}};
                read_valid <= 0;
            end
        end
    end

    // write
    always @(posedge clk) begin
        if (i_rst) begin
            waddr <= INIT_WRITE_ADDRESS;
        end else if (i_wen && ~o_full) begin
            sfifo[waddr[ADDR_WIDTH-1 : 0]] <= i_data;
            waddr <= waddr + 1;
        end
    end

endmodule
