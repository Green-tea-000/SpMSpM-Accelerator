// e.g., when MERGE_WAYS = 8:
// line 0 --/ \--------------------------------== ofifo1 0
// line 1 --\ /--/ \---------------------------== ofifo1 1
// line 2 --/ \--\ /--/ \----------------------== ofifo1 2
// line 3 --\ /--/ \--\ /--/ \-----------------== ofifo1 3
// line 4 --/ \--\ /--/ \--\ /--/ \------------== ofifo1 4
// line 5 --\ /--/ \--\ /--/ \--\ /--/ \-------== ofifo1 5
// line 6 --/ \--\ /--/ \--\ /--/ \--\ /--/ \--== ofifo1 6
// line 7 --\ /-------\ /-------\ /-------\ /--== ofifo1 7
// stage     0    1    2    3    4    5    6

module AdderNetworkFloat #(
                           parameter VALUE_WIDTH          = 32,
                           parameter ROW_WIDTH            = 32,
                           parameter COL_WIDTH            = 32,
                           parameter MERGE_WAYS           = 8,
                           parameter VALID_DATA_CNT_WIDTH = $clog2(MERGE_WAYS + 1))
    (
     input  wire                                clk,
     input  wire                                rst,

     input  wire [VALUE_WIDTH*MERGE_WAYS-1 : 0] ad_input_val,
     input  wire [ROW_WIDTH*MERGE_WAYS-1 : 0]   ad_input_row,
     input  wire [COL_WIDTH*MERGE_WAYS-1 : 0]   ad_input_col,
     input  wire [MERGE_WAYS-1 : 0]             ad_input_istail,
     input  wire [MERGE_WAYS-1 : 0]             ad_input_isvalid,
     output wire                                ad_input_ready,

     output wire [VALUE_WIDTH*MERGE_WAYS-1 : 0] ad_output_val,
     output wire [ROW_WIDTH*MERGE_WAYS-1 : 0]   ad_output_row,
     output wire [COL_WIDTH*MERGE_WAYS-1 : 0]   ad_output_col,
     output wire [MERGE_WAYS-1 : 0]             ad_output_istail,
     output wire [MERGE_WAYS-1 : 0]             ad_output_isvalid,
     output wire [VALID_DATA_CNT_WIDTH-1 : 0]   ad_output_credit_out);


    localparam RCT_WIDTH = ROW_WIDTH + COL_WIDTH + 1;

    localparam ACC_IDX_WIDTH = $clog2(MERGE_WAYS);

    localparam OFIFO1_ADDR_WIDTH = 5;
    localparam OFIFO2_ADDR_WIDTH = 3;

    localparam ACC_CTRL_FIFO_ADDR_WIDTH = OFIFO1_ADDR_WIDTH;

    localparam STATE_ACC_INIT = 2'h0;
    localparam STATE_ACC_EXE  = 2'h1;
    localparam STATE_ACC_TAIL = 2'h2;
    localparam STATE_ACC_DONE = 2'h3;


    wire [VALUE_WIDTH-1 : 0]           input_val[MERGE_WAYS-1 : 0];
    wire [ROW_WIDTH-1 : 0]             input_row[MERGE_WAYS-1 : 0];
    wire [COL_WIDTH-1 : 0]             input_col[MERGE_WAYS-1 : 0];
    wire                               input_isvalid;

    wire [VALUE_WIDTH-1 : 0]           output_val[MERGE_WAYS-1 : 0];
    wire [ROW_WIDTH-1 : 0]             output_row[MERGE_WAYS-1 : 0];
    wire [COL_WIDTH-1 : 0]             output_col[MERGE_WAYS-1 : 0];
    wire [MERGE_WAYS-1 : 0]            output_istail;

    wire [VALUE_WIDTH-1 : 0]           adder_cell_data[MERGE_WAYS*MERGE_WAYS-1 : 0];
    wire [MERGE_WAYS*MERGE_WAYS-1 : 0] adder_cell_ctrl;
    wire [MERGE_WAYS*MERGE_WAYS-1 : 0] adder_cell_valid;
    wire [MERGE_WAYS*MERGE_WAYS-1 : 0] adder_cell_ready;

    wire [MERGE_WAYS-1 : 0]            ofifo1_rct_ready;
    wire [MERGE_WAYS-1 : 0]            ofifo1_rct_valid;
    wire [MERGE_WAYS-1 : 0]            ofifo1_val_ready;
    wire [MERGE_WAYS-1 : 0]            ofifo1_val_valid;
    wire                               ofifo1_ren;
    wire                               ofifo1_ren_debug;

    wire [VALUE_WIDTH-1 : 0]           ofifo1_dout_val[MERGE_WAYS-1 : 0];
    wire [ROW_WIDTH-1 : 0]             ofifo1_dout_row[MERGE_WAYS-1 : 0];
    wire [COL_WIDTH-1 : 0]             ofifo1_dout_col[MERGE_WAYS-1 : 0];
    wire [MERGE_WAYS-1 : 0]            ofifo1_dout_istail;

    wire [MERGE_WAYS-1 : 0]            ofifo2_rct_ready;
    wire [MERGE_WAYS-1 : 0]            ofifo2_rct_valid;
    wire [MERGE_WAYS-1 : 0]            ofifo2_val_ready;
    wire [MERGE_WAYS-1 : 0]            ofifo2_val_valid;
    wire                               ofifo2_ren;

    reg                                vflag_reg;
    reg  [ROW_WIDTH-1 : 0]             row_reg;
    reg  [COL_WIDTH-1 : 0]             col_reg;
    reg                                acc_reg1, acc_reg2;
    reg                                valid_reg1, valid_reg2;
    reg  [MERGE_WAYS-1 : 0]            ctrl_reg;
    reg  [ACC_IDX_WIDTH-1 : 0]         acc_idx_calc;
    reg  [ACC_IDX_WIDTH-1 : 0]         acc_idx_reg;

    wire                               acc_ctrl_fifo_wen;
    wire [ACC_IDX_WIDTH : 0]           acc_ctrl_fifo_din;
    wire                               acc_ctrl_fifo_ren;
    wire [ACC_IDX_WIDTH : 0]           acc_ctrl_fifo_dout;
    wire                               acc_ctrl_fifo_empty;
    wire                               acc_ctrl_fifo_full;

    wire                               acc_flag;
    wire [ACC_IDX_WIDTH-1 : 0]         acc_idx;

    reg  [1:0]                         acc_state = STATE_ACC_INIT;

    reg  [VALUE_WIDTH-1 : 0]           feedback_val;

    wire                               acc_unit_a_tvalid;
    wire                               acc_unit_a_tready;
    wire [VALUE_WIDTH-1 : 0]           acc_unit_a_tdata;
    wire                               acc_unit_b_tvalid;
    wire                               acc_unit_b_tready;
    wire [VALUE_WIDTH-1 : 0]           acc_unit_b_tdata;
    wire                               acc_unit_s_tvalid;
    wire                               acc_unit_s_tready;
    wire [VALUE_WIDTH-1 : 0]           acc_unit_s_tdata;

    reg                                output_valid;
    reg  [MERGE_WAYS-1 : 0]            output_val_zero;
    reg  [VALID_DATA_CNT_WIDTH-1 : 0]  output_credit;

    integer i;

    genvar genvar_i;
    genvar genvar_j;


    generate
        for (genvar_i = 0; genvar_i < MERGE_WAYS; genvar_i = genvar_i + 1) begin
            assign ad_output_val[genvar_i*VALUE_WIDTH +: VALUE_WIDTH] = output_val[genvar_i];
            assign ad_output_row[genvar_i*ROW_WIDTH +: ROW_WIDTH] = output_row[genvar_i];
            assign ad_output_col[genvar_i*COL_WIDTH +: COL_WIDTH] = output_col[genvar_i];
            assign ad_output_istail[genvar_i] = output_istail[genvar_i];
            assign ad_output_isvalid[genvar_i] = ofifo2_ren;
        end
    endgenerate

    assign ad_output_credit_out = output_credit;


    assign ad_input_ready = (&adder_cell_ready[MERGE_WAYS-1 : 0]) &&
                            (ofifo1_rct_ready[0]);


    generate
        for (genvar_i = 0; genvar_i < MERGE_WAYS; genvar_i = genvar_i + 1) begin
            assign input_val[genvar_i] = ad_input_val[genvar_i*VALUE_WIDTH +: VALUE_WIDTH];
            assign input_row[genvar_i] = ad_input_row[genvar_i*ROW_WIDTH +: ROW_WIDTH];
            assign input_col[genvar_i] = ad_input_col[genvar_i*COL_WIDTH +: COL_WIDTH];
        end
    endgenerate


    // ad_input_isvalid[0], ad_input_isvalid[1], ...,
    // and ad_input_isvalid[MERGE_WAYS-1] always have the same value (0 or 1);
    // so using only ad_input_isvalid[0] is enough
    assign input_isvalid = ad_input_isvalid[0];


    generate
        for (genvar_i = 0; genvar_i < MERGE_WAYS; genvar_i = genvar_i + 1) begin
            assign adder_cell_data[genvar_i] = input_val[genvar_i];
            assign adder_cell_valid[genvar_i] = input_isvalid;
        end
    endgenerate


    generate
        for (genvar_i = 0; genvar_i < MERGE_WAYS; genvar_i = genvar_i + 1) begin
            if (genvar_i == MERGE_WAYS-1) begin
                assign adder_cell_ctrl[genvar_i] = 0;
            end else begin
                // logically, it is guaranteed that when ad_input_istail[genvar_i+1] = 0,
                // ad_input_istail[genvar_i] = 0;
                // thus, "!ad_input_istail[genvar_i] &&" can be safely eliminated
                // assign adder_cell_ctrl[genvar_i] = !ad_input_istail[genvar_i] &&
                //                                    !ad_input_istail[genvar_i+1] &&
                //                                    (input_row[genvar_i] == input_row[genvar_i+1]) &&
                //                                    (input_col[genvar_i] == input_col[genvar_i+1]);
                assign adder_cell_ctrl[genvar_i] = !ad_input_istail[genvar_i+1] &&
                                                   (input_row[genvar_i] == input_row[genvar_i+1]) &&
                                                   (input_col[genvar_i] == input_col[genvar_i+1]);
            end
        end
    endgenerate


    // stage 1, 3, 5, ... of line MERGE_WAYS-1: simply pass data through a FIFO
    generate
        for (genvar_i = 0; genvar_i < MERGE_WAYS-1; genvar_i = genvar_i + 1) begin
            if (genvar_i%2 == 1) begin
                localparam I_IDX = (genvar_i+1)*MERGE_WAYS - 1;
                localparam O_IDX = I_IDX + MERGE_WAYS;

                // let pfifo_length = 2**PASS_FIFO_ADDR_WIDTH;
                // to achieve optimal performance,
                // pfifo_length should not be smaller than the latency of the float adder IP
                localparam PASS_FIFO_ADDR_WIDTH = 3;

                wire                     pfifo_wen;
                wire [VALUE_WIDTH-1 : 0] pfifo_din;
                wire                     pfifo_ren;
                wire [VALUE_WIDTH-1 : 0] pfifo_dout;
                wire                     pfifo_empty;
                wire                     pfifo_full;

                wire                     pfifo_ready;
                wire                     pfifo_valid;


                assign adder_cell_data[O_IDX] = pfifo_dout;
                assign adder_cell_ctrl[O_IDX] = 0;
                assign adder_cell_valid[O_IDX] = pfifo_valid;
                assign adder_cell_ready[I_IDX] = pfifo_ready;


                assign pfifo_ready = !pfifo_full;
                assign pfifo_valid = !pfifo_empty;


                assign pfifo_wen = adder_cell_valid[I_IDX] && pfifo_ready;
                assign pfifo_din = adder_cell_data[I_IDX];
                assign pfifo_ren = pfifo_valid && adder_cell_ready[O_IDX];

                SyncFIFOSRL #(
                              .DATA_WIDTH(VALUE_WIDTH),
                              .ADDR_WIDTH(PASS_FIFO_ADDR_WIDTH))
                pfifo (
                       .clk(clk),
                       .i_rst(rst),
                       .i_wen(pfifo_wen),
                       .i_data(pfifo_din),
                       .i_ren(pfifo_ren),
                       .o_data(pfifo_dout),
                       .o_empty(pfifo_empty),
                       .o_full(pfifo_full));
            end
        end
    endgenerate


    generate
        for (genvar_i = 0; genvar_i < MERGE_WAYS-1; genvar_i = genvar_i + 1) begin
            for (genvar_j = 0; genvar_j < (MERGE_WAYS-genvar_i)/2; genvar_j = genvar_j + 1) begin
                localparam I_IDX_A = genvar_i*MERGE_WAYS + genvar_i + genvar_j*2;
                localparam I_IDX_B = I_IDX_A + 1;
                localparam O_IDX_A = I_IDX_A + MERGE_WAYS;
                localparam O_IDX_B = O_IDX_A + 1;

                wire [VALUE_WIDTH-1 : 0] ac_a;
                wire                     ac_a_ctrl;
                wire                     ac_a_valid;
                wire                     ac_a_ready;
                wire [VALUE_WIDTH-1 : 0] ac_b;
                wire                     ac_b_ctrl;
                wire                     ac_b_valid;
                wire                     ac_b_ready;
                wire [VALUE_WIDTH-1 : 0] ac_dout_a;
                wire                     ac_dout_ctrl_a;
                wire [VALUE_WIDTH-1 : 0] ac_dout_b;
                wire                     ac_dout_ctrl_b;
                wire                     ac_dout_valid;
                wire                     ac_dout_ready;

                assign ac_a = adder_cell_data[I_IDX_A];
                assign ac_a_ctrl = adder_cell_ctrl[I_IDX_A];
                assign ac_a_valid = adder_cell_valid[I_IDX_A];
                assign adder_cell_ready[I_IDX_A] = ac_a_ready;

                assign ac_b = adder_cell_data[I_IDX_B];
                assign ac_b_ctrl = adder_cell_ctrl[I_IDX_B];
                assign ac_b_valid = adder_cell_valid[I_IDX_B];
                assign adder_cell_ready[I_IDX_B] = ac_b_ready;

                assign adder_cell_data[O_IDX_A] = ac_dout_a;
                assign adder_cell_ctrl[O_IDX_A] = ac_dout_ctrl_a;
                assign adder_cell_data[O_IDX_B] = ac_dout_b;
                assign adder_cell_ctrl[O_IDX_B] = ac_dout_ctrl_b;
                assign adder_cell_valid[O_IDX_A] = ac_dout_valid && adder_cell_ready[O_IDX_B];
                assign adder_cell_valid[O_IDX_B] = ac_dout_valid && adder_cell_ready[O_IDX_A];
                assign ac_dout_ready = adder_cell_ready[O_IDX_A] && adder_cell_ready[O_IDX_B];


                AdderCell #(
                            .VAL_WIDTH(VALUE_WIDTH))
                adder_cell (
                            .clk(clk),
                            .i_rst(rst),
                            .i_a(ac_a),
                            .i_a_ctrl(ac_a_ctrl),
                            .i_a_valid(ac_a_valid),
                            .o_a_ready(ac_a_ready),
                            .i_b(ac_b),
                            .i_b_ctrl(ac_b_ctrl),
                            .i_b_valid(ac_b_valid),
                            .o_b_ready(ac_b_ready),
                            .o_dout_a(ac_dout_a),
                            .o_dout_ctrl_a(ac_dout_ctrl_a),
                            .o_dout_b(ac_dout_b),
                            .o_dout_ctrl_b(ac_dout_ctrl_b),
                            .o_dout_valid(ac_dout_valid),
                            .i_dout_ready(ac_dout_ready));
            end
        end
    endgenerate


    // assign ofifo1_ren = (&ofifo1_rct_valid) && (&ofifo1_val_valid) &&
    //                     ofifo2_val_ready[0] && acc_unit_a_tready && acc_unit_b_tready;
    assign ofifo1_ren = ofifo1_val_valid[MERGE_WAYS-1] &&
                        ofifo2_val_ready[0] && acc_unit_a_tready;

    generate
        for (genvar_i = 0; genvar_i < MERGE_WAYS; genvar_i = genvar_i + 1) begin
            localparam IDX_A = (genvar_i % 2 == 0)? genvar_i : genvar_i - 1;
            localparam IDX_B = (genvar_i % 2 == 0)? genvar_i + 1 : genvar_i;
            localparam IDX = (genvar_i == MERGE_WAYS - 1)? MERGE_WAYS*MERGE_WAYS - 1 :
                             (genvar_i + 1) * MERGE_WAYS + genvar_i;

            wire                     ofifo1_rct_wen;
            wire [RCT_WIDTH-1 : 0]   ofifo1_rct_din;
            wire                     ofifo1_rct_ren;
            wire [RCT_WIDTH-1 : 0]   ofifo1_rct_dout;
            wire                     ofifo1_rct_empty;
            wire                     ofifo1_rct_full;

            wire                     ofifo1_val_wen;
            wire [VALUE_WIDTH-1 : 0] ofifo1_val_din;
            wire                     ofifo1_val_ren;
            wire [VALUE_WIDTH-1 : 0] ofifo1_val_dout;
            wire                     ofifo1_val_empty;
            wire                     ofifo1_val_full;

            assign {ofifo1_dout_row[genvar_i],
                    ofifo1_dout_col[genvar_i],
                    ofifo1_dout_istail[genvar_i]} = ofifo1_rct_dout;

            assign ofifo1_rct_valid[genvar_i] = !ofifo1_rct_empty;
            assign ofifo1_rct_ready[genvar_i] = !ofifo1_rct_full;

            assign ofifo1_rct_wen = input_isvalid;
            assign ofifo1_rct_din = {input_row[genvar_i],
                                     input_col[genvar_i],
                                     ad_input_istail[genvar_i]};
            assign ofifo1_rct_ren = ofifo1_ren;

            SyncFIFOSRL #(
                          .DATA_WIDTH(RCT_WIDTH),
                          .ADDR_WIDTH(OFIFO1_ADDR_WIDTH))
            ofifo1_rct (
                       .clk(clk),
                       .i_rst(rst),
                       .i_wen(ofifo1_rct_wen),
                       .i_data(ofifo1_rct_din),
                       .i_ren(ofifo1_rct_ren),
                       .o_data(ofifo1_rct_dout),
                       .o_empty(ofifo1_rct_empty),
                       .o_full(ofifo1_rct_full));


            assign ofifo1_dout_val[genvar_i] = ofifo1_val_dout;

            assign ofifo1_val_valid[genvar_i] = !ofifo1_val_empty;
            assign ofifo1_val_ready[genvar_i] = !ofifo1_val_full;

            // input into the corresponding adder cell
            assign adder_cell_ready[IDX] = ofifo1_val_ready[genvar_i];

            assign ofifo1_val_wen = ofifo1_val_ready[IDX_A] &&
                                    ofifo1_val_ready[IDX_B] &&
                                    adder_cell_valid[IDX];
            assign ofifo1_val_din = adder_cell_data[IDX];
            assign ofifo1_val_ren = ofifo1_ren;

            SyncFIFOSRL #(
                          .DATA_WIDTH(VALUE_WIDTH),
                          .ADDR_WIDTH(OFIFO1_ADDR_WIDTH))
            ofifo1_val (
                       .clk(clk),
                       .i_rst(rst),
                       .i_wen(ofifo1_val_wen),
                       .i_data(ofifo1_val_din),
                       .i_ren(ofifo1_val_ren),
                       .o_data(ofifo1_val_dout),
                       .o_empty(ofifo1_val_empty),
                       .o_full(ofifo1_val_full));
        end
    endgenerate


    ////// accumulation

    always @(posedge clk) begin
        if (rst) begin
            vflag_reg <= 0;
            row_reg <= 0;
            col_reg <= 0;
        end else begin
            if (input_isvalid) begin
                vflag_reg <= 1;
                row_reg <= input_row[MERGE_WAYS-1];
                col_reg <= input_col[MERGE_WAYS-1];
            end
        end
    end

    always @(posedge clk) begin
        if (rst) begin
            acc_reg1 <= 0;
            acc_reg2 <= 0;
            valid_reg1 <= 0;
            valid_reg2 <= 0;
        end else begin
            acc_reg1 <= (!ad_input_istail[0] && vflag_reg &&
                         (input_row[0] == row_reg) &&
                         (input_col[0] == col_reg));
            acc_reg2 <= acc_reg1;

            valid_reg1 <= input_isvalid;
            valid_reg2 <= valid_reg1;
        end
    end

    always @(*) begin
        acc_idx_calc = 0;
        for (i = 0; i < MERGE_WAYS; i = i + 1) begin
            if (!ctrl_reg[MERGE_WAYS-1-i]) begin
                acc_idx_calc = MERGE_WAYS-1-i;
            end
        end
    end

    always @(posedge clk) begin
        if (rst) begin
            ctrl_reg <= 0;
            acc_idx_reg <= 0;
        end else begin
            ctrl_reg <= adder_cell_ctrl[MERGE_WAYS-1 : 0];
            acc_idx_reg <= acc_idx_calc;
        end
    end


    assign acc_ctrl_fifo_wen = valid_reg2;
    assign acc_ctrl_fifo_din = {acc_reg2, acc_idx_reg};
    assign acc_ctrl_fifo_ren = ofifo1_ren;

    SyncFIFOSRL #(
                  .DATA_WIDTH(ACC_IDX_WIDTH+1),
                  .ADDR_WIDTH(ACC_CTRL_FIFO_ADDR_WIDTH))
    acc_ctrl_fifo (
                   .clk(clk),
                   .i_rst(rst),
                   .i_wen(acc_ctrl_fifo_wen),
                   .i_data(acc_ctrl_fifo_din),
                   .i_ren(acc_ctrl_fifo_ren),
                   .o_data(acc_ctrl_fifo_dout),
                   .o_empty(acc_ctrl_fifo_empty),
                   .o_full(acc_ctrl_fifo_full));

    assign {acc_flag, acc_idx} = acc_ctrl_fifo_dout;


    always @(posedge clk) begin
        if (rst) begin
            acc_state <= STATE_ACC_INIT;
        end else begin
            case (acc_state)
                STATE_ACC_INIT: begin
                    if (ofifo1_ren) begin
                        acc_state <= STATE_ACC_EXE;
                    end
                end
                STATE_ACC_EXE: begin
                    if (ofifo1_ren && ofifo1_dout_istail[0]) begin
                        acc_state <= STATE_ACC_TAIL;
                    end
                end
                STATE_ACC_TAIL: begin
                    if (ofifo1_ren) begin // ofifo1_dout_istail[0] is 1
                        acc_state <= STATE_ACC_DONE;
                    end
                end
                default: begin // STATE_ACC_DONE
                    if (acc_unit_b_tready) begin
                        acc_state <= STATE_ACC_INIT;
                    end
                end
            endcase
        end
    end


    assign ofifo2_ren = ofifo2_val_valid[MERGE_WAYS-1];

    generate
        for (genvar_i = 0; genvar_i < MERGE_WAYS; genvar_i = genvar_i + 1) begin
            wire                     ofifo2_rct_wen;
            wire [RCT_WIDTH-1 : 0]   ofifo2_rct_din;
            wire                     ofifo2_rct_ren;
            wire [RCT_WIDTH-1 : 0]   ofifo2_rct_dout;
            wire                     ofifo2_rct_empty;
            wire                     ofifo2_rct_full;

            assign {output_row[genvar_i],
                    output_col[genvar_i],
                    output_istail[genvar_i]} = ofifo2_rct_dout;

            assign ofifo2_rct_valid[genvar_i] = !ofifo2_rct_empty;
            assign ofifo2_rct_ready[genvar_i] = !ofifo2_rct_full;

            assign ofifo2_rct_wen = ofifo1_ren;
            assign ofifo2_rct_din = {ofifo1_dout_row[genvar_i],
                                     ofifo1_dout_col[genvar_i],
                                     ofifo1_dout_istail[genvar_i]};
            assign ofifo2_rct_ren = ofifo2_ren;

            SyncFIFOSRL #(
                          .DATA_WIDTH(RCT_WIDTH),
                          .ADDR_WIDTH(OFIFO2_ADDR_WIDTH))
            ofifo2_rct (
                        .clk(clk),
                        .i_rst(rst),
                        .i_wen(ofifo2_rct_wen),
                        .i_data(ofifo2_rct_din),
                        .i_ren(ofifo2_rct_ren),
                        .o_data(ofifo2_rct_dout),
                        .o_empty(ofifo2_rct_empty),
                        .o_full(ofifo2_rct_full));
        end
    endgenerate


    generate
        for (genvar_i = 0; genvar_i < MERGE_WAYS; genvar_i = genvar_i + 1) begin
            if (genvar_i == MERGE_WAYS - 1) begin
                wire                     ofifo2_val_wen;
                wire [VALUE_WIDTH-1 : 0] ofifo2_val_din;
                wire                     ofifo2_val_ren;
                wire [VALUE_WIDTH-1 : 0] ofifo2_val_dout;
                wire                     ofifo2_val_empty;
                wire                     ofifo2_val_full;

                assign output_val[genvar_i] = ofifo2_val_dout;

                assign ofifo2_val_valid[genvar_i] = !ofifo2_val_empty;
                assign ofifo2_val_ready[genvar_i] = !ofifo2_val_full;

                assign ofifo2_val_wen = acc_unit_s_tvalid && acc_unit_s_tready;
                assign ofifo2_val_din = acc_unit_s_tdata;
                assign ofifo2_val_ren = ofifo2_ren;

                SyncFIFOSRL #(
                              .DATA_WIDTH(VALUE_WIDTH),
                              .ADDR_WIDTH(OFIFO2_ADDR_WIDTH))
                ofifo2_val (
                            .clk(clk),
                            .i_rst(rst),
                            .i_wen(ofifo2_val_wen),
                            .i_data(ofifo2_val_din),
                            .i_ren(ofifo2_val_ren),
                            .o_data(ofifo2_val_dout),
                            .o_empty(ofifo2_val_empty),
                            .o_full(ofifo2_val_full));
            end else begin
                wire                     ofifo2_val_wen;
                wire [VALUE_WIDTH-1 : 0] ofifo2_val_din;
                wire                     ofifo2_val_ren;
                wire [VALUE_WIDTH-1 : 0] ofifo2_val_dout;
                wire                     ofifo2_val_empty;
                wire                     ofifo2_val_full;

                assign output_val[genvar_i] = ofifo2_val_dout;

                assign ofifo2_val_valid[genvar_i] = !ofifo2_val_empty;
                assign ofifo2_val_ready[genvar_i] = !ofifo2_val_full;

                assign ofifo2_val_wen = ofifo1_ren;
                assign ofifo2_val_din = (acc_flag && (acc_idx == genvar_i))? 0 : ofifo1_dout_val[genvar_i];
                assign ofifo2_val_ren = ofifo2_ren;

                SyncFIFOSRL #(
                              .DATA_WIDTH(VALUE_WIDTH),
                              .ADDR_WIDTH(OFIFO2_ADDR_WIDTH))
                ofifo2_val (
                            .clk(clk),
                            .i_rst(rst),
                            .i_wen(ofifo2_val_wen),
                            .i_data(ofifo2_val_din),
                            .i_ren(ofifo2_val_ren),
                            .o_data(ofifo2_val_dout),
                            .o_empty(ofifo2_val_empty),
                            .o_full(ofifo2_val_full));
            end
        end
    endgenerate


    always @(posedge clk) begin
        if (rst) begin
            feedback_val <= 0;
        end else begin
            if (ofifo1_ren) begin
                feedback_val <= ofifo1_dout_val[MERGE_WAYS-1];
            end
        end
    end


    assign acc_unit_a_tvalid = (ofifo1_ren && (acc_state != STATE_ACC_INIT)) ||
                               (acc_state == STATE_ACC_DONE);
    assign acc_unit_a_tdata = feedback_val;
    assign acc_unit_b_tvalid = acc_unit_a_tvalid;
    assign acc_unit_b_tdata = (acc_flag && (acc_state == STATE_ACC_EXE))? ofifo1_dout_val[acc_idx] : 0;
    // logically, ofifo2_val[MERGE_WAYS-1] is always ready to receive data from acc_unit
    // because data written into this fifo are always read out immediately;
    // therefore, acc_unit_s_tready can be fixed to 1
    // assign acc_unit_s_tready = ofifo2_val_ready[MERGE_WAYS-1];
    assign acc_unit_s_tready = 1;

    addfp32_0 acc_unit (
                        .aclk(clk),
                        .aresetn(!rst),
                        .s_axis_a_tvalid(acc_unit_a_tvalid),
                        .s_axis_a_tready(acc_unit_a_tready),
                        .s_axis_a_tdata(acc_unit_a_tdata),
                        .s_axis_b_tvalid(acc_unit_b_tvalid),
                        .s_axis_b_tready(acc_unit_b_tready),
                        .s_axis_b_tdata(acc_unit_b_tdata),
                        .m_axis_result_tvalid(acc_unit_s_tvalid),
                        .m_axis_result_tready(acc_unit_s_tready),
                        .m_axis_result_tdata(acc_unit_s_tdata));


    ////// output credit

    always @(posedge clk) begin
        if (rst) begin
            output_valid <= 0;
            output_val_zero <= 0;
            output_credit <= 0;
        end else begin
            output_valid <= ofifo2_ren;
            for (i = 0; i < MERGE_WAYS; i = i + 1) begin
                output_val_zero[i] <= (!output_istail[i] && (output_val[i] == 0));
            end
            output_credit <= (output_valid && (&output_val_zero))? MERGE_WAYS : 0;
        end
    end

endmodule

