module Adder_Layers #(parameter VALUE_WIDTH = 32,
                      parameter ROW_WIDTH = 32,
                      parameter COL_WIDTH = 32,
                      parameter COO_DATA_WIDTH = 98,
                      parameter MERGE_WAYS = 8,
                      parameter PIPE_LINE_STAGES = 8,
                      parameter VALID_DATA_CNT_WIDTH = $clog2(MERGE_WAYS + 1),
                      
                      parameter AL_FIFO_DEPTH = 16,
                      parameter AL_FIFO_CREDIT_WIDTH  = $clog2(MERGE_WAYS * AL_FIFO_DEPTH + 1),
                      parameter AL_N_LAYERS   = 2
                      )
                     (input  wire clk,
                      input  wire rst,
                      
                      input  wire                                    als_input_ren,
                      input  wire [VALID_DATA_CNT_WIDTH-1 : 0]       als_input_credit_in,

                      input  wire [VALUE_WIDTH * MERGE_WAYS - 1 : 0] als_input_val,
                      input  wire [ROW_WIDTH * MERGE_WAYS - 1 : 0]   als_input_row,
                      input  wire [COL_WIDTH * MERGE_WAYS - 1 : 0]   als_input_col,
                      input  wire [MERGE_WAYS - 1 : 0]               als_input_istail,
                      input  wire [MERGE_WAYS - 1 : 0]               als_input_isvalid,

                      output wire [VALUE_WIDTH * MERGE_WAYS - 1 : 0] als_output_val,
                      output wire [ROW_WIDTH * MERGE_WAYS - 1 : 0]   als_output_row,
                      output wire [COL_WIDTH * MERGE_WAYS - 1 : 0]   als_output_col,
                      output wire [MERGE_WAYS - 1 : 0]               als_output_istail,
                      output wire [MERGE_WAYS - 1 : 0]               als_output_isvalid,
                      
                      output wire [MERGE_WAYS - 1 : 0]               als_output_empty,
                      output wire [MERGE_WAYS - 1 : 0]               als_output_full,
                      output wire [MERGE_WAYS - 1 : 0]               als_output_rvalid,
                      output wire [VALID_DATA_CNT_WIDTH-1 : 0]       als_output_credit_out,
                      output wire [AL_FIFO_CREDIT_WIDTH-1 : 0]       als_output_credit_counter);

    genvar gen_i;
    integer loop_i;

    wire                                    al_input_ren[MERGE_WAYS-1 : 0];
    wire [VALID_DATA_CNT_WIDTH-1 : 0]       al_input_credit_in[MERGE_WAYS-1 : 0];

    wire [VALUE_WIDTH * MERGE_WAYS - 1 : 0] al_input_val[MERGE_WAYS-1 : 0];
    wire [ROW_WIDTH * MERGE_WAYS - 1 : 0]   al_input_row[MERGE_WAYS-1 : 0];
    wire [COL_WIDTH * MERGE_WAYS - 1 : 0]   al_input_col[MERGE_WAYS-1 : 0];
    wire [MERGE_WAYS - 1 : 0]               al_input_istail[MERGE_WAYS-1 : 0];
    wire [MERGE_WAYS - 1 : 0]               al_input_isvalid[MERGE_WAYS-1 : 0];

    wire [VALUE_WIDTH * MERGE_WAYS - 1 : 0] al_output_val[MERGE_WAYS-1 : 0];
    wire [ROW_WIDTH * MERGE_WAYS - 1 : 0]   al_output_row[MERGE_WAYS-1 : 0];
    wire [COL_WIDTH * MERGE_WAYS - 1 : 0]   al_output_col[MERGE_WAYS-1 : 0];
    wire [MERGE_WAYS - 1 : 0]               al_output_istail[MERGE_WAYS-1 : 0];
    wire [MERGE_WAYS - 1 : 0]               al_output_isvalid[MERGE_WAYS-1 : 0];
    
    wire [MERGE_WAYS - 1 : 0]               al_output_empty[MERGE_WAYS-1 : 0];
    wire [MERGE_WAYS - 1 : 0]               al_output_full[MERGE_WAYS-1 : 0];
    wire [MERGE_WAYS - 1 : 0]               al_output_rvalid[MERGE_WAYS-1 : 0];
    wire [VALID_DATA_CNT_WIDTH-1 : 0]       al_output_credit_out[MERGE_WAYS-1 : 0];
    wire [AL_FIFO_CREDIT_WIDTH-1 : 0]       al_output_credit_counter[MERGE_WAYS-1 : 0];

