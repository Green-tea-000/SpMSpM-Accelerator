module Adder_Layer #(parameter VALUE_WIDTH = 32,
                      parameter ROW_WIDTH = 32,
                      parameter COL_WIDTH = 32,
                      parameter COO_DATA_WIDTH = 98,
                      parameter MERGE_WAYS = 8,
                      parameter PIPE_LINE_STAGES = 8,
                      parameter VALID_DATA_CNT_WIDTH = $clog2(MERGE_WAYS + 1),
                      
                      parameter AL_FIFO_DEPTH = 16,
                      parameter AL_FIFO_CREDIT_WIDTH  = $clog2(MERGE_WAYS * AL_FIFO_DEPTH + 1))
                     (input  wire clk,
                      input  wire rst,
                      
                      input  wire                                    al_input_ren,
                      input  wire [VALID_DATA_CNT_WIDTH-1 : 0]       al_input_credit_in,

                      input  wire [VALUE_WIDTH * MERGE_WAYS - 1 : 0] al_input_val,
                      input  wire [ROW_WIDTH * MERGE_WAYS - 1 : 0]   al_input_row,
                      input  wire [COL_WIDTH * MERGE_WAYS - 1 : 0]   al_input_col,
                      input  wire [MERGE_WAYS - 1 : 0]               al_input_istail,
                      input  wire [MERGE_WAYS - 1 : 0]               al_input_isvalid,

                      output wire [VALUE_WIDTH * MERGE_WAYS - 1 : 0] al_output_val,
                      output wire [ROW_WIDTH * MERGE_WAYS - 1 : 0]   al_output_row,
                      output wire [COL_WIDTH * MERGE_WAYS - 1 : 0]   al_output_col,
                      output wire [MERGE_WAYS - 1 : 0]               al_output_istail,
                      output wire [MERGE_WAYS - 1 : 0]               al_output_isvalid,
                      
                      output wire [MERGE_WAYS - 1 : 0]               al_output_empty,
                      output wire [MERGE_WAYS - 1 : 0]               al_output_full,
                      output wire [MERGE_WAYS - 1 : 0]               al_output_rvalid,
                      output wire [VALID_DATA_CNT_WIDTH-1 : 0]       al_output_credit_out,
                      output wire [AL_FIFO_CREDIT_WIDTH-1 : 0]       al_output_credit_counter);

    genvar gen_i;
    integer loop_i;
    localparam ROTATE_OFFSET_WIDTH = $clog2(MERGE_WAYS);

    wire [VALUE_WIDTH * MERGE_WAYS - 1 : 0] al_anoutput_val;
    wire [ROW_WIDTH * MERGE_WAYS - 1 : 0]   al_anoutput_row;
    wire [COL_WIDTH * MERGE_WAYS - 1 : 0]   al_anoutput_col;
    wire [MERGE_WAYS - 1 : 0]               al_anoutput_istail;
    wire [MERGE_WAYS - 1 : 0]               al_anoutput_isvalid;
    wire [VALID_DATA_CNT_WIDTH - 1 : 0]     al_anoutput_credit_out;

    wire [VALUE_WIDTH * MERGE_WAYS - 1 : 0] al_zero_elimi_output_val;
    wire [ROW_WIDTH * MERGE_WAYS - 1 : 0]   al_zero_elimi_output_row;
    wire [COL_WIDTH * MERGE_WAYS - 1 : 0]   al_zero_elimi_output_col;
    wire [MERGE_WAYS - 1 : 0]               al_zero_elimi_output_istail;
    wire [MERGE_WAYS - 1 : 0]               al_zero_elimi_output_isvalid;
    wire [VALID_DATA_CNT_WIDTH - 1 : 0]     al_zero_elimi_output_valid_count;
    
    reg  [AL_FIFO_CREDIT_WIDTH-1 : 0]       al_credit_counter_reg;
    reg  [AL_FIFO_CREDIT_WIDTH-1 : 0]       al_credit_out_ad_reg;
    reg  [AL_FIFO_CREDIT_WIDTH-1 : 0]       al_credit_out_ze_reg;
    reg  [AL_FIFO_CREDIT_WIDTH-1 : 0]       al_credit_out_ofifo_reg;
    reg  [AL_FIFO_CREDIT_WIDTH-1 : 0]       al_credit_out_reg1;
    reg  [AL_FIFO_CREDIT_WIDTH-1 : 0]       al_credit_out_reg2;

    reg  [$clog2(MERGE_WAYS)-1 : 0]         al_barrel_nshift_reg;
    reg  [$clog2(MERGE_WAYS)-1 : 0]         al_barrel_inshift_reg;
    reg  [MERGE_WAYS*COO_DATA_WIDTH-1 : 0]  al_barrel_idata_reg;
    wire [MERGE_WAYS*COO_DATA_WIDTH-1 : 0]  al_barrel_odata_wire;
    
    wire [COO_DATA_WIDTH-1 : 0]             al_ofifo_data[MERGE_WAYS-1 : 0];

    reg                                     al_exist_tail_reg;

