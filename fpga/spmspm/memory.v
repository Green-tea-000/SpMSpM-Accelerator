/********************************************************************************/
// memory with two ports: one read port and one write port
// the read port is synchronous
// using BRAMs
module MemoryBRAM #(
                    parameter ADDR_WIDTH = 3,
                    parameter DATA_WIDTH = 8)
    (
     input  wire                    clk,
     input  wire                    i_rst,
     input  wire                    i_ren,
     input  wire                    i_wen,
     input  wire [ADDR_WIDTH-1 : 0] i_raddr,
     input  wire [ADDR_WIDTH-1 : 0] i_waddr,
     input  wire [DATA_WIDTH-1 : 0] i_data,
     output wire [DATA_WIDTH-1 : 0] o_data);

    localparam MEM_DEPTH = 2**ADDR_WIDTH;

    (* ram_style = "block" *)
    reg  [DATA_WIDTH-1 : 0] mem[MEM_DEPTH-1 : 0];
    reg  [DATA_WIDTH-1 : 0] data;

    integer i;

    initial begin
        for (i = 0; i < MEM_DEPTH; i = i + 1) begin
            mem[i] = 0;
        end
    end

    assign o_data = data;

    // read
    always @(posedge clk) begin
        if (i_rst) begin
            data <= 0;
        end else begin
            if (i_ren) begin
                data <= mem[i_raddr];
            end
        end
    end

    // write
    always @(posedge clk) begin
        if (i_wen) begin
            mem[i_waddr] <= i_data;
        end
    end

endmodule

/********************************************************************************/
// memory with two ports: one read port and one write port
// the read port is synchronous
// using URAMs
module MemoryURAM #(
                    parameter ADDR_WIDTH = 3,
                    parameter DATA_WIDTH = 8)
    (
     input  wire                    clk,
     input  wire                    i_rst,
     input  wire                    i_ren,
     input  wire                    i_wen,
     input  wire [ADDR_WIDTH-1 : 0] i_raddr,
     input  wire [ADDR_WIDTH-1 : 0] i_waddr,
     input  wire [DATA_WIDTH-1 : 0] i_data,
     output wire [DATA_WIDTH-1 : 0] o_data);

    localparam MEM_DEPTH = 2**ADDR_WIDTH;

    (* ram_style = "ultra" *)
    reg  [DATA_WIDTH-1 : 0] mem[MEM_DEPTH-1 : 0];
    reg  [DATA_WIDTH-1 : 0] data;

    integer i;

    initial begin
        for (i = 0; i < MEM_DEPTH; i = i + 1) begin
            mem[i] = 0;
        end
    end

    assign o_data = data;

    // read
    always @(posedge clk) begin
        if (i_rst) begin
            data <= 0;
        end else begin
            if (i_ren) begin
                data <= mem[i_raddr];
            end
        end
    end

    // write
    always @(posedge clk) begin
        if (i_wen) begin
            mem[i_waddr] <= i_data;
        end
    end

endmodule

