module Main;
    parameter MATRIX_FORMAT                 = "CSR";
    parameter POINTER_INIT_FILE_A           = "rom/a_pointer.sim";
    parameter POINTER_FIFO_DEPTH_A          = 5;
    parameter VALUE_INDEX_INIT_FILE_A       = "rom/a_value_index.sim";
    parameter VALUE_INDEX_FIFO_DEPTH_A      = 6;
    parameter POINTER_INIT_FILE_B           = "rom/b_pointer.sim";
    parameter POINTER_FIFO_DEPTH_B          = 5;
    parameter VALUE_INDEX_INIT_FILE_B       = "rom/b_value_index.sim";
    parameter VALUE_INDEX_FIFO_DEPTH_B      = 8;
    parameter N_ROWS                        = 4;
    parameter N_COLS                        = 4;
    parameter VALUE_WIDTH                   = 5;
    parameter OUTPUT_POINTER_FIFO_DEPTH     = 8;
    parameter OUTPUT_VALUE_INDEX_FIFO_DEPTH = 8;

    localparam N_NONZEROS_MAX   = VALUE_INDEX_FIFO_DEPTH_A + VALUE_INDEX_FIFO_DEPTH_B;
    localparam ROW_WIDTH        = $clog2(N_ROWS);
    localparam COL_WIDTH        = $clog2(N_COLS);
    localparam DIM1_INDEX_WIDTH = (MATRIX_FORMAT == "CSR")? ROW_WIDTH : COL_WIDTH;
    localparam DIM2_INDEX_WIDTH = (MATRIX_FORMAT == "CSR")? COL_WIDTH : ROW_WIDTH;


    reg                           clk = 0;
    reg                           rst;

    wire                          data_request_a;
    wire [DIM1_INDEX_WIDTH-1 : 0] dim1_index_a;
    wire [DIM2_INDEX_WIDTH-1 : 0] dim2_index_a;
    wire [VALUE_WIDTH-1 : 0]      value_a;
    wire                          data_send_a;
    wire                          done_a;

    wire                          data_request_b;
    wire [DIM1_INDEX_WIDTH-1 : 0] dim1_index_b;
    wire [DIM2_INDEX_WIDTH-1 : 0] dim2_index_b;
    wire [VALUE_WIDTH-1 : 0]      value_b;
    wire                          data_send_b;
    wire                          done_b;

    wire [DIM1_INDEX_WIDTH-1 : 0] dim1_index_sum;
    wire [DIM2_INDEX_WIDTH-1 : 0] dim2_index_sum;
    wire [VALUE_WIDTH : 0]        value_sum;
    wire                          valid_sum;
    wire                          done_sum;

    wire                          flow_control_pointer;
    wire                          flow_control_value_index;

    wire                          output_manager_done;


    always #60 clk = ~clk;

    initial begin
        rst = 1;
        #120 rst = 0;
    end


    always @(posedge clk) begin
        if (output_manager_done) begin
            $finish;
        end
    end


    InputManager #(
                   .MATRIX_FORMAT(MATRIX_FORMAT),
                   .POINTER_INIT_FILE(POINTER_INIT_FILE_A),
                   .POINTER_FIFO_DEPTH(POINTER_FIFO_DEPTH_A),
                   .VALUE_INDEX_INIT_FILE(VALUE_INDEX_INIT_FILE_A),
                   .VALUE_INDEX_FIFO_DEPTH(VALUE_INDEX_FIFO_DEPTH_A),
                   .N_ROWS(N_ROWS),
                   .N_COLS(N_COLS),
                   .VALUE_WIDTH(VALUE_WIDTH))
    input_manager_a (
                     .clk(clk),
                     .i_rst(rst),
                     .i_data_request(data_request_a),
                     .o_dim1_index(dim1_index_a),
                     .o_dim2_index(dim2_index_a),
                     .o_value(value_a),
                     .o_data_send(data_send_a),
                     .o_done(done_a));

    InputManager #(
                   .MATRIX_FORMAT(MATRIX_FORMAT),
                   .POINTER_INIT_FILE(POINTER_INIT_FILE_B),
                   .POINTER_FIFO_DEPTH(POINTER_FIFO_DEPTH_B),
                   .VALUE_INDEX_INIT_FILE(VALUE_INDEX_INIT_FILE_B),
                   .VALUE_INDEX_FIFO_DEPTH(VALUE_INDEX_FIFO_DEPTH_B),
                   .N_ROWS(N_ROWS),
                   .N_COLS(N_COLS),
                   .VALUE_WIDTH(VALUE_WIDTH))
    input_manager_b (
                     .clk(clk),
                     .i_rst(rst),
                     .i_data_request(data_request_b),
                     .o_dim1_index(dim1_index_b),
                     .o_dim2_index(dim2_index_b),
                     .o_value(value_b),
                     .o_data_send(data_send_b),
                     .o_done(done_b));

    ProcessingElement #(
                        .MATRIX_FORMAT(MATRIX_FORMAT),
                        .N_ROWS(N_ROWS),
                        .N_COLS(N_COLS),
                        .VALUE_WIDTH(VALUE_WIDTH),
                        .OUTPUT_POINTER_FIFO_DEPTH(OUTPUT_POINTER_FIFO_DEPTH),
                        .OUTPUT_VALUE_INDEX_FIFO_DEPTH(OUTPUT_VALUE_INDEX_FIFO_DEPTH))
    processing_element (
                        .clk(clk),
                        .i_rst(rst),
                        .o_data_request_a(data_request_a),
                        .i_dim1_index_a(dim1_index_a),
                        .i_dim2_index_a(dim2_index_a),
                        .i_value_a(value_a),
                        .i_data_send_a(data_send_a),
                        .i_done_a(done_a),
                        .o_data_request_b(data_request_b),
                        .i_dim1_index_b(dim1_index_b),
                        .i_dim2_index_b(dim2_index_b),
                        .i_value_b(value_b),
                        .i_data_send_b(data_send_b),
                        .i_done_b(done_b),
                        .o_dim1_index_sum(dim1_index_sum),
                        .o_dim2_index_sum(dim2_index_sum),
                        .o_value_sum(value_sum),
                        .o_valid_sum(valid_sum),
                        .o_done_sum(done_sum),
                        .i_flow_control_pointer(flow_control_pointer),
                        .i_flow_control_value_index(flow_control_value_index));

    OutputManager #(
                    .MATRIX_FORMAT(MATRIX_FORMAT),
                    .N_NONZEROS_MAX(N_NONZEROS_MAX),
                    .N_ROWS(N_ROWS),
                    .N_COLS(N_COLS),
                    .VALUE_WIDTH(VALUE_WIDTH),
                    .POINTER_FIFO_DEPTH(OUTPUT_POINTER_FIFO_DEPTH),
                    .VALUE_INDEX_FIFO_DEPTH(OUTPUT_VALUE_INDEX_FIFO_DEPTH))
    output_manager (
                    .clk(clk),
                    .i_rst(rst),
                    .i_dim1_index_sum(dim1_index_sum),
                    .i_dim2_index_sum(dim2_index_sum),
                    .i_value_sum(value_sum),
                    .i_valid_sum(valid_sum),
                    .i_done_sum(done_sum),
                    .o_flow_control_pointer(flow_control_pointer),
                    .o_flow_control_value_index(flow_control_value_index),
                    .o_done(output_manager_done));

    // generate waveform (vcd file)
`ifdef GENERATE_WAVEFORM // defined in Makefile
    initial begin
        $dumpfile("waveform.vcd");
        // dump all variables in the current testbench module
        //      and in all other modules instantiated by it
        $dumpvars;
    end
`endif

endmodule
