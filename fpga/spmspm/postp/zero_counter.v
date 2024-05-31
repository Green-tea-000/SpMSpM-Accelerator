module Zero_Counter #(parameter VALUE_WIDTH = 64,
    parameter ROW_WIDTH = 32,
    parameter COL_WIDTH = 32,
    parameter MERGE_WAYS = 8,
    parameter ZERO_CNT_ID = 1,
    parameter VALID_DATA_CNT_WIDTH = $clog2(MERGE_WAYS + 1))
   (input wire clk,
    input wire rst,

    input  wire [VALUE_WIDTH * MERGE_WAYS - 1 : 0] zr_input_val,
    input  wire [ROW_WIDTH * MERGE_WAYS - 1 : 0]   zr_input_row,
    input  wire [COL_WIDTH * MERGE_WAYS - 1 : 0]   zr_input_col,
    input  wire [MERGE_WAYS - 1 : 0]               zr_input_istail,
    input  wire [MERGE_WAYS - 1 : 0]               zr_input_isvalid,

    output reg [VALUE_WIDTH * MERGE_WAYS - 1 : 0]  zr_output_val,
    output reg [ROW_WIDTH * MERGE_WAYS - 1 : 0]    zr_output_row,
    output reg [COL_WIDTH * MERGE_WAYS - 1 : 0]    zr_output_col,
    output reg [MERGE_WAYS - 1 : 0]                zr_output_istail,
    output reg [MERGE_WAYS - 1 : 0]                zr_output_isvalid,
    output reg [VALID_DATA_CNT_WIDTH - 1 : 0]      zr_output_valid_data_cnt);


    localparam ZC_N_LANES = MERGE_WAYS + (1 << ZERO_CNT_ID);
    localparam ZC_N_STAGES = $clog2(MERGE_WAYS) + 2;
    localparam ZEROVAL = $clog2(ZC_N_LANES + 1);

    reg [VALUE_WIDTH-1:0] zr_pipeline_regs_val    [MERGE_WAYS-1:0][ZC_N_STAGES-1:0];
    reg [ROW_WIDTH-1:0]   zr_pipeline_regs_row    [MERGE_WAYS-1:0][ZC_N_STAGES-1:0];
    reg [COL_WIDTH-1:0]   zr_pipeline_regs_col    [MERGE_WAYS-1:0][ZC_N_STAGES-1:0];
    reg                   zr_pipeline_regs_istail [MERGE_WAYS-1:0][ZC_N_STAGES-1:0];
    reg                   zr_pipeline_regs_isvalid[MERGE_WAYS-1:0][ZC_N_STAGES-1:0];

    reg [ZEROVAL-1:0]     zr_n_shift              [ZC_N_LANES-1:0][ZC_N_STAGES-1:0];

