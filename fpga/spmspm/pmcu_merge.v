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
     input  wire                               i_ctrl_feedback_prev,
     input  wire                               i_ctrl_feedback,
     input  wire                               i_ctrl_last_round,
     input  wire                               i_ctrl_valid,
     output wire                               o_ctrl_fifo_ready,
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


    localparam STATE_NORMAL   = 2'h0;
    localparam STATE_PADDING1 = 2'h2;
    localparam STATE_PADDING2 = 2'h3;

    localparam IFIFO_IDX_ADDR_WIDTH = 3;
    localparam IFIFO_IDX_DATA_WIDTH = 1 + IDX_WIDTH; // finish bit + idx

    localparam IFIFO_VAL_ADDR_WIDTH = 3;
    localparam IFIFO_VAL_DATA_WIDTH = VAL_WIDTH; // value

    localparam CTRL_FIFO1_ADDR_WIDTH = 6;
    localparam CTRL_FIFO1_DATA_WIDTH = 1; // feedback_prev
    localparam CTRL_FIFO2_ADDR_WIDTH = 6;
    localparam CTRL_FIFO2_DATA_WIDTH = 1 + 1; // feedback + last_round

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


    wire [IDX_WIDTH-1 : 0]             index[LWMT_N_WAYS-1 : 0];
    wire [LWMT_N_WAYS-1 : 0]           index_fbit;
    wire [VAL_WIDTH-1 : 0]             value[LWMT_N_WAYS-1 : 0];
    wire [LWMT_N_WAYS-1 : 0]           index_value_valid;
    wire [LWMT_N_WAYS-1 : 0]           index_value_request;

    wire                               ctrl_fifo1_wen;
    wire [CTRL_FIFO1_DATA_WIDTH-1 : 0] ctrl_fifo1_din;
    wire                               ctrl_fifo1_ren;
    wire [CTRL_FIFO1_DATA_WIDTH-1 : 0] ctrl_fifo1_dout;
    wire                               ctrl_fifo1_empty;
    wire                               ctrl_fifo1_full;

    wire                               ctrl_fifo2_wen;
    wire [CTRL_FIFO2_DATA_WIDTH-1 : 0] ctrl_fifo2_din;
    wire                               ctrl_fifo2_ren;
    wire [CTRL_FIFO2_DATA_WIDTH-1 : 0] ctrl_fifo2_dout;
    wire                               ctrl_fifo2_empty;
    wire                               ctrl_fifo2_full;

    wire                               ctrl_fifo_ready;

    wire                               ctrl_feedback;
    wire                               ctrl_feedback_prev;
    wire                               ctrl_last_round;

    wire [LWMT_N_WAYS*IDX_WIDTH-1 : 0] lwmt_din_idx;
    wire [LWMT_N_WAYS-1 : 0]           lwmt_din_idx_fbit;
    wire [LWMT_N_WAYS*VAL_WIDTH-1 : 0] lwmt_din_val;
    wire [LWMT_N_WAYS-1 : 0]           lwmt_din_valid;
    wire [LWMT_N_WAYS-1 : 0]           lwmt_ififo_ready;
    wire [IDX_WIDTH-1 : 0]             lwmt_dout_idx;
    wire                               lwmt_dout_idx_fbit;
    wire [VAL_WIDTH-1 : 0]             lwmt_dout_val;
    wire                               lwmt_dout_valid;
    wire                               lwmt_ofifo_ready;

    reg  [1:0]                         state_lwmt;

    wire                               tail_bit;
    wire                               feedback_bit;
    wire                               finish_bit;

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

    wire [VAL_WIDTH-1 : 0]             mux_val_in1;
    wire [VAL_WIDTH-1 : 0]             mux_val_in2;
    wire                               mux_val_sel;
    wire [VAL_WIDTH-1 : 0]             mux_val_out;

    reg  [MT_IFIFO_CREDIT_COUNTER_WIDTH-1 : 0] credit_counter_mt_ififo;
    reg  [OFIFO2_CREDIT_COUNTER_WIDTH-1 : 0]   credit_counter_ofifo2;

    genvar genvar_i;


    assign o_ctrl_fifo_ready = ctrl_fifo_ready;

    assign o_idx = ofifo_dout_idx;
    assign o_val = ofifo_dout_val;
    assign o_idx_val_valid = !ofifo2_empty && !ofifo_dout_feedback &&
                             !ofifo_dout_fbit && (credit_counter_mt_ififo > 0);

    assign o_next = !ofifo2_empty && !ofifo_dout_feedback &&
                    ofifo_dout_fbit && (credit_counter_mt_ififo > 0);

    assign o_tail = ofifo_dout_tail;


    ////// input data from pmcu mul

    generate
        for (genvar_i = 0; genvar_i < LWMT_N_WAYS; genvar_i = genvar_i + 1) begin
            wire                              ififo_idx_wen;
            wire [IFIFO_IDX_DATA_WIDTH-1 : 0] ififo_idx_din;
            wire                              ififo_idx_ren;
            wire [IFIFO_IDX_DATA_WIDTH-1 : 0] ififo_idx_dout;
            wire                              ififo_idx_empty;
            wire                              ififo_idx_full;

            wire                              ififo_val_wen;
            wire [IFIFO_VAL_DATA_WIDTH-1 : 0] ififo_val_din;
            wire                              ififo_val_ren;
            wire [IFIFO_VAL_DATA_WIDTH-1 : 0] ififo_val_dout;
            wire                              ififo_val_empty;
            wire                              ififo_val_full;

            wire                              ififo_idx_ready;
            wire                              ififo_idx_valid;
            wire                              ififo_val_ready;
            wire                              ififo_val_valid;

            wire                              ififo_ren;


            assign o_idx_fifo_ready[genvar_i] = ififo_idx_ready;
            assign o_val_fifo_ready[genvar_i] = ififo_val_ready;


            assign {index_fbit[genvar_i], index[genvar_i]} = ififo_idx_dout;
            assign value[genvar_i] = ififo_val_dout;
            assign index_value_valid[genvar_i] = ififo_idx_valid && ififo_val_valid;


            assign ififo_ren = index_value_valid[genvar_i] && index_value_request[genvar_i];


            assign ififo_idx_wen = i_idx_valid[genvar_i] && ififo_idx_ready;
            assign ififo_idx_din = {i_idx_fbit[genvar_i], i_idx[genvar_i*IDX_WIDTH +: IDX_WIDTH]};
            assign ififo_idx_ren = ififo_ren;

            assign ififo_idx_ready = !ififo_idx_full;
            assign ififo_idx_valid = !ififo_idx_empty;

            SyncFIFOSRL #(
                          .DATA_WIDTH(IFIFO_IDX_DATA_WIDTH),
                          .ADDR_WIDTH(IFIFO_IDX_ADDR_WIDTH))
            ififo_idx (
                       .clk(clk),
                       .i_rst(i_rst),
                       .i_wen(ififo_idx_wen),
                       .i_data(ififo_idx_din),
                       .i_ren(ififo_idx_ren),
                       .o_data(ififo_idx_dout),
                       .o_empty(ififo_idx_empty),
                       .o_full(ififo_idx_full));


            assign ififo_val_wen = i_val_valid[genvar_i] && ififo_val_ready;
            assign ififo_val_din = i_val[genvar_i*VAL_WIDTH +: VAL_WIDTH];
            assign ififo_val_ren = ififo_ren;

            assign ififo_val_ready = !ififo_val_full;
            assign ififo_val_valid = !ififo_val_empty;

            SyncFIFOSRL #(
                          .DATA_WIDTH(IFIFO_VAL_DATA_WIDTH),
                          .ADDR_WIDTH(IFIFO_VAL_ADDR_WIDTH))
            ififo_val (
                       .clk(clk),
                       .i_rst(i_rst),
                       .i_wen(ififo_val_wen),
                       .i_data(ififo_val_din),
                       .i_ren(ififo_val_ren),
                       .o_data(ififo_val_dout),
                       .o_empty(ififo_val_empty),
                       .o_full(ififo_val_full));

            // always @(posedge clk) begin
            //     if (PMCU_ID == 1) begin
            //         if (ififo_ren) begin
            //             $display("lwmt way %0d: fbit = %0d, column = %0d, value = %0d", genvar_i,
            //                      ififo_idx_dout[IDX_WIDTH],
            //                      ififo_idx_dout[IDX_WIDTH-1 : 0],
            //                      ififo_val_dout);
            //         end
            //     end
            // end

        end
    endgenerate


    generate
        for (genvar_i = 0; genvar_i < LWMT_N_WAYS; genvar_i = genvar_i + 1) begin
            if (genvar_i == LWMT_N_WAYS-1) begin
                assign index_value_request[genvar_i] = lwmt_ififo_ready[genvar_i] &&
                                                       !ctrl_fifo1_empty &&
                                                       !ctrl_feedback_prev;
            end else begin
                assign index_value_request[genvar_i] = lwmt_ififo_ready[genvar_i];
            end
        end
    endgenerate


    ////// control signals from pmcu mul

    assign ctrl_fifo_ready = !ctrl_fifo1_full && !ctrl_fifo2_full;

    assign ctrl_fifo1_wen = ctrl_fifo_ready && i_ctrl_valid;
    assign ctrl_fifo1_din = i_ctrl_feedback_prev;
    assign ctrl_fifo1_ren = lwmt_din_valid[LWMT_N_WAYS-1] && lwmt_din_idx_fbit[LWMT_N_WAYS-1];

    assign ctrl_feedback_prev = ctrl_fifo1_dout;

    SyncFIFOSRL #(
                  .DATA_WIDTH(CTRL_FIFO1_DATA_WIDTH),
                  .ADDR_WIDTH(CTRL_FIFO1_ADDR_WIDTH))
    ctrl_fifo1 (
                .clk(clk),
                .i_rst(i_rst),
                .i_wen(ctrl_fifo1_wen),
                .i_data(ctrl_fifo1_din),
                .i_ren(ctrl_fifo1_ren),
                .o_data(ctrl_fifo1_dout),
                .o_empty(ctrl_fifo1_empty),
                .o_full(ctrl_fifo1_full));


    assign ctrl_fifo2_wen = ctrl_fifo1_wen;
    assign ctrl_fifo2_din = {i_ctrl_feedback, i_ctrl_last_round};
    assign ctrl_fifo2_ren = lwmt_dout_valid && lwmt_dout_idx_fbit;

    assign {ctrl_feedback, ctrl_last_round} = ctrl_fifo2_dout;

    SyncFIFOSRL #(
                  .DATA_WIDTH(CTRL_FIFO2_DATA_WIDTH),
                  .ADDR_WIDTH(CTRL_FIFO2_ADDR_WIDTH))
    ctrl_fifo2 (
                .clk(clk),
                .i_rst(i_rst),
                .i_wen(ctrl_fifo2_wen),
                .i_data(ctrl_fifo2_din),
                .i_ren(ctrl_fifo2_ren),
                .o_data(ctrl_fifo2_dout),
                .o_empty(ctrl_fifo2_empty),
                .o_full(ctrl_fifo2_full));


    ////// input data for the last way of lightweight merge tree

    assign mux_sel = ctrl_feedback_prev;


    assign mux_idx_in1 = index[LWMT_N_WAYS-1];
    assign mux_idx_in2 = ofifo_dout_idx;
    assign mux_idx_sel = mux_sel;

    Mux2to1 #(
              .DATA_WIDTH(IDX_WIDTH))
    mux_idx (
             .i_in1(mux_idx_in1),
             .i_in2(mux_idx_in2),
             .i_sel(mux_idx_sel),
             .o_out(mux_idx_out));


    assign mux_idx_fbit_in1 = index_fbit[LWMT_N_WAYS-1];
    assign mux_idx_fbit_in2 = ofifo_dout_fbit;
    assign mux_idx_fbit_sel = mux_sel;

    Mux2to1 #(
              .DATA_WIDTH(1))
    mux_idx_fbit (
                  .i_in1(mux_idx_fbit_in1),
                  .i_in2(mux_idx_fbit_in2),
                  .i_sel(mux_idx_fbit_sel),
                  .o_out(mux_idx_fbit_out));


    assign mux_val_in1 = value[LWMT_N_WAYS-1];
    assign mux_val_in2 = ofifo_dout_val;
    assign mux_val_sel = mux_sel;

    Mux2to1 #(
              .DATA_WIDTH(VAL_WIDTH))
    mux_val (
             .i_in1(mux_val_in1),
             .i_in2(mux_val_in2),
             .i_sel(mux_val_sel),
             .o_out(mux_val_out));


    ////// lightweight merge tree

    generate
        for (genvar_i = 0; genvar_i < LWMT_N_WAYS; genvar_i = genvar_i + 1) begin
            if (genvar_i == LWMT_N_WAYS-1) begin
                assign lwmt_din_idx[genvar_i*IDX_WIDTH +: IDX_WIDTH] = mux_idx_out;
                assign lwmt_din_idx_fbit[genvar_i] = mux_idx_fbit_out;
                assign lwmt_din_val[genvar_i*VAL_WIDTH +: VAL_WIDTH] = mux_val_out;
                assign lwmt_din_valid[genvar_i] = lwmt_ififo_ready[genvar_i] && !ctrl_fifo1_empty &&
                                                  ((ctrl_feedback_prev && !ofifo2_empty && ofifo_dout_feedback) ||
                                                   (!ctrl_feedback_prev && index_value_valid[genvar_i]));
            end else begin
                assign lwmt_din_idx[genvar_i*IDX_WIDTH +: IDX_WIDTH] = index[genvar_i];
                assign lwmt_din_idx_fbit[genvar_i] = index_fbit[genvar_i];
                assign lwmt_din_val[genvar_i*VAL_WIDTH +: VAL_WIDTH] = value[genvar_i];
                assign lwmt_din_valid[genvar_i] = lwmt_ififo_ready[genvar_i] && index_value_valid[genvar_i];
            end
        end
    endgenerate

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
          .i_val(lwmt_din_val),
          .i_idx_val_valid(lwmt_din_valid),
          .o_ready(lwmt_ififo_ready),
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


    always @(posedge clk) begin
        if (i_rst) begin
            state_lwmt <= STATE_NORMAL;
        end else begin
            case (state_lwmt)
                STATE_NORMAL: begin
                    if (ctrl_last_round && lwmt_dout_valid && lwmt_dout_idx_fbit) begin
                        state_lwmt <= STATE_PADDING1;
                    end
                end
                STATE_PADDING1: begin
                    if (lwmt_ofifo_ready) begin
                        state_lwmt <= STATE_PADDING2;
                    end
                end
                STATE_PADDING2: begin
                    if (lwmt_ofifo_ready) begin
                        state_lwmt <= STATE_NORMAL;
                    end
                end
            endcase
        end
    end


    ////// output fifos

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


    assign tail_bit = (state_lwmt == STATE_PADDING1 || state_lwmt == STATE_PADDING2);
    assign feedback_bit = (state_lwmt == STATE_PADDING1 || state_lwmt == STATE_PADDING2)? 0 : ctrl_feedback;
    assign finish_bit = (state_lwmt == STATE_PADDING1 || state_lwmt == STATE_PADDING2)? 0 : lwmt_dout_idx_fbit;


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
                         (ofifo_dout_feedback && lwmt_ififo_ready[LWMT_N_WAYS-1] &&
                          !ctrl_fifo1_empty && ctrl_feedback_prev));

    assign {ofifo_dout_tail, ofifo_dout_feedback, ofifo_dout_fbit,
            ofifo_dout_idx, ofifo_dout_val} = ofifo2_dout;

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