/********************************************************************************/
// memory with two ports: one read port and one write port
// the read port is synchronous
// using BRAMs or URAMs
// MEM_TYPE = "BRAM" or "URAM"
module MemoryCustom #(
                      parameter MEM_TYPE   = "BRAM",
                      parameter ADDR_WIDTH = 3,
                      parameter DATA_WIDTH = 8)
    (
     input  wire                    clk,
     input  wire                    i_rst,
     input  wire                    i_ren,
     input  wire                    i_wen,
     input  wire [ADDR_WIDTH-1 : 0] i_raddr,
     input  wire [ADDR_WIDTH-1 : 0] i_waddr,
     input  wire [DATA_WIDTH-1 : 0] i_data,
     output wire [DATA_WIDTH-1 : 0] o_data);

    localparam MEM_DEPTH = 2**ADDR_WIDTH;

    generate
        if (MEM_TYPE == "BRAM") begin
            (* ram_style = "block" *)
            reg  [DATA_WIDTH-1 : 0] mem[MEM_DEPTH-1 : 0];
            reg  [DATA_WIDTH-1 : 0] data;

            integer i;

            initial begin
                for (i = 0; i < MEM_DEPTH; i = i + 1) begin
                    mem[i] = 0;
                end
            end

            assign o_data = data;

            // read
            always @(posedge clk) begin
                if (i_rst) begin
                    data <= 0;
                end else begin
                    if (i_ren) begin
                        data <= mem[i_raddr];
                    end
                end
            end

            // write
            always @(posedge clk) begin
                if (i_wen) begin
                    mem[i_waddr] <= i_data;
                end
            end
        end else begin // MEM_TYPE == "URAM"
            (* ram_style = "ultra" *)
            reg  [DATA_WIDTH-1 : 0] mem[MEM_DEPTH-1 : 0];
            reg  [DATA_WIDTH-1 : 0] data;

            integer i;

            initial begin
                for (i = 0; i < MEM_DEPTH; i = i + 1) begin
                    mem[i] = 0;
                end
            end

            assign o_data = data;

            // read
            always @(posedge clk) begin
                if (i_rst) begin
                    data <= 0;
                end else begin
                    if (i_ren) begin
                        data <= mem[i_raddr];
                    end
                end
            end

            // write
            always @(posedge clk) begin
                if (i_wen) begin
                    mem[i_waddr] <= i_data;
                end
            end
        end
    endgenerate

endmodule

/********************************************************************************/
// memory with two ports: one read port and one write port
// the read port is synchronous
// using LUTRAMs
module MemoryLUTRAM #(
                      parameter ADDR_WIDTH = 3,
                      parameter DATA_WIDTH = 8)
    (
     input  wire                    clk,
     input  wire                    i_rst,
     input  wire                    i_ren,
     input  wire                    i_wen,
     input  wire [ADDR_WIDTH-1 : 0] i_raddr,
     input  wire [ADDR_WIDTH-1 : 0] i_waddr,
     input  wire [DATA_WIDTH-1 : 0] i_data,
     output wire [DATA_WIDTH-1 : 0] o_data);

    localparam MEM_DEPTH = 2**ADDR_WIDTH;

    (* ram_style = "distributed" *)
    reg  [DATA_WIDTH-1 : 0] mem[MEM_DEPTH-1 : 0];
    reg  [DATA_WIDTH-1 : 0] data;

    integer i;

    initial begin
        for (i = 0; i < MEM_DEPTH; i = i + 1) begin
            mem[i] = 0;
        end
    end

    assign o_data = data;

    // read
    always @(posedge clk) begin
        if (i_rst) begin
            data <= 0;
        end else begin
            if (i_ren) begin
                data <= mem[i_raddr];
            end
        end
    end

    // write
    always @(posedge clk) begin
        if (i_wen) begin
            mem[i_waddr] <= i_data;
        end
    end

endmodule

/********************************************************************************/
// memory with two ports: one read port and one write port
// the read port is synchronous
// the style of ram is not specified (it will be decided by Vivado)
module MemoryAuto #(
                    parameter ADDR_WIDTH = 3,
                    parameter DATA_WIDTH = 8)
    (
     input  wire                    clk,
     input  wire                    i_rst,
     input  wire                    i_ren,
     input  wire                    i_wen,
     input  wire [ADDR_WIDTH-1 : 0] i_raddr,
     input  wire [ADDR_WIDTH-1 : 0] i_waddr,
     input  wire [DATA_WIDTH-1 : 0] i_data,
     output wire [DATA_WIDTH-1 : 0] o_data);

    localparam MEM_DEPTH = 2**ADDR_WIDTH;

    (* ram_style = "auto" *)
    reg  [DATA_WIDTH-1 : 0] mem[MEM_DEPTH-1 : 0];
    reg  [DATA_WIDTH-1 : 0] data;

    integer i;

    initial begin
        for (i = 0; i < MEM_DEPTH; i = i + 1) begin
            mem[i] = 0;
        end
    end

    assign o_data = data;

    // read
    always @(posedge clk) begin
        if (i_rst) begin
            data <= 0;
        end else begin
            if (i_ren) begin
                data <= mem[i_raddr];
            end
        end
    end

    // write
    always @(posedge clk) begin
        if (i_wen) begin
            mem[i_waddr] <= i_data;
        end
    end

endmodule
