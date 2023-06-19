module IndexValDistributor
  #(
    parameter INDEX_WIDTH = 32,
    parameter VAL_WIDTH   = 32,
    parameter TUPLE_WIDTH = INDEX_WIDTH + VAL_WIDTH,
    parameter VAL_LSB     = 0,
    parameter INDEX_LSB   = VAL_WIDTH,
    // number of (index, value) tuples contained in
    // each data block from HBM
    parameter N_TUPLES    = 8,
    // distribute indices and values to N_WAYS ways
    // N_WAYS must be a multiple or a factor of N_TUPLES
    parameter N_WAYS      = 8)
    (
     input  wire                              clk,
     input  wire                              i_rst,
     input  wire [N_TUPLES*TUPLE_WIDTH-1 : 0] i_index_val_tuples,
     input  wire                              i_index_val_tuples_valid,
     input  wire                              i_index_val_tuples_last,
     // i_index_val_tuples_num is the number of
     // (index, value) tuples contained in the last data block from HBM
     // it is used only when i_index_val_tuples_last = 1
     input  wire [$clog2(N_TUPLES+1)-1 : 0]   i_index_val_tuples_num,
     output wire                              o_index_val_tuples_request,
     input  wire                              i_indices_request,
     output wire [N_WAYS*INDEX_WIDTH-1 : 0]   o_indices,
     output wire                              o_indices_valid,
     input  wire                              i_vals_request,
     output wire [N_WAYS*VAL_WIDTH-1 : 0]     o_vals,
     output wire                              o_vals_valid,
     output wire [N_WAYS-1 : 0]               o_indices_vals_last);


    wire [N_TUPLES*INDEX_WIDTH-1 : 0] din_indices;
    wire [N_TUPLES*VAL_WIDTH-1 : 0]   din_vals;

    genvar genvar_i;


    generate
        for (genvar_i = 0; genvar_i < N_TUPLES; genvar_i = genvar_i + 1) begin
            assign din_indices[genvar_i*INDEX_WIDTH +: INDEX_WIDTH] = i_index_val_tuples[genvar_i*TUPLE_WIDTH+INDEX_LSB +: INDEX_WIDTH];
            assign din_vals[genvar_i*VAL_WIDTH +: VAL_WIDTH] = i_index_val_tuples[genvar_i*TUPLE_WIDTH+VAL_LSB +: VAL_WIDTH];
        end
    endgenerate


    generate
        if (N_TUPLES <= N_WAYS) begin // N_WAYS = K * N_TUPLES
            localparam K            = N_WAYS / N_TUPLES;
            localparam COUTER_WIDTH = $clog2(K);

            localparam STATE_ACCUMULATE = 2'h0;
            localparam STATE_DISTRIBUTE = 2'h1;
            localparam STATE_FINISH     = 2'h2;

            reg  [N_WAYS*INDEX_WIDTH-1 : 0] indices;
            reg  [N_WAYS*VAL_WIDTH-1 : 0]   vals;

            reg  [1:0]                      state = STATE_ACCUMULATE;
            reg  [COUTER_WIDTH-1 : 0]       counter;
            reg                             last_flag;
            reg  [N_WAYS-1 : 0]             indices_vals_last;


            assign o_index_val_tuples_request = (state == STATE_ACCUMULATE);
            assign o_indices = indices;
            assign o_indices_valid = (state == STATE_DISTRIBUTE) || (state == STATE_FINISH);
            assign o_vals = vals;
            assign o_vals_valid = (state == STATE_DISTRIBUTE) || (state == STATE_FINISH);
            assign o_indices_vals_last = indices_vals_last;


            always @(posedge clk) begin
                if (i_rst) begin
                    state <= STATE_ACCUMULATE;
                    counter <= 0;
                    last_flag <= 0;
                    indices <= 0;
                    vals <= 0;
                    indices_vals_last <= {(N_WAYS){1'b1}};
                end else begin
                    case (state)
                        STATE_ACCUMULATE: begin
                            if (i_index_val_tuples_valid || last_flag) begin
                                indices <= (din_indices << ((K-1)*N_TUPLES*INDEX_WIDTH)) |
                                           (indices >> (N_TUPLES*INDEX_WIDTH));
                                vals <= (din_vals << ((K-1)*N_TUPLES*VAL_WIDTH)) |
                                        (vals >> (N_TUPLES*VAL_WIDTH));

                                if (i_index_val_tuples_last) begin
                                    last_flag <= 1;
                                    indices_vals_last <= indices_vals_last << i_index_val_tuples_num;
                                end else if (!last_flag) begin
                                    indices_vals_last <= indices_vals_last << N_TUPLES;
                                end

                                counter <= counter + 1;
                                if (counter == K-1) begin
                                    state <= STATE_DISTRIBUTE;
                                end
                            end
                        end
                        STATE_DISTRIBUTE: begin
                            counter <= 0;
                            if (i_indices_request && i_vals_request) begin
                                state <= (last_flag)? STATE_FINISH : STATE_ACCUMULATE;
                                indices_vals_last <= {(N_WAYS){1'b1}};
                            end
                        end
                        default: begin // STATE_FINISH
                            last_flag <= 0;
                            if (i_indices_request && i_vals_request) begin
                                state <= STATE_ACCUMULATE;
                            end
                        end
                    endcase
                end
            end
        end else begin // N_TUPLES = K * N_WAYS
            localparam K            = N_TUPLES / N_WAYS;
            localparam COUTER_WIDTH = $clog2(K);

            localparam STATE_IDLE       = 2'h0;
            localparam STATE_DISTRIBUTE = 2'h1;
            localparam STATE_FINISH     = 2'h2;

            reg  [N_TUPLES*INDEX_WIDTH-1 : 0] indices_in;
            reg  [N_TUPLES*VAL_WIDTH-1 : 0]   vals_in;

            reg  [N_WAYS*INDEX_WIDTH-1 : 0]   indices_out;
            reg  [N_WAYS*VAL_WIDTH-1 : 0]     vals_out;

            reg  [1:0]                        state = STATE_IDLE;
            reg  [COUTER_WIDTH-1 : 0]         counter;
            reg                               last_flag;
            reg  [N_WAYS-1 : 0]               indices_vals_last;
            reg  [$clog2(N_TUPLES+1)-1 : 0]   indices_vals_remaining;


            assign o_index_val_tuples_request = (state == STATE_IDLE);
            assign o_indices = indices_out;
            assign o_indices_valid = (state == STATE_DISTRIBUTE) || (state == STATE_FINISH);
            assign o_vals = vals_out;
            assign o_vals_valid = (state == STATE_DISTRIBUTE) || (state == STATE_FINISH);
            assign o_indices_vals_last = indices_vals_last;


            always @(posedge clk) begin
                if (i_rst) begin
                    state <= STATE_IDLE;
                    counter <= 0;
                    last_flag <= 0;
                    indices_in <= 0;
                    vals_in <= 0;
                    indices_out <= 0;
                    vals_out <= 0;
                    indices_vals_last <= 0;
                    indices_vals_remaining <= 0;
                end else begin
                    case (state)
                        STATE_IDLE: begin
                            counter <= 0;
                            indices_in <= {{(N_WAYS*INDEX_WIDTH){1'b0}},
                                           din_indices[N_TUPLES*INDEX_WIDTH-1 : N_WAYS*INDEX_WIDTH]};
                            vals_in <= {{(N_WAYS*VAL_WIDTH){1'b0}},
                                        din_vals[N_TUPLES*VAL_WIDTH-1 : N_WAYS*VAL_WIDTH]};
                            indices_out <= din_indices[N_WAYS*INDEX_WIDTH-1 : 0];
                            vals_out <= din_vals[N_WAYS*VAL_WIDTH-1 : 0];
                            if (i_index_val_tuples_valid) begin
                                state <= STATE_DISTRIBUTE;
                                if (i_index_val_tuples_last) begin
                                    last_flag <= 1;
                                    if (i_index_val_tuples_num >= N_WAYS) begin
                                        indices_vals_last <= 0;
                                        indices_vals_remaining <= i_index_val_tuples_num - N_WAYS;
                                    end else begin
                                        indices_vals_last <= {(N_WAYS){1'b1}} << i_index_val_tuples_num;
                                        indices_vals_remaining <= 0;
                                    end
                                end
                            end
                        end
                        STATE_DISTRIBUTE: begin
                            if (i_indices_request && i_vals_request) begin
                                counter <= counter + 1;
                                indices_in <= indices_in >> (N_WAYS * INDEX_WIDTH);
                                vals_in <= vals_in >> (N_WAYS * VAL_WIDTH);
                                indices_out <= indices_in[N_WAYS*INDEX_WIDTH-1 : 0];
                                vals_out <= vals_in[N_WAYS*VAL_WIDTH-1 : 0];

                                if (last_flag) begin
                                    if (indices_vals_remaining >= N_WAYS) begin
                                        indices_vals_last <= 0;
                                        indices_vals_remaining <= indices_vals_remaining - N_WAYS;
                                    end else begin
                                        indices_vals_last <= {(N_WAYS){1'b1}} << indices_vals_remaining;
                                        indices_vals_remaining <= 0;
                                        if (indices_vals_remaining == 0) begin
                                            state <= STATE_FINISH;
                                        end
                                    end
                                end else if (counter == K-1) begin
                                    state <= STATE_IDLE;
                                end
                            end
                        end
                        default: begin // STATE_FINISH
                            last_flag <= 0;
                            if (i_indices_request && i_vals_request) begin
                                indices_vals_last <= 0;
                                state <= STATE_IDLE;
                            end
                        end
                    endcase
                end
            end
        end
    endgenerate


endmodule