// input
    generate
        for(gen_i = 0; gen_i < AL_N_LAYERS; gen_i = gen_i + 1) begin
            if(gen_i != AL_N_LAYERS - 1) begin
                assign al_input_ren[gen_i]       = (~al_output_empty[gen_i][MERGE_WAYS-1]) &&
                                                   (al_output_credit_counter[gen_i+1] >= MERGE_WAYS);
            end

            else begin
                assign al_input_ren[AL_N_LAYERS-1] =  als_input_ren;
            end
        end
    endgenerate

    generate
        for(gen_i = 0; gen_i < AL_N_LAYERS; gen_i = gen_i + 1) begin
            if(gen_i == 0) begin
                assign al_input_credit_in[0] = als_input_credit_in;
            end

            else begin
                assign al_input_credit_in[gen_i] = al_output_credit_out[gen_i-1];
            end
        end
    endgenerate

    generate
        for(gen_i = 0; gen_i < AL_N_LAYERS; gen_i = gen_i + 1) begin
            if(gen_i == 0) begin
                assign al_input_val[0]       = als_input_val;
                assign al_input_row[0]       = als_input_row;
                assign al_input_col[0]       = als_input_col;
                assign al_input_istail[0]    = als_input_istail;
                assign al_input_isvalid[0]   = als_input_isvalid;
            end

            else begin
                assign al_input_val[gen_i]       = al_output_val[gen_i-1];
                assign al_input_row[gen_i]       = al_output_row[gen_i-1];
                assign al_input_col[gen_i]       = al_output_col[gen_i-1];
                assign al_input_istail[gen_i]    = al_output_istail[gen_i-1];
                assign al_input_isvalid[gen_i]   = al_output_isvalid[gen_i-1];
            end
        end
    endgenerate

// output
    assign als_output_val     = al_output_val[AL_N_LAYERS-1];
    assign als_output_row     = al_output_row[AL_N_LAYERS-1];
    assign als_output_col     = al_output_col[AL_N_LAYERS-1];
    assign als_output_istail  = al_output_istail[AL_N_LAYERS-1];
    assign als_output_isvalid = al_output_isvalid[AL_N_LAYERS-1];

    assign als_output_empty          = al_output_empty[AL_N_LAYERS-1];
    assign als_output_full           = al_output_full[AL_N_LAYERS-1];
    assign als_output_rvalid         = al_output_rvalid[AL_N_LAYERS-1];
    assign als_output_credit_out     = al_output_credit_out[AL_N_LAYERS-1];
    assign als_output_credit_counter = al_output_credit_counter[0];

// Adder layzer
    generate
        for(gen_i = 0; gen_i < AL_N_LAYERS; gen_i = gen_i + 1) begin
            Adder_Layer #(  .VALUE_WIDTH(VALUE_WIDTH),
                            .ROW_WIDTH(ROW_WIDTH),
                            .COL_WIDTH(COL_WIDTH),
                            .COO_DATA_WIDTH(COO_DATA_WIDTH),
                            .MERGE_WAYS(MERGE_WAYS),
                            .PIPE_LINE_STAGES(PIPE_LINE_STAGES),
                            .VALID_DATA_CNT_WIDTH(VALID_DATA_CNT_WIDTH),
                            
                            .AL_FIFO_DEPTH(AL_FIFO_DEPTH),
                            .AL_FIFO_CREDIT_WIDTH(AL_FIFO_CREDIT_WIDTH))
         adder_layer_inst(
                        .clk(clk),
                        .rst(rst),
                        
                        .al_input_ren(al_input_ren[gen_i]),
                        .al_input_credit_in(al_input_credit_in[gen_i]),

                        .al_input_val(al_input_val[gen_i]),
                        .al_input_row(al_input_row[gen_i]),
                        .al_input_col(al_input_col[gen_i]),
                        .al_input_istail(al_input_istail[gen_i]),
                        .al_input_isvalid(al_input_isvalid[gen_i]),

                        .al_output_val(al_output_val[gen_i]),
                        .al_output_row(al_output_row[gen_i]),
                        .al_output_col(al_output_col[gen_i]),
                        .al_output_istail(al_output_istail[gen_i]),
                        .al_output_isvalid(al_output_isvalid[gen_i]),
                        
                        .al_output_empty(al_output_empty[gen_i]),
                        .al_output_full(al_output_full[gen_i]),
                        .al_output_rvalid(al_output_rvalid[gen_i]),
                        .al_output_credit_out(al_output_credit_out[gen_i]),
                        .al_output_credit_counter(al_output_credit_counter[gen_i])
                    );
        end
    endgenerate

//*****************
/*
// Debug
    integer fptr_al0_1 = $fopen("./simout/al0_in.txt", "w");

    always@(posedge clk) begin
        if(al_input_isvalid[0][0]) begin
            for(loop_i = 0; loop_i < MERGE_WAYS; loop_i = loop_i + 1) begin
            
                $fdisplay(fptr_al0_1, "%.6e %-d %-d %-d %-d", $bitstoshortreal(al_input_val[0][loop_i*VALUE_WIDTH +: VALUE_WIDTH]),
                                                        al_input_row[0][loop_i*ROW_WIDTH +: ROW_WIDTH],
                                                        al_input_col[0][loop_i*COL_WIDTH +: COL_WIDTH],
                                                        al_input_istail[0][loop_i],
                                                        al_input_isvalid[0][loop_i]);
            end
        end
    end

    integer fptr_al0_0 = $fopen("./simout/al0_out.txt", "w");

    always@(posedge clk) begin
        if(al_output_isvalid[0][0]) begin
            for(loop_i = 0; loop_i < MERGE_WAYS; loop_i = loop_i + 1) begin
            
                $fdisplay(fptr_al0_0, "%.6e %-d %-d %-d %-d", $bitstoshortreal(al_output_val[0][loop_i*VALUE_WIDTH +: VALUE_WIDTH]),
                                                        al_output_row[0][loop_i*ROW_WIDTH +: ROW_WIDTH],
                                                        al_output_col[0][loop_i*COL_WIDTH +: COL_WIDTH],
                                                        al_output_istail[0][loop_i],
                                                        al_output_isvalid[0][loop_i]);
            end
        end
    end
*/
endmodule
