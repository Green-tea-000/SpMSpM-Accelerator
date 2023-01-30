module MergeNode #(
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
                   // number of tuples per cycle
                   parameter TPC            = 8,
                   // merge fifo
                   parameter MERGE_FIFO_LEN = 4,
                   // credit-based flow control
                   parameter I_CREDIT_WIDTH = $clog2(2 * TPC + 1),
                   parameter O_CREDIT_WIDTH = $clog2(TPC + 1),
                   parameter CREDIT_COUNTER_MAX = 2 * TPC * MERGE_FIFO_LEN)
    (
     input  wire                        clk,
     input  wire                        i_rst,
     input  wire [TPC-1 : 0]            i_fifo_empty_a,
     input  wire [TPC-1 : 0]            i_fifo_empty_b,
     output wire [TPC-1 : 0]            o_fifo_ren_a,
     output wire [TPC-1 : 0]            o_fifo_ren_b,
     input  wire [TPC*DATA_WIDTH-1 : 0] i_in_a,
     input  wire [TPC*DATA_WIDTH-1 : 0] i_in_b,
     output wire [O_CREDIT_WIDTH-1 : 0] o_credit_a,
     output wire [O_CREDIT_WIDTH-1 : 0] o_credit_b,
     input  wire [I_CREDIT_WIDTH-1 : 0] i_credit,
     output wire [TPC*DATA_WIDTH-1 : 0] o_out,
     // o_sel = 0 => store o_out into first half output fifos
     // o_sel = 1 => store o_out into second half output fifos
     output wire                        o_sel);

    localparam [DATA_WIDTH-1 : 0] BUBBLE_TUPLE = {(DATA_WIDTH){1'b0}};
    localparam [DATA_WIDTH-1 : 0] TAIL_TUPLE   = {1'b1, 1'b1, {(DATA_WIDTH-2){1'b0}}};

    localparam CREDIT_COUNTER_WIDTH = $clog2(CREDIT_COUNTER_MAX + 1);

    wire [DATA_WIDTH-1 : 0]           in_a[TPC-1 : 0];
    wire [DATA_WIDTH-1 : 0]           in_b[TPC-1 : 0];

    reg  [DATA_WIDTH-1 : 0]           regs_a[TPC-1 : 0];
    reg  [DATA_WIDTH-1 : 0]           regs_b[TPC-1 : 0];
    reg  [DATA_WIDTH-1 : 0]           regs_min[TPC-1 : 0];

    reg                               finish_flag;
    reg  [1:0]                        finish_counter;

    wire [TPC-1 : 0]                  is_valid_a, is_valid_b;
    wire [ROW_WIDTH-1 : 0]            row_index_a[TPC-1 : 0];
    wire [ROW_WIDTH-1 : 0]            row_index_b[TPC-1 : 0];
    wire [COL_WIDTH-1 : 0]            col_index_a[TPC-1 : 0];
    wire [COL_WIDTH-1 : 0]            col_index_b[TPC-1 : 0];
    wire [TPC-1 : 0]                  is_tail_a, is_tail_b, is_tail_min;

    wire                              invalid_tuples_exist, tail_tuples_exist;

    reg  [TPC-1 : 0]                  sel_min;

    wire [TPC-1 : 0]                  fifo_ren_a;
    wire [TPC-1 : 0]                  fifo_ren_b;

    wire [TPC-1 : 0]                  credit_a;
    wire [TPC-1 : 0]                  credit_b;
    reg  [O_CREDIT_WIDTH-1 : 0]       credit_out_a;
    reg  [O_CREDIT_WIDTH-1 : 0]       credit_out_b;
    reg  [CREDIT_COUNTER_WIDTH-1 : 0] credit_counter;

    wire [TPC*DATA_WIDTH-1 : 0]       mergenet_in;
    wire [TPC*DATA_WIDTH-1 : 0]       mergenet_out;
    wire                              mergenet_sel;

    genvar gv_i;
    integer i;

    assign o_fifo_ren_a = fifo_ren_a;
    assign o_fifo_ren_b = fifo_ren_b;
    assign o_credit_a = credit_out_a;
    assign o_credit_b = credit_out_b;
    assign o_out = mergenet_out;
    assign o_sel = mergenet_sel;

    // data from fifo set A and fifo set B
    generate
        for (gv_i = 0; gv_i < TPC; gv_i = gv_i + 1) begin
            assign in_a[gv_i] = i_in_a[gv_i*DATA_WIDTH +: DATA_WIDTH];
            assign in_b[gv_i] = i_in_b[gv_i*DATA_WIDTH +: DATA_WIDTH];
        end
    endgenerate

    // data from fifo set A/B are stored in register set A/B
    // data selected from these two register sets are stored in register set min
    generate
        for (gv_i = 0; gv_i < TPC; gv_i = gv_i + 1) begin
            assign is_valid_a[gv_i] = regs_a[gv_i][VALID_BIT];
            assign row_index_a[gv_i] = regs_a[gv_i][ROW_LSB +: ROW_WIDTH];
            assign col_index_a[gv_i] = regs_a[gv_i][COL_LSB +: COL_WIDTH];
            assign is_tail_a[gv_i] = regs_a[gv_i][TAIL_BIT];

            assign is_valid_b[gv_i] = regs_b[gv_i][VALID_BIT];
            assign row_index_b[gv_i] = regs_b[gv_i][ROW_LSB +: ROW_WIDTH];
            assign col_index_b[gv_i] = regs_b[gv_i][COL_LSB +: COL_WIDTH];
            assign is_tail_b[gv_i] = regs_b[gv_i][TAIL_BIT];

            assign is_tail_min[gv_i] = regs_min[gv_i][TAIL_BIT];
        end
    endgenerate

    assign invalid_tuples_exist = !((&is_valid_a) & (&is_valid_b));
    assign tail_tuples_exist = |is_tail_min;

    // select data from register set A or register set B
    generate
        for (gv_i = 0; gv_i < TPC; gv_i = gv_i + 1) begin
            always @(*) begin
                if (is_tail_a[gv_i] && is_tail_b[gv_i]) begin
                    sel_min[gv_i] = 0;
                end else if (is_tail_a[gv_i]) begin
                    sel_min[gv_i] = 1;
                end else if (is_tail_b[gv_i]) begin
                    sel_min[gv_i] = 0;
                end else begin
                    if (is_valid_a[gv_i] && is_valid_b[gv_i]) begin
                        sel_min[gv_i] = ((row_index_a[gv_i] < row_index_b[gv_i]) ||
                                         (row_index_a[gv_i] == row_index_b[gv_i] &&
                                          col_index_a[gv_i] <= col_index_b[gv_i]))? 0 : 1;
                    end else if (is_valid_a[gv_i]) begin
                        sel_min[gv_i] = 1;
                    end else if (is_valid_b[gv_i]) begin
                        sel_min[gv_i] = 0;
                    end else begin
                        sel_min[gv_i] = 0;
                    end
                end
            end
        end
    endgenerate

    // finish flag
    always @(posedge clk) begin
        if (i_rst) begin
            finish_flag <= 0;
        end else begin
            if (!finish_flag && tail_tuples_exist) begin
                finish_flag <= 1;
            end else if (finish_counter == 2) begin
                finish_flag <= 0;
            end
        end
    end

    // finish counter
    always @(posedge clk) begin
        if (i_rst) begin
            finish_counter <= 0;
        end else begin
            if (finish_flag && finish_counter < 2 && credit_counter >= TPC*2) begin
                finish_counter <= finish_counter + 1;
            end else if (finish_counter == 2) begin
                finish_counter <= 0;
            end
        end
    end

    // regs_a, regs_b, regs_min
    generate
        for (gv_i = 0; gv_i < TPC; gv_i = gv_i + 1) begin
            always @(posedge clk) begin
                if (i_rst) begin
                    regs_a[gv_i] <= BUBBLE_TUPLE;
                    regs_b[gv_i] <= BUBBLE_TUPLE;
                    regs_min[gv_i] <= BUBBLE_TUPLE;
                end else begin
                    // regs_a, regs_b
                    if (finish_flag) begin
                        regs_a[gv_i] <= BUBBLE_TUPLE;
                        regs_b[gv_i] <= BUBBLE_TUPLE;
                    end else begin
                        if (!sel_min[gv_i]) begin
                            if ((!invalid_tuples_exist && credit_counter >= TPC*2) ||
                                (!is_valid_a[gv_i])) begin
                                regs_a[gv_i] <= (i_fifo_empty_a[gv_i])? BUBBLE_TUPLE : in_a[gv_i];
                            end
                        end else begin
                            if ((!invalid_tuples_exist && credit_counter >= TPC*2) ||
                                (!is_valid_b[gv_i])) begin
                                regs_b[gv_i] <= (i_fifo_empty_b[TPC-gv_i-1])? BUBBLE_TUPLE : in_b[TPC-gv_i-1];
                            end
                        end
                    end

                    // regs_min
                    if (finish_flag && finish_counter < 2 && credit_counter >= TPC*2) begin
                        regs_min[gv_i] <= TAIL_TUPLE;
                    end else if (!invalid_tuples_exist && !tail_tuples_exist && credit_counter >= TPC*2) begin
                        regs_min[gv_i] <= (sel_min[gv_i] == 0)? regs_a[gv_i] : regs_b[gv_i];
                    end else begin
                        regs_min[gv_i] <= BUBBLE_TUPLE;
                    end
                end
            end
        end
    endgenerate

    // read enable signals for fifo set A and fifo set B
    generate
        for (gv_i = 0; gv_i < TPC; gv_i = gv_i + 1) begin
            assign fifo_ren_a[gv_i] = !i_fifo_empty_a[gv_i] &&
                                      (finish_flag ||
                                       (!sel_min[gv_i] &&
                                        ((!invalid_tuples_exist && credit_counter >= TPC*2) ||
                                         !is_valid_a[gv_i])));
            assign fifo_ren_b[gv_i] = !i_fifo_empty_b[gv_i] &&
                                      (finish_flag ||
                                       (sel_min[TPC-gv_i-1] &&
                                        ((!invalid_tuples_exist && credit_counter >= TPC*2) ||
                                         !is_valid_b[TPC-gv_i-1])));
        end
    endgenerate

    // may need to be revised for better operating frequency
    assign credit_a = fifo_ren_a;
    assign credit_b = fifo_ren_b;

    // output credits
    always @(*) begin
        credit_out_a = 0;
        credit_out_b = 0;
        for (i = 0; i < TPC; i = i + 1) begin
            credit_out_a = credit_out_a + credit_a[i];
            credit_out_b = credit_out_b + credit_b[i];
        end
    end

    // credit counter
    always @(posedge clk) begin
        if (i_rst) begin
            credit_counter <= CREDIT_COUNTER_MAX;
        end else begin
            if ((finish_flag && finish_counter < 2 && credit_counter >= TPC*2) ||
                (!invalid_tuples_exist && !tail_tuples_exist && credit_counter >= TPC*2)) begin
                credit_counter <= credit_counter + i_credit - TPC;
            end else begin
                credit_counter <= credit_counter + i_credit;
            end
        end
    end

    generate
        for (gv_i = 0; gv_i < TPC; gv_i = gv_i + 1) begin
            assign mergenet_in[gv_i*DATA_WIDTH +: DATA_WIDTH] = regs_min[gv_i];
        end
    endgenerate

    MergeNetwork #(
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
                   .TPC(TPC))
    mergenet (
              .clk(clk),
              .i_rst(i_rst),
              .i_in(mergenet_in),
              .o_out(mergenet_out),
              .o_sel(mergenet_sel));

endmodule
