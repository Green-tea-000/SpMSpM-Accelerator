module InputManager #(
                      parameter MATRIX_FORMAT          = "CSR",
                      parameter POINTER_INIT_FILE      = "",
                      parameter POINTER_FIFO_DEPTH     = 9,
                      parameter VALUE_INDEX_INIT_FILE  = "",
                      parameter VALUE_INDEX_FIFO_DEPTH = 32,
                      parameter N_ROWS                 = 8,
                      parameter N_COLS                 = 8,
                      parameter VALUE_WIDTH            = 8,
                      parameter ROW_WIDTH              = $clog2(N_ROWS),
                      parameter COL_WIDTH              = $clog2(N_COLS),
                      parameter DIM1_INDEX_WIDTH       = (MATRIX_FORMAT == "CSR")? ROW_WIDTH : COL_WIDTH,
                      parameter DIM2_INDEX_WIDTH       = (MATRIX_FORMAT == "CSR")? COL_WIDTH : ROW_WIDTH)
    (
     input  wire                          clk,
     input  wire                          i_rst,
     input  wire                          i_data_request,
     output wire [DIM1_INDEX_WIDTH-1 : 0] o_dim1_index,
     output wire [DIM2_INDEX_WIDTH-1 : 0] o_dim2_index,
     output wire [VALUE_WIDTH-1 : 0]      o_value,
     output wire                          o_data_send,
     output wire                          o_done);


    localparam N_NONZEROS                  = VALUE_INDEX_FIFO_DEPTH;
    localparam POINTER_FIFO_DATA_WIDTH     = $clog2(N_NONZEROS + 1);

    localparam VALUE_INDEX_FIFO_DATA_WIDTH = VALUE_WIDTH + DIM2_INDEX_WIDTH;

    localparam DIM1_INDEX_MAX              = (MATRIX_FORMAT == "CSR")? N_ROWS : N_COLS;


    reg  [POINTER_FIFO_DATA_WIDTH-1 : 0]     pointer = 0;
    wire [POINTER_FIFO_DATA_WIDTH-1 : 0]     pointer_next;

    wire                                     pointer_fifo_ren;
    wire [POINTER_FIFO_DATA_WIDTH-1 : 0]     pointer_fifo_dout;
    wire                                     pointer_fifo_empty;

    wire                                     value_index_fifo_ren;
    wire [VALUE_INDEX_FIFO_DATA_WIDTH-1 : 0] value_index_fifo_dout;
    wire                                     value_index_fifo_empty;

    reg  [DIM1_INDEX_WIDTH : 0]              dim1_index_counter = 0;
    reg  [DIM1_INDEX_WIDTH-1 : 0]            dim1_index_reg = 0;

    reg                                      done_reg = 0;


    assign o_dim1_index = dim1_index_reg;
    assign o_dim2_index = value_index_fifo_dout[VALUE_WIDTH +: DIM2_INDEX_WIDTH];
    assign o_value = value_index_fifo_dout[0 +: VALUE_WIDTH];
    assign o_data_send = value_index_fifo_ren;
    assign o_done = done_reg;


    assign pointer_next = pointer_fifo_dout;

    always @(posedge clk) begin
        if (i_rst) begin
            pointer <= 0;
        end else begin
            if (pointer_fifo_ren) begin
                pointer <= pointer_next;
            end else if (value_index_fifo_ren) begin
                pointer <= pointer + 1;
            end
        end
    end

    always @(posedge clk) begin
        if (i_rst) begin
            dim1_index_counter <= 0;
            dim1_index_reg <= 0;
        end else begin
            if (pointer_fifo_ren) begin
                dim1_index_counter <= dim1_index_counter + 1;
            end
            dim1_index_reg <= (dim1_index_counter < 2)? 0 : dim1_index_counter - 2;
        end
    end

    always @(posedge clk) begin
        if (i_rst) begin
            done_reg <= 0;
        end else begin
            if ((pointer == pointer_next) && (dim1_index_reg == DIM1_INDEX_MAX - 1)) begin
                done_reg <= 1;
            end
        end
    end


    assign pointer_fifo_ren = (!pointer_fifo_empty) && (pointer == pointer_next);

    // pointer fifo
    SyncFIFOBRAM #(
                   .INIT_FILE(POINTER_INIT_FILE),
                   .DEPTH(POINTER_FIFO_DEPTH),
                   .DATA_WIDTH(POINTER_FIFO_DATA_WIDTH))
    pointer_fifo (
                  .clk(clk),
                  .i_rst(i_rst),
                  .i_wen(1'b0),
                  .i_data({(POINTER_FIFO_DATA_WIDTH){1'b0}}),
                  .i_ren(pointer_fifo_ren),
                  .o_data(pointer_fifo_dout),
                  .o_empty(pointer_fifo_empty),
                  .o_full());


    assign value_index_fifo_ren = i_data_request && (!value_index_fifo_empty) && (pointer_next != pointer);

    // value index fifo
    SyncFIFOBRAM #(
                   .INIT_FILE(VALUE_INDEX_INIT_FILE),
                   .DEPTH(VALUE_INDEX_FIFO_DEPTH),
                   .DATA_WIDTH(VALUE_INDEX_FIFO_DATA_WIDTH))
    value_index_fifo (
                      .clk(clk),
                      .i_rst(i_rst),
                      .i_wen(1'b0),
                      .i_data({(VALUE_INDEX_FIFO_DATA_WIDTH){1'b0}}),
                      .i_ren(value_index_fifo_ren),
                      .o_data(value_index_fifo_dout),
                      .o_empty(value_index_fifo_empty),
                      .o_full());

endmodule