// Adder_Network
    AdderNetworkFloat #(.VALUE_WIDTH(VALUE_WIDTH),
                      .ROW_WIDTH(ROW_WIDTH),
                      .COL_WIDTH(COL_WIDTH),
                      .MERGE_WAYS(MERGE_WAYS),
                      .VALID_DATA_CNT_WIDTH(VALID_DATA_CNT_WIDTH),
                      .PIPE_LINE_STAGES(PIPE_LINE_STAGES))
    AL_AN(
    .clk(clk),
    .rst(rst),
    .ad_input_val(al_input_val),
    .ad_input_row(al_input_row),
    .ad_input_col(al_input_col),
    .ad_input_istail(al_input_istail),
    .ad_input_isvalid(al_input_isvalid),

    .ad_output_val(al_anoutput_val),
    .ad_output_row(al_anoutput_row),
    .ad_output_col(al_anoutput_col),
    .ad_output_istail(al_anoutput_istail),
    .ad_output_isvalid(al_anoutput_isvalid),
    .ad_output_credit_out(al_anoutput_credit_out));

// Zero_Eliminator
    Zero_Eliminator #(.VALUE_WIDTH(VALUE_WIDTH),
                    .ROW_WIDTH    (ROW_WIDTH),
                    .COL_WIDTH    (COL_WIDTH),
                    .MERGE_WAYS   (MERGE_WAYS),
                    .VALID_DATA_CNT_WIDTH(VALID_DATA_CNT_WIDTH))
    zero_elim (.clk           (clk),
        .rst                  (rst),
        .ze_input_val         (al_anoutput_val),
        .ze_input_row         (al_anoutput_row),
        .ze_input_col         (al_anoutput_col),
        .ze_input_istail      (al_anoutput_istail),
        .ze_input_isvalid     (al_anoutput_isvalid),

        .ze_output_val        (al_zero_elimi_output_val),
        .ze_output_row        (al_zero_elimi_output_row),
        .ze_output_col        (al_zero_elimi_output_col),
        .ze_output_istail     (al_zero_elimi_output_istail),
        .ze_output_isvalid    (al_zero_elimi_output_isvalid),
        .ze_output_valid_count(al_zero_elimi_output_valid_count));

//********************************
// Rotate_FIFO

// credit counter
    assign al_output_credit_counter = al_credit_counter_reg - al_input_credit_in + al_credit_out_reg2;

    always@(posedge clk) begin
        if(rst) begin
            al_credit_counter_reg <= MERGE_WAYS * AL_FIFO_DEPTH;
        end

        else begin
            al_credit_counter_reg <= al_output_credit_counter;
        end
    end

    always@(posedge clk) begin
        if(rst) begin
            al_credit_out_ad_reg    <= 0;
            al_credit_out_ze_reg    <= 0;
            al_credit_out_ofifo_reg <= 0;
            al_credit_out_reg1      <= 0;
            al_credit_out_reg2      <= 0;
        end

        else begin
            al_credit_out_ad_reg    <= al_anoutput_credit_out;
            al_credit_out_ze_reg    <= (al_zero_elimi_output_isvalid[0] ? MERGE_WAYS - al_zero_elimi_output_valid_count : 0);
            al_credit_out_ofifo_reg <= (al_output_rvalid[0] ? MERGE_WAYS : 0);
            al_credit_out_reg1      <= al_credit_out_ze_reg + al_credit_out_ofifo_reg;
            al_credit_out_reg2      <= al_credit_out_reg1 + al_credit_out_ad_reg;
        end
    end

