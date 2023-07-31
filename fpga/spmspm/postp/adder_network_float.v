module AdderNetworkFloat #(parameter VALUE_WIDTH = 32,
                      parameter ROW_WIDTH = 32,
                      parameter COL_WIDTH = 32,
                      parameter MERGE_WAYS = 8,
                      parameter VALID_DATA_CNT_WIDTH = $clog2(MERGE_WAYS + 1), 
                      parameter PIPE_LINE_STAGES = 8)
                     (input  wire clk,
                      input  wire rst,

                      input  wire [VALUE_WIDTH * MERGE_WAYS - 1 : 0] ad_input_val,
                      input  wire [ROW_WIDTH * MERGE_WAYS - 1 : 0]   ad_input_row,
                      input  wire [COL_WIDTH * MERGE_WAYS - 1 : 0]   ad_input_col,
                      input  wire [MERGE_WAYS - 1 : 0]               ad_input_istail,
                      input  wire [MERGE_WAYS - 1 : 0]               ad_input_isvalid,

                      output wire [VALUE_WIDTH * MERGE_WAYS - 1 : 0] ad_output_val,
                      output wire [ROW_WIDTH * MERGE_WAYS - 1 : 0]   ad_output_row,
                      output wire [COL_WIDTH * MERGE_WAYS - 1 : 0]   ad_output_col,
                      output wire [MERGE_WAYS - 1 : 0]               ad_output_istail,
                      output wire [MERGE_WAYS - 1 : 0]               ad_output_isvalid,
                      output wire [VALID_DATA_CNT_WIDTH - 1 : 0]     ad_output_credit_out);
     
    reg [VALUE_WIDTH-1:0] pipeline_regs_val     [MERGE_WAYS-1:0][MERGE_WAYS-2:0];
    reg [ROW_WIDTH-1:0]   pipeline_regs_row     [MERGE_WAYS-1:0][MERGE_WAYS-2:0];
    reg [COL_WIDTH-1:0]   pipeline_regs_col     [MERGE_WAYS-1:0][MERGE_WAYS-2:0];
    reg                   pipeline_regs_istail  [MERGE_WAYS-1:0][MERGE_WAYS-2:0];
    reg                   pipeline_regs_isvalid [MERGE_WAYS-1:0][MERGE_WAYS-2:0];

    reg [VALID_DATA_CNT_WIDTH-1:0] ad_isvalid_zero[(2*MERGE_WAYS-1)-1 : 0];

