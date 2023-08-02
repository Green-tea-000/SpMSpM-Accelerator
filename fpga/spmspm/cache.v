module Cache #(
               parameter INDEX_WIDTH = 8,
               parameter TAG_WIDTH   = 8,
               parameter LINE_WIDTH  = 512,
               parameter N_WAYS      = 4,
               parameter MEM_TYPE    = "BRAM")
    (
     input  wire                     clk,
     input  wire                     i_rst,
     input  wire [INDEX_WIDTH-1 : 0] i_index,
     input  wire [TAG_WIDTH-1 : 0]   i_tag,
     output wire                     o_hit,
     output wire [LINE_WIDTH-1 : 0]  o_data,
     input  wire [LINE_WIDTH-1 : 0]  i_data,
     input  wire                     i_data_valid);

    localparam N_SETS = 2**INDEX_WIDTH;
    localparam WAY_WIDTH = (N_WAYS == 1)? 1 : $clog2(N_WAYS);

    wire [N_WAYS-1 : 0]     hit;
    wire [LINE_WIDTH-1 : 0] cache_line[N_WAYS-1 : 0];
    wire [WAY_WIDTH-1 : 0]  evicted_way;

    genvar genvar_i;


    generate
        if (N_WAYS == 1) begin // direct-mapped cache
            assign o_hit = hit[0];
            assign o_data = cache_line[0];

            assign evicted_way = 0;
        end else begin // set-associative cache
            reg  [LINE_WIDTH-1 : 0]  dout;

            wire                     way_mem_ren;
            reg                      way_mem_wen;
            reg  [INDEX_WIDTH-1 : 0] way_mem_addr;
            wire [INDEX_WIDTH-1 : 0] way_mem_raddr;
            wire [INDEX_WIDTH-1 : 0] way_mem_waddr;
            reg  [WAY_WIDTH-1 : 0]   way_mem_din;
            wire [WAY_WIDTH-1 : 0]   way_mem_dout;

            reg  [WAY_WIDTH-1 : 0]   evicted_way_reg;

            integer i;


            assign o_hit = |hit;
            assign o_data = dout;

            assign evicted_way = evicted_way_reg;


            always @(*) begin
                dout = 0;
                for (i = 0; i < N_WAYS; i = i + 1) begin
                    if (hit[i]) begin
                        dout = cache_line[i];
                    end
                end
            end


            always @(posedge clk) begin
                if (i_rst) begin
                    evicted_way_reg <= 0;
                end else begin
                    evicted_way_reg <= way_mem_dout;
                end
            end


            assign way_mem_ren = 1'b1;
            assign way_mem_raddr = way_mem_addr;
            assign way_mem_waddr = way_mem_addr;

            always @(posedge clk) begin
                if (i_rst) begin
                    way_mem_wen <= 0;
                    way_mem_addr <= 0;
                    way_mem_din <= 0;
                end else begin
                    way_mem_wen <= i_data_valid;
                    way_mem_addr <= i_index;
                    way_mem_din <= evicted_way_reg + 1;
                end
            end


            MemoryAuto #(
                         .ADDR_WIDTH(INDEX_WIDTH),
                         .DATA_WIDTH(WAY_WIDTH))
            way_mem (
                     .clk(clk),
                     .i_rst(i_rst),
                     .i_ren(way_mem_ren),
                     .i_wen(way_mem_wen),
                     .i_raddr(way_mem_raddr),
                     .i_waddr(way_mem_waddr),
                     .i_data(way_mem_din),
                     .o_data(way_mem_dout));
        end
    endgenerate


    generate
        for (genvar_i = 0; genvar_i < N_WAYS; genvar_i = genvar_i + 1) begin
            wire                                cache_mem_ren;
            wire                                cache_mem_wen;
            wire [INDEX_WIDTH-1 : 0]            cache_mem_raddr;
            wire [INDEX_WIDTH-1 : 0]            cache_mem_waddr;
            wire [1+TAG_WIDTH+LINE_WIDTH-1 : 0] cache_mem_din;
            wire [1+TAG_WIDTH+LINE_WIDTH-1 : 0] cache_mem_dout;
            wire                                valid_bit;
            wire [TAG_WIDTH-1 : 0]              tag;
            wire [LINE_WIDTH-1 : 0]             cache_data;

            assign hit[genvar_i] = valid_bit && (tag == i_tag);
            assign cache_line[genvar_i] = cache_data;

            assign {valid_bit, tag, cache_data} = cache_mem_dout;

            assign cache_mem_ren = 1'b1;
            assign cache_mem_wen = i_data_valid && (evicted_way == genvar_i);
            assign cache_mem_raddr = i_index;
            assign cache_mem_waddr = i_index;
            assign cache_mem_din = {1'b1, i_tag, i_data};

            MemoryCustom #(
                           .ADDR_WIDTH(INDEX_WIDTH),
                           .DATA_WIDTH(1+TAG_WIDTH+LINE_WIDTH),
                           .MEM_TYPE(MEM_TYPE))
            cache_mem (
                       .clk(clk),
                       .i_rst(i_rst),
                       .i_ren(cache_mem_ren),
                       .i_wen(cache_mem_wen),
                       .i_raddr(cache_mem_raddr),
                       .i_waddr(cache_mem_waddr),
                       .i_data(cache_mem_din),
                       .o_data(cache_mem_dout));
        end
    endgenerate

endmodule
