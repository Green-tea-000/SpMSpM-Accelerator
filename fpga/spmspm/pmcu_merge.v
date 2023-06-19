module PMCUMerge #(
                   parameter PMCU_ID               = 0,
                   parameter IDX_WIDTH             = 32,
                   parameter VAL_WIDTH             = 32,
                   // LWMT_N_WAYS should be a power of 2
                   parameter LWMT_N_WAYS           = 4,
                   parameter LWMT_IFIFO_ADDR_WIDTH = 3,
                   parameter LWMT_OFIFO_ADDR_WIDTH = 10,
                   // each merge tree way is equipped with
                   // 2 input merge FIFOs of length MT_MERGE_FIFO_LEN
                   // credit value returned each cycle:
                   //   - two merge FIFOs are dequeued    => 2
                   //   - only one merge FIFO is dequeued => 1
                   //   - otherwise                       => 0
                   parameter MT_MERGE_FIFO_LEN     = 4,
                   parameter MT_O_CREDIT_WIDTH     = $clog2(2 + 1))
    (
     input  wire                               clk,
     input  wire                               i_rst,
     input  wire                               i_start,
     input  wire                               i_feedback,
     input  wire                               i_last_round,
     output wire                               o_ready,
     input  wire [LWMT_N_WAYS*IDX_WIDTH-1 : 0] i_idx,
     input  wire [LWMT_N_WAYS-1 : 0]           i_idx_fbit, // finish bit
     input  wire [LWMT_N_WAYS-1 : 0]           i_idx_valid,
     output wire [LWMT_N_WAYS-1 : 0]           o_idx_fifo_ready,
     input  wire [LWMT_N_WAYS*VAL_WIDTH-1 : 0] i_val,
     input  wire [LWMT_N_WAYS-1 : 0]           i_val_valid,
     output wire [LWMT_N_WAYS-1 : 0]           o_val_fifo_ready,
     output wire [IDX_WIDTH-1 : 0]             o_idx,
     output wire [VAL_WIDTH-1 : 0]             o_val,
     output wire                               o_idx_val_valid,
     output wire                               o_next,
     output wire                               o_tail,
     input  wire [MT_O_CREDIT_WIDTH-1 : 0]     i_credit);


    localparam STATE_READY    = 2'h0;
    localparam STATE_BUSY     = 2'h1;
    localparam STATE_PADDING1 = 2'h2;
    localparam STATE_PADDING2 = 2'h3;

    localparam STATE_OUTPUT   = 1'h0;
    localparam STATE_FEEDBACK = 1'h1;

    // information contained in each entry of an output FIFO (OFIFO):
    //   - tail bit
    //   - feedback bit
    //   - finish bit
    //   - index
    //   - value
    // OFIFO1 is implemented using BRAMs (read latency = 1 cycle)
    // OFIFO2 is implemented using SRLs or LUTRAMs (read latency = 0)
    // OFIFO2 is used to make implementation easier
    localparam OFIFO_DATA_WIDTH  = 1 + 1 + 1 + IDX_WIDTH + VAL_WIDTH;
    localparam OFIFO1_ADDR_WIDTH = LWMT_OFIFO_ADDR_WIDTH;
    localparam OFIFO2_ADDR_WIDTH = 3;
    localparam OFIFO2_LEN        = 2**OFIFO2_ADDR_WIDTH;

    localparam MT_IFIFO_CREDIT_COUNTER_MAX = 2 * MT_MERGE_FIFO_LEN;
    localparam MT_IFIFO_CREDIT_COUNTER_WIDTH = $clog2(MT_IFIFO_CREDIT_COUNTER_MAX + 1);
    localparam OFIFO2_CREDIT_COUNTER_MAX = OFIFO2_LEN;
    localparam OFIFO2_CREDIT_COUNTER_WIDTH = $clog2(OFIFO2_CREDIT_COUNTER_MAX + 1);


    reg  [1:0]                         state_lwmt;
    reg                                last_round;
    wire                               tail_bit;

    reg                                state_ctrl;
    wire                               feedback_bit;

    wire                               finish_bit;

    wire [LWMT_N_WAYS*IDX_WIDTH-1 : 0] lwmt_din_idx;
    wire [LWMT_N_WAYS-1 : 0]           lwmt_din_idx_fbit;
    wire [LWMT_N_WAYS-1 : 0]           lwmt_din_idx_valid;
    wire [LWMT_N_WAYS-1 : 0]           lwmt_din_idx_fifo_ready;
    wire [LWMT_N_WAYS*VAL_WIDTH-1 : 0] lwmt_din_val;
    wire [LWMT_N_WAYS-1 : 0]           lwmt_din_val_valid;
    wire [LWMT_N_WAYS-1 : 0]           lwmt_din_val_fifo_ready;
    wire [IDX_WIDTH-1 : 0]             lwmt_dout_idx;
    wire                               lwmt_dout_idx_fbit;
    wire [VAL_WIDTH-1 : 0]             lwmt_dout_val;
    wire                               lwmt_dout_valid;
    wire                               lwmt_ofifo_ready;

    wire                               ofifo1_wen;
    wire [OFIFO_DATA_WIDTH-1 : 0]      ofifo1_din;
    wire                               ofifo1_ren;
    wire [OFIFO_DATA_WIDTH-1 : 0]      ofifo1_dout;
    wire                               ofifo1_empty;
    wire                               ofifo1_full;

    wire                               ofifo2_wen;
    wire [OFIFO_DATA_WIDTH-1 : 0]      ofifo2_din;
    wire                               ofifo2_ren;
    wire [OFIFO_DATA_WIDTH-1 : 0]      ofifo2_dout;
    wire                               ofifo2_empty;

    wire                               ofifo_dout_tail;
    wire                               ofifo_dout_feedback;
    wire                               ofifo_dout_fbit;
    wire [IDX_WIDTH-1 : 0]             ofifo_dout_idx;
    wire [VAL_WIDTH-1 : 0]             ofifo_dout_val;

    reg                                ofifo1_dout_valid;
    wire                               ofifo2_dout_valid;

    wire                               mux_sel;

    wire [IDX_WIDTH-1 : 0]             mux_idx_in1;
    wire [IDX_WIDTH-1 : 0]             mux_idx_in2;
    wire                               mux_idx_sel;
    wire [IDX_WIDTH-1 : 0]             mux_idx_out;

    wire                               mux_idx_fbit_in1;
    wire                               mux_idx_fbit_in2;
    wire                               mux_idx_fbit_sel;
    wire                               mux_idx_fbit_out;

    wire                               mux_idx_valid_in1;
    wire                               mux_idx_valid_in2;
    wire                               mux_idx_valid_sel;
    wire                               mux_idx_valid_out;

    wire [VAL_WIDTH-1 : 0]             mux_val_in1;
    wire [VAL_WIDTH-1 : 0]             mux_val_in2;
    wire                               mux_val_sel;
    wire [VAL_WIDTH-1 : 0]             mux_val_out;

    wire                               mux_val_valid_in1;
    wire                               mux_val_valid_in2;
    wire                               mux_val_valid_sel;
    wire                               mux_val_valid_out;

    reg  [MT_IFIFO_CREDIT_COUNTER_WIDTH-1 : 0] credit_counter_mt_ififo;
    reg  [OFIFO2_CREDIT_COUNTER_WIDTH-1 : 0]   credit_counter_ofifo2;

    genvar genvar_i;


    assign o_ready = (state_lwmt == STATE_READY);
    assign o_idx_fifo_ready = lwmt_din_idx_fifo_ready;
    assign o_val_fifo_ready = lwmt_din_val_fifo_ready;
    assign o_idx = ofifo_dout_idx;
    assign o_val = ofifo_dout_val;
    assign o_idx_val_valid = !ofifo2_empty && !ofifo_dout_feedback &&
                             !ofifo_dout_fbit && (credit_counter_mt_ififo > 0);
    assign o_next = !ofifo2_empty && !ofifo_dout_feedback &&
                    ofifo_dout_fbit && (credit_counter_mt_ififo > 0);
    assign o_tail = ofifo_dout_tail;


    assign tail_bit = (state_lwmt == STATE_PADDING1 || state_lwmt == STATE_PADDING2);
    assign feedback_bit = (state_ctrl == STATE_FEEDBACK);
    assign finish_bit = (state_lwmt == STATE_PADDING1 || state_lwmt == STATE_PADDING2)? 0 : lwmt_dout_idx_fbit;

    assign {ofifo_dout_tail, ofifo_dout_feedback, ofifo_dout_fbit,
            ofifo_dout_idx, ofifo_dout_val} = ofifo2_dout;


    always @(posedge clk) begin
        if (i_rst) begin
            last_round <= 0;
            state_lwmt <= STATE_READY;
        end else begin
            case (state_lwmt)
                STATE_READY: begin
                    last_round <= i_last_round;
                    if (i_start) begin
                        state_lwmt <= STATE_BUSY;
                    end
                end
                STATE_BUSY: begin
                    if (lwmt_dout_valid && lwmt_dout_idx_fbit) begin
                        state_lwmt <= (last_round)? STATE_PADDING1 : STATE_READY;
                    end
                end
                STATE_PADDING1: begin
                    if (lwmt_ofifo_ready) begin
                        state_lwmt <= STATE_PADDING2;
                    end
                end
                default: begin // STATE_PADDING2
                    if (lwmt_ofifo_ready) begin
                        state_lwmt <= STATE_READY;
                    end
                end
            endcase
        end
    end


    always @(posedge clk) begin
        if (i_rst) begin
            state_ctrl <= STATE_OUTPUT;
        end else begin
            case (state_ctrl)
                STATE_OUTPUT: begin
                    if (i_start && i_feedback && (state_lwmt == STATE_READY)) begin
                        state_ctrl <= STATE_FEEDBACK;
                    end
                end
                default: begin // STATE_FEEDBACK
                    if (i_start && !i_feedback && (state_lwmt == STATE_READY)) begin
                        state_ctrl <= STATE_OUTPUT;
                    end
                end
            endcase
        end
    end


    always @(posedge clk) begin
        if (i_rst) begin
            credit_counter_mt_ififo <= MT_IFIFO_CREDIT_COUNTER_MAX;
            credit_counter_ofifo2 <= OFIFO2_CREDIT_COUNTER_MAX;
        end else begin
            // credit_counter_mt_ififo
            if (!ofifo2_empty && !ofifo_dout_feedback &&
                !ofifo_dout_fbit && (credit_counter_mt_ififo > 0)) begin
                credit_counter_mt_ififo <= credit_counter_mt_ififo + i_credit - 1;
            end else begin
                credit_counter_mt_ififo <= credit_counter_mt_ififo + i_credit;
            end

            // credit_counter_ofifo2
            if (ofifo1_ren && !ofifo2_ren) begin
                credit_counter_ofifo2 <= credit_counter_ofifo2 - 1;
            end else if (!ofifo1_ren && ofifo2_ren) begin
                credit_counter_ofifo2 <= credit_counter_ofifo2 + 1;
            end
        end
    end


    assign mux_sel = !ofifo2_empty && ofifo_dout_feedback;


    assign mux_idx_in1 = i_idx[(LWMT_N_WAYS-1)*IDX_WIDTH +: IDX_WIDTH];
    assign mux_idx_in2 = ofifo_dout_idx;
    assign mux_idx_sel = mux_sel;

    Mux2to1 #(
              .DATA_WIDTH(IDX_WIDTH))
    mux_idx (
             .i_in1(mux_idx_in1),
             .i_in2(mux_idx_in2),
             .i_sel(mux_idx_sel),
             .o_out(mux_idx_out));


    assign mux_idx_fbit_in1 = i_idx_fbit[LWMT_N_WAYS-1];
    assign mux_idx_fbit_in2 = ofifo_dout_fbit;
    assign mux_idx_fbit_sel = mux_sel;

    Mux2to1 #(
              .DATA_WIDTH(1))
    mux_idx_fbit (
                  .i_in1(mux_idx_fbit_in1),
                  .i_in2(mux_idx_fbit_in2),
                  .i_sel(mux_idx_fbit_sel),
                  .o_out(mux_idx_fbit_out));


    assign mux_idx_valid_in1 = i_idx_valid[LWMT_N_WAYS-1];
    assign mux_idx_valid_in2 = mux_sel;
    assign mux_idx_valid_sel = mux_sel;

    Mux2to1 #(
              .DATA_WIDTH(1))
    mux_idx_valid (
                   .i_in1(mux_idx_valid_in1),
                   .i_in2(mux_idx_valid_in2),
                   .i_sel(mux_idx_valid_sel),
                   .o_out(mux_idx_valid_out));


    assign mux_val_in1 = i_val[(LWMT_N_WAYS-1)*VAL_WIDTH +: VAL_WIDTH];
    assign mux_val_in2 = ofifo_dout_val;
    assign mux_val_sel = mux_sel;

    Mux2to1 #(
              .DATA_WIDTH(VAL_WIDTH))
    mux_val (
             .i_in1(mux_val_in1),
             .i_in2(mux_val_in2),
             .i_sel(mux_val_sel),
             .o_out(mux_val_out));


    assign mux_val_valid_in1 = i_val_valid[LWMT_N_WAYS-1];
    assign mux_val_valid_in2 = mux_sel;
    assign mux_val_valid_sel = mux_sel;

    Mux2to1 #(
              .DATA_WIDTH(1))
    mux_val_valid (
                   .i_in1(mux_val_valid_in1),
                   .i_in2(mux_val_valid_in2),
                   .i_sel(mux_val_valid_sel),
                   .o_out(mux_val_valid_out));


    // input data of lightweight merge tree: ways 0, 1, ..., LWMT_NWAYS-2
    generate
        for (genvar_i = 0; genvar_i < LWMT_N_WAYS-1; genvar_i = genvar_i + 1) begin
            assign lwmt_din_idx[genvar_i*IDX_WIDTH +: IDX_WIDTH] = i_idx[genvar_i*IDX_WIDTH +: IDX_WIDTH];
            assign lwmt_din_idx_fbit[genvar_i] = i_idx_fbit[genvar_i];
            assign lwmt_din_idx_valid[genvar_i] = i_idx_valid[genvar_i] && lwmt_din_idx_fifo_ready[genvar_i];
            assign lwmt_din_val[genvar_i*VAL_WIDTH +: VAL_WIDTH] = i_val[genvar_i*VAL_WIDTH +: VAL_WIDTH];
            assign lwmt_din_val_valid[genvar_i] = i_val_valid[genvar_i] && lwmt_din_val_fifo_ready[genvar_i];
        end
    endgenerate

    // input data of lightweight merge tree: way LWMT_NWAYS-1
    assign lwmt_din_idx[(LWMT_N_WAYS-1)*IDX_WIDTH +: IDX_WIDTH] = mux_idx_out;
    assign lwmt_din_idx_fbit[LWMT_N_WAYS-1] = mux_idx_fbit_out;
    assign lwmt_din_idx_valid[LWMT_N_WAYS-1] = mux_idx_valid_out && lwmt_din_idx_fifo_ready[LWMT_N_WAYS-1];
    assign lwmt_din_val[(LWMT_N_WAYS-1)*VAL_WIDTH +: VAL_WIDTH] = mux_val_out;
    assign lwmt_din_val_valid[LWMT_N_WAYS-1] = mux_val_valid_out && lwmt_din_val_fifo_ready[LWMT_N_WAYS-1];

    assign lwmt_ofifo_ready = !ofifo1_full;

    LwMergeTree #(
                  .PMCU_ID(PMCU_ID),
                  .IDX_WIDTH(IDX_WIDTH),
                  .VAL_WIDTH(VAL_WIDTH),
                  .N_WAYS(LWMT_N_WAYS),
                  .IFIFO_ADDR_WIDTH(LWMT_IFIFO_ADDR_WIDTH))
    lwmt (
          .clk(clk),
          .i_rst(i_rst),
          .i_idx(lwmt_din_idx),
          .i_idx_fbit(lwmt_din_idx_fbit),
          .i_idx_valid(lwmt_din_idx_valid),
          .o_idx_fifo_ready(lwmt_din_idx_fifo_ready),
          .i_val(lwmt_din_val),
          .i_val_valid(lwmt_din_val_valid),
          .o_val_fifo_ready(lwmt_din_val_fifo_ready),
          .o_idx(lwmt_dout_idx),
          .o_idx_fbit(lwmt_dout_idx_fbit),
          .o_val(lwmt_dout_val),
          .o_idx_val_valid(lwmt_dout_valid),
          .i_ready(lwmt_ofifo_ready));

    // always @(posedge clk) begin
    //     if (PMCU_ID == 1) begin
    //         if (lwmt_dout_valid) begin
    //             $display("@@@@@@ [pmcu_merge.v] lwmt output (PMCU %0d)", PMCU_ID);
    //             $display("  feedback bit = %0d", feedback_bit);
    //             $display("  fbit = %0d", lwmt_dout_idx_fbit);
    //             $display("  column = %0d, value = %0d", lwmt_dout_idx, lwmt_dout_val);
    //         end
    //     end
    // end


    assign ofifo1_wen = lwmt_dout_valid || ((state_lwmt == STATE_PADDING1 ||
                                             state_lwmt == STATE_PADDING2) && lwmt_ofifo_ready);
    assign ofifo1_din = {tail_bit, feedback_bit, finish_bit, lwmt_dout_idx, lwmt_dout_val};
    assign ofifo1_ren = !ofifo1_empty && (credit_counter_ofifo2 > 0);

    SyncFIFOBRAM #(
                   .DATA_WIDTH(OFIFO_DATA_WIDTH),
                   .ADDR_WIDTH(OFIFO1_ADDR_WIDTH))
    ofifo1 (
            .clk(clk),
            .i_rst(i_rst),
            .i_wen(ofifo1_wen),
            .i_data(ofifo1_din),
            .i_ren(ofifo1_ren),
            .o_data(ofifo1_dout),
            .o_empty(ofifo1_empty),
            .o_full(ofifo1_full));


    always @(posedge clk) begin
        ofifo1_dout_valid <= ofifo1_ren;
    end

    assign ofifo2_wen = ofifo1_dout_valid;
    assign ofifo2_din = ofifo1_dout;
    assign ofifo2_ren = !ofifo2_empty &&
                        ((!ofifo_dout_feedback && ((credit_counter_mt_ififo > 0) || ofifo_dout_fbit)) ||
                         (ofifo_dout_feedback && lwmt_din_idx_fifo_ready[LWMT_N_WAYS-1]));

    SyncFIFOSRL #(
                  .DATA_WIDTH(OFIFO_DATA_WIDTH),
                  .ADDR_WIDTH(OFIFO2_ADDR_WIDTH))
    ofifo2 (
            .clk(clk),
            .i_rst(i_rst),
            .i_wen(ofifo2_wen),
            .i_data(ofifo2_din),
            .i_ren(ofifo2_ren),
            .o_data(ofifo2_dout),
            .o_empty(ofifo2_empty),
            .o_full());

    // always @(posedge clk) begin
    //     if (PMCU_ID == 1) begin
    //         if (ofifo2_wen) begin
    //             $display("$$$$$$ [pmcu_merge.v] data coming to ofifo2 (PMCU %0d)", PMCU_ID);
    //             $display("  feedback bit = %0d", ofifo2_din[VAL_WIDTH+IDX_WIDTH+1]);
    //             $display("  fbit = %0d", ofifo2_din[VAL_WIDTH+IDX_WIDTH]);
    //             $display("  column = %0d, value = %0d",
    //                      ofifo2_din[VAL_WIDTH +: IDX_WIDTH],
    //                      ofifo2_din[0 +: VAL_WIDTH]);
    //         end
    //     end
    // end

endmodule
