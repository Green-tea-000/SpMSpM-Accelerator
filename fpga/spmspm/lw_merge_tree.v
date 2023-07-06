module LwMergeTree #(
                     parameter PMCU_ID                  = 0,
                     parameter IDX_WIDTH                = 32,
                     parameter VAL_WIDTH                = 32,
                     // N_WAYS should be a power of 2
                     parameter N_WAYS                   = 4,
                     parameter IFIFO_ADDR_WIDTH         = 3,
                     parameter OFIFO_CREDIT_COUNTER_MAX = 1024)
    (
     input  wire                          clk,
     input  wire                          i_rst,
     input  wire [N_WAYS*IDX_WIDTH-1 : 0] i_idx,
     input  wire [N_WAYS-1 : 0]           i_idx_fbit, // finish bit
     input  wire [N_WAYS*VAL_WIDTH-1 : 0] i_val,
     input  wire [N_WAYS-1 : 0]           i_idx_val_valid,
     output wire [N_WAYS-1 : 0]           o_ready,
     input  wire                          i_ctrl_feedback,
     input  wire                          i_ctrl_last_round,
     input  wire                          i_ctrl_valid,
     output wire                          o_ctrl_fifo_ready,
     output wire [IDX_WIDTH-1 : 0]        o_idx,
     output wire [VAL_WIDTH-1 : 0]        o_val,
     output wire                          o_idx_val_valid,
     output wire                          o_tail_bit,
     output wire                          o_feedback_bit,
     output wire                          o_finish_bit,
     input  wire                          i_credit);


    localparam N_NODES                     = N_WAYS - 1;
    localparam N_LEAVES                    = N_WAYS / 2;

    localparam IFIFO_DATA_WIDTH            = 1 + IDX_WIDTH + VAL_WIDTH;

    // accumulation fifos
    localparam AFIFO1_ADDR_WIDTH           = 4;
    localparam AFIFO2_ADDR_WIDTH           = 4;
    localparam AFIFO1_DATA_WIDTH           = IDX_WIDTH + 1 + 1 + 1; // idx + tail + feedback + finish
    localparam AFIFO2_DATA_WIDTH           = VAL_WIDTH + 1; // val + last
    localparam AFIFO1_CREDIT_COUNTER_MAX   = 2**AFIFO1_ADDR_WIDTH;
    localparam AFIFO1_CREDIT_COUNTER_WIDTH = $clog2(AFIFO1_CREDIT_COUNTER_MAX + 1);
    localparam AFIFO2_CREDIT_COUNTER_MAX   = 2**AFIFO2_ADDR_WIDTH;
    localparam AFIFO2_CREDIT_COUNTER_WIDTH = $clog2(AFIFO2_CREDIT_COUNTER_MAX + 1);

    localparam OFIFO_CREDIT_COUNTER_WIDTH  = $clog2(OFIFO_CREDIT_COUNTER_MAX + 1);

    localparam CTRL_FIFO_ADDR_WIDTH        = 6;
    localparam CTRL_FIFO_DATA_WIDTH        = 1 + 1; // feedback + last_round

    localparam STATE_NORMAL                = 2'h0;
    localparam STATE_PADDING1              = 2'h2;
    localparam STATE_PADDING2              = 2'h3;


    wire [IDX_WIDTH : 0]   mtree_din_key[N_WAYS-1 : 0];
    wire [VAL_WIDTH-1 : 0] mtree_din_val[N_WAYS-1 : 0];
    wire [N_WAYS-1 : 0]    mtree_din_valid;
    wire [IDX_WIDTH : 0]   mtree_dout_key;
    wire [VAL_WIDTH-1 : 0] mtree_dout_val;
    wire                   mtree_dout_valid;
    wire                   mtree_dout_fbit;

    wire                   mtree_dout_send;

    wire [N_WAYS-1 : 0]    way_selected;

    wire [IDX_WIDTH : 0]   lw_mnode_key_a[N_NODES-1 : 0];
    wire [IDX_WIDTH : 0]   lw_mnode_key_b[N_NODES-1 : 0];
    wire [IDX_WIDTH : 0]   lw_mnode_key[N_NODES-1 : 0];
    wire [VAL_WIDTH-1 : 0] lw_mnode_val_a[N_NODES-1 : 0];
    wire [VAL_WIDTH-1 : 0] lw_mnode_val_b[N_NODES-1 : 0];
    wire [VAL_WIDTH-1 : 0] lw_mnode_val[N_NODES-1 : 0];
    wire [N_NODES-1 : 0]   lw_mnode_selected;
    wire [N_NODES-1 : 0]   lw_mnode_selected_a;
    wire [N_NODES-1 : 0]   lw_mnode_selected_b;

    reg  [AFIFO1_CREDIT_COUNTER_WIDTH-1 : 0] afifo1_credit_counter;
    wire                                     afifo1_credit_available;
    wire                                     afifo1_credit_minus;
    wire                                     afifo1_credit_plus1;
    wire                                     afifo1_credit_plus2;

    reg  [AFIFO2_CREDIT_COUNTER_WIDTH-1 : 0] afifo2_credit_counter;
    wire                                     afifo2_credit_available;
    wire                                     afifo2_credit_minus;
    wire                                     afifo2_credit_plus;

    wire                                     afifos_credit_available;

    reg  [OFIFO_CREDIT_COUNTER_WIDTH-1 : 0]  ofifo_credit_counter;
    wire                                     ofifo_credit_available;
    wire                                     ofifo_credit_minus;
    wire                                     ofifo_credit_plus;

    wire                                     ctrl_fifo_wen;
    wire [CTRL_FIFO_DATA_WIDTH-1 : 0]        ctrl_fifo_din;
    wire                                     ctrl_fifo_ren;
    wire [CTRL_FIFO_DATA_WIDTH-1 : 0]        ctrl_fifo_dout;
    wire                                     ctrl_fifo_full;

    wire                                     ctrl_feedback;
    wire                                     ctrl_last_round;

    reg  [1:0]                               state;
    wire                                     padding;

    wire                                     mtree_dout_padding_send;

    reg  [IDX_WIDTH-1 : 0]                   preg_idx1;
    reg  [IDX_WIDTH-1 : 0]                   preg_idx2;
    reg  [IDX_WIDTH-1 : 0]                   preg_idx3;
    reg  [VAL_WIDTH-1 : 0]                   preg_val1;
    reg  [VAL_WIDTH-1 : 0]                   preg_val2;
    reg  [VAL_WIDTH-1 : 0]                   preg_val3;
    reg                                      preg_valid1;
    reg                                      preg_valid2;
    reg                                      preg_valid3;
    reg                                      preg_tail_bit1;
    reg                                      preg_tail_bit2;
    reg                                      preg_tail_bit3;
    reg                                      preg_feedback_bit1;
    reg                                      preg_feedback_bit2;
    reg                                      preg_feedback_bit3;
    reg                                      preg_finish_bit1;
    reg                                      preg_finish_bit2;
    reg                                      preg_finish_bit3;

    reg                                      last_flag;

    wire                                     afifo1_wen;
    wire [AFIFO1_DATA_WIDTH-1 : 0]           afifo1_din;
    wire                                     afifo1_ren;
    wire [AFIFO1_DATA_WIDTH-1 : 0]           afifo1_dout;
    wire                                     afifo1_empty;

    wire                                     afifo1_valid;
    wire [IDX_WIDTH-1 : 0]                   afifo1_dout_idx;
    wire                                     afifo1_dout_tail;
    wire                                     afifo1_dout_feedback;
    wire                                     afifo1_dout_finish;

    wire                                     afifo2_wen;
    wire [AFIFO2_DATA_WIDTH-1 : 0]           afifo2_din;
    wire                                     afifo2_ren;
    wire [AFIFO2_DATA_WIDTH-1 : 0]           afifo2_dout;
    wire                                     afifo2_empty;

    wire                                     afifo2_valid;
    wire [VAL_WIDTH-1 : 0]                   afifo2_dout_val;
    wire                                     afifo2_dout_last;

    wire [VAL_WIDTH-1 : 0]                   acc_din;
    wire                                     acc_din_valid;
    wire                                     acc_din_last;
    wire                                     acc_din_ready;
    wire [VAL_WIDTH-1 : 0]                   acc_dout;
    wire                                     acc_dout_valid;
    wire                                     acc_dout_last;
    wire                                     acc_dout_ready;

    reg  [IDX_WIDTH-1 : 0]                   oreg_idx;
    reg  [VAL_WIDTH-1 : 0]                   oreg_val;
    reg                                      oreg_valid;
    reg                                      oreg_tail;
    reg                                      oreg_feedback;
    reg                                      oreg_finish;

    genvar genvar_i;


    assign o_ctrl_fifo_ready = !ctrl_fifo_full;

    assign o_idx = oreg_idx;
    assign o_val = oreg_val;
    assign o_idx_val_valid = oreg_valid;
    assign o_tail_bit = oreg_tail;
    assign o_feedback_bit = oreg_feedback;
    assign o_finish_bit = oreg_finish;


    ////// lightweight merge tree

    assign mtree_dout_key = lw_mnode_key[0];
    assign mtree_dout_val = lw_mnode_val[0];
    assign mtree_dout_valid = (&mtree_din_valid);
    assign mtree_dout_fbit = mtree_dout_key[IDX_WIDTH];

    assign mtree_dout_send = mtree_dout_valid && afifos_credit_available;


    generate
        for (genvar_i = 0; genvar_i < N_WAYS; genvar_i = genvar_i + 1) begin
            if (genvar_i % 2 == 0) begin
                localparam LEAF_NODE = (N_NODES - N_LEAVES) + (genvar_i / 2);
                assign way_selected[genvar_i] = lw_mnode_selected_a[LEAF_NODE];
            end else begin
                localparam LEAF_NODE = (N_NODES - N_LEAVES) + (genvar_i / 2);
                assign way_selected[genvar_i] = lw_mnode_selected_b[LEAF_NODE];
            end
        end
    endgenerate


    generate
        for (genvar_i = 0; genvar_i < N_WAYS; genvar_i = genvar_i + 1) begin
            wire                          ififo_wen;
            wire [IFIFO_DATA_WIDTH-1 : 0] ififo_din;
            wire                          ififo_ren;
            wire [IFIFO_DATA_WIDTH-1 : 0] ififo_dout;
            wire                          ififo_empty;
            wire                          ififo_full;

            reg  [IDX_WIDTH : 0]          idx_reg; // finish bit + index
            reg  [VAL_WIDTH-1 : 0]        val_reg; // value
            reg                           idx_val_valid;


            assign o_ready[genvar_i] = !ififo_full;

            assign mtree_din_key[genvar_i] = idx_reg;
            assign mtree_din_val[genvar_i] = val_reg;

            assign mtree_din_valid[genvar_i] = idx_val_valid;


            always @(posedge clk) begin
                if (i_rst) begin
                    idx_reg <= 0;
                    val_reg <= 0;
                    idx_val_valid <= 0;
                end else begin
                    if (!ififo_empty &&
                        (!idx_val_valid || (mtree_dout_send && way_selected[genvar_i]))) begin
                        {idx_reg, val_reg} <= ififo_dout;
                        idx_val_valid <= 1;
                    end else if (mtree_dout_send &&
                                 (mtree_dout_fbit || (way_selected[genvar_i] && ififo_empty))) begin
                        idx_val_valid <= 0;
                    end
                end
            end


            assign ififo_wen = i_idx_val_valid[genvar_i];
            assign ififo_din = {i_idx_fbit[genvar_i],
                                i_idx[genvar_i*IDX_WIDTH +: IDX_WIDTH],
                                i_val[genvar_i*VAL_WIDTH +: VAL_WIDTH]};
            assign ififo_ren = !ififo_empty &&
                               (!idx_val_valid || (mtree_dout_send && way_selected[genvar_i]));

            SyncFIFOSRL #(
                          .DATA_WIDTH(IFIFO_DATA_WIDTH),
                          .ADDR_WIDTH(IFIFO_ADDR_WIDTH))
            ififo (
                   .clk(clk),
                   .i_rst(i_rst),
                   .i_wen(ififo_wen),
                   .i_data(ififo_din),
                   .i_ren(ififo_ren),
                   .o_data(ififo_dout),
                   .o_empty(ififo_empty),
                   .o_full(ififo_full));


            // always @(posedge clk) begin
            //     if (PMCU_ID == 1) begin
            //         if (ififo_wen) begin
            //             $display("###### [lw_merge_tree.v] data to lwmt input fifo (PMCU %0d, lwmt way %0d)",
            //                      PMCU_ID, genvar_i);
            //             $display("  fbit   = %0d", ififo_din[VAL_WIDTH+IDX_WIDTH]);
            //             $display("  column = %0d", ififo_din[VAL_WIDTH+IDX_WIDTH-1 : VAL_WIDTH]);
            //             $display("  value  = %0d", ififo_din[VAL_WIDTH-1 : 0]);
            //         end
            //     end
            // end

        end
    endgenerate


    generate
        for (genvar_i = 0; genvar_i < N_NODES; genvar_i = genvar_i + 1) begin
            if (genvar_i >= (N_NODES - N_LEAVES)) begin // leaf nodes
                localparam WAY_A = (genvar_i - (N_NODES - N_LEAVES)) * 2;
                localparam WAY_B = (genvar_i - (N_NODES - N_LEAVES)) * 2 + 1;
                assign lw_mnode_key_a[genvar_i] = mtree_din_key[WAY_A];
                assign lw_mnode_key_b[genvar_i] = mtree_din_key[WAY_B];
                assign lw_mnode_val_a[genvar_i] = mtree_din_val[WAY_A];
                assign lw_mnode_val_b[genvar_i] = mtree_din_val[WAY_B];
            end else begin
                localparam CHILD_NODE_A = genvar_i * 2 + 1;
                localparam CHILD_NODE_B = genvar_i * 2 + 2;
                assign lw_mnode_key_a[genvar_i] = lw_mnode_key[CHILD_NODE_A];
                assign lw_mnode_key_b[genvar_i] = lw_mnode_key[CHILD_NODE_B];
                assign lw_mnode_val_a[genvar_i] = lw_mnode_val[CHILD_NODE_A];
                assign lw_mnode_val_b[genvar_i] = lw_mnode_val[CHILD_NODE_B];
            end
        end
    endgenerate


    generate
        for (genvar_i = 0; genvar_i < N_NODES; genvar_i = genvar_i + 1) begin
            if (genvar_i == 0) begin // root node
                assign lw_mnode_selected[genvar_i] = 1;
            end else if (genvar_i % 2 == 1) begin
                localparam PARENT_NODE = (genvar_i - 1) / 2;
                assign lw_mnode_selected[genvar_i] = lw_mnode_selected_a[PARENT_NODE];
            end else begin
                localparam PARENT_NODE = (genvar_i - 2) / 2;
                assign lw_mnode_selected[genvar_i] = lw_mnode_selected_b[PARENT_NODE];
            end
        end
    endgenerate


    generate
        for (genvar_i = 0; genvar_i < N_NODES; genvar_i = genvar_i + 1) begin
            LwMergeNode #(
                          .KEY_WIDTH(IDX_WIDTH+1),
                          .VAL_WIDTH(VAL_WIDTH))
            lw_mnode (
                      .i_key_a(lw_mnode_key_a[genvar_i]),
                      .i_key_b(lw_mnode_key_b[genvar_i]),
                      .o_key(lw_mnode_key[genvar_i]),
                      .i_val_a(lw_mnode_val_a[genvar_i]),
                      .i_val_b(lw_mnode_val_b[genvar_i]),
                      .o_val(lw_mnode_val[genvar_i]),
                      .i_selected(lw_mnode_selected[genvar_i]),
                      .o_selected_a(lw_mnode_selected_a[genvar_i]),
                      .o_selected_b(lw_mnode_selected_b[genvar_i]));
        end
    endgenerate


    ////// credit counters for accumulation and output fifos

    assign afifos_credit_available = afifo1_credit_available && afifo2_credit_available;
    assign afifo1_credit_available = (afifo1_credit_counter > 0);
    assign afifo2_credit_available = (afifo2_credit_counter > 0);

    assign ofifo_credit_available = (ofifo_credit_counter > 0);


    // credit counter for accumulation fifo1

    assign afifo1_credit_minus = mtree_dout_padding_send;
    assign afifo1_credit_plus1 = preg_valid3 && !last_flag;
    assign afifo1_credit_plus2 = afifo1_ren;

    always @(posedge clk) begin
        if (i_rst) begin
            afifo1_credit_counter <= AFIFO1_CREDIT_COUNTER_MAX;
        end else begin
            if (afifo1_credit_minus && !afifo1_credit_plus1 && !afifo1_credit_plus2) begin
                afifo1_credit_counter <= afifo1_credit_counter - 1;
            end else if ((!afifo1_credit_minus && !afifo1_credit_plus1 && afifo1_credit_plus2) ||
                         (!afifo1_credit_minus && afifo1_credit_plus1 && !afifo1_credit_plus2) ||
                         (afifo1_credit_minus && afifo1_credit_plus1 && afifo1_credit_plus2)) begin
                afifo1_credit_counter <= afifo1_credit_counter + 1;
            end else if (!afifo1_credit_minus && afifo1_credit_plus1 && afifo1_credit_plus2) begin
                afifo1_credit_counter <= afifo1_credit_counter + 2;
            end
        end
    end


    // credit counter for accumulation fifo2

    assign afifo2_credit_minus = mtree_dout_padding_send;
    assign afifo2_credit_plus = afifo2_ren;

    always @(posedge clk) begin
        if (i_rst) begin
            afifo2_credit_counter <= AFIFO2_CREDIT_COUNTER_MAX;
        end else begin
            if (afifo2_credit_minus && !afifo2_credit_plus) begin
                afifo2_credit_counter <= afifo2_credit_counter - 1;
            end else if (!afifo2_credit_minus && afifo2_credit_plus) begin
                afifo2_credit_counter <= afifo2_credit_counter + 1;
            end
        end
    end


    // credit counter for output fifo

    assign ofifo_credit_minus = afifo1_ren;
    assign ofifo_credit_plus = i_credit;

    always @(posedge clk) begin
        if (i_rst) begin
            ofifo_credit_counter <= OFIFO_CREDIT_COUNTER_MAX;
        end else begin
            if (ofifo_credit_minus && !ofifo_credit_plus) begin
                ofifo_credit_counter <= ofifo_credit_counter - 1;
            end else if (!ofifo_credit_minus && ofifo_credit_plus) begin
                ofifo_credit_counter <= ofifo_credit_counter + 1;
            end
        end
    end


    ////// accumulation and output

    assign ctrl_fifo_wen = i_ctrl_valid;
    assign ctrl_fifo_din = {i_ctrl_feedback, i_ctrl_last_round};
    assign ctrl_fifo_ren = mtree_dout_send && mtree_dout_fbit;

    assign {ctrl_feedback, ctrl_last_round} = ctrl_fifo_dout;

    SyncFIFOSRL #(
                  .DATA_WIDTH(CTRL_FIFO_DATA_WIDTH),
                  .ADDR_WIDTH(CTRL_FIFO_ADDR_WIDTH))
    ctrl_fifo (
               .clk(clk),
               .i_rst(i_rst),
               .i_wen(ctrl_fifo_wen),
               .i_data(ctrl_fifo_din),
               .i_ren(ctrl_fifo_ren),
               .o_data(ctrl_fifo_dout),
               .o_empty(),
               .o_full(ctrl_fifo_full));


    assign padding = (state == STATE_PADDING1 || state == STATE_PADDING2);

    always @(posedge clk) begin
        if (i_rst) begin
            state <= STATE_NORMAL;
        end else begin
            case (state)
                STATE_NORMAL: begin
                    if (ctrl_last_round && mtree_dout_send && mtree_dout_fbit) begin
                        state <= STATE_PADDING1;
                    end
                end
                STATE_PADDING1: begin
                    if (afifos_credit_available) begin
                        state <= STATE_PADDING2;
                    end
                end
                default: begin // STATE_PADDING2
                    if (afifos_credit_available) begin
                        state <= STATE_NORMAL;
                    end
                end
            endcase
        end
    end


    assign mtree_dout_padding_send = ((mtree_dout_valid || padding) && afifos_credit_available);

    always @(posedge clk) begin
        if (i_rst) begin
            preg_idx1 <= 0;
            preg_val1 <= 0;
            preg_valid1 <= 0;
            preg_tail_bit1 <= 0;
            preg_feedback_bit1 <= 0;
            preg_finish_bit1 <= 0;

            preg_idx2 <= 0;
            preg_val2 <= 0;
            preg_valid2 <= 0;
            preg_tail_bit2 <= 0;
            preg_feedback_bit2 <= 0;
            preg_finish_bit2 <= 0;

            preg_idx3 <= 0;
            preg_val3 <= 0;
            preg_valid3 <= 0;
            preg_tail_bit3 <= 0;
            preg_feedback_bit3 <= 0;
            preg_finish_bit3 <= 0;

            last_flag <= 0;
        end else begin
            preg_idx1 <= mtree_dout_key[IDX_WIDTH-1 : 0];
            preg_val1 <= mtree_dout_val;
            preg_valid1 <= mtree_dout_padding_send;
            preg_tail_bit1 <= padding;
            preg_feedback_bit1 <= (padding)? 0 : ctrl_feedback;
            preg_finish_bit1 <= (padding)? 0 : mtree_dout_fbit;

            if (preg_valid1) begin
                preg_idx2 <= preg_idx1;
                preg_val2 <= preg_val1;
                preg_valid2 <= 1;
                preg_tail_bit2 <= preg_tail_bit1;
                preg_feedback_bit2 <= preg_feedback_bit1;
                preg_finish_bit2 <= preg_finish_bit1;
            end else if (preg_valid2 && (preg_tail_bit2 || preg_finish_bit2)) begin
                preg_valid2 <= 0;
            end

            if (preg_valid2 && (preg_valid1 || preg_tail_bit2 || preg_finish_bit2)) begin
                preg_valid3 <= 1;

                if (preg_tail_bit2 || preg_finish_bit2 ||
                    preg_tail_bit1 || preg_finish_bit1 || (preg_idx2 != preg_idx1)) begin
                    last_flag <= 1;
                end else begin
                    last_flag <= 0;
                end
            end else begin
                preg_valid3 <= 0;
            end
            preg_idx3 <= preg_idx2;
            preg_val3 <= preg_val2;
            preg_tail_bit3 <= preg_tail_bit2;
            preg_feedback_bit3 <= preg_feedback_bit2;
            preg_finish_bit3 <= preg_finish_bit2;
        end
    end


    // reg  [31:0] debug_counter = 0;
    // always @(posedge clk) begin
    //     if (PMCU_ID == 0) begin
    //         if (preg_valid1) begin
    //             $display("[lw_merge_tree.v] data before accumulation (PMCU ID %0d)", PMCU_ID);
    //             $display("  idx      = %0d", preg_idx1);
    //             $display("  val      = %0d", preg_val1);
    //             $display("  tail     = %0d", preg_tail_bit1);
    //             $display("  feedback = %0d", preg_feedback_bit1);
    //             $display("  finish   = %0d", preg_finish_bit1);

    //             debug_counter <= debug_counter + 1;
    //             if (debug_counter == 9) begin
    //                 $finish;
    //             end
    //         end
    //     end
    // end


    assign afifo1_valid = !afifo1_empty;

    assign afifo1_wen = preg_valid3 && last_flag;
    assign afifo1_din = {preg_idx3, preg_tail_bit3, preg_feedback_bit3, preg_finish_bit3};
    assign afifo1_ren = afifo1_valid && acc_dout_valid && acc_dout_last && ofifo_credit_available;

    assign {afifo1_dout_idx, afifo1_dout_tail, afifo1_dout_feedback, afifo1_dout_finish} = afifo1_dout;

    SyncFIFOSRL #(
                  .DATA_WIDTH(AFIFO1_DATA_WIDTH),
                  .ADDR_WIDTH(AFIFO1_ADDR_WIDTH))
    afifo1 (
            .clk(clk),
            .i_rst(i_rst),
            .i_wen(afifo1_wen),
            .i_data(afifo1_din),
            .i_ren(afifo1_ren),
            .o_data(afifo1_dout),
            .o_empty(afifo1_empty),
            .o_full());


    assign afifo2_valid = !afifo2_empty;

    assign afifo2_wen = preg_valid3;
    assign afifo2_din = {preg_val3, last_flag};
    assign afifo2_ren = afifo2_valid && acc_din_ready;

    assign {afifo2_dout_val, afifo2_dout_last} = afifo2_dout;

    SyncFIFOSRL #(
                  .DATA_WIDTH(AFIFO2_DATA_WIDTH),
                  .ADDR_WIDTH(AFIFO2_ADDR_WIDTH))
    afifo2 (
            .clk(clk),
            .i_rst(i_rst),
            .i_wen(afifo2_wen),
            .i_data(afifo2_din),
            .i_ren(afifo2_ren),
            .o_data(afifo2_dout),
            .o_empty(afifo2_empty),
            .o_full());


    assign acc_din = afifo2_dout_val;
    assign acc_din_valid = afifo2_valid;
    assign acc_din_last = afifo2_dout_last;
    assign acc_dout_ready = afifo1_valid && ofifo_credit_available;
    // fp ip: acc_dout_ready might be relaxed as follows:
    // assign acc_dout_ready = (afifo1_valid && ofifo_credit_available) || (!acc_dout_last);

    Accumulator #(
                  .PMCU_ID(PMCU_ID),
                  .DATA_WIDTH(VAL_WIDTH))
    acc (
         .clk(clk),
         .i_rst(i_rst),
         .i_din(acc_din),
         .i_din_valid(acc_din_valid),
         .i_din_last(acc_din_last),
         .o_din_ready(acc_din_ready),
         .o_dout(acc_dout),
         .o_dout_valid(acc_dout_valid),
         .o_dout_last(acc_dout_last),
         .i_dout_ready(acc_dout_ready));


    always @(posedge clk) begin
        if (i_rst) begin
            oreg_idx <= 0;
            oreg_val <= 0;
            oreg_valid <= 0;
            oreg_tail <= 0;
            oreg_feedback <= 0;
            oreg_finish <= 0;
        end else begin
            oreg_idx <= afifo1_dout_idx;
            oreg_val <= acc_dout;

            oreg_valid <= ofifo_credit_available && afifo1_valid && acc_dout_valid && acc_dout_last;

            oreg_tail <= afifo1_dout_tail;
            oreg_feedback <= afifo1_dout_feedback;
            oreg_finish <= afifo1_dout_finish;
        end
    end

endmodule
