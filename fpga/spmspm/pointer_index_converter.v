module PointerIndexConverter
  #(
    parameter POINTER_WIDTH = 32,
    // number of pointers contained in each data block from HBM
    parameter N_POINTERS    = 16,
    parameter INDEX_WIDTH   = 32,
    // distribute converted indices to N_INDICES ways
    parameter N_INDICES     = 8)
    (
     input  wire                                  clk,
     input  wire                                  i_rst,
     input  wire [N_POINTERS*POINTER_WIDTH-1 : 0] i_pointers,
     input  wire                                  i_pointers_valid,
     output wire                                  o_pointers_request,
     input  wire                                  i_indices_request,
     output wire [N_INDICES*INDEX_WIDTH-1 : 0]    o_indices,
     output wire                                  o_indices_valid,
     output wire [N_INDICES-1 : 0]                o_indices_last);

    localparam STATE_INIT               = 3'h0;
    localparam STATE_CONVERT_POINTERS   = 3'h1;
    localparam STATE_WAIT_NEXT_POINTERS = 3'h2;
    localparam STATE_SEND_INDICES       = 3'h3;
    localparam STATE_FINISH_1           = 3'h4;
    localparam STATE_FINISH_2           = 3'h5;

    localparam INDEX_COUNTER_WIDTH   = $clog2(N_INDICES + 1);
    localparam POINTER_COUNTER_WIDTH = $clog2(N_POINTERS);

    reg  [2:0]                            state = STATE_INIT;

    reg  [N_POINTERS*POINTER_WIDTH-1 : 0] pointers;
    reg  [POINTER_WIDTH-1 : 0]            curr_pointer;
    reg  [POINTER_WIDTH-1 : 0]            prev_pointer;
    reg  [POINTER_COUNTER_WIDTH-1 : 0]    pointer_counter;

    reg  [INDEX_WIDTH-1 : 0]              indices[N_INDICES-1 : 0];
    reg  [N_INDICES-1 : 0]                indices_last;
    reg  [INDEX_WIDTH-1 : 0]              curr_index;
    reg  [POINTER_WIDTH-1 : 0]            index_num;
    reg  [INDEX_COUNTER_WIDTH-1 : 0]      index_filled;
    reg  [INDEX_COUNTER_WIDTH-1 : 0]      index_remaining;

    integer i;
    genvar genvar_i;


    assign o_pointers_request = (state == STATE_INIT) || (state == STATE_WAIT_NEXT_POINTERS);
    generate
        for (genvar_i = 0; genvar_i < N_INDICES; genvar_i = genvar_i + 1) begin
            assign o_indices[genvar_i*INDEX_WIDTH +: INDEX_WIDTH] = indices[genvar_i];
        end
    endgenerate
    assign o_indices_valid = (state == STATE_SEND_INDICES) ||
                             (state == STATE_FINISH_1) || (state == STATE_FINISH_2);
    assign o_indices_last = indices_last;


    always @(posedge clk) begin
        if (i_rst) begin
            state <= STATE_INIT;
            pointers <= 0;
            curr_pointer <= 0;
            prev_pointer <= 0;
            pointer_counter <= 0;
            for (i = 0; i < N_INDICES; i = i + 1) begin
                indices[i] <= 0;
            end
            indices_last <= 0;
            curr_index <= 0;
            index_num <= 0;
            index_filled <= 0;
            index_remaining <= 0;
        end else begin
            case (state)
                STATE_INIT: begin
                    pointers <= {{(2*POINTER_WIDTH){1'b0}},
                                 i_pointers[N_POINTERS*POINTER_WIDTH-1 : 2*POINTER_WIDTH]};
                    curr_pointer <= i_pointers[POINTER_WIDTH +: POINTER_WIDTH];
                    prev_pointer <= i_pointers[0 +: POINTER_WIDTH];
                    pointer_counter <= 1;

                    curr_index <= 0;
                    index_num <= i_pointers[POINTER_WIDTH +: POINTER_WIDTH] - i_pointers[0 +: POINTER_WIDTH];
                    index_filled <= 0;
                    index_remaining <= N_INDICES;

                    if (i_pointers_valid) begin
                        state <= STATE_CONVERT_POINTERS;
                    end
                end
                STATE_CONVERT_POINTERS: begin
                    for (i = 0; i < N_INDICES; i = i + 1) begin
                        if (index_filled <= i) begin
                            indices[i] <= curr_index;
                        end
                    end

                    if (curr_pointer < prev_pointer) begin // last pointer detected
                        indices_last <= {(N_INDICES){1'b1}} << index_filled;
                        state <= STATE_FINISH_1;
                    end else begin
                        indices_last <= 0;
                        if (index_num <= index_remaining) begin
                            pointers <= pointers >> POINTER_WIDTH;
                            curr_pointer <= pointers[0 +: POINTER_WIDTH];
                            prev_pointer <= curr_pointer;
                            pointer_counter <= pointer_counter + 1;

                            curr_index <= curr_index + 1;
                            index_num <= pointers[0 +: POINTER_WIDTH] - curr_pointer;
                            index_filled <= index_filled + index_num;
                            index_remaining <= index_remaining - index_num;
                            if (pointer_counter == N_POINTERS-1) begin
                                state <= STATE_WAIT_NEXT_POINTERS;
                            end
                        end else begin
                            index_num <= index_num - index_remaining;
                            index_filled <= 0;
                            index_remaining <= N_INDICES;
                            state <= STATE_SEND_INDICES;
                        end
                    end
                end
                STATE_WAIT_NEXT_POINTERS: begin
                    pointers <= {{(POINTER_WIDTH){1'b0}},
                                 i_pointers[N_POINTERS*POINTER_WIDTH-1 : POINTER_WIDTH]};
                    curr_pointer <= i_pointers[0 +: POINTER_WIDTH];
                    pointer_counter <= 0;

                    index_num <= i_pointers[0 +: POINTER_WIDTH] - prev_pointer;

                    if (i_pointers_valid) begin
                        state <= STATE_CONVERT_POINTERS;
                    end
                end
                STATE_SEND_INDICES: begin
                    if (i_indices_request) begin
                        state <= STATE_CONVERT_POINTERS;
                    end
                end
                STATE_FINISH_1: begin
                    if (i_indices_request) begin
                        state <= STATE_FINISH_2;
                        indices_last <= {(N_INDICES){1'b1}};
                    end
                end
                default: begin // STATE_FINISH_2
                    if (i_indices_request) begin
                        state <= STATE_INIT;
                    end
                end
            endcase
        end
    end

endmodule
