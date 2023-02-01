module MergeTreeWrapper #(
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
                          parameter MT_I_CREDIT_WIDTH = $clog2(N_WAYS + 1),
                          parameter MT_O_CREDIT_WIDTH = $clog2(2 + 1),
                          parameter MT_CREDIT_COUNTER_MAX = N_WAYS * MERGE_FIFO_LEN)
    (
     input  wire    clk,
     input  wire    i_rst,
     axis_if.SLAVE  axis_if_slave[N_WAYS],
     axis_if.MASTER axis_if_master[1]);

    localparam [DATA_WIDTH-1 : 0] BUBBLE_TUPLE = {(DATA_WIDTH){1'b0}};

    wire [N_WAYS*DATA_WIDTH-1 : 0]        mt_din;
    reg  [MT_I_CREDIT_WIDTH-1 : 0]        mt_credit_in;
    wire [N_WAYS*DATA_WIDTH-1 : 0]        mt_dout;
    wire [N_WAYS*MT_O_CREDIT_WIDTH-1 : 0] mt_credit_out;

    wire                                  fs_wen;
    wire [N_WAYS*DATA_WIDTH-1 : 0]        fs_din;
    wire                                  fs_ren;
    wire [N_WAYS*DATA_WIDTH-1 : 0]        fs_dout;
    wire                                  fs_empty;

    wire [N_WAYS*DATA_WIDTH-1 : 0]        axis_master0_tdata;
    wire                                  axis_master0_tvalid;
    wire                                  axis_master0_tready;

    genvar genvar_i;


    assign axis_if_master[0].tdata = axis_master0_tdata;
    assign axis_if_master[0].tvalid = axis_master0_tvalid;
    assign axis_master0_tready = axis_if_master[0].tready;


    generate
        for (genvar_i = 0; genvar_i < N_WAYS; genvar_i = genvar_i + 1) begin
            localparam CREDIT_COUNTER_MAX = 2 * MERGE_FIFO_LEN;
            localparam CREDIT_COUNTER_WIDTH = $clog2(CREDIT_COUNTER_MAX + 1);

            wire [DATA_WIDTH-1 : 0] axis_slave_tdata;
            wire                    axis_slave_tvalid;
            wire                    axis_slave_tready;

            wire [MT_O_CREDIT_WIDTH-1 : 0]    credit_from_mt;
            reg  [CREDIT_COUNTER_WIDTH-1 : 0] credit_counter;

            assign axis_slave_tdata = axis_if_slave[genvar_i].tdata[DATA_WIDTH-1 : 0];
            assign axis_slave_tvalid = axis_if_slave[genvar_i].tvalid;
            assign axis_if_slave[genvar_i].tready = axis_slave_tready;

            // input into merge tree
            assign mt_din[genvar_i*DATA_WIDTH +: DATA_WIDTH] = (axis_slave_tvalid)?
                                                               axis_slave_tdata : BUBBLE_TUPLE;

            assign credit_from_mt = mt_credit_out[genvar_i*MT_O_CREDIT_WIDTH +: MT_O_CREDIT_WIDTH];
            assign axis_slave_tready = (credit_counter > 0);

            always @(posedge clk) begin
                if (i_rst) begin
                    credit_counter <= CREDIT_COUNTER_MAX;
                end else begin
                    if (axis_slave_tvalid) begin
                        credit_counter <= credit_counter + credit_from_mt - 1;
                    end else begin
                        credit_counter <= credit_counter + credit_from_mt;
                    end
                end
            end
        end
    endgenerate


    always @(posedge clk) begin
        if (i_rst) begin
            mt_credit_in <= 0;
        end else begin
            if (fs_ren) begin
                mt_credit_in <= N_WAYS;
            end else begin
                mt_credit_in <= 0;
            end
        end
    end

    // merge tree
    MergeTree #(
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
                .N_WAYS(N_WAYS),
                .MERGE_FIFO_LEN(MERGE_FIFO_LEN),
                .I_CREDIT_WIDTH(MT_I_CREDIT_WIDTH),
                .O_CREDIT_WIDTH(MT_O_CREDIT_WIDTH),
                .CREDIT_COUNTER_MAX(MT_CREDIT_COUNTER_MAX))
    mt (
        .clk(clk),
        .i_rst(rst),
        .i_in(mt_din),
        .i_credit(mt_credit_in),
        .o_out(mt_dout),
        .o_credit(mt_credit_out));


    assign fs_wen = mt_dout[VALID_BIT];
    assign fs_din = mt_dout;
    assign fs_ren = (!fs_empty && axis_master0_tready);

    // reg  [7:0] tmp_counter;
    // always @(posedge clk) begin
    //     if (i_rst) begin
    //         tmp_counter <= 0;
    //     end else begin
    //         if (tmp_counter < 9) begin
    //             tmp_counter <= tmp_counter + 1;
    //         end
    //     end
    // end

    // assign fs_wen = (tmp_counter > 0) && (tmp_counter < 9);
    // assign fs_din = {{127{8'h68}}, tmp_counter};
    // assign fs_ren = (!fs_empty && axis_master0_tready);

    // store merge tree's output data in fifos
    FIFOSet #(
              .N_FIFOS(N_WAYS),
              .DATA_WIDTH(DATA_WIDTH),
              .ADDR_WIDTH($clog2(MERGE_FIFO_LEN)))
    fs (
        .clk(clk),
        .i_rst(i_rst),
        .i_wen(fs_wen),
        .i_data(fs_din),
        .i_ren(fs_ren),
        .o_data(fs_dout),
        .o_empty(fs_empty));


    assign axis_master0_tdata = fs_dout;
    assign axis_master0_tvalid = fs_ren;

endmodule
