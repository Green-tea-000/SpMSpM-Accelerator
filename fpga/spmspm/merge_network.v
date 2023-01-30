module MergeNetwork #(
                      parameter ROW_WIDTH     = 32,
                      parameter COL_WIDTH     = 32,
                      parameter VAL_WIDTH     = 32,
                      parameter DATA_WIDTH    = 98,
                      parameter VAL_LSB       = 0,
                      parameter COL_LSB       = VAL_WIDTH,
                      parameter ROW_LSB       = VAL_WIDTH + COL_WIDTH,
                      parameter TAIL_BIT      = VAL_WIDTH + COL_WIDTH + ROW_WIDTH,
                      parameter VALID_BIT     = VAL_WIDTH + COL_WIDTH + ROW_WIDTH + 1,
                      // cas pipelined = yes or no
                      parameter CAS_PIPELINED = "yes",
                      // number of tuples per cycle
                      parameter TPC           = 8)
    (
     input  wire                        clk,
     input  wire                        i_rst,
     input  wire [TPC*DATA_WIDTH-1 : 0] i_in,
     output wire [TPC*DATA_WIDTH-1 : 0] o_out,
     // o_sel = 0 => store o_out into first half output fifos
     // o_sel = 1 => store o_out into second half output fifos
     output wire                        o_sel);

    // number of CAS (compare and swap) stages
    localparam N_STAGES = $clog2(TPC);
    // number of pipeline registers (registers inside CAS units are not counted)
    localparam N_PIPELINE_REGS = N_STAGES * TPC;

    wire [DATA_WIDTH-1 : 0] din[TPC-1 : 0];
    wire [DATA_WIDTH-1 : 0] dout[TPC-1 : 0];

    // pipeline registers inside CAS (compare and swap) units are not counted
    // structure of pipeline_regs (e.g., n_tuples_per_cycle_ = 8)
    //   pipeline_regs[0]...[2]: 1st line (connected to din[0] and dout[0])
    //   pipeline_regs[3]...[5]: 2nd line (connected to din[1] and dout[1])
    //   ...
    //   pipeline_regs[21]...[23]: 8th line (connected to din[7] and dout[7])
    reg  [DATA_WIDTH-1 : 0] pipeline_regs[N_PIPELINE_REGS-1 : 0];

    // e.g., TPC = 8
    //   sel_reg = 0 => store output data into output fifos 0 to 7 (first half output fifos)
    //   sel_reg = 1 => store output data into output fifos 8 to 15 (second half output fifos)
    reg  sel_reg;

    // when tail_bundle_counter = 2 and a new bundle (the last tail bundle) is output,
    // sel_reg is reset to 0 (tail_bundle_counter is also reset to 0)
    reg  [1:0] tail_bundle_counter;
    // current implementation: tuples in a bundle are all valid or invalid
    wire       is_valid_bundle;
    wire       is_tail_bundle;

    genvar gv_i, gv_j, gv_k;

    generate
        for (gv_i = 0; gv_i < TPC; gv_i = gv_i + 1) begin
            assign din[gv_i] = i_in[gv_i*DATA_WIDTH +: DATA_WIDTH];
            assign dout[gv_i] = pipeline_regs[gv_i*N_STAGES + N_STAGES - 1];
            assign o_out[gv_i*DATA_WIDTH +: DATA_WIDTH] = dout[gv_i];
        end
    endgenerate

    assign o_sel = sel_reg;

    generate
        for (gv_i = 0; gv_i < N_STAGES; gv_i = gv_i + 1) begin
            for (gv_j = 0; gv_j < 2**gv_i; gv_j = gv_j + 1) begin
                for (gv_k = gv_j*(2**(N_STAGES-gv_i));
                     gv_k < gv_j*(2**(N_STAGES-gv_i)) + 2**(N_STAGES-gv_i-1);
                     gv_k = gv_k + 1) begin
                    if (gv_i == 0) begin
                        localparam LINE1_INDEX = gv_k;
                        localparam LINE2_INDEX = gv_k + 2**(N_STAGES-gv_i-1);
                        localparam CAS_OREG1_INDEX = LINE1_INDEX*N_STAGES + gv_i;
                        localparam CAS_OREG2_INDEX = LINE2_INDEX*N_STAGES + gv_i;

                        wire [DATA_WIDTH-1 : 0] cas_in1, cas_in2;
                        wire [DATA_WIDTH-1 : 0] cas_out1, cas_out2;

                        assign cas_in1 = din[LINE1_INDEX];
                        assign cas_in2 = din[LINE2_INDEX];

                        always @(posedge clk) begin
                            if (i_rst) begin
                                pipeline_regs[CAS_OREG1_INDEX] <= 0;
                                pipeline_regs[CAS_OREG2_INDEX] <= 0;
                            end else begin
                                pipeline_regs[CAS_OREG1_INDEX] <= cas_out1;
                                pipeline_regs[CAS_OREG2_INDEX] <= cas_out2;
                            end
                        end

                        CAS #(
                              .ROW_WIDTH(ROW_WIDTH),
                              .COL_WIDTH(COL_WIDTH),
                              .VAL_WIDTH(VAL_WIDTH),
                              .DATA_WIDTH(DATA_WIDTH),
                              .VAL_LSB(VAL_LSB),
                              .COL_LSB(COL_LSB),
                              .ROW_LSB(ROW_LSB),
                              .TAIL_BIT(TAIL_BIT),
                              .VALID_BIT(VALID_BIT),
                              .PIPELINED(CAS_PIPELINED))
                        cas_unit (
                                  .clk(clk),
                                  .i_rst(i_rst),
                                  .i_in1(cas_in1),
                                  .i_in2(cas_in2),
                                  .o_out1(cas_out1),
                                  .o_out2(cas_out2));
                    end else begin
                        localparam LINE1_INDEX = gv_k;
                        localparam LINE2_INDEX = gv_k + 2**(N_STAGES-gv_i-1);
                        localparam CAS_OREG1_INDEX = LINE1_INDEX*N_STAGES + gv_i;
                        localparam CAS_OREG2_INDEX = LINE2_INDEX*N_STAGES + gv_i;
                        localparam CAS_IREG1_INDEX = CAS_OREG1_INDEX - 1;
                        localparam CAS_IREG2_INDEX = CAS_OREG2_INDEX - 1;

                        wire [DATA_WIDTH-1 : 0] cas_in1, cas_in2;
                        wire [DATA_WIDTH-1 : 0] cas_out1, cas_out2;

                        assign cas_in1 = pipeline_regs[CAS_IREG1_INDEX];
                        assign cas_in2 = pipeline_regs[CAS_IREG2_INDEX];

                        always @(posedge clk) begin
                            if (i_rst) begin
                                pipeline_regs[CAS_OREG1_INDEX] <= 0;
                                pipeline_regs[CAS_OREG2_INDEX] <= 0;
                            end else begin
                                pipeline_regs[CAS_OREG1_INDEX] <= cas_out1;
                                pipeline_regs[CAS_OREG2_INDEX] <= cas_out2;
                            end
                        end

                        CAS #(
                              .ROW_WIDTH(ROW_WIDTH),
                              .COL_WIDTH(COL_WIDTH),
                              .VAL_WIDTH(VAL_WIDTH),
                              .DATA_WIDTH(DATA_WIDTH),
                              .VAL_LSB(VAL_LSB),
                              .COL_LSB(COL_LSB),
                              .ROW_LSB(ROW_LSB),
                              .TAIL_BIT(TAIL_BIT),
                              .VALID_BIT(VALID_BIT),
                              .PIPELINED(CAS_PIPELINED))
                        cas_unit (
                                  .clk(clk),
                                  .i_rst(i_rst),
                                  .i_in1(cas_in1),
                                  .i_in2(cas_in2),
                                  .o_out1(cas_out1),
                                  .o_out2(cas_out2));
                    end
                end
            end
        end
    endgenerate

    assign is_valid_bundle = pipeline_regs[TPC*N_STAGES - 1][VALID_BIT];
    assign is_tail_bundle  = pipeline_regs[TPC*N_STAGES - 1][TAIL_BIT];
    always @(posedge clk) begin
        if (i_rst) begin
            sel_reg <= 0;
            tail_bundle_counter <= 0;
        end else begin
            if (is_valid_bundle) begin
                sel_reg <= (tail_bundle_counter < 2)? !sel_reg : 0;
                if (is_tail_bundle) begin
                    tail_bundle_counter <= (tail_bundle_counter < 2)? tail_bundle_counter + 1 : 0;
                end
            end
        end
    end

endmodule
