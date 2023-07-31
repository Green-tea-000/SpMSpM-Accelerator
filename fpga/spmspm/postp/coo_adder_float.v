module Coo_Adder_Float #(
    parameter VALUE_WIDTH = 32,
    parameter ROW_WIDTH = 32,
    parameter COL_WIDTH = 32,
    parameter MERGE_WAYS = 8,
    parameter COO_DATA_WIDTH = VALUE_WIDTH + ROW_WIDTH +COL_WIDTH + 2,
    parameter PIPE_LINE_STAGES2 = 8,
    parameter CAF_FIFO_DEPTH   = 16,
    parameter VALID_DATA_CNT_WIDTH = $clog2(MERGE_WAYS + 1),
    parameter CAF_CREDIT_WIDTH = $clog2(MERGE_WAYS*CAF_FIFO_DEPTH + 1))
   (
    input wire clk,
    input wire rst,

    input  wire                                    ca_input_wen,
    input  wire                                    ca_input_ren,

    input  wire [VALID_DATA_CNT_WIDTH-1 : 0]       ca_input_credit_in,
    input  wire [VALID_DATA_CNT_WIDTH-1 : 0]       ca_input_credit_in_an,

    input  wire [MERGE_WAYS * VALUE_WIDTH - 1 : 0] ca_input_val,
    input  wire [MERGE_WAYS *   ROW_WIDTH - 1 : 0] ca_input_row,
    input  wire [MERGE_WAYS *   COL_WIDTH - 1 : 0] ca_input_col,
    input  wire [MERGE_WAYS               - 1 : 0] ca_input_istail,
    input  wire [MERGE_WAYS               - 1 : 0] ca_input_isvalid,

    output reg [MERGE_WAYS * VALUE_WIDTH - 1 : 0] ca_output_val,
    output reg [MERGE_WAYS *   ROW_WIDTH - 1 : 0] ca_output_row,
    output reg [MERGE_WAYS *   COL_WIDTH - 1 : 0] ca_output_col,
    output reg [MERGE_WAYS               - 1 : 0] ca_output_istail,
    output reg [MERGE_WAYS               - 1 : 0] ca_output_isvalid,

    output wire [MERGE_WAYS-1 : 0]                 ca_output_empty,
    output wire [MERGE_WAYS-1 : 0]                 ca_output_full,
    
    output wire [CAF_CREDIT_WIDTH-1 : 0]           ca_output_credit_counter,
    output reg  [VALID_DATA_CNT_WIDTH-1 : 0]       ca_output_valid_num,
    output reg                                     ca_output_valid_num_valid,
    output wire  [VALID_DATA_CNT_WIDTH-1 : 0]      ca_output_credit_out
    );

    integer loop_i;
    genvar gen_i;
    
    reg  [CAF_CREDIT_WIDTH-1 : 0] ca_credit_counter_reg;
    reg  [CAF_CREDIT_WIDTH-1 : 0] ca_credit_out_ofifo_reg;
    reg  [CAF_CREDIT_WIDTH-1 : 0] ca_credit_out_an_reg;
    reg  [CAF_CREDIT_WIDTH-1 : 0] ca_credit_out_reg;

    reg  [1:0]               ca_fp_state_reg;
    wire                     ca_hassameid_wire;
    wire                     ca_ififo_ren_wire;
    
    reg  [VALUE_WIDTH-1 : 0] ca_last_val_reg;
    reg  [ROW_WIDTH-1 : 0]   ca_last_row_reg;
    reg  [COL_WIDTH-1 : 0]   ca_last_col_reg;
    reg                      ca_last_istail_reg;
    reg                      ca_last_isvalid_reg;

    wire [VALUE_WIDTH-1 : 0] ca_ofifo_val_wire     [MERGE_WAYS-1 : 0];
    wire [ROW_WIDTH-1 : 0]   ca_ofifo_row_wire     [MERGE_WAYS-1 : 0];
    wire [COL_WIDTH-1 : 0]   ca_ofifo_col_wire     [MERGE_WAYS-1 : 0];
    wire                     ca_ofifo_istail_wire  [MERGE_WAYS-1 : 0];
    wire                     ca_ofifo_isvalid_wire [MERGE_WAYS-1 : 0];
    wire [MERGE_WAYS-1 : 0]  ca_ofifo_islast_wire;

    
    wire                     ca_ofp_tvalid_wire;
    wire [MERGE_WAYS-1 : 0]  ca_ofp_islast_wire;
    wire [VALUE_WIDTH-1 : 0] ca_ofp_val_wire     [MERGE_WAYS-1 : 0];
    wire [ROW_WIDTH-1 : 0]   ca_ofp_row_wire     [MERGE_WAYS-1 : 0];
    wire [COL_WIDTH-1 : 0]   ca_ofp_col_wire     [MERGE_WAYS-1 : 0];
    wire                     ca_ofp_istail_wire  [MERGE_WAYS-1 : 0];
    wire                     ca_ofp_isvalid_wire [MERGE_WAYS-1 : 0];

    reg  [VALUE_WIDTH-1 : 0] ca_output_val_reg     [MERGE_WAYS-1 : 0];
    reg  [ROW_WIDTH-1 : 0]   ca_output_row_reg     [MERGE_WAYS-1 : 0];
    reg  [COL_WIDTH-1 : 0]   ca_output_col_reg     [MERGE_WAYS-1 : 0];
    reg                      ca_output_istail_reg  [MERGE_WAYS-1 : 0];
    reg                      ca_output_isvalid_reg [MERGE_WAYS-1 : 0];
    reg  [MERGE_WAYS-1 : 0]  ca_output_islast_reg;

    reg                      ca_oreg_hasvalid;

    wire [MERGE_WAYS-1 : 0]  ca_oreg_ren_wire;

    wire                     cafp_input_tvalid;

    wire [VALUE_WIDTH-1 : 0] cafp_input_last_val;
    
    wire [MERGE_WAYS*VALUE_WIDTH-1 : 0] cafp_input_val;
    wire [MERGE_WAYS*ROW_WIDTH  -1 : 0] cafp_input_row;
    wire [MERGE_WAYS*COL_WIDTH  -1 : 0] cafp_input_col;
    wire [MERGE_WAYS            -1 : 0] cafp_input_istail;
    wire [MERGE_WAYS            -1 : 0] cafp_input_isvalid;

    wire  [MERGE_WAYS-1 : 0]            cafp_output_islast;
    wire                                cafp_output_tvalid;

    wire [MERGE_WAYS*VALUE_WIDTH-1 : 0] cafp_output_val;
    wire [MERGE_WAYS*ROW_WIDTH  -1 : 0] cafp_output_row;
    wire [MERGE_WAYS*COL_WIDTH  -1 : 0] cafp_output_col;
    wire [MERGE_WAYS            -1 : 0] cafp_output_istail;
    wire [MERGE_WAYS            -1 : 0] cafp_output_isvalid;

