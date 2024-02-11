module InputManagerPostMerge #(
                       parameter MATRIX_FORMAT          = "CSR",
                       parameter VALUE_WIDTH            = 8,
                       parameter ROW_WIDTH              = 32,
                       parameter COL_WIDTH              = 32,
                       parameter MERGE_WAYS             = 8,
                       parameter VALID_DATA_CNT_WIDTH   = $clog2(MERGE_WAYS + 1),
                       
                       parameter COO_FIFO_DEPTH         = 16,
                       parameter COO_DATA_WIDTH         = VALUE_WIDTH + ROW_WIDTH + COL_WIDTH + 2,
                       parameter COO_FIFO_CREDIT_WIDTH  = $clog2(MERGE_WAYS * COO_FIFO_DEPTH + 1))
    (input  wire  clk,
     input  wire  rst,
    
     input  wire                                       impm_input_ren,
     input  wire                                       impm_input_wen,

     input  wire  [MERGE_WAYS*COO_DATA_WIDTH-1 : 0]    impm_input_coo_data, 
     
     output wire  [MERGE_WAYS*VALUE_WIDTH-1 : 0]       impm_output_value,
     output wire  [MERGE_WAYS*ROW_WIDTH-1 : 0]         impm_output_row,
     output wire  [MERGE_WAYS*COL_WIDTH-1 : 0]         impm_output_col,
     output wire  [MERGE_WAYS-1 : 0]                   impm_output_istail,
     output wire  [MERGE_WAYS-1 : 0]                   impm_output_isvalid,
    
     output wire  [MERGE_WAYS-1 : 0]                   impm_output_empty,
     output wire  [MERGE_WAYS-1 : 0]                   impm_output_full,

     output reg   [COO_FIFO_CREDIT_WIDTH-1 : 0]        impm_output_credit_counter,
     output wire  [VALID_DATA_CNT_WIDTH -1 : 0]        impm_output_credit_out,
     output wire                                       impm_output_rvalid
    );

    wire [MERGE_WAYS-1:0]                             impm_fifo_rvalid;
    wire [COO_DATA_WIDTH-1 : 0]                       impm_coo_data_out[MERGE_WAYS-1:0];

    genvar i;   

    always@(posedge clk) begin
        if(rst) begin
            impm_output_credit_counter <= MERGE_WAYS * COO_FIFO_DEPTH;
        end

        else begin
            impm_output_credit_counter <= impm_output_credit_counter
                                        + (impm_fifo_rvalid[0]     ? MERGE_WAYS : 0) 
                                        - (impm_input_wen          ? MERGE_WAYS : 0);
        end
    end

    generate
        for(i = 0 ; i < MERGE_WAYS; i = i + 1) begin
            SyncFIFOBRAM_2  #(.INIT_FILE(""),
                            .DEPTH      (COO_FIFO_DEPTH),
                            .DATA_WIDTH (COO_DATA_WIDTH),
                            .ADDR_WIDTH ($clog2(COO_FIFO_DEPTH)))
            post_merge_fifo(.clk    (clk),
                            .i_rst   (rst),
                            .i_wen   (impm_input_wen),
                            .i_data  (impm_input_coo_data[i*COO_DATA_WIDTH +: COO_DATA_WIDTH]),
                            .i_ren   (impm_input_ren),
                            .o_data  (impm_coo_data_out[i]),
                            .o_empty (impm_output_empty[i]),
                            .o_full  (impm_output_full[i]),
                            .o_rvalid(impm_fifo_rvalid[i])
                            );
        end
    endgenerate
    
    generate
        for(i = 0 ; i < MERGE_WAYS ; i = i + 1) begin
            assign impm_output_value[i * VALUE_WIDTH +: VALUE_WIDTH] = 
                            impm_coo_data_out[i][(ROW_WIDTH+COL_WIDTH+2) +: VALUE_WIDTH];

            assign impm_output_row[i * ROW_WIDTH +: ROW_WIDTH] =
                            impm_coo_data_out[i][(COL_WIDTH+2)           +: ROW_WIDTH];

            assign impm_output_col[i* COL_WIDTH +: COL_WIDTH] =
                            impm_coo_data_out[i][2                       +: COL_WIDTH];

            assign impm_output_istail[i] =
                            impm_coo_data_out[i][1];

            assign impm_output_isvalid[i] = 
                            impm_coo_data_out[i][0];
        end
    endgenerate

    assign impm_output_rvalid     = impm_output_isvalid[0];
    assign impm_output_credit_out = ((~impm_output_istail[0] && impm_output_isvalid[0]) ? MERGE_WAYS : 0);
endmodule
