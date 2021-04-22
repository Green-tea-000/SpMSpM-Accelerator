module ProcessingElement #(
                           parameter MATRIX_FORMAT    = "CSR",
                           parameter N_ROWS           = 8,
                           parameter N_COLS           = 8,
                           parameter VALUE_WIDTH      = 8,
                           parameter ROW_WIDTH        = $clog2(N_ROWS),
                           parameter COL_WIDTH        = $clog2(N_COLS),
                           parameter DIM1_INDEX_WIDTH = (MATRIX_FORMAT == "CSR")? ROW_WIDTH : COL_WIDTH,
                           parameter DIM2_INDEX_WIDTH = (MATRIX_FORMAT == "CSR")? COL_WIDTH : ROW_WIDTH,
                           parameter OUTPUT_POINTER_FIFO_DEPTH     = 8,
                           parameter OUTPUT_VALUE_INDEX_FIFO_DEPTH = 8)
    (
     input  wire                          clk,
     input  wire                          i_rst,
     // matrix a
     output wire                          o_data_request_a,
     input  wire [DIM1_INDEX_WIDTH-1 : 0] i_dim1_index_a,
     input  wire [DIM2_INDEX_WIDTH-1 : 0] i_dim2_index_a,
     input  wire [VALUE_WIDTH-1 : 0]      i_value_a,
     input  wire                          i_data_send_a,
     input  wire                          i_done_a,
     // matrix b
     output wire                          o_data_request_b,
     input  wire [DIM1_INDEX_WIDTH-1 : 0] i_dim1_index_b,
     input  wire [DIM2_INDEX_WIDTH-1 : 0] i_dim2_index_b,
     input  wire [VALUE_WIDTH-1 : 0]      i_value_b,
     input  wire                          i_data_send_b,
     input  wire                          i_done_b,
     // matrix sum
     output wire [DIM1_INDEX_WIDTH-1 : 0] o_dim1_index_sum,
     output wire [DIM2_INDEX_WIDTH-1 : 0] o_dim2_index_sum,
     output wire [VALUE_WIDTH : 0]        o_value_sum,
     output wire                          o_valid_sum,
     output wire                          o_done_sum,
     // input flow control signals from output fifos
     input  wire                          i_flow_control_pointer,
     input  wire                          i_flow_control_value_index);


    localparam STATE_IDLE    = 2'b00;
    localparam STATE_RUNNING = 2'b01;
    localparam STATE_DONE    = 2'b10;

    localparam CREDIT_POINTER_FIFO_WIDTH     = $clog2(OUTPUT_POINTER_FIFO_DEPTH + 1);
    localparam CREDIT_VALUE_INDEX_FIFO_WIDTH = $clog2(OUTPUT_VALUE_INDEX_FIFO_DEPTH + 1);


    reg  [1:0] state_a = STATE_IDLE;
    reg  [1:0] state_b = STATE_IDLE;

    reg                           select_a;
    reg                           select_b;
    reg  [DIM1_INDEX_WIDTH-1 : 0] dim1_index_sum;
    reg  [DIM2_INDEX_WIDTH-1 : 0] dim2_index_sum;
    reg  [VALUE_WIDTH : 0]        value_sum;

    reg  [DIM1_INDEX_WIDTH-1 : 0] dim1_index_sum_reg;
    reg  [DIM2_INDEX_WIDTH-1 : 0] dim2_index_sum_reg;
    reg  [VALUE_WIDTH : 0]        value_sum_reg;
    reg                           valid_sum_reg = 0;

    reg  [CREDIT_POINTER_FIFO_WIDTH-1 : 0]     credit_pointer = OUTPUT_POINTER_FIFO_DEPTH;
    reg  [CREDIT_VALUE_INDEX_FIFO_WIDTH-1 : 0] credit_value_index = OUTPUT_VALUE_INDEX_FIFO_DEPTH;

    assign o_data_request_a = (state_a == STATE_IDLE) || select_a;
    assign o_data_request_b = (state_b == STATE_IDLE) || select_b;
    assign o_dim1_index_sum = dim1_index_sum_reg;
    assign o_dim2_index_sum = dim2_index_sum_reg;
    assign o_value_sum = value_sum_reg;
    assign o_valid_sum = valid_sum_reg;
    assign o_done_sum = (state_a == STATE_DONE) && (state_b == STATE_DONE);


    always @(posedge clk) begin
        if (i_rst) begin
            credit_pointer <= OUTPUT_POINTER_FIFO_DEPTH;
            credit_value_index <= OUTPUT_VALUE_INDEX_FIFO_DEPTH;
        end else begin
            if (select_a || select_b) begin
                credit_pointer <= (i_flow_control_pointer)? credit_pointer : credit_pointer - 1;
                credit_value_index <= (i_flow_control_value_index)? credit_value_index : credit_value_index - 1;
            end else if (i_flow_control_pointer || i_flow_control_value_index) begin
                credit_pointer <= (i_flow_control_pointer)? credit_pointer + 1 : credit_pointer;
                credit_value_index <= (i_flow_control_value_index)? credit_value_index + 1 : credit_value_index;
            end
        end
    end


    // state of input data (matrix a)
    always @(posedge clk) begin
        if (i_rst) begin
            state_a <= STATE_IDLE;
        end else begin
            case (state_a)
                STATE_IDLE: begin
                    state_a <= (i_data_send_a)? STATE_RUNNING :
                               (i_done_a)? STATE_DONE : STATE_IDLE;
                end
                STATE_RUNNING: begin
                    state_a <= (select_a && !i_data_send_a)? STATE_IDLE : STATE_RUNNING;
                end
                default: begin // STATE_DONE
                    state_a <= STATE_DONE;
                end
            endcase
        end
    end

    // state of input data (matrix b)
    always @(posedge clk) begin
        if (i_rst) begin
            state_b <= STATE_IDLE;
        end else begin
            case (state_b)
                STATE_IDLE: begin
                    state_b <= (i_data_send_b)? STATE_RUNNING :
                               (i_done_b)? STATE_DONE : STATE_IDLE;
                end
                STATE_RUNNING: begin
                    state_b <= (select_b && !i_data_send_b)? STATE_IDLE : STATE_RUNNING;
                end
                default: begin // STATE_DONE
                    state_b <= STATE_DONE;
                end
            endcase
        end
    end


    // computation logic
    always @(*) begin
        if ((state_a == STATE_RUNNING) && (state_b == STATE_RUNNING) &&
            (credit_pointer > 0) && (credit_value_index > 0)) begin
            if (i_dim1_index_a == i_dim1_index_b) begin
                dim1_index_sum = i_dim1_index_a;
                if (i_dim2_index_a == i_dim2_index_b) begin
                    select_a = 1;
                    select_b = 1;
                    dim2_index_sum = i_dim2_index_a;
                    value_sum = i_value_a + i_value_b;
                end else if (i_dim2_index_a < i_dim2_index_b) begin
                    select_a = 1;
                    select_b = 0;
                    dim2_index_sum = i_dim2_index_a;
                    value_sum = i_value_a;
                end else begin
                    select_a = 0;
                    select_b = 1;
                    dim2_index_sum <= i_dim2_index_b;
                    value_sum = i_value_b;
                end
            end else if (i_dim1_index_a < i_dim1_index_b) begin
                select_a = 1;
                select_b = 0;
                dim1_index_sum = i_dim1_index_a;
                dim2_index_sum = i_dim2_index_a;
                value_sum = i_value_a;
            end else begin
                select_a = 0;
                select_b = 1;
                dim1_index_sum = i_dim1_index_b;
                dim2_index_sum = i_dim2_index_b;
                value_sum = i_value_b;
            end
        end else if ((state_a == STATE_RUNNING) && i_done_b &&
                     (credit_pointer > 1) && (credit_value_index > 0)) begin
            select_a = 1;
            select_b = 0;
            dim1_index_sum = i_dim1_index_a;
            dim2_index_sum = i_dim2_index_a;
            value_sum = i_value_a;
        end else if ((state_b == STATE_RUNNING) && i_done_a &&
                     (credit_pointer > 1) && (credit_value_index > 0)) begin
            select_a = 0;
            select_b = 1;
            dim1_index_sum = i_dim1_index_b;
            dim2_index_sum = i_dim2_index_b;
            value_sum = i_value_b;
        end else begin
            select_a = 0;
            select_b = 0;
            dim1_index_sum = 0;
            dim2_index_sum = 0;
            value_sum = 0;
        end
    end

    always @(posedge clk) begin
        if (i_rst) begin
            dim1_index_sum_reg <= 0;
            dim2_index_sum_reg <= 0;
            value_sum_reg <= 0;
            valid_sum_reg <= 0;
        end else begin
            dim1_index_sum_reg <= dim1_index_sum;
            dim2_index_sum_reg <= dim2_index_sum;
            value_sum_reg <= value_sum;
            valid_sum_reg <= select_a | select_b;
        end
    end

    // always @(posedge clk) begin
    //     if (valid_sum_reg) begin
    //         $display("dim1 = %d, dim2 = %d, value = %d", dim1_index_sum_reg, dim2_index_sum_reg, value_sum_reg);
    //     end
    // end

endmodule