//**************************************************************************************************************
/*
// initialization
    always@(posedge clk) begin
        if(rst) begin
                zr_output_val            <= {(VALUE_WIDTH * MERGE_WAYS){1'b0}};
                zr_output_row            <= {(ROW_WIDTH * MERGE_WAYS){1'b0}};
                zr_output_col            <= {(COL_WIDTH * MERGE_WAYS){1'b0}};
                zr_output_istail         <= {MERGE_WAYS{1'b0}};
                zr_output_isvalid        <= {MERGE_WAYS{1'b0}};
                zr_output_valid_data_cnt <= 0;
        end
    end

    generate
        for(genvar i = 0 ; i < ZC_N_STAGES ; i = i + 1) begin
            for(genvar j = 0 ; j < MERGE_WAYS; j = j + 1) begin
                always@(posedge clk) begin
                    if(rst) begin
                        zr_pipeline_regs_val [j][i] = {VALUE_WIDTH{1'b0}};
                        zr_pipeline_regs_row [j][i] = {ROW_WIDTH{1'b0}};
                        zr_pipeline_regs_col [j][i] = {COL_WIDTH{1'b0}};
                        zr_pipeline_regs_istail [j][i] = 1'b0;
                        zr_pipeline_regs_isvalid [j][i] = 1'b0;
                    end
                end
            end
        end
    endgenerate

    generate
        for(genvar i = 0 ; i < ZC_N_STAGES ; i = i + 1) begin
            for(genvar j = 0 ; j < ZC_N_LANES; j = j + 1) begin
                always@(posedge clk) begin
                    if(rst) begin
                        zr_n_shift [j][i] = {ZEROVAL{1'b0}};
                    end
                end
            end
        end
    endgenerate
*/
//**************************************************************************************************************

    generate
        // pipeline_wires_val[i][j] = val of ith stage and jth line
        for(genvar i = 0; i < ZC_N_STAGES ; i = i + 1) begin
            for(genvar j = 0; j < MERGE_WAYS ; j = j + 1)begin
                if (i == 0) begin
                    always@(posedge clk) begin
                        if(rst) begin
                            zr_pipeline_regs_val[j][0]     <= {VALUE_WIDTH{1'b0}};
                            zr_pipeline_regs_row[j][0]     <= {ROW_WIDTH{1'b0}};
                            zr_pipeline_regs_col[j][0]     <= {COL_WIDTH{1'b0}};
                            zr_pipeline_regs_istail[j][0]  <= 1'b0;
                            zr_pipeline_regs_isvalid[j][0] <= 1'b0;
                        end

                        else begin
                            zr_pipeline_regs_val[j][0]     <= zr_input_val[(j + 1) * VALUE_WIDTH  - 1 -: VALUE_WIDTH];
                            zr_pipeline_regs_row[j][0]     <= zr_input_row[(j + 1) * ROW_WIDTH - 1 -: ROW_WIDTH];
                            zr_pipeline_regs_col[j][0]     <= zr_input_col[(j + 1) * COL_WIDTH - 1 -: COL_WIDTH];
                            zr_pipeline_regs_istail[j][0]  <= zr_input_istail[j];
                            zr_pipeline_regs_isvalid[j][0] <= zr_input_isvalid[j];
                        end
                    end
                end

                else begin
                    always@(posedge clk) begin
                        if(rst) begin
                            zr_pipeline_regs_val[j][i]     <= {VALUE_WIDTH{1'b0}};
                            zr_pipeline_regs_row[j][i]     <= {ROW_WIDTH{1'b0}};
                            zr_pipeline_regs_col[j][i]     <= {COL_WIDTH{1'b0}};
                            zr_pipeline_regs_istail[j][i]  <= 1'b0;
                            zr_pipeline_regs_isvalid[j][i] <= 1'b0;
                        end

                        else begin
                            zr_pipeline_regs_val[j][i]     <= zr_pipeline_regs_val[j][i - 1];
                            zr_pipeline_regs_row[j][i]     <= zr_pipeline_regs_row[j][i - 1];
                            zr_pipeline_regs_col[j][i]     <= zr_pipeline_regs_col[j][i - 1];
                            zr_pipeline_regs_istail[j][i]  <= zr_pipeline_regs_istail[j][i - 1];
                            zr_pipeline_regs_isvalid[j][i] <= zr_pipeline_regs_isvalid[j][i - 1];
                        end
                    end
                end
            end
        end
    endgenerate

    generate
        // pipeline_wires_val[i][j] = val of ith stage and jth line
        for(genvar i = 0; i < ZC_N_STAGES ; i = i + 1) begin
            for(genvar j = 0; j < ZC_N_LANES ; j = j + 1)begin
                if (i == 0) begin
                    if(j == 0)begin
                        always@(posedge clk) begin
                            if(rst) begin
                                zr_n_shift[j][0] <= {ZEROVAL{1'b0}};
                            end

                            else begin
                                zr_n_shift[j][0] <= {ZEROVAL{1'b0}};
                            end
                        end
                    end

                    else if(j <= MERGE_WAYS) begin
                        always@(posedge clk) begin
                            if(rst) begin
                                zr_n_shift[j][0] <= {ZEROVAL{1'b0}};
                            end

                            else begin
                                zr_n_shift[j][0] <= (zr_input_val[j * VALUE_WIDTH - 1 -: VALUE_WIDTH] == {VALUE_WIDTH{1'b0}} ?
                                                        1'b1 : 1'b0);
                            end
                        end
                    end

                    else begin
                        always@(posedge clk) begin
                            if(rst) begin
                                zr_n_shift[j][0] <= {ZEROVAL{1'b0}};
                            end

                            else begin
                                zr_n_shift[j][0] <= 1'b1;
                            end
                        end
                    end
                end

                else begin
                    if(j < (1 << (i - 1))) begin
                        always@(posedge clk)begin
                             if(rst) begin
                                zr_n_shift[j][i] <= {ZEROVAL{1'b0}};
                            end

                            else begin
                                zr_n_shift[j][i] <= zr_n_shift[j][i - 1];
                            end
                        end
                    end

                    else begin
                        always @(posedge clk)begin
                            if(rst) begin
                                zr_n_shift[j][i] <= {ZEROVAL{1'b0}};
                            end

                            else begin
                                zr_n_shift[j][i] <= zr_n_shift[j][i - 1] + zr_n_shift[j - (1 << (i - 1))][i - 1];
                            end
                        end
                    end
                end
            end
        end
    endgenerate

    generate
        for(genvar i = 0 ; i < MERGE_WAYS ; i = i + 1)begin
            if(i + (1 << ZERO_CNT_ID) < MERGE_WAYS) begin
                always@(posedge clk) begin
                    if(rst) begin
                        zr_output_val[i * VALUE_WIDTH +: VALUE_WIDTH] <= {VALUE_WIDTH{1'b0}};
                        zr_output_row[i * ROW_WIDTH +: ROW_WIDTH]     <= {ROW_WIDTH{1'b0}};
                        zr_output_col[i * COL_WIDTH +: COL_WIDTH]     <= {COL_WIDTH{1'b0}};
                        zr_output_istail[i]                           <= 1'b0;
                        zr_output_isvalid[i]                          <= 1'b0;
                    end

                    else begin
                        zr_output_val[i * VALUE_WIDTH +: VALUE_WIDTH] <= (zr_n_shift[i + (1 << ZERO_CNT_ID)][ZC_N_STAGES - 1][ZERO_CNT_ID]) ?
                                                                          zr_pipeline_regs_val[i + (1 << ZERO_CNT_ID)][ZC_N_STAGES - 1] : zr_pipeline_regs_val[i][ZC_N_STAGES - 1];

                        zr_output_row[i * ROW_WIDTH +: ROW_WIDTH]     <= (zr_n_shift[i + (1 << ZERO_CNT_ID)][ZC_N_STAGES - 1][ZERO_CNT_ID]) ?
                                                                          zr_pipeline_regs_row[i + (1 << ZERO_CNT_ID)][ZC_N_STAGES - 1] : zr_pipeline_regs_row[i][ZC_N_STAGES - 1];

                        zr_output_col[i * COL_WIDTH +: COL_WIDTH]     <= (zr_n_shift[i + (1 << ZERO_CNT_ID)][ZC_N_STAGES - 1][ZERO_CNT_ID]) ?
                                                                          zr_pipeline_regs_col[i + (1 << ZERO_CNT_ID)][ZC_N_STAGES - 1] : zr_pipeline_regs_col[i][ZC_N_STAGES - 1];

                        zr_output_istail[i]                           <= (zr_n_shift[i + (1 << ZERO_CNT_ID)][ZC_N_STAGES - 1][ZERO_CNT_ID]) ?
                                                                          zr_pipeline_regs_istail[i + (1 << ZERO_CNT_ID)][ZC_N_STAGES - 1] : zr_pipeline_regs_istail[i][ZC_N_STAGES - 1];

                        zr_output_isvalid[i]                          <= (zr_n_shift[i + (1 << ZERO_CNT_ID)][ZC_N_STAGES - 1][ZERO_CNT_ID]) ?
                                                                          zr_pipeline_regs_isvalid[i + (1 << ZERO_CNT_ID)][ZC_N_STAGES - 1] : zr_pipeline_regs_isvalid[i][ZC_N_STAGES - 1];
                    end
                end
            end

            else begin
                always@(posedge clk) begin
                    if(rst) begin
                        zr_output_val[i * VALUE_WIDTH +: VALUE_WIDTH] <= {VALUE_WIDTH{1'b0}};
                        zr_output_row[i * ROW_WIDTH +: ROW_WIDTH]     <= {ROW_WIDTH{1'b0}};
                        zr_output_col[i * COL_WIDTH +: COL_WIDTH]     <= {COL_WIDTH{1'b0}};
                        zr_output_istail[i]                           <= 1'b0;
                        zr_output_isvalid[i]                          <= 1'b0;
                    end

                    else begin
                        zr_output_val[(i + 1) * VALUE_WIDTH - 1 -: VALUE_WIDTH] <= (zr_n_shift[i + (1 << ZERO_CNT_ID)][ZC_N_STAGES - 1][ZERO_CNT_ID]) ?
                                                                                    {VALUE_WIDTH{1'b0}} : zr_pipeline_regs_val[i][ZC_N_STAGES - 1];

                        zr_output_row[(i + 1) * ROW_WIDTH - 1 -: ROW_WIDTH]     <= (zr_n_shift[i + (1 << ZERO_CNT_ID)][ZC_N_STAGES - 1][ZERO_CNT_ID]) ?
                                                                                    {ROW_WIDTH{1'b0}} : zr_pipeline_regs_row[i][ZC_N_STAGES - 1];

                        zr_output_col[(i + 1) * COL_WIDTH - 1 -: COL_WIDTH]     <= (zr_n_shift[i + (1 << ZERO_CNT_ID)][ZC_N_STAGES - 1][ZERO_CNT_ID]) ?
                                                                                    {COL_WIDTH{1'b0}} : zr_pipeline_regs_col[i][ZC_N_STAGES - 1];

                        zr_output_istail[i]                                     <= (zr_n_shift[i + (1 << ZERO_CNT_ID)][ZC_N_STAGES - 1][ZERO_CNT_ID]) ?
                                                                                    1'b0 : zr_pipeline_regs_istail[i][ZC_N_STAGES - 1];

                        zr_output_isvalid[i]                                    <= (zr_n_shift[i + (1 << ZERO_CNT_ID)][ZC_N_STAGES - 1][ZERO_CNT_ID]) ?
                                                                                    1'b0 : zr_pipeline_regs_isvalid[i][ZC_N_STAGES - 1];
                    end
                end
            end
        end
    endgenerate

    always@(posedge clk) begin
        if(rst) begin
            zr_output_valid_data_cnt <= 0;
        end

        else begin
            zr_output_valid_data_cnt <= (zr_pipeline_regs_istail[0][ZC_N_STAGES - 1])?
                                        MERGE_WAYS :
                                        MERGE_WAYS - zr_n_shift[MERGE_WAYS][ZC_N_STAGES-1][VALID_DATA_CNT_WIDTH-1:0];

        end
    end
endmodule

