module MergeTreeSim;
    localparam CLK_CYCLE = 20;

    reg  clk = 0;
    reg  rst;

    always #(CLK_CYCLE/2) clk = ~clk;

    initial begin
        rst = 1;
        #(CLK_CYCLE*2) rst = 0;
    end


    localparam ISEQ_LEN = 200;


    localparam ROW_WIDTH      = 32;
    localparam COL_WIDTH      = 32;
    localparam VAL_WIDTH      = 32;
    localparam DATA_WIDTH     = 98;
    localparam VAL_LSB        = 0;
    localparam COL_LSB        = VAL_WIDTH;
    localparam ROW_LSB        = VAL_WIDTH + COL_WIDTH;
    localparam TAIL_BIT       = VAL_WIDTH + COL_WIDTH + ROW_WIDTH;
    localparam VALID_BIT      = VAL_WIDTH + COL_WIDTH + ROW_WIDTH + 1;
    // cas pipelined = yes or no
    localparam CAS_PIPELINED  = "yes";
    // number of input sequences (ways)
    localparam N_WAYS         = 8;
    // merge fifo
    localparam MERGE_FIFO_LEN = 4;
    // credit-based flow control
    localparam MT_I_CREDIT_WIDTH = $clog2(N_WAYS + 1);
    localparam MT_O_CREDIT_WIDTH = $clog2(2 + 1);
    localparam MT_CREDIT_COUNTER_MAX = N_WAYS * MERGE_FIFO_LEN;

    localparam [DATA_WIDTH-1 : 0] BUBBLE_TUPLE = {(DATA_WIDTH){1'b0}};

    wire [N_WAYS*DATA_WIDTH-1 : 0]        mt_din;
    reg  [MT_I_CREDIT_WIDTH-1 : 0]        mt_credit_in;
    wire [N_WAYS*DATA_WIDTH-1 : 0]        mt_dout;
    wire [N_WAYS*MT_O_CREDIT_WIDTH-1 : 0] mt_credit_out;

    wire                                  mt_dout_valid;
    wire                                  mt_dout_tail;

    genvar genvar_i;

    // supply input data to merge tree
    generate
        for (genvar_i = 0; genvar_i < N_WAYS; genvar_i = genvar_i + 1) begin
            localparam CREDIT_COUNTER_MAX = 2 * MERGE_FIFO_LEN;
            localparam CREDIT_COUNTER_WIDTH = $clog2(CREDIT_COUNTER_MAX + 1);
            localparam IMEM_ADDR_WIDTH = $clog2(ISEQ_LEN + 1);

            reg  [255:0]                      filename;
            reg  [DATA_WIDTH-1 : 0]           imem[ISEQ_LEN-1 : 0];
            reg  [IMEM_ADDR_WIDTH-1 : 0]      imem_addr;
            reg  [DATA_WIDTH-1 : 0]           imem_data;
            reg                               imem_data_valid;

            wire [MT_O_CREDIT_WIDTH-1 : 0]    credit_from_mt;
            reg  [CREDIT_COUNTER_WIDTH-1 : 0] credit_counter;
            wire                              send;

            reg  [6:0]                        randnum;

            initial begin
                $sformat(filename, "datagen/mtdata/iseq_%0d.dat", genvar_i);
                $readmemh(filename, imem, 0, ISEQ_LEN-1);
            end

            assign mt_din[genvar_i*DATA_WIDTH +: DATA_WIDTH] = (imem_data_valid)? imem_data : BUBBLE_TUPLE;

            assign credit_from_mt = mt_credit_out[genvar_i*MT_O_CREDIT_WIDTH +: MT_O_CREDIT_WIDTH];

            assign send = (credit_counter > 0 && imem_addr < ISEQ_LEN && randnum < 50);

            always @(posedge clk) begin
                if (rst) begin
                    randnum <= 0;
                end else begin
                    if (credit_counter > 0 && imem_addr < ISEQ_LEN) begin
                        randnum <= $random % 100;
                    end
                end
            end

            always @(posedge clk) begin
                if (rst) begin
                    imem_addr <= 0;
                end else begin
                    if (send) begin
                        imem_addr <= imem_addr + 1;
                    end
                end
            end

            always @(posedge clk) begin
                if (rst) begin
                    imem_data <= 0;
                    imem_data_valid <= 0;
                end else begin
                    imem_data <= imem[imem_addr];
                    imem_data_valid <= send;
                end
            end

            always @(posedge clk) begin
                if (rst) begin
                    credit_counter <= CREDIT_COUNTER_MAX;
                end else begin
                    if (send) begin
                        credit_counter <= credit_counter + credit_from_mt - 1;
                    end else begin
                        credit_counter <= credit_counter + credit_from_mt;
                    end
                end
            end
        end
    endgenerate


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


    // get output data from merge tree
    assign mt_dout_valid = mt_dout[VALID_BIT];
    assign mt_dout_tail = mt_dout[TAIL_BIT];

    always @(posedge clk) begin
        if (rst) begin
            mt_credit_in <= 0;
        end else begin
            if (mt_dout_valid) begin
                mt_credit_in <= N_WAYS;
            end else begin
                mt_credit_in <= 0;
            end
        end
    end

    reg  [31:0] bundle_counter;
    integer i;
    always @(posedge clk) begin
        if (rst) begin
            bundle_counter <= 0;
            $display("reset");
        end else begin
            if (mt_dout_valid) begin
                bundle_counter <= bundle_counter + 1;
                $display("bundle %0d:", bundle_counter + 1);
                for (i = 0; i < N_WAYS; i = i + 1) begin
                    $display("  %h", mt_dout[i*DATA_WIDTH +: DATA_WIDTH]);
                end
            end
            if (mt_dout_tail) begin
                $finish;
            end
        end
    end

endmodule
