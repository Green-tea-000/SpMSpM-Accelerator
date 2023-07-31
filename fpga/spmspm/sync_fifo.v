module SyncFIFO #(
                  parameter DATA_WIDTH  = 512,
                  parameter ADDR_WIDTH  = 8) // FIFO_DEPTH = 2^ADDR_WIDTH
    (
     input  wire                    clk,
     input  wire                    i_rst,
     input  wire                    i_wen,
     input  wire [DATA_WIDTH-1 : 0] i_data,
     input  wire                    i_ren,
     output wire [DATA_WIDTH-1 : 0] o_data,
     output wire                    o_empty,
     output wire                    o_full);

    SyncFIFOSRL #(
                  .DATA_WIDTH(DATA_WIDTH),
                  .ADDR_WIDTH(ADDR_WIDTH))
    sync_fifo_srl (
                   .clk(clk),
                   .i_rst(i_rst),
                   .i_wen(i_wen),
                   .i_data(i_data),
                   .i_ren(i_ren),
                   .o_data(o_data),
                   .o_empty(o_empty),
                   .o_full(o_full));

endmodule


/********************************************************************************/
// using lut ram
module SyncFIFOLUTRAM #(
                        parameter DATA_WIDTH  = 512,
                        parameter ADDR_WIDTH  = 8) // FIFO_DEPTH = 2^ADDR_WIDTH
    (
     input  wire                    clk,
     input  wire                    i_rst,
     input  wire                    i_wen,
     input  wire [DATA_WIDTH-1 : 0] i_data,
     input  wire                    i_ren,
     output wire [DATA_WIDTH-1 : 0] o_data,
     output wire                    o_empty,
     output wire                    o_full);

    reg  [DATA_WIDTH-1 : 0] sfifo[(2**ADDR_WIDTH)-1 : 0];
    reg  [ADDR_WIDTH : 0]   waddr;
    reg  [ADDR_WIDTH : 0]   raddr;

    wire [DATA_WIDTH-1 : 0] data;

    // output signals
    assign o_data  = data;
    assign o_empty = (waddr == raddr);
    assign o_full  = (waddr[ADDR_WIDTH] != raddr[ADDR_WIDTH]) &&
                     (waddr[ADDR_WIDTH-1 : 0] == raddr[ADDR_WIDTH-1 : 0]);

    // read
    assign data = sfifo[raddr[ADDR_WIDTH-1 : 0]];
    always @(posedge clk) begin
        if (i_rst) begin
            raddr <= 0;
        end else if (i_ren) begin
            raddr <= raddr + 1;
        end
    end

    // write
    always @(posedge clk) begin
        if (i_rst) begin
            waddr <= 0;
        end else if (i_wen) begin
            sfifo[waddr[ADDR_WIDTH-1 : 0]] <= i_data;
            waddr <= waddr + 1;
        end
    end

endmodule


/********************************************************************************/
// using srl
module SyncFIFOSRL #(
                     parameter DATA_WIDTH  = 512,
                     parameter ADDR_WIDTH  = 8) // FIFO_DEPTH = 2^ADDR_WIDTH
    (
     input  wire                    clk,
     input  wire                    i_rst,
     input  wire                    i_wen,
     input  wire [DATA_WIDTH-1 : 0] i_data,
     input  wire                    i_ren,
     output wire [DATA_WIDTH-1 : 0] o_data,
     output wire                    o_empty,
     output wire                    o_full);

    wire                    increment_counter;
    wire                    decrement_counter;
    wire [ADDR_WIDTH-1 : 0] raddr;

    reg  [ADDR_WIDTH : 0]   counter;

    assign o_empty = (counter == 0);
    assign o_full = counter[ADDR_WIDTH];

    assign increment_counter = i_wen;
    assign decrement_counter = i_ren;

    always @(posedge clk) begin
        if (i_rst) begin
            counter <= 0;
        end else begin
            if (increment_counter && !decrement_counter) begin
                counter <= counter + 1;
            end else if (!increment_counter && decrement_counter) begin
                counter <= counter - 1;
            end
        end
    end

    assign raddr = counter[ADDR_WIDTH-1 : 0] - 1;

    SRL #(
          .DATA_WIDTH(DATA_WIDTH),
          .ADDR_WIDTH(ADDR_WIDTH))
    srl (
         .clk(clk),
         .clk_en(i_wen),
         .i_data(i_data),
         .i_raddr(raddr),
         .o_data(o_data));

endmodule


