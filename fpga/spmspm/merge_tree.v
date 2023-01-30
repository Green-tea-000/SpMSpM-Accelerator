module MergeTree #(
                   parameter ROW_WIDTH      = 32,
                   parameter COL_WIDTH      = 32,
                   parameter VAL_WIDTH      = 32,
                   parameter DATA_WIDTH     = 98,
                   parameter VAL_LSB        = 0,
                   parameter COL_LSB        = VAL_WIDTH,
                   parameter ROW_LSB        = VAL_WIDTH + COL_WIDTH,
                   parameter TAIL_BIT       = VAL_WIDTH + COL_WIDTH + ROW_WIDTH,
                   parameter VALID_BIT      = VAL_WIDTH + COL_WIDTH + ROW_WIDTH + 1,
                   // cas pipelined = yes or no
                   parameter CAS_PIPELINED  = "yes",
                   // number of input sequences (ways)
                   parameter N_WAYS         = 8,
                   // merge fifo
                   parameter MERGE_FIFO_LEN = 4,
                   // credit-based flow control
                   parameter I_CREDIT_WIDTH = $clog2(N_WAYS + 1),
                   parameter O_CREDIT_WIDTH = $clog2(2 + 1),
                   parameter CREDIT_COUNTER_MAX = N_WAYS * MERGE_FIFO_LEN)
    (
     input  wire                               clk,
     input  wire                               i_rst,
     input  wire [N_WAYS*DATA_WIDTH-1 : 0]     i_in,
     input  wire [I_CREDIT_WIDTH-1 : 0]        i_credit,
     output wire [N_WAYS*DATA_WIDTH-1 : 0]     o_out,
     output wire [N_WAYS*O_CREDIT_WIDTH-1 : 0] o_credit);

    localparam N_STAGES = $clog2(N_WAYS);
    localparam CREDIT_WIDTH_MAX = $clog2(N_WAYS + 1);

    wire [N_WAYS*DATA_WIDTH-1 : 0] stage_din[N_STAGES-1 : 0];
    wire [N_WAYS*DATA_WIDTH-1 : 0] stage_dout[N_STAGES-1 : 0];

    wire [CREDIT_WIDTH_MAX-1 : 0]  stage_credit_in[N_WAYS-2 : 0];
    wire [CREDIT_WIDTH_MAX-1 : 0]  stage_credit_out[2*N_WAYS-3 : 0];

    wire                           stage_sel_in[2*N_WAYS-3 : 0];
    wire                           stage_sel_out[N_WAYS-2 : 0];

    genvar gv_i, gv_j;

    assign o_out = stage_dout[N_STAGES-1];
    generate
        for (gv_i = 0; gv_i < N_WAYS; gv_i = gv_i + 1) begin
            assign o_credit[gv_i*O_CREDIT_WIDTH +:O_CREDIT_WIDTH] = stage_credit_out[gv_i];
        end
    endgenerate

    generate
        for (gv_i = 0; gv_i < N_STAGES; gv_i = gv_i + 1) begin
            if (gv_i == 0) begin // leaf nodes
                assign stage_din[gv_i] = i_in;
            end else begin
                assign stage_din[gv_i] = stage_dout[gv_i-1];
            end
        end
    endgenerate

    generate
        for (gv_i = 0; gv_i < N_WAYS-1; gv_i = gv_i + 1) begin
            if (gv_i == N_WAYS-2) begin // root node
                assign stage_credit_in[gv_i] = i_credit;
            end else begin
                assign stage_credit_in[gv_i] = stage_credit_out[N_WAYS+gv_i];
            end
        end
    endgenerate

    generate
        for (gv_i = 0; gv_i < 2*N_WAYS-2; gv_i = gv_i + 1) begin
            if (gv_i < N_WAYS) begin
                reg  sel_reg;
                always @(posedge clk) begin
                    if (i_rst) begin
                        sel_reg <= 0;
                    end else begin
                        if (i_in[gv_i*DATA_WIDTH + VALID_BIT]) begin
                            sel_reg <= !sel_reg;
                        end
                    end
                end
                assign stage_sel_in[gv_i] = sel_reg;
            end else begin
                assign stage_sel_in[gv_i] = stage_sel_out[gv_i-N_WAYS];
            end
        end
    endgenerate

    generate
        for (gv_i = 0; gv_i < N_STAGES; gv_i = gv_i + 1) begin
            for (gv_j = 0; gv_j < 2**(N_STAGES-gv_i-1); gv_j = gv_j + 1) begin
                localparam N_MNODES = 2**(N_STAGES-gv_i-1);
                localparam MNODE_TPC = 2**(gv_i+1);
                localparam MNODE_I_CREDIT_WIDTH = (gv_i == N_STAGES-1)?
                                                  $clog2(MNODE_TPC+1) : $clog2(2*MNODE_TPC+1);
                localparam MNODE_O_CREDIT_WIDTH = $clog2(MNODE_TPC+1);
                localparam MNODE_CREDIT_COUNTER_MAX = (gv_i == N_STAGES-1)?
                                                      CREDIT_COUNTER_MAX : 2*MNODE_TPC*MERGE_FIFO_LEN;

                localparam MFIFO_ADDR_WIDTH = $clog2(MERGE_FIFO_LEN);

                localparam MFIFOS_A_DIN_LSB = gv_j*(MNODE_TPC*DATA_WIDTH);
                localparam MFIFOS_B_DIN_LSB = gv_j*(MNODE_TPC*DATA_WIDTH) + (MNODE_TPC/2)*DATA_WIDTH;

                localparam MNODE_DOUT_LSB = gv_j*(MNODE_TPC*DATA_WIDTH);

                localparam CREDIT_IN_IDX = 2**N_STAGES - 2**(N_STAGES-gv_i) + gv_j;
                localparam CREDIT_OUT_A_IDX = 2**(N_STAGES+1) - 2**(N_STAGES+1-gv_i) + 2*gv_j;
                localparam CREDIT_OUT_B_IDX = 2**(N_STAGES+1) - 2**(N_STAGES+1-gv_i) + 2*gv_j + 1;

                localparam SEL_IN_A_IDX = 2**(N_STAGES+1) - 2**(N_STAGES+1-gv_i) + 2*gv_j;
                localparam SEL_IN_B_IDX = 2**(N_STAGES+1) - 2**(N_STAGES+1-gv_i) + 2*gv_j + 1;
                localparam SEL_OUT_IDX = 2**N_STAGES - 2**(N_STAGES-gv_i) + gv_j;

                wire                                  mfifos_a_wen;
                wire                                  mfifos_a_sel;
                wire [(MNODE_TPC/2)*DATA_WIDTH-1 : 0] mfifos_a_din;
                wire [MNODE_TPC-1 : 0]                mfifos_a_ren;
                wire [MNODE_TPC*DATA_WIDTH-1 : 0]     mfifos_a_dout;
                wire [MNODE_TPC-1 : 0]                mfifos_a_empty;

                wire                                  mfifos_b_wen;
                wire                                  mfifos_b_sel;
                wire [(MNODE_TPC/2)*DATA_WIDTH-1 : 0] mfifos_b_din;
                wire [MNODE_TPC-1 : 0]                mfifos_b_ren;
                wire [MNODE_TPC*DATA_WIDTH-1 : 0]     mfifos_b_dout;
                wire [MNODE_TPC-1 : 0]                mfifos_b_empty;

                wire [MNODE_TPC-1 : 0]                mnode_fifo_empty_a;
                wire [MNODE_TPC-1 : 0]                mnode_fifo_empty_b;
                wire [MNODE_TPC-1 : 0]                mnode_fifo_ren_a;
                wire [MNODE_TPC-1 : 0]                mnode_fifo_ren_b;
                wire [MNODE_TPC*DATA_WIDTH-1 : 0]     mnode_din_a;
                wire [MNODE_TPC*DATA_WIDTH-1 : 0]     mnode_din_b;
                wire [MNODE_O_CREDIT_WIDTH-1 : 0]     mnode_credit_out_a;
                wire [MNODE_O_CREDIT_WIDTH-1 : 0]     mnode_credit_out_b;
                wire [MNODE_I_CREDIT_WIDTH-1 : 0]     mnode_credit_in;
                wire [MNODE_TPC*DATA_WIDTH-1 : 0]     mnode_dout;
                wire                                  mnode_sel;

                assign stage_dout[gv_i][MNODE_DOUT_LSB +: (MNODE_TPC*DATA_WIDTH)] = mnode_dout;

                assign stage_credit_out[CREDIT_OUT_A_IDX] = mnode_credit_out_a;
                assign stage_credit_out[CREDIT_OUT_B_IDX] = mnode_credit_out_b;

                assign stage_sel_out[SEL_OUT_IDX] = mnode_sel;

                assign mfifos_a_wen = mfifos_a_din[VALID_BIT];
                assign mfifos_a_sel = stage_sel_in[SEL_IN_A_IDX];
                assign mfifos_a_din = stage_din[gv_i][MFIFOS_A_DIN_LSB +: ((MNODE_TPC/2)*DATA_WIDTH)];
                assign mfifos_a_ren = mnode_fifo_ren_a;

                assign mfifos_b_wen = mfifos_b_din[VALID_BIT];
                assign mfifos_b_sel = stage_sel_in[SEL_IN_B_IDX];
                assign mfifos_b_din = stage_din[gv_i][MFIFOS_B_DIN_LSB +: ((MNODE_TPC/2)*DATA_WIDTH)];
                assign mfifos_b_ren = mnode_fifo_ren_b;

                MergeFIFOSet #(
                               .N_FIFOS(MNODE_TPC),
                               .DATA_WIDTH(DATA_WIDTH),
                               .ADDR_WIDTH(MFIFO_ADDR_WIDTH))
                mfifos_a (
                          .clk(clk),
                          .i_rst(i_rst),
                          .i_wen(mfifos_a_wen),
                          .i_sel(mfifos_a_sel),
                          .i_data(mfifos_a_din),
                          .i_ren(mfifos_a_ren),
                          .o_data(mfifos_a_dout),
                          .o_empty(mfifos_a_empty));

                MergeFIFOSet #(
                               .N_FIFOS(MNODE_TPC),
                               .DATA_WIDTH(DATA_WIDTH),
                               .ADDR_WIDTH(MFIFO_ADDR_WIDTH))
                mfifos_b (
                          .clk(clk),
                          .i_rst(i_rst),
                          .i_wen(mfifos_b_wen),
                          .i_sel(mfifos_b_sel),
                          .i_data(mfifos_b_din),
                          .i_ren(mfifos_b_ren),
                          .o_data(mfifos_b_dout),
                          .o_empty(mfifos_b_empty));

                assign mnode_fifo_empty_a = mfifos_a_empty;
                assign mnode_fifo_empty_b = mfifos_b_empty;
                assign mnode_din_a = mfifos_a_dout;
                assign mnode_din_b = mfifos_b_dout;
                assign mnode_credit_in = stage_credit_in[CREDIT_IN_IDX][MNODE_I_CREDIT_WIDTH-1 : 0];

                MergeNode #(
                            .ROW_WIDTH(ROW_WIDTH),
                            .COL_WIDTH(COL_WIDTH),
                            .VAL_WIDTH(VAL_WIDTH),
                            .DATA_WIDTH(DATA_WIDTH),
                            .VAL_LSB(VAL_LSB),
                            .COL_LSB(COL_LSB),
                            .ROW_LSB(ROW_LSB),
                            .TAIL_BIT(TAIL_BIT),
                            .VALID_BIT(VALID_BIT),
                            .CAS_PIPELINED(CAS_PIPELINED),
                            .TPC(MNODE_TPC),
                            .MERGE_FIFO_LEN(MERGE_FIFO_LEN),
                            .I_CREDIT_WIDTH(MNODE_I_CREDIT_WIDTH),
                            .O_CREDIT_WIDTH(MNODE_O_CREDIT_WIDTH),
                            .CREDIT_COUNTER_MAX(MNODE_CREDIT_COUNTER_MAX))
                mnode (
                       .clk(clk),
                       .i_rst(i_rst),
                       .i_fifo_empty_a(mnode_fifo_empty_a),
                       .i_fifo_empty_b(mnode_fifo_empty_b),
                       .o_fifo_ren_a(mnode_fifo_ren_a),
                       .o_fifo_ren_b(mnode_fifo_ren_b),
                       .i_in_a(mnode_din_a),
                       .i_in_b(mnode_din_b),
                       .o_credit_a(mnode_credit_out_a),
                       .o_credit_b(mnode_credit_out_b),
                       .i_credit(mnode_credit_in),
                       .o_out(mnode_dout),
                       .o_sel(mnode_sel));
            end
        end
    endgenerate
    

endmodule
