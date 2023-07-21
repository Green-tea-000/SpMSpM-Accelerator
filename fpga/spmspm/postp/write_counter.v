module Write_Counter #(parameter VALUE_WIDTH = 64,
    parameter ROW_WIDTH = 32,
    parameter COL_WIDTH = 32,
    parameter MERGE_WAYS = 8,
    parameter VALID_DATA_CNT_WIDTH = $clog2(MERGE_WAYS + 1),
    parameter FINAL_ELEM_WIDTH = 64)
   (input wire clk,
    input wire rst,
    input wire [ROW_WIDTH-1 : 0]                    wc_max_row_id,
    input wire [ROW_WIDTH*MERGE_WAYS-1 : 0]         wc_input_row,
    input wire [MERGE_WAYS-1 : 0]                   wc_input_istail,
    input wire [MERGE_WAYS-1 : 0]                   wc_input_isvalid,
    input wire [VALID_DATA_CNT_WIDTH - 1 : 0]       wc_input_valid_num,
    input wire                                      wc_input_valid_num_valid,
    
    output reg [MERGE_WAYS*FINAL_ELEM_WIDTH-1 : 0]  wc_output_ptrarr_cnt,
    output reg [MERGE_WAYS*ROW_WIDTH-1:0]           wc_output_ptrarr_nwrr,
    output reg [MERGE_WAYS-1:0]                     wc_output_ptrarr_istail,
    output reg [MERGE_WAYS-1:0]                     wc_output_ptrarr_isvalid,
    output reg                                      wc_output_ptrarr_iszero  // isvalid, but all nwrr = 0 
   );

    reg [FINAL_ELEM_WIDTH-1 : 0]  wc_ptrarr_cnt_reg[MERGE_WAYS-1:0];
    reg [ROW_WIDTH-1:0]           wc_ptrarr_nwrr_reg[MERGE_WAYS-1:0];
    reg                           wc_ptrarr_istail_reg[MERGE_WAYS-1:0];
    reg                           wc_ptrarr_isvalid_reg[MERGE_WAYS-1:0];
    
    reg   [FINAL_ELEM_WIDTH-1:0]         wc_last_cnt;
    reg   [ROW_WIDTH-1:0]                wc_last_rowid;
    reg                                  wc_terminator;  // if 1, output only (istail, isvalid) = (1, 1)
    reg   [$clog2(MERGE_WAYS) : 0]       wc_last_id;

   
    wire wc_exist_valid = wc_input_isvalid[0]; 
    wire wc_exist_tail  = wc_input_istail[MERGE_WAYS-1];

    reg wc_allrows_same;

    integer loop_j;
    reg [ROW_WIDTH-1 : 0] wc_max_row_id_reg;

    //**************************************************************************************************************

    //**************************************************************************************************************

    always@(posedge clk) begin
        wc_max_row_id_reg <= wc_max_row_id;
        //wc_max_row_id_reg <= 100;
    end

    generate
        for(genvar i = 0 ; i < MERGE_WAYS ; i = i + 1) begin
            if(i == 0) begin
                always@(posedge  clk) begin
                    if(rst) begin
                        wc_ptrarr_cnt_reg[i]     <= {FINAL_ELEM_WIDTH{1'b0}};
                        wc_ptrarr_nwrr_reg[i]    <= {ROW_WIDTH{1'b0}};
                        wc_ptrarr_istail_reg[i]  <= 1'b0;
                        wc_ptrarr_isvalid_reg[i] <= 1'b0;
                    end
                        
                    else begin
                        if(wc_exist_valid) begin
                            if(!wc_input_istail[i])begin // normal data
                                wc_ptrarr_cnt_reg[i]     <= wc_last_cnt + i + 1;
                                wc_ptrarr_nwrr_reg[i]    <= wc_input_row[(i + 1) * ROW_WIDTH - 1 -: ROW_WIDTH] - wc_last_rowid;
                                wc_ptrarr_istail_reg[i]  <= wc_input_istail[i];
                                wc_ptrarr_isvalid_reg[i] <= wc_input_isvalid[i];
                            end

                            else if(wc_input_istail[0] && ~wc_terminator) begin // first tail
                                wc_ptrarr_cnt_reg[i]     <= wc_last_cnt + 1;
                                wc_ptrarr_nwrr_reg[i]    <= wc_max_row_id_reg - wc_last_rowid; // extended
                                wc_ptrarr_istail_reg[i]  <= 0;
                                wc_ptrarr_isvalid_reg[i] <= 1;
                            end

                            else if(wc_terminator) begin // first tail
                                wc_ptrarr_cnt_reg[i]     <= 0;
                                wc_ptrarr_nwrr_reg[i]    <= 1; // extended
                                wc_ptrarr_istail_reg[i]  <= 1;
                                wc_ptrarr_isvalid_reg[i] <= 1;
                            end 
                        end

                        else begin 
                            if(~wc_terminator) begin  // bubble
                                wc_ptrarr_cnt_reg[i]     <= 0;
                                wc_ptrarr_nwrr_reg[i]    <= 0;
                                wc_ptrarr_istail_reg[i]  <= 0;
                                wc_ptrarr_isvalid_reg[i] <= 0;
                            end

                            else begin
                                wc_ptrarr_cnt_reg[i]     <= 1;
                                wc_ptrarr_nwrr_reg[i]    <= MERGE_WAYS;
                                wc_ptrarr_istail_reg[i]  <= 1;
                                wc_ptrarr_isvalid_reg[i] <= 1;
                            end
                        end
                    end
                end
            end

            else begin
                always@(posedge  clk) begin
                    if(rst) begin
                        wc_ptrarr_cnt_reg[i]     <= {FINAL_ELEM_WIDTH{1'b0}};
                        wc_ptrarr_nwrr_reg[i]    <= {ROW_WIDTH{1'b0}};
                        wc_ptrarr_istail_reg[i]  <= 1'b0;
                        wc_ptrarr_isvalid_reg[i] <= 1'b0;
                    end
                
                    else begin
                        if(wc_exist_valid) begin
                            if(!wc_input_istail[i] && wc_input_isvalid[i]) begin // normal valid data
                                wc_ptrarr_cnt_reg[i]     <= wc_last_cnt + i + 1;
                                wc_ptrarr_nwrr_reg[i]    <= wc_input_row[(i + 1) * ROW_WIDTH - 1 -: ROW_WIDTH] - wc_input_row[i * ROW_WIDTH - 1 -: ROW_WIDTH];
                                wc_ptrarr_istail_reg[i]  <= wc_input_istail[i];
                                wc_ptrarr_isvalid_reg[i] <= wc_input_isvalid[i];
                            end

                            else if(wc_input_istail[0] && ~wc_terminator) begin // first tail
                                wc_ptrarr_cnt_reg[i]     <= 0;
                                wc_ptrarr_nwrr_reg[i]    <= 0;
                                wc_ptrarr_istail_reg[i]  <= 0;
                                wc_ptrarr_isvalid_reg[i] <= 0;
                            end

                            else begin
                                wc_ptrarr_cnt_reg[i]     <= 0;
                                wc_ptrarr_nwrr_reg[i]    <= 0;
                                wc_ptrarr_istail_reg[i]  <= 0;
                                wc_ptrarr_isvalid_reg[i] <= 0;
                            end

                        end
                    
                        else begin 
                            if(~wc_terminator) begin  // bubble
                                wc_ptrarr_cnt_reg[i]     <= 0;
                                wc_ptrarr_nwrr_reg[i]    <= 0;
                                wc_ptrarr_istail_reg[i]  <= 0;
                                wc_ptrarr_isvalid_reg[i] <= 0;
                            end

                            else begin
                                wc_ptrarr_cnt_reg[i]     <= 1;
                                wc_ptrarr_nwrr_reg[i]    <= 1;
                                wc_ptrarr_istail_reg[i]  <= 1;
                                wc_ptrarr_isvalid_reg[i] <= 1;
                            end
                        end
                    end
                end
            end
        end
    endgenerate
    
    // wc_last_id
    always@(posedge clk) begin
        if(rst) begin
            wc_last_id <= 0;
        end
        
        else begin
            for(loop_j = 0; loop_j <MERGE_WAYS; loop_j = loop_j + 1) begin
                if(wc_input_isvalid[loop_j] ^ wc_input_isvalid[loop_j + 1]) begin
                    wc_last_id <= loop_j;
                end
            end
        end
    end

    // wc_last_cnt and wc_last_rowid
    always@(posedge clk) begin
        if(rst) begin    
            wc_last_cnt   <= {FINAL_ELEM_WIDTH{1'b1}};
            wc_last_rowid <= {ROW_WIDTH{1'b1}};
        end

        else begin
            if(wc_exist_valid) begin
                for(loop_j = 0; loop_j < MERGE_WAYS ; loop_j = loop_j + 1)begin
                    if(loop_j < MERGE_WAYS - 1) begin
                        if(wc_input_isvalid[loop_j] ^ wc_input_isvalid[loop_j + 1]) begin
                            wc_last_cnt   <= wc_last_cnt + loop_j + 1;
                            wc_last_rowid <= wc_input_row[loop_j * ROW_WIDTH +: ROW_WIDTH];
                        end
                    end

                    else begin
                        if(wc_input_isvalid[loop_j]) begin
                            wc_last_cnt   <= wc_last_cnt + loop_j + 1;
                            wc_last_rowid <= wc_input_row[loop_j * ROW_WIDTH +: ROW_WIDTH];
                        end
                    end
                end
            end
            
            else begin
                wc_last_cnt         <= wc_last_cnt;
                wc_last_rowid       <= wc_last_rowid;
            end
        end
    end

    always@(posedge clk) begin
        if(rst) begin
            wc_terminator <= 0;
        end

        else begin
            wc_terminator <= wc_terminator | wc_input_istail[0];
        end
    end

    // output data
    generate
        for(genvar i = 0; i < MERGE_WAYS; i = i + 1) begin
            always@(posedge clk) begin
                if(rst) begin
                    wc_output_ptrarr_cnt[i*ROW_WIDTH +: ROW_WIDTH]  <= 0;
                    wc_output_ptrarr_nwrr[i*ROW_WIDTH +: ROW_WIDTH] <= 0;
                    wc_output_ptrarr_istail[i]                      <= 0;
                    wc_output_ptrarr_isvalid[i]                     <= 0;
                end

                else begin
                    wc_output_ptrarr_cnt[i*ROW_WIDTH +: ROW_WIDTH]  <= wc_ptrarr_cnt_reg[i];
                    wc_output_ptrarr_nwrr[i*ROW_WIDTH +: ROW_WIDTH] <= wc_ptrarr_nwrr_reg[i];
                    wc_output_ptrarr_istail[i]                      <= wc_ptrarr_istail_reg[i];
                    wc_output_ptrarr_isvalid[i]                     <= wc_ptrarr_isvalid_reg[i];
                end
            end
        end
    endgenerate

     // wc_output_iszero
     always@(posedge clk) begin
        if(rst) begin
            wc_allrows_same <= 0;
        end

        else begin
            if(wc_input_valid_num == 0) begin
                wc_allrows_same <= 0;
            end

            else begin
                wc_allrows_same <= (wc_input_row[ROW_WIDTH-1 : 0] == wc_input_row[ROW_WIDTH*(wc_input_valid_num - 1) +: ROW_WIDTH]);
            end
        end
    end

    always@(posedge clk) begin
        if(rst) begin
            wc_output_ptrarr_iszero <= 0;
        end

        else begin
            wc_output_ptrarr_iszero <= (wc_allrows_same) && (wc_ptrarr_isvalid_reg[0]) &&
                                       (wc_ptrarr_nwrr_reg[0] == 0);
        end
    end
endmodule