// credit
    assign ca_output_credit_counter = (ca_credit_counter_reg 
                                      - ca_input_credit_in 
                                      + ca_credit_out_reg);
    
    always@(posedge clk) begin
        if(rst)  begin
            ca_credit_counter_reg <= MERGE_WAYS*CAF_FIFO_DEPTH;
        end

        else  begin
            ca_credit_counter_reg <= ca_output_credit_counter;
        end
    end

    always@(posedge clk) begin
        if(rst) begin
            ca_credit_out_an_reg <= 0;
            ca_credit_out_ofifo_reg <= 0;
            ca_credit_out_reg <= 0;
        end

        else begin
            ca_credit_out_an_reg    <= ca_input_credit_in_an;
            ca_credit_out_ofifo_reg <= (ca_ofifo_isvalid_wire[0] ? MERGE_WAYS : 0);
            ca_credit_out_reg       <= ca_credit_out_an_reg + ca_credit_out_ofifo_reg;
        end
    end

    assign ca_hassameid_wire  = (ca_ofifo_isvalid_wire[0] && ca_last_isvalid_reg) && 
                                (ca_ofifo_row_wire[0] == ca_last_row_reg) && 
                                (ca_ofifo_col_wire[0] == ca_last_col_reg);

    assign ca_ififo_ren_wire  = (ca_input_ren) && (~ca_output_empty[0]) &&
                                 ((ca_fp_state_reg == 2'b00) ||
                                (ca_fp_state_reg == 2'b01 && ~ca_hassameid_wire));

// CA FIFO
    generate
        for(gen_i = 0 ; gen_i < MERGE_WAYS; gen_i = gen_i + 1) begin
            wire [COO_DATA_WIDTH-1 : 0] ca_fifo_idata_wire;
            wire [COO_DATA_WIDTH-1 : 0] ca_fifo_odata_wire;

            assign ca_fifo_idata_wire = {ca_input_val[gen_i*VALUE_WIDTH +: VALUE_WIDTH], 
                                         ca_input_row[gen_i*ROW_WIDTH   +: ROW_WIDTH], 
                                         ca_input_col[gen_i*COL_WIDTH   +: COL_WIDTH], 
                                         ca_input_istail[gen_i], 
                                         ca_input_isvalid[gen_i]};

            SyncFIFOBRAM_2  #(.DEPTH      (CAF_FIFO_DEPTH),
                            .DATA_WIDTH (COO_DATA_WIDTH))
              ca_merge_fifo(.clk     (clk),
                            .i_rst   (rst),
                            .i_wen   (ca_input_wen && ca_input_isvalid[0]),
                            .i_data  (ca_fifo_idata_wire),
                            .i_ren   (ca_ififo_ren_wire),
                            .o_data  (ca_fifo_odata_wire),
                            .o_empty (ca_output_empty[gen_i]),
                            .o_full  (ca_output_full[gen_i])
                            //.o_rvalid(ca_output_rvalid[gen_i])
                            );
            
            assign ca_ofifo_val_wire    [gen_i] = ca_fifo_odata_wire[ROW_WIDTH+COL_WIDTH+2 +: VALUE_WIDTH];
            assign ca_ofifo_row_wire    [gen_i] = ca_fifo_odata_wire[          COL_WIDTH+2 +:   ROW_WIDTH];
            assign ca_ofifo_col_wire    [gen_i] = ca_fifo_odata_wire[                    2 +:   COL_WIDTH];
            assign ca_ofifo_istail_wire [gen_i] = ca_fifo_odata_wire[1];
            assign ca_ofifo_isvalid_wire[gen_i] = ca_fifo_odata_wire[0];
        end
    endgenerate

    generate
        for(gen_i = 0; gen_i < MERGE_WAYS; gen_i = gen_i + 1) begin
            if(gen_i != MERGE_WAYS -1) begin
                assign ca_ofifo_islast_wire[gen_i] = (ca_ofifo_isvalid_wire[gen_i] ^ ca_ofifo_isvalid_wire[gen_i+1]);
            end

            else begin
                assign ca_ofifo_islast_wire[gen_i] = (ca_ofifo_isvalid_wire[gen_i]);
            end
        end
    endgenerate

// FP adder pipe
    always@(posedge clk) begin
        if(rst) begin
            ca_fp_state_reg <= 2'b00;
        end

        else begin
            if(ca_fp_state_reg == 2'b00) begin
                ca_fp_state_reg <= ((~ca_output_empty[0]) ? 2'b01 : 2'b00); // found first element 00 -> 01
            end

            else if (ca_fp_state_reg == 2'b01) begin
                ca_fp_state_reg <= (ca_hassameid_wire ? 2'b11 : 2'b01);   // fp is busy   01 -> 11
            end

            else if (ca_fp_state_reg == 2'b11) begin
                ca_fp_state_reg <= (ca_ofp_tvalid_wire ? 2'b01 : 2'b11);  // fp is not busy 11 -> 01
            end
        end
    end
    
    assign cafp_input_tvalid = ca_hassameid_wire;
    assign cafp_input_last_val = ca_last_val_reg;
    generate
        for(gen_i = 0; gen_i < MERGE_WAYS; gen_i = gen_i + 1) begin
            assign cafp_input_val[gen_i*VALUE_WIDTH +: VALUE_WIDTH] = ca_ofifo_val_wire    [gen_i];
            assign cafp_input_row[gen_i*ROW_WIDTH +: ROW_WIDTH]     = ca_ofifo_row_wire    [gen_i];
            assign cafp_input_col[gen_i*COL_WIDTH +: COL_WIDTH]     = ca_ofifo_col_wire    [gen_i];
            assign cafp_input_istail[gen_i]                         = ca_ofifo_istail_wire [gen_i];
            assign cafp_input_isvalid[gen_i]                        = ca_ofifo_isvalid_wire[gen_i];
        end        
    endgenerate
    
    Coo_Adder_Float_Pipe #(
    .VALUE_WIDTH(VALUE_WIDTH),
    .ROW_WIDTH(ROW_WIDTH),
    .COL_WIDTH(COL_WIDTH),
    .MERGE_WAYS(MERGE_WAYS),
    .PIPE_LINE_STAGES2(PIPE_LINE_STAGES2))
   coo_adder_float_pipe_isst
   (.clk(clk),
    .rst(rst),

    .cafp_input_tvalid(cafp_input_tvalid),
    .cafp_input_last_val(cafp_input_last_val),
    
    .cafp_input_val(cafp_input_val),
    .cafp_input_row(cafp_input_row),
    .cafp_input_col(cafp_input_col),
    .cafp_input_istail(cafp_input_istail),
    .cafp_input_isvalid(cafp_input_isvalid),

    .cafp_output_islast(cafp_output_islast),
    .cafp_output_tvalid(cafp_output_tvalid),

    .cafp_output_val(cafp_output_val),
    .cafp_output_row(cafp_output_row),
    .cafp_output_col(cafp_output_col),
    .cafp_output_istail(cafp_output_istail),
    .cafp_output_isvalid(cafp_output_isvalid)
    );

    assign ca_ofp_islast_wire = cafp_output_islast;
    assign ca_ofp_tvalid_wire = cafp_output_tvalid;

    generate
        for(gen_i = 0; gen_i < MERGE_WAYS; gen_i = gen_i + 1) begin
            assign ca_ofp_val_wire    [gen_i] = cafp_output_val[gen_i*VALUE_WIDTH +: VALUE_WIDTH];
            assign ca_ofp_row_wire    [gen_i] = cafp_output_row[gen_i*ROW_WIDTH +: ROW_WIDTH];
            assign ca_ofp_col_wire    [gen_i] = cafp_output_col[gen_i*COL_WIDTH +: COL_WIDTH];
            assign ca_ofp_istail_wire [gen_i] = cafp_output_istail[gen_i];
            assign ca_ofp_isvalid_wire[gen_i] = cafp_output_isvalid[gen_i];
        end        
    endgenerate

// Last Elem
    always@(posedge clk) begin
        if(rst) begin
            ca_last_val_reg     <= {(VALUE_WIDTH){1'b0}};
            ca_last_row_reg     <= {(COL_WIDTH){1'b0}};
            ca_last_col_reg     <= {(ROW_WIDTH){1'b0}};
            ca_last_istail_reg  <= 1'b0;
            ca_last_isvalid_reg <= 1'b0;
        end

        else begin
            for(loop_i = 0; loop_i < MERGE_WAYS; loop_i = loop_i + 1)  begin
                if(ca_ofifo_islast_wire[loop_i] && ~ca_hassameid_wire) begin
                    ca_last_val_reg     <= ca_ofifo_val_wire    [loop_i];
                    ca_last_row_reg     <= ca_ofifo_row_wire    [loop_i];
                    ca_last_col_reg     <= ca_ofifo_col_wire    [loop_i];
                    ca_last_istail_reg  <= ca_ofifo_istail_wire [loop_i];
                    ca_last_isvalid_reg <= ca_ofifo_isvalid_wire[loop_i];
                end
            end

            for(loop_i = 0; loop_i < MERGE_WAYS; loop_i = loop_i + 1)  begin
                if(ca_ofp_islast_wire[loop_i] && ca_ofp_tvalid_wire) begin
                    ca_last_val_reg     <= ca_ofp_val_wire    [loop_i];
                    ca_last_row_reg     <= ca_ofp_row_wire    [loop_i];
                    ca_last_col_reg     <= ca_ofp_col_wire    [loop_i];
                    ca_last_istail_reg  <= ca_ofp_istail_wire [loop_i];
                    ca_last_isvalid_reg <= ca_ofp_isvalid_wire[loop_i];
                end
            end
        end
    end

// Output Reg
    always@(posedge clk) begin
        for(loop_i = 0; loop_i < MERGE_WAYS; loop_i = loop_i + 1) begin
            if(rst) begin
                ca_output_val_reg     [loop_i] <= {(VALUE_WIDTH){1'b0}};
                ca_output_row_reg     [loop_i] <= {(ROW_WIDTH){1'b0}};
                ca_output_col_reg     [loop_i] <= {(COL_WIDTH){1'b0}};
                ca_output_istail_reg  [loop_i] <= 1'b0;
                ca_output_isvalid_reg [loop_i] <= 1'b0;
            end

            else begin
                ca_output_val_reg     [loop_i] <= ((ca_ofp_tvalid_wire) ? ca_ofp_val_wire[loop_i] : 
                                                   ((ca_ofifo_isvalid_wire[0]) ? ca_ofifo_val_wire[loop_i] : ca_output_val_reg[loop_i]));

                ca_output_row_reg     [loop_i] <= ((ca_ofp_tvalid_wire) ? ca_ofp_row_wire[loop_i]     :
                                                  ((ca_ofifo_isvalid_wire[0]) ? ca_ofifo_row_wire[loop_i] : ca_output_row_reg[loop_i]));

                ca_output_col_reg     [loop_i] <= ((ca_ofp_tvalid_wire) ? ca_ofp_col_wire[loop_i]     :
                                                  ((ca_ofifo_isvalid_wire[0])  ? ca_ofifo_col_wire[loop_i] : ca_output_col_reg[loop_i]));

                ca_output_istail_reg  [loop_i] <= ((ca_ofp_tvalid_wire) ? ca_ofp_istail_wire[loop_i]  :
                                                  ((ca_ofifo_isvalid_wire[0])  ? ca_ofifo_istail_wire[loop_i] : ca_output_istail_reg[loop_i]));

                ca_output_isvalid_reg [loop_i] <= ((ca_ofp_tvalid_wire) ? ca_ofp_isvalid_wire[loop_i] :
                                                  ((ca_ofifo_isvalid_wire[0]) ? ca_ofifo_isvalid_wire[loop_i] : ca_output_isvalid_reg[loop_i]));
            end
        end
    end

    always@(posedge clk) begin
        if(rst) begin
            ca_output_islast_reg <= 1'b0;
        end

        else begin
            ca_output_islast_reg <= ((ca_ofp_tvalid_wire) ? ca_ofp_islast_wire : (ca_ofifo_isvalid_wire[0] ? ca_ofifo_islast_wire : ca_output_islast_reg)); 
        end
    end

// Module Output    
    generate
        for(gen_i = 0; gen_i < MERGE_WAYS; gen_i = gen_i + 1) begin
            assign ca_oreg_ren_wire[gen_i] = (ca_ofifo_isvalid_wire[0]) && ((~ca_output_islast_reg[gen_i]) || (~ca_hassameid_wire)) && (ca_output_isvalid_reg[gen_i]);  
        end
    endgenerate

    always@(posedge clk) begin
        for(loop_i = 0; loop_i < MERGE_WAYS; loop_i = loop_i + 1) begin
            if(rst) begin
                ca_output_val    [loop_i*VALUE_WIDTH +: VALUE_WIDTH] <= {(VALUE_WIDTH){1'b0}};
                ca_output_row    [loop_i*ROW_WIDTH   +: ROW_WIDTH]   <= {(ROW_WIDTH){1'b0}};
                ca_output_col    [loop_i*COL_WIDTH   +: COL_WIDTH]   <= {(COL_WIDTH){1'b0}};
                ca_output_istail [loop_i] <= 1'b0;
                ca_output_isvalid[loop_i] <= 1'b0;
            end

            else begin
                ca_output_val    [loop_i*VALUE_WIDTH +: VALUE_WIDTH] <= (ca_oreg_ren_wire[loop_i] || ca_output_istail[loop_i] ? ca_output_val_reg[loop_i] : {(VALUE_WIDTH){1'b0}});
                ca_output_row    [loop_i*ROW_WIDTH   +: ROW_WIDTH]   <= (ca_oreg_ren_wire[loop_i] || ca_output_istail[loop_i] ? ca_output_row_reg[loop_i] : {(ROW_WIDTH){1'b0}});
                ca_output_col    [loop_i*COL_WIDTH   +: COL_WIDTH]   <= (ca_oreg_ren_wire[loop_i] || ca_output_istail[loop_i] ? ca_output_col_reg[loop_i] : {(COL_WIDTH){1'b0}});
                ca_output_istail [loop_i] <= (ca_oreg_ren_wire[loop_i] || ca_output_istail[loop_i] ? ca_output_istail_reg[loop_i]  : 1'b0);
                ca_output_isvalid[loop_i] <= (ca_oreg_ren_wire[loop_i] || ca_output_istail[loop_i] ? ca_output_isvalid_reg[loop_i] : 1'b0);
            end
        end
    end


    always@(posedge clk) begin
        if(rst) begin
            ca_output_valid_num_valid <= 0;
        end

        else begin
            ca_output_valid_num_valid <= (ca_oreg_ren_wire[0] || (ca_output_islast_reg[0] && ca_hassameid_wire));
        end
    end
    
    always@(posedge clk) begin    
        if(rst) begin
            ca_output_valid_num <= 0;
        end

        else begin
            ca_output_valid_num <= 0;
            for(loop_i = 0; loop_i < MERGE_WAYS; loop_i = loop_i + 1) begin
                if(loop_i != MERGE_WAYS - 1) begin
                    if(ca_oreg_ren_wire[loop_i] ^ ca_oreg_ren_wire[loop_i+1] ) begin
                        ca_output_valid_num <= loop_i + 1;
                    end
                end

                else begin
                    if(ca_oreg_ren_wire[loop_i]) begin
                        ca_output_valid_num <= loop_i + 1;
                    end
                end
            end
        end
    end

    assign ca_output_credit_out = ((ca_ofifo_isvalid_wire[0]) ? MERGE_WAYS : 0);
endmodule