// rotate
    always@(posedge clk) begin
        if(rst) begin
            al_barrel_nshift_reg <= {($clog2(MERGE_WAYS)){1'b0}};
        end

        else begin
            al_barrel_nshift_reg <= al_barrel_nshift_reg + al_zero_elimi_output_valid_count[$clog2(MERGE_WAYS)-1 : 0];
        end
    end

    always@(posedge clk) begin
        if(rst) begin
            al_barrel_inshift_reg <= {($clog2(MERGE_WAYS)){1'b0}};
        end

        else begin
            al_barrel_inshift_reg <= al_barrel_nshift_reg;
        end
    end

    generate
        for(gen_i = 0; gen_i < MERGE_WAYS; gen_i = gen_i + 1) begin
            always@(posedge clk) begin
                if(rst) begin
                    al_barrel_idata_reg[gen_i*COO_DATA_WIDTH +:COO_DATA_WIDTH] <= 0;
                end

                else begin
                    al_barrel_idata_reg[gen_i*COO_DATA_WIDTH +:COO_DATA_WIDTH] <= {al_zero_elimi_output_val[gen_i * VALUE_WIDTH  +: VALUE_WIDTH],
                                                                                    al_zero_elimi_output_row[gen_i * ROW_WIDTH  +: ROW_WIDTH],
                                                                                    al_zero_elimi_output_col[gen_i * COL_WIDTH  +: COL_WIDTH],
                                                                                    al_zero_elimi_output_istail[gen_i],
                                                                                    al_zero_elimi_output_isvalid[gen_i]};
                end
            end
        end
    endgenerate

    Barrel_Shifter #(.DATA_WIDTH(COO_DATA_WIDTH),
                     .MERGE_WAYS(MERGE_WAYS))
    barrel_shifter_al(.clk(clk),
                      .rst(rst),
                      .bs_input_data(al_barrel_idata_reg),
                      .bs_input_nshift(al_barrel_inshift_reg),
                      .bs_output_data(al_barrel_odata_wire));
    
// coo_fifo
    generate
        for(gen_i = 0 ; gen_i < MERGE_WAYS; gen_i = gen_i + 1) begin
            SyncFIFOBRAM_2  #(.INIT_FILE(""),
                            .DEPTH(AL_FIFO_DEPTH),
                            .DATA_WIDTH(COO_DATA_WIDTH),
                            .ADDR_WIDTH($clog2(AL_FIFO_DEPTH)))
            al_fifo(.clk    (clk),
                    .i_rst  (rst),
                    .i_wen  (al_barrel_odata_wire[gen_i*COO_DATA_WIDTH]),
                    .i_data (al_barrel_odata_wire[gen_i*COO_DATA_WIDTH +: COO_DATA_WIDTH]),
                    .i_ren  (al_input_ren),
                    .o_data (al_ofifo_data[gen_i]),
                    .o_empty(al_output_empty[gen_i]),
                    .o_full (al_output_full[gen_i]),
                    .o_rvalid(al_output_rvalid[gen_i]));
        end
    endgenerate

    always@(posedge clk) begin
        if(rst) begin
            al_exist_tail_reg <= 0;
        end

        else begin
            al_exist_tail_reg <= al_exist_tail_reg | al_ofifo_data[MERGE_WAYS-1][1];
        end
    end

    generate
        for(gen_i = 0; gen_i < MERGE_WAYS; gen_i = gen_i + 1) begin
            assign al_output_val[gen_i*VALUE_WIDTH +: VALUE_WIDTH] = (~al_exist_tail_reg ? al_ofifo_data[gen_i][ROW_WIDTH + COL_WIDTH + 2 +: VALUE_WIDTH] : 0);
            assign al_output_row[gen_i*  ROW_WIDTH +: ROW_WIDTH]   = (~al_exist_tail_reg ? al_ofifo_data[gen_i][COL_WIDTH + 2 +: ROW_WIDTH] : 0);
            assign al_output_col[gen_i*  COL_WIDTH +: COL_WIDTH]   = (~al_exist_tail_reg ? al_ofifo_data[gen_i][2 +: COL_WIDTH] : 0);
            assign al_output_istail[gen_i]  = (~al_exist_tail_reg ? al_ofifo_data[gen_i][1] : 1);
            assign al_output_isvalid[gen_i] = (~al_exist_tail_reg ? al_ofifo_data[gen_i][0] : 1);
        end
    endgenerate

    assign al_output_credit_out = (al_output_rvalid[0] ? MERGE_WAYS : 0);
endmodule