//**************************************************************************************************************

    integer loop_i;
    genvar gen_i;
    genvar gen_j;

    generate
    // pipeline_wires_val[gen_i][gen_j] = val of ith stage and jth line
    for(gen_i = 0; gen_i < MERGE_WAYS -1 ; gen_i = gen_i + 1) begin
        for(gen_j = 0 ; gen_j < MERGE_WAYS ; gen_j = gen_j + 1) begin
            if (gen_i == 0) begin
                if(gen_j[0] == 0) begin
                    wire                     fap_input_isadd;

                    wire [VALUE_WIDTH-1 : 0] fap_input_val_a;
                    wire [ROW_WIDTH-1   : 0] fap_input_row_a;
                    wire [COL_WIDTH-1   : 0] fap_input_col_a;
                    wire                     fap_input_istail_a;
                    wire                     fap_input_isvalid_a;

                    wire [VALUE_WIDTH-1 : 0] fap_input_val_b;
                    wire [ROW_WIDTH-1   : 0] fap_input_row_b;
                    wire [COL_WIDTH-1   : 0] fap_input_col_b;
                    wire                     fap_input_istail_b;
                    wire                     fap_input_isvalid_b;

                    wire [VALUE_WIDTH-1 : 0] fap_output_val_a;
                    wire [ROW_WIDTH-1   : 0] fap_output_row_a;
                    wire [COL_WIDTH-1   : 0] fap_output_col_a;
                    wire                     fap_output_istail_a;
                    wire                     fap_output_isvalid_a;

                    wire [VALUE_WIDTH-1 : 0] fap_output_val_b;
                    wire [ROW_WIDTH-1   : 0] fap_output_row_b;
                    wire [COL_WIDTH-1   : 0] fap_output_col_b;
                    wire                     fap_output_istail_b;
                    wire                     fap_output_isvalid_b;

                    assign fap_input_isadd = (!ad_input_istail[gen_j] && ad_input_isvalid[gen_j] && 
                                              !ad_input_istail[gen_j + 1] && ad_input_isvalid[gen_j + 1]) && 
                                              ((ad_input_row[(gen_j + 1) * ROW_WIDTH - 1 -: ROW_WIDTH] == ad_input_row[(gen_j + 2) * ROW_WIDTH - 1 -: ROW_WIDTH]) && 
                                               (ad_input_col[(gen_j + 1) * COL_WIDTH - 1 -: COL_WIDTH] == ad_input_col[(gen_j + 2) * COL_WIDTH - 1 -: COL_WIDTH]));
                    
                    assign fap_input_val_a     = ad_input_val    [gen_j*VALUE_WIDTH +: VALUE_WIDTH];
                    assign fap_input_row_a     = ad_input_row    [gen_j*ROW_WIDTH   +: ROW_WIDTH];
                    assign fap_input_col_a     = ad_input_col    [gen_j*COL_WIDTH   +: COL_WIDTH];
                    assign fap_input_istail_a  = ad_input_istail [gen_j];
                    assign fap_input_isvalid_a = ad_input_isvalid[gen_j];

                    assign fap_input_val_b     = ad_input_val    [(gen_j+1)*VALUE_WIDTH +: VALUE_WIDTH];
                    assign fap_input_row_b     = ad_input_row    [(gen_j+1)*ROW_WIDTH   +: ROW_WIDTH];
                    assign fap_input_col_b     = ad_input_col    [(gen_j+1)*COL_WIDTH   +: COL_WIDTH];
                    assign fap_input_istail_b  = ad_input_istail [gen_j+1];
                    assign fap_input_isvalid_b = ad_input_isvalid[gen_j+1];


                    FloatAdderPipe#(.VALUE_WIDTH     (VALUE_WIDTH),
                                    .ROW_WIDTH       (ROW_WIDTH),
                                    .COL_WIDTH       (COL_WIDTH),
                                    .MERGE_WAYS      (MERGE_WAYS),
                                    .PIPE_LINE_STAGES(PIPE_LINE_STAGES)
                                    )
                    float_adder_pipe_inst(.clk(clk),
                                          .rst(rst),
                                          
                                          .fap_input_isadd     (fap_input_isadd),

                                          .fap_input_val_a     (fap_input_val_a),
                                          .fap_input_row_a     (fap_input_row_a),
                                          .fap_input_col_a     (fap_input_col_a),
                                          .fap_input_istail_a  (fap_input_istail_a),
                                          .fap_input_isvalid_a (fap_input_isvalid_a),

                                          .fap_input_val_b     (fap_input_val_b),
                                          .fap_input_row_b     (fap_input_row_b),
                                          .fap_input_col_b     (fap_input_col_b),
                                          .fap_input_istail_b  (fap_input_istail_b),
                                          .fap_input_isvalid_b (fap_input_isvalid_b),

                                          .fap_output_val_a    (fap_output_val_a),
                                          .fap_output_row_a    (fap_output_row_a),
                                          .fap_output_col_a    (fap_output_col_a),
                                          .fap_output_istail_a (fap_output_istail_a),
                                          .fap_output_isvalid_a(fap_output_isvalid_a),

                                          .fap_output_val_b    (fap_output_val_b),
                                          .fap_output_row_b    (fap_output_row_b),
                                          .fap_output_col_b    (fap_output_col_b),
                                          .fap_output_istail_b (fap_output_istail_b),
                                          .fap_output_isvalid_b(fap_output_isvalid_b)
                                        );

                    always@(posedge clk) begin
                        if(rst) begin
                            pipeline_regs_val[gen_j][0]     <= {VALUE_WIDTH{1'b0}};
                            pipeline_regs_row[gen_j][0]     <= {ROW_WIDTH{1'b0}};
                            pipeline_regs_col[gen_j][0]     <= {COL_WIDTH{1'b0}};
                            pipeline_regs_istail[gen_j][0]  <= 1'b0;
                            pipeline_regs_isvalid[gen_j][0] <= 1'b0;

                            pipeline_regs_val[gen_j + 1][0]     <= {VALUE_WIDTH{1'b0}};
                            pipeline_regs_row[gen_j + 1][0]     <= {ROW_WIDTH{1'b0}};
                            pipeline_regs_col[gen_j + 1][0]     <= {COL_WIDTH{1'b0}};
                            pipeline_regs_istail[gen_j + 1][0]  <= 1'b0;
                            pipeline_regs_isvalid[gen_j + 1][0] <= 1'b0;
                        end

                        else begin
                            pipeline_regs_val[gen_j][0]     <= fap_output_val_a;
                            pipeline_regs_row[gen_j][0]     <= fap_output_row_a;
                            pipeline_regs_col[gen_j][0]     <= fap_output_col_a;
                            pipeline_regs_istail[gen_j][0]  <= fap_output_istail_a;
                            pipeline_regs_isvalid[gen_j][0] <= fap_output_isvalid_a;

                            pipeline_regs_val[gen_j + 1][0]     <= fap_output_val_b;
                            pipeline_regs_row[gen_j + 1][0]     <= fap_output_row_b;
                            pipeline_regs_col[gen_j + 1][0]     <= fap_output_col_b;
                            pipeline_regs_istail[gen_j + 1][0]  <= fap_output_istail_b;
                            pipeline_regs_isvalid[gen_j + 1][0] <= fap_output_isvalid_b;
                        end
                    end
                end
            end

            else begin
                if (gen_j < gen_i || ((gen_i[0] == 1'b1) && ((gen_j == MERGE_WAYS-1)))) begin // no fpadder
                    reg [VALUE_WIDTH-1:0] pipeline_buffer_val    [PIPE_LINE_STAGES:0];
                    reg [ROW_WIDTH-1:0]   pipeline_buffer_row    [PIPE_LINE_STAGES:0];
                    reg [COL_WIDTH-1:0]   pipeline_buffer_col    [PIPE_LINE_STAGES:0];
                    reg                   pipeline_buffer_istail [PIPE_LINE_STAGES:0];
                    reg                   pipeline_buffer_isvalid[PIPE_LINE_STAGES:0];

                    always@(posedge clk)begin
                        for(loop_i = 0; loop_i <= PIPE_LINE_STAGES; loop_i = loop_i + 1) begin
                            if(loop_i == 0) begin
                                if(rst) begin
                                    pipeline_buffer_val[0]     <= {VALUE_WIDTH{1'b0}};
                                    pipeline_buffer_row[0]     <= {ROW_WIDTH{1'b0}};
                                    pipeline_buffer_col[0]     <= {COL_WIDTH{1'b0}};
                                    pipeline_buffer_istail[0]  <= 1'b0;
                                    pipeline_buffer_isvalid[0] <= 1'b0;
                                end

                                else begin
                                    pipeline_buffer_val[0]     <= pipeline_regs_val    [gen_j][gen_i-1];
                                    pipeline_buffer_row[0]     <= pipeline_regs_row    [gen_j][gen_i-1];
                                    pipeline_buffer_col[0]     <= pipeline_regs_col    [gen_j][gen_i-1];
                                    pipeline_buffer_istail[0]  <= pipeline_regs_istail [gen_j][gen_i-1];
                                    pipeline_buffer_isvalid[0] <= pipeline_regs_isvalid[gen_j][gen_i-1];
                                end
                            end

                            else begin
                                if(rst) begin
                                    pipeline_buffer_val[loop_i]     <= {VALUE_WIDTH{1'b0}};
                                    pipeline_buffer_row[loop_i]     <= {ROW_WIDTH{1'b0}};
                                    pipeline_buffer_col[loop_i]     <= {COL_WIDTH{1'b0}};
                                    pipeline_buffer_istail[loop_i]  <= 1'b0;
                                    pipeline_buffer_isvalid[loop_i] <= 1'b0;
                                end

                                else begin
                                    pipeline_buffer_val[loop_i]     <= pipeline_buffer_val    [loop_i-1];
                                    pipeline_buffer_row[loop_i]     <= pipeline_buffer_row    [loop_i-1];
                                    pipeline_buffer_col[loop_i]     <= pipeline_buffer_col    [loop_i-1];
                                    pipeline_buffer_istail[loop_i]  <= pipeline_buffer_istail [loop_i-1];
                                    pipeline_buffer_isvalid[loop_i] <= pipeline_buffer_isvalid[loop_i-1];
                                end
                            end
                        end
                    end

                    always@(posedge clk) begin
                        if(rst) begin
                            pipeline_regs_val[gen_j][gen_i]     <= {VALUE_WIDTH{1'b0}};
                            pipeline_regs_row[gen_j][gen_i]     <= {ROW_WIDTH{1'b0}};
                            pipeline_regs_col[gen_j][gen_i]     <= {COL_WIDTH{1'b0}};
                            pipeline_regs_istail[gen_j][gen_i]  <= 1'b0;
                            pipeline_regs_isvalid[gen_j][gen_i] <= 1'b0;
                        end

                        else begin
                            pipeline_regs_val[gen_j][gen_i]     <= pipeline_buffer_val    [PIPE_LINE_STAGES];
                            pipeline_regs_row[gen_j][gen_i]     <= pipeline_buffer_row    [PIPE_LINE_STAGES];
                            pipeline_regs_col[gen_j][gen_i]     <= pipeline_buffer_col    [PIPE_LINE_STAGES];
                            pipeline_regs_istail[gen_j][gen_i]  <= pipeline_buffer_istail [PIPE_LINE_STAGES];
                            pipeline_regs_isvalid[gen_j][gen_i] <= pipeline_buffer_isvalid[PIPE_LINE_STAGES];
                        end
                    end
                end

                else if (gen_j[0] == gen_i[0]) begin // fp adder
                    wire                     fap_input_isadd;

                    wire [VALUE_WIDTH-1 : 0] fap_input_val_a;
                    wire [ROW_WIDTH-1   : 0] fap_input_row_a;
                    wire [COL_WIDTH-1   : 0] fap_input_col_a;
                    wire                     fap_input_istail_a;
                    wire                     fap_input_isvalid_a;

                    wire [VALUE_WIDTH-1 : 0] fap_input_val_b;
                    wire [ROW_WIDTH-1   : 0] fap_input_row_b;
                    wire [COL_WIDTH-1   : 0] fap_input_col_b;
                    wire                     fap_input_istail_b;
                    wire                     fap_input_isvalid_b;

                    wire [VALUE_WIDTH-1 : 0] fap_output_val_a;
                    wire [ROW_WIDTH-1   : 0] fap_output_row_a;
                    wire [COL_WIDTH-1   : 0] fap_output_col_a;
                    wire                     fap_output_istail_a;
                    wire                     fap_output_isvalid_a;

                    wire [VALUE_WIDTH-1 : 0] fap_output_val_b;
                    wire [ROW_WIDTH-1   : 0] fap_output_row_b;
                    wire [COL_WIDTH-1   : 0] fap_output_col_b;
                    wire                     fap_output_istail_b;
                    wire                     fap_output_isvalid_b;

                    assign fap_input_isadd = (!pipeline_regs_istail[gen_j][gen_i - 1] && pipeline_regs_isvalid[gen_j][gen_i - 1] && 
                                              !pipeline_regs_istail[gen_j + 1][gen_i - 1] && pipeline_regs_isvalid[gen_j + 1][gen_i - 1]) && 
                                             (pipeline_regs_row[gen_j][gen_i - 1] == pipeline_regs_row[gen_j + 1][gen_i - 1] && 
                                              (pipeline_regs_col[gen_j][gen_i - 1] == pipeline_regs_col[gen_j + 1][gen_i - 1]));
                    
                    assign fap_input_val_a     = pipeline_regs_val    [gen_j][gen_i-1];
                    assign fap_input_row_a     = pipeline_regs_row    [gen_j][gen_i-1];
                    assign fap_input_col_a     = pipeline_regs_col    [gen_j][gen_i-1];
                    assign fap_input_istail_a  = pipeline_regs_istail [gen_j][gen_i-1];
                    assign fap_input_isvalid_a = pipeline_regs_isvalid[gen_j][gen_i-1];

                    assign fap_input_val_b     = pipeline_regs_val    [gen_j+1][gen_i-1];
                    assign fap_input_row_b     = pipeline_regs_row    [gen_j+1][gen_i-1];
                    assign fap_input_col_b     = pipeline_regs_col    [gen_j+1][gen_i-1];
                    assign fap_input_istail_b  = pipeline_regs_istail [gen_j+1][gen_i-1];
                    assign fap_input_isvalid_b = pipeline_regs_isvalid[gen_j+1][gen_i-1];


                    FloatAdderPipe#(.VALUE_WIDTH     (VALUE_WIDTH),
                                    .ROW_WIDTH       (ROW_WIDTH),
                                    .COL_WIDTH       (COL_WIDTH),
                                    .MERGE_WAYS      (MERGE_WAYS),
                                    .PIPE_LINE_STAGES(PIPE_LINE_STAGES)
                                    )
                    float_adder_pipe_inst(.clk(clk),
                                          .rst(rst),
                                          
                                          .fap_input_isadd     (fap_input_isadd),

                                          .fap_input_val_a     (fap_input_val_a),
                                          .fap_input_row_a     (fap_input_row_a),
                                          .fap_input_col_a     (fap_input_col_a),
                                          .fap_input_istail_a  (fap_input_istail_a),
                                          .fap_input_isvalid_a (fap_input_isvalid_a),

                                          .fap_input_val_b     (fap_input_val_b),
                                          .fap_input_row_b     (fap_input_row_b),
                                          .fap_input_col_b     (fap_input_col_b),
                                          .fap_input_istail_b  (fap_input_istail_b),
                                          .fap_input_isvalid_b (fap_input_isvalid_b),

                                          .fap_output_val_a    (fap_output_val_a),
                                          .fap_output_row_a    (fap_output_row_a),
                                          .fap_output_col_a    (fap_output_col_a),
                                          .fap_output_istail_a (fap_output_istail_a),
                                          .fap_output_isvalid_a(fap_output_isvalid_a),

                                          .fap_output_val_b    (fap_output_val_b),
                                          .fap_output_row_b    (fap_output_row_b),
                                          .fap_output_col_b    (fap_output_col_b),
                                          .fap_output_istail_b (fap_output_istail_b),
                                          .fap_output_isvalid_b(fap_output_isvalid_b)
                                        );

                    always@(posedge clk) begin
                        if(rst) begin
                            pipeline_regs_val[gen_j][gen_i]     <= {VALUE_WIDTH{1'b0}};
                            pipeline_regs_row[gen_j][gen_i]     <= {ROW_WIDTH{1'b0}};
                            pipeline_regs_col[gen_j][gen_i]     <= {COL_WIDTH{1'b0}};
                            pipeline_regs_istail[gen_j][gen_i]  <= 1'b0;
                            pipeline_regs_isvalid[gen_j][gen_i] <= 1'b0;

                            pipeline_regs_val[gen_j + 1][gen_i]     <= {VALUE_WIDTH{1'b0}};
                            pipeline_regs_row[gen_j + 1][gen_i]     <= {ROW_WIDTH{1'b0}};
                            pipeline_regs_col[gen_j + 1][gen_i]     <= {COL_WIDTH{1'b0}};
                            pipeline_regs_istail[gen_j + 1][gen_i]  <= 1'b0;
                            pipeline_regs_isvalid[gen_j + 1][gen_i] <= 1'b0;
                        end

                        else begin
                            pipeline_regs_val[gen_j][gen_i]     <= fap_output_val_a;
                            pipeline_regs_row[gen_j][gen_i]     <= fap_output_row_a;
                            pipeline_regs_col[gen_j][gen_i]     <= fap_output_col_a;
                            pipeline_regs_istail[gen_j][gen_i]  <= fap_output_istail_a;
                            pipeline_regs_isvalid[gen_j][gen_i] <= fap_output_isvalid_a;

                            pipeline_regs_val[gen_j + 1][gen_i]     <= fap_output_val_b;
                            pipeline_regs_row[gen_j + 1][gen_i]     <= fap_output_row_b;
                            pipeline_regs_col[gen_j + 1][gen_i]     <= fap_output_col_b;
                            pipeline_regs_istail[gen_j + 1][gen_i]  <= fap_output_istail_b;
                            pipeline_regs_isvalid[gen_j + 1][gen_i] <= fap_output_isvalid_b;
                        end
                    end
                end                
            end
        end
    end
    endgenerate

    // credit_out tree
    generate
        for (gen_i = 0; gen_i < (2*MERGE_WAYS - 1); gen_i = gen_i + 1) begin
            if (gen_i >= (MERGE_WAYS - 1)) begin
                always@(posedge clk) begin
                    if(rst) begin
                        ad_isvalid_zero[gen_i] <= 0; 
                    end else begin
                        ad_isvalid_zero[gen_i] <= (pipeline_regs_val[gen_i - (MERGE_WAYS - 1)][MERGE_WAYS-2] == {(VALUE_WIDTH){1'b0}}) && 
                          (!pipeline_regs_istail[gen_i - (MERGE_WAYS - 1)][MERGE_WAYS-2]) &&
                            (pipeline_regs_isvalid[gen_i - (MERGE_WAYS - 1)][MERGE_WAYS-2]); 
                    end
                end
            end else begin
                always@(posedge clk) begin
                    if(rst) begin
                        ad_isvalid_zero[gen_i] <= 0; 
                    end else begin
                        ad_isvalid_zero[gen_i] <= ad_isvalid_zero[2*gen_i+1] + ad_isvalid_zero[2*gen_i+2];
                    end
                end
            end
        end
    endgenerate

    // output data
    generate
        for(gen_i = 0; gen_i < MERGE_WAYS; gen_i = gen_i + 1) begin
            assign ad_output_val[gen_i*VALUE_WIDTH +: VALUE_WIDTH] = pipeline_regs_val[gen_i][MERGE_WAYS-2];
            assign ad_output_row[gen_i*ROW_WIDTH   +: ROW_WIDTH]   = pipeline_regs_row[gen_i][MERGE_WAYS-2];
            assign ad_output_col[gen_i*COL_WIDTH   +: COL_WIDTH]   = pipeline_regs_col[gen_i][MERGE_WAYS-2];
            assign ad_output_istail [gen_i]                        = pipeline_regs_istail[gen_i][MERGE_WAYS-2];
            assign ad_output_isvalid[gen_i]                        = ((pipeline_regs_val[gen_i][MERGE_WAYS-2] == {(VALUE_WIDTH){1'b0}}) && !pipeline_regs_istail[gen_i][MERGE_WAYS-2]) ?
                                                                       1'b0 : pipeline_regs_isvalid[gen_i][MERGE_WAYS-2];
            //assign ad_output_isvalid[gen_i]                        = pipeline_regs_isvalid[gen_i][MERGE_WAYS-2];
        end
    endgenerate

    assign ad_output_credit_out = (ad_isvalid_zero[0] == MERGE_WAYS ? MERGE_WAYS : 0);
/*
    // Denug
    integer fptr_al0_0 = $fopen("./simout/adnet_credit_out.txt", "w");

    always@(posedge clk) begin
        if(ad_output_credit_out > 0) begin
                $fdisplay(fptr_al0_0, "ad_output_credit_out: %-d", ad_output_credit_out);
        end
    end
*/
endmodule

