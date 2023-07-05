module LwMergeTree #(
                     parameter PMCU_ID          = 0,
                     parameter IDX_WIDTH        = 32,
                     parameter VAL_WIDTH        = 32,
                     // N_WAYS should be a power of 2
                     parameter N_WAYS           = 4,
                     parameter IFIFO_ADDR_WIDTH = 3)
    (
     input  wire                          clk,
     input  wire                          i_rst,
     input  wire [N_WAYS*IDX_WIDTH-1 : 0] i_idx,
     input  wire [N_WAYS-1 : 0]           i_idx_fbit, // finish bit
     input  wire [N_WAYS*VAL_WIDTH-1 : 0] i_val,
     input  wire [N_WAYS-1 : 0]           i_idx_val_valid,
     output wire [N_WAYS-1 : 0]           o_ready,
     output wire [IDX_WIDTH-1 : 0]        o_idx,
     output wire                          o_idx_fbit,
     output wire [VAL_WIDTH-1 : 0]        o_val,
     output wire                          o_idx_val_valid,
     input  wire                          i_ready);


    localparam N_NODES = N_WAYS - 1;
    localparam N_LEAVES = N_WAYS / 2;

    localparam IFIFO_DATA_WIDTH = 1 + IDX_WIDTH + VAL_WIDTH;


    wire [IDX_WIDTH : 0]   mtree_din_key[N_WAYS-1 : 0];
    wire [VAL_WIDTH-1 : 0] mtree_din_val[N_WAYS-1 : 0];
    wire [N_WAYS-1 : 0]    mtree_din_valid;
    wire [IDX_WIDTH : 0]   mtree_dout_key;
    wire [VAL_WIDTH-1 : 0] mtree_dout_val;
    wire                   mtree_dout_valid;
    wire                   mtree_dout_fbit;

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

    genvar genvar_i;


    assign o_idx = mtree_dout_key[IDX_WIDTH-1 : 0];
    assign o_idx_fbit = mtree_dout_key[IDX_WIDTH];
    assign o_val = mtree_dout_val;
    assign o_idx_val_valid = mtree_dout_valid;


    assign mtree_dout_key = lw_mnode_key[0];
    assign mtree_dout_val = lw_mnode_val[0];
    assign mtree_dout_valid = (&mtree_din_valid) && i_ready;
    assign mtree_dout_fbit = mtree_dout_key[IDX_WIDTH];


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
                        (!idx_val_valid || (mtree_dout_valid && way_selected[genvar_i]))) begin
                        {idx_reg, val_reg} <= ififo_dout;
                        idx_val_valid <= 1;
                    end else if (mtree_dout_valid &&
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
                               (!idx_val_valid || (mtree_dout_valid && way_selected[genvar_i]));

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

endmodule