// shift register (bus)
module SRL #(
             parameter DATA_WIDTH  = 512,
             parameter ADDR_WIDTH  = 8)
    (
     input  wire                    clk,
     input  wire                    clk_en,
     input  wire [DATA_WIDTH-1 : 0] i_data,
     input  wire [ADDR_WIDTH-1 : 0] i_raddr,
     output wire [DATA_WIDTH-1 : 0] o_data);

    localparam SRL_DEPTH = 2**ADDR_WIDTH;

    reg  [SRL_DEPTH-1 : 0] shift_reg[DATA_WIDTH-1 : 0];

    integer i;
    initial begin
        for (i = 0; i < DATA_WIDTH; i = i + 1) begin
            shift_reg[i] = {SRL_DEPTH{1'b0}};
        end
    end

    genvar genvar_i;
    generate
        for (genvar_i = 0; genvar_i < DATA_WIDTH; genvar_i = genvar_i + 1) begin
            always @(posedge clk) begin
                if (clk_en) begin
                    shift_reg[genvar_i] <= {shift_reg[genvar_i][SRL_DEPTH-2 : 0], i_data[genvar_i]};
                end
            end
            assign o_data[genvar_i] = shift_reg[genvar_i][i_raddr];
        end
    endgenerate

endmodule


/********************************************************************************/
// using bram
module SyncFIFOBRAM #(
                      parameter DATA_WIDTH  = 512,
                      parameter ADDR_WIDTH  = 8) // FIFO_DEPTH = 2^ADDR_WIDTH
    (
     input  wire                    clk,
     input  wire                    i_rst,
     input  wire                    i_wen,
     input  wire [DATA_WIDTH-1 : 0] i_data,
     input  wire                    i_ren,
     output wire [DATA_WIDTH-1 : 0] o_data,
     output wire                    o_empty,
     output wire                    o_full);

    (* ram_style = "block" *)
    reg  [DATA_WIDTH-1 : 0] sfifo[(2**ADDR_WIDTH)-1 : 0];
    reg  [ADDR_WIDTH : 0]   waddr;
    reg  [ADDR_WIDTH : 0]   raddr;

    reg  [DATA_WIDTH-1 : 0] data_reg;

    // output signals
    assign o_data  = data_reg;
    assign o_empty = (waddr == raddr);
    assign o_full  = (waddr[ADDR_WIDTH] != raddr[ADDR_WIDTH]) &&
                     (waddr[ADDR_WIDTH-1 : 0] == raddr[ADDR_WIDTH-1 : 0]);

    // read
    always @(posedge clk) begin
        if (i_rst) begin
            data_reg <= 0;
        end else begin
            data_reg <= sfifo[raddr[ADDR_WIDTH-1 : 0]];
        end
    end
    always @(posedge clk) begin
        if (i_rst) begin
            raddr <= 0;
        end else if (i_ren) begin
            raddr <= raddr + 1;
        end
    end

    // write
    always @(posedge clk) begin
        if (i_rst) begin
            waddr <= 0;
        end else if (i_wen) begin
            sfifo[waddr[ADDR_WIDTH-1 : 0]] <= i_data;
            waddr <= waddr + 1;
        end
    end

endmodule


/********************************************************************************/
// using uram
module SyncFIFOURAM #(
                      parameter DATA_WIDTH  = 512,
                      parameter ADDR_WIDTH  = 8) // FIFO_DEPTH = 2^ADDR_WIDTH
    (
     input  wire                    clk,
     input  wire                    i_rst,
     input  wire                    i_wen,
     input  wire [DATA_WIDTH-1 : 0] i_data,
     input  wire                    i_ren,
     output wire [DATA_WIDTH-1 : 0] o_data,
     output wire                    o_empty,
     output wire                    o_full);

    (* ram_style = "ultra" *)
    reg  [DATA_WIDTH-1 : 0] sfifo[(2**ADDR_WIDTH)-1 : 0];
    reg  [ADDR_WIDTH : 0]   waddr;
    reg  [ADDR_WIDTH : 0]   raddr;

    reg  [DATA_WIDTH-1 : 0] data_reg;

    // output signals
    assign o_data  = data_reg;
    assign o_empty = (waddr == raddr);
    assign o_full  = (waddr[ADDR_WIDTH] != raddr[ADDR_WIDTH]) &&
                     (waddr[ADDR_WIDTH-1 : 0] == raddr[ADDR_WIDTH-1 : 0]);

    // read
    always @(posedge clk) begin
        if (i_rst) begin
            data_reg <= 0;
        end else begin
            data_reg <= sfifo[raddr[ADDR_WIDTH-1 : 0]];
        end
    end
    always @(posedge clk) begin
        if (i_rst) begin
            raddr <= 0;
        end else if (i_ren) begin
            raddr <= raddr + 1;
        end
    end

    // write
    always @(posedge clk) begin
        if (i_rst) begin
            waddr <= 0;
        end else if (i_wen) begin
            sfifo[waddr[ADDR_WIDTH-1 : 0]] <= i_data;
            waddr <= waddr + 1;
        end
    end

endmodule
