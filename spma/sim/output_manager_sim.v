module OutputManager #(
                       parameter MATRIX_FORMAT    = "CSR",
                       parameter N_NONZEROS_MAX   = 64,
                       parameter N_ROWS           = 8,
                       parameter N_COLS           = 8,
                       parameter VALUE_WIDTH      = 8,
                       parameter ROW_WIDTH        = $clog2(N_ROWS),
                       parameter COL_WIDTH        = $clog2(N_COLS),
                       parameter DIM1_INDEX_WIDTH = (MATRIX_FORMAT == "CSR")? ROW_WIDTH : COL_WIDTH,
                       parameter DIM2_INDEX_WIDTH = (MATRIX_FORMAT == "CSR")? COL_WIDTH : ROW_WIDTH,
                       parameter POINTER_FIFO_DEPTH     = 8,
                       parameter VALUE_INDEX_FIFO_DEPTH = 8)
    (
     input  wire                          clk,
     input  wire                          i_rst,
     input  wire [DIM1_INDEX_WIDTH-1 : 0] i_dim1_index_sum,
     input  wire [DIM2_INDEX_WIDTH-1 : 0] i_dim2_index_sum,
     input  wire [VALUE_WIDTH : 0]        i_value_sum,
     input  wire                          i_valid_sum,
     input  wire                          i_done_sum,
     output wire                          o_flow_control_pointer,
     output wire                          o_flow_control_value_index,
     output wire                          o_done);

    localparam POINTER_FIFO_DATA_WIDTH = $clog2(N_NONZEROS_MAX + 1);

    localparam VALUE_INDEX_FIFO_DATA_WIDTH = VALUE_WIDTH + 1 + DIM2_INDEX_WIDTH;

    localparam STATE_READ_IDLE      = 3'b000;
    localparam STATE_READ_REQUEST   = 3'b001;
    localparam STATE_READ_WAIT      = 3'b010;
    localparam STATE_READ_DATA      = 3'b011;
    localparam STATE_READ_DONE      = 3'b100;
    localparam RANDOM_LATENCY       = 8;
    localparam RANDOM_LATENCY_WIDTH = $clog2(RANDOM_LATENCY);

    localparam DIM1_INDEX_MAX    = (MATRIX_FORMAT == "CSR")? N_ROWS : N_COLS;


    // pointer fifo: p
    reg                                      pointer_fifo_wen = 0;
    reg  [POINTER_FIFO_DATA_WIDTH-1 : 0]     pointer_fifo_din;
    wire                                     pointer_fifo_ren;
    wire [POINTER_FIFO_DATA_WIDTH-1 : 0]     pointer_fifo_dout;
    wire                                     pointer_fifo_empty;

    // pointer metadata fifo: pmeta
    // in the pointer array result, p[i] appears pmeta[i] times
    // e.g. output matrix size = 4x4
    //      p = [0, 2, 5]
    //      pmeta = [2, 1, 2]
    //      => ponter array result = [0, 0, 2, 5, 5]
    //         (p[0] = 0 appears two times)
    //         (p[1] = 2 appears one time)
    //         (p[2] = 5 appears two times)
    reg                                      pointer_metadata_fifo_wen = 0;
    reg  [POINTER_FIFO_DATA_WIDTH-1 : 0]     pointer_metadata_fifo_din;
    wire                                     pointer_metadata_fifo_ren;
    wire [POINTER_FIFO_DATA_WIDTH-1 : 0]     pointer_metadata_fifo_dout;
    wire                                     pointer_metadata_fifo_empty;

    wire                                     value_index_fifo_wen;
    wire [VALUE_INDEX_FIFO_DATA_WIDTH-1 : 0] value_index_fifo_din;
    wire                                     value_index_fifo_ren;
    wire [VALUE_INDEX_FIFO_DATA_WIDTH-1 : 0] value_index_fifo_dout;
    wire                                     value_index_fifo_empty;

    reg  [2:0]                               state_read_pointer = STATE_READ_IDLE;
    reg  [2:0]                               state_read_value_index = STATE_READ_IDLE;
    reg  [RANDOM_LATENCY_WIDTH-1 : 0]        counter_read_pointer = 0;
    reg  [RANDOM_LATENCY_WIDTH-1 : 0]        counter_read_value_index = 0;

    reg  [POINTER_FIFO_DATA_WIDTH-1 : 0]     data_counter = 0;
    reg  [DIM1_INDEX_WIDTH-1 : 0]            dim1_index_previous = 0;

    reg                                      last_pointer_write = 0;
    reg                                      last_pointer_write_done = 0;


    assign o_flow_control_pointer = pointer_fifo_ren;
    assign o_flow_control_value_index = value_index_fifo_ren;
    assign o_done = (state_read_pointer == STATE_READ_DONE) &&
                    (state_read_value_index == STATE_READ_DONE);


    always @(posedge clk) begin
        if (i_rst) begin
            data_counter <= 0;
            dim1_index_previous <= 0;
            pointer_fifo_wen <= 0;
            pointer_fifo_din <= 0;
            pointer_metadata_fifo_wen <= 0;
            pointer_metadata_fifo_din <= 0;
            last_pointer_write <= 0;
            last_pointer_write_done <= 0;
        end else begin
            last_pointer_write_done <= last_pointer_write;

            pointer_fifo_wen <= 0;
            pointer_metadata_fifo_wen <= 0;

            if (i_valid_sum) begin
                data_counter <= data_counter + 1;
                dim1_index_previous <= i_dim1_index_sum;
                if ((i_dim1_index_sum != dim1_index_previous) || (data_counter == 0)) begin
                    pointer_fifo_wen <= 1;
                    pointer_fifo_din <= data_counter;
                    pointer_metadata_fifo_wen <= 1;
                    pointer_metadata_fifo_din <= (data_counter == 0)? i_dim1_index_sum + 1 :
                                                 i_dim1_index_sum - dim1_index_previous;
                end
            end else if (i_done_sum && !last_pointer_write) begin
                pointer_fifo_wen <= 1;
                pointer_fifo_din <= data_counter;
                pointer_metadata_fifo_wen <= 1;
                pointer_metadata_fifo_din <= DIM1_INDEX_MAX - dim1_index_previous;
                last_pointer_write <= 1;
            end
        end
    end

    always @(posedge clk) begin
        if (i_rst) begin
            state_read_pointer <= STATE_READ_IDLE;
            counter_read_pointer <= 0;
        end else begin
            case (state_read_pointer)
                STATE_READ_IDLE: begin
                    if (counter_read_pointer == 0) begin
                        state_read_pointer <= STATE_READ_REQUEST;
                    end else begin
                        counter_read_pointer <= counter_read_pointer - 1;
                    end
                end
                STATE_READ_REQUEST: begin
                    if (pointer_fifo_ren) begin
                        state_read_pointer <= STATE_READ_WAIT;
                    end else if (last_pointer_write_done) begin
                        state_read_pointer <= STATE_READ_DONE;
                    end
                end
                STATE_READ_WAIT: begin
                    state_read_pointer <= STATE_READ_DATA;
                end
                STATE_READ_DATA: begin
                    $display("pointer = %d (appears %d time(s) in the pointer array result)",
                             pointer_fifo_dout, pointer_metadata_fifo_dout);
                    state_read_pointer <= STATE_READ_IDLE;
                    counter_read_pointer <= {$random} % RANDOM_LATENCY;
                end
                default: begin // STATE_READ_DONE
                    state_read_pointer <= STATE_READ_DONE;
                end
            endcase
        end
    end

    assign pointer_fifo_ren = (!pointer_fifo_empty) && (state_read_pointer == STATE_READ_REQUEST);

    SyncFIFOBRAM #(
                   .INIT_FILE(""),
                   .DEPTH(POINTER_FIFO_DEPTH),
                   .DATA_WIDTH(POINTER_FIFO_DATA_WIDTH))
    pointer_fifo (
                  .clk(clk),
                  .i_rst(i_rst),
                  .i_wen(pointer_fifo_wen),
                  .i_data(pointer_fifo_din),
                  .i_ren(pointer_fifo_ren),
                  .o_data(pointer_fifo_dout),
                  .o_empty(pointer_fifo_empty),
                  .o_full());

    assign pointer_metadata_fifo_ren = (!pointer_metadata_fifo_empty) &&
                                       (state_read_pointer == STATE_READ_REQUEST);

    SyncFIFOBRAM #(
                   .INIT_FILE(""),
                   .DEPTH(POINTER_FIFO_DEPTH),
                   .DATA_WIDTH(POINTER_FIFO_DATA_WIDTH))
    pointer_metadata_fifo (
                           .clk(clk),
                           .i_rst(i_rst),
                           .i_wen(pointer_metadata_fifo_wen),
                           .i_data(pointer_metadata_fifo_din),
                           .i_ren(pointer_metadata_fifo_ren),
                           .o_data(pointer_metadata_fifo_dout),
                           .o_empty(pointer_metadata_fifo_empty),
                           .o_full());


    assign value_index_fifo_wen = i_valid_sum;
    assign value_index_fifo_din = {i_dim2_index_sum, i_value_sum};
    assign value_index_fifo_ren = (!value_index_fifo_empty) &&
                                  (state_read_value_index == STATE_READ_REQUEST);

    always @(posedge clk) begin
        if (i_rst) begin
            state_read_value_index <= STATE_READ_IDLE;
            counter_read_value_index <= 0;
        end else begin
            case (state_read_value_index)
                STATE_READ_IDLE: begin
                    if (counter_read_value_index == 0) begin
                        state_read_value_index <= STATE_READ_REQUEST;
                    end else begin
                        counter_read_value_index <= counter_read_value_index - 1;
                    end
                end
                STATE_READ_REQUEST: begin
                    if (value_index_fifo_ren) begin
                        state_read_value_index <= STATE_READ_WAIT;
                    end else if (last_pointer_write_done) begin
                        state_read_value_index <= STATE_READ_DONE;
                    end
                end
                STATE_READ_WAIT: begin
                    state_read_value_index <= STATE_READ_DATA;
                end
                STATE_READ_DATA: begin
                    $display("dim2 index = %d, value = %d",
                             value_index_fifo_dout[VALUE_WIDTH+1 +: DIM2_INDEX_WIDTH],
                             value_index_fifo_dout[0 +: VALUE_WIDTH+1]);
                    state_read_value_index <= STATE_READ_IDLE;
                    counter_read_value_index <= {$random} % RANDOM_LATENCY;
                end
                default: begin // STATE_READ_DONE
                    state_read_value_index <= STATE_READ_DONE;
                end
            endcase
        end
    end

    SyncFIFOBRAM #(
                   .INIT_FILE(""),
                   .DEPTH(VALUE_INDEX_FIFO_DEPTH),
                   .DATA_WIDTH(VALUE_INDEX_FIFO_DATA_WIDTH))
    value_index_fifo (
                      .clk(clk),
                      .i_rst(i_rst),
                      .i_wen(value_index_fifo_wen),
                      .i_data(value_index_fifo_din),
                      .i_ren(value_index_fifo_ren),
                      .o_data(value_index_fifo_dout),
                      .o_empty(value_index_fifo_empty),
                      .o_full());

endmodule
