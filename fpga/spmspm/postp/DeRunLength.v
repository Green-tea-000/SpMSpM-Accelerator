module De_RunLen #(
    parameter VALUE_WIDTH = 64,
    parameter ROW_WIDTH = 32,
    parameter COL_WIDTH = 32,
    parameter MERGE_WAYS = 8,
    parameter DRLI_DEPTH = 8,
    parameter DRL_IN_FIFO_CREDIT_WIDTH = $clog2(DRLI_DEPTH + 1),
    parameter DRLO_DEPTH = 8,
    parameter DRL_OUT_FIFO_CREDIT_WIDTH = $clog2(MERGE_WAYS*DRLO_DEPTH + 1)
    )
    (
        input  wire clk,
        input  wire rst,

        input  wire                              drl_input_ren,
        input  wire [MERGE_WAYS-1 : 0]           drl_input_rvalid,
        output wire                              drl_output_wen,

        input  wire [ROW_WIDTH-1 : 0]            drl_input_cnt,
        input  wire [ROW_WIDTH-1 : 0]            drl_input_nwrr,
        input  wire                              drl_input_istail,
        input  wire                              drl_input_isvalid,

        output wire [MERGE_WAYS*ROW_WIDTH-1 : 0] drl_output_wnum,
        output wire                              drl_output_rvalid,
        
        output wire [MERGE_WAYS-1 : 0]           drl_output_empty,
        output wire [MERGE_WAYS-1 : 0]           drl_output_full,
        output reg                               drl_output_exist_tail
    );
    
    localparam DRL_IN_FIFO_MAX_CREDIT = DRLI_DEPTH;
    localparam DRL_FIFO_MAX_CREDIT    = MERGE_WAYS * DRLO_DEPTH;
    localparam ROTATE_OFFSET_WIDTH    = $clog2(MERGE_WAYS);

    integer loop_i;
    genvar gen_i;

    wire [DRL_IN_FIFO_CREDIT_WIDTH-1 : 0] drl_infifo_credit_counter;
    reg  [DRL_IN_FIFO_CREDIT_WIDTH-1 : 0] drl_infifo_credit_counter_reg;

    wire [(ROW_WIDTH+ROW_WIDTH+2)-1 : 0]  drl_fifo_out_data;
    wire                                  drl_fifo_out_rvalid;

    reg  [1:0]                            drl_empty_state_reg; // 00: not detected first valid,      01: found only first valid, 
                                                               // 10: first valid, but not drl_valid 11: else 
    wire                                  drl_ififo_empty;

    reg [ROW_WIDTH-1 : 0]                 drl_fifo_out_cnt_reg;
    reg [ROW_WIDTH-1 : 0]                 drl_fifo_out_nwrr_reg;
    reg                                   drl_fifo_out_istail_reg;
    reg                                   drl_fifo_out_isvalid_reg;

    reg [ROW_WIDTH-1 : 0]                 drl_fifo_out_shift_cnt_reg;
    reg [ROW_WIDTH-1 : 0]                 drl_fifo_out_shift_nwrr_reg;
    reg                                   drl_fifo_out_shift_istail_reg;
    reg                                   drl_fifo_out_shift_isvalid_reg;
    
    reg  [ROW_WIDTH-1 : 0]                drl_cnt_reg;  // {drl_input_cnt, drl_input_istail}
    reg  [ROW_WIDTH-1 : 0]                drl_nwrr_reg;
    reg                                   drl_cnt_istail_reg;
    reg                                   drl_cnt_isvalid_reg;
    
    wire [ROW_WIDTH-1 : 0]                drl_write_min;
    wire                                  drl_isnwrr_min;

    reg  [ROW_WIDTH : 0]                  drl_write_data_reg; // {drl_input_cnt, drl_input_istail}
    reg  [ROW_WIDTH-1 : 0]                drl_next_write_reg;
    wire [MERGE_WAYS-1 : 0]               drl_ofifo_valid_filter;

    wire [DRL_OUT_FIFO_CREDIT_WIDTH-1 : 0]         drl_ofifo_credit_counter;
    reg  [DRL_OUT_FIFO_CREDIT_WIDTH-1 : 0]         drl_ofifo_credit_counter_reg;
    reg  [ROTATE_OFFSET_WIDTH-1 : 0]               drl_rotate_reg [MERGE_WAYS-1 : 0]; 

    reg  [$clog2(MERGE_WAYS)-1 : 0]       drl_barrel_nshift_reg;
    reg  [$clog2(MERGE_WAYS)-1 : 0]       drl_barrel_inshift_reg;
    reg  [MERGE_WAYS-1 : 0]               drl_barrel_idata_reg;
    wire [MERGE_WAYS-1 : 0]               drl_barrel_odata_wire;
    reg  [ROW_WIDTH : 0]                  drl_write_indata_reg; // {drl_input_cnt, drl_input_istail}

    wire [ROW_WIDTH : 0]                  drl_ofifo_out_data[MERGE_WAYS-1 : 0];
    wire [MERGE_WAYS-1 : 0]               drl_fifo_empty;
    wire [MERGE_WAYS-1 : 0]               drl_fifo_full;
    wire [MERGE_WAYS-1 : 0]               drl_ofifo_rvalid;

    
//************************************************************************************
// DRL Input FIFO
//　credit counter
    assign drl_infifo_credit_counter = drl_infifo_credit_counter_reg 
                                        - (drl_input_rvalid != {(MERGE_WAYS){1'b0}})
                                        + (drl_fifo_out_rvalid);
    
    always@(posedge clk) begin
        if(rst) begin
            drl_infifo_credit_counter_reg <= DRL_IN_FIFO_MAX_CREDIT;
        end

        else begin
            drl_infifo_credit_counter_reg <= drl_infifo_credit_counter;
        end
    end

//　input data
    assign drl_output_wen = (drl_infifo_credit_counter > 0);
    assign drl_ififo_ren  = (drl_empty_state_reg == 2'b01) ||
                            (drl_empty_state_reg == 2'b11 && 
                             drl_isnwrr_min && (drl_fifo_out_data[2 +: ROW_WIDTH] <= MERGE_WAYS) &&
                             (drl_fifo_out_data[2 +: ROW_WIDTH] <= drl_ofifo_credit_counter_reg));

    assign drl_write_min  = ((drl_nwrr_reg <= MERGE_WAYS) && (drl_nwrr_reg <= drl_ofifo_credit_counter_reg)) ?    
                             (drl_nwrr_reg) : ((MERGE_WAYS <= drl_ofifo_credit_counter_reg) ? MERGE_WAYS : drl_ofifo_credit_counter_reg);

    SyncFIFOBRAM_2  #(.DEPTH     (DRLI_DEPTH),
                    .DATA_WIDTH(ROW_WIDTH+ROW_WIDTH+2)
                           )
     drl_input_fifo(.clk    (clk),
                    .i_rst  (rst),
                    .i_wen  (drl_input_isvalid),
                    .i_data ({drl_input_cnt, drl_input_nwrr, drl_input_istail, drl_input_isvalid}),
                    .i_ren  (drl_ififo_ren),
                    .o_data (drl_fifo_out_data),
                    .o_empty(drl_ififo_empty),
                    //.o_full (omp_output_full[gen_i]),
                    .o_rvalid(drl_fifo_out_rvalid)
                    );
    
    always@(posedge clk) begin
        if(rst) begin
            drl_empty_state_reg <= 2'b00;
        end

        else begin
            if(drl_empty_state_reg == 2'b00) begin
                drl_empty_state_reg[0] <= drl_empty_state_reg[0] || (~drl_ififo_empty);
            end

            else if(drl_empty_state_reg == 2'b01) begin
                drl_empty_state_reg   <= 2'b10;
            end

            else begin
                drl_empty_state_reg   <= 2'b11;
            end
        end
    end
    
//************************************************************************************
// 
    // drl_cnt_reg and drl_nwrr_reg
    always@(posedge clk) begin
        if(rst) begin
            drl_cnt_reg         <= {(ROW_WIDTH){1'b0}};
            drl_nwrr_reg        <= {(ROW_WIDTH){1'b0}};
            drl_cnt_istail_reg  <= 1'b0;
            drl_cnt_isvalid_reg <= 1'b0;
        end

        else begin
            if(drl_isnwrr_min) begin
                drl_cnt_reg         <= drl_fifo_out_data[ROW_WIDTH + 2 +: ROW_WIDTH];
                drl_nwrr_reg        <= drl_fifo_out_data[            2 +: ROW_WIDTH];
                drl_cnt_istail_reg  <= drl_fifo_out_data[1];
                drl_cnt_isvalid_reg <= drl_fifo_out_data[0];
            end
            
            else begin
                drl_cnt_reg         <= drl_cnt_reg;
                drl_nwrr_reg        <= drl_nwrr_reg - drl_write_min;
                drl_cnt_istail_reg  <= drl_cnt_istail_reg;
                drl_cnt_isvalid_reg <= drl_cnt_isvalid_reg;
            end
        end
    end

    assign drl_isnwrr_min = ((drl_nwrr_reg <= MERGE_WAYS) && (drl_nwrr_reg <= drl_ofifo_credit_counter_reg));
    assign drl_write_min  = ((drl_nwrr_reg <= MERGE_WAYS) && (drl_nwrr_reg <= drl_ofifo_credit_counter_reg)) ?    
                             (drl_nwrr_reg) : ((MERGE_WAYS <= drl_ofifo_credit_counter_reg) ? MERGE_WAYS : drl_ofifo_credit_counter_reg);


    // drl_write_data_reg drl_next_write_reg
    always@(posedge clk) begin
        if(rst) begin
            drl_write_data_reg <= {(ROW_WIDTH+1){1'b0}};
            drl_next_write_reg <= {(ROW_WIDTH){1'b0}};
        end

        else begin
            drl_write_data_reg <= {drl_cnt_reg, drl_cnt_istail_reg};
            drl_next_write_reg <= drl_write_min;
        end
    end

//************************************************************************************
// DRL Output FIFO 
    // credit_counter
    assign drl_ofifo_credit_counter =  drl_ofifo_credit_counter_reg 
                                    - drl_next_write_reg 
                                    + (drl_output_rvalid ? MERGE_WAYS : 0);
    always@(posedge clk) begin
        if(rst) begin
            drl_ofifo_credit_counter_reg <= DRL_FIFO_MAX_CREDIT;
        end

        else begin
            drl_ofifo_credit_counter_reg <= drl_ofifo_credit_counter;
        end
    end

    generate
        for(gen_i = 0; gen_i < MERGE_WAYS; gen_i = gen_i + 1) begin
            assign drl_ofifo_valid_filter[gen_i] = (gen_i < drl_next_write_reg);
        end 
    endgenerate

    always@(posedge clk) begin
        if(rst) begin
            drl_barrel_nshift_reg <= {($clog2(MERGE_WAYS)){1'b0}};
        end

        else begin
            drl_barrel_nshift_reg <= drl_barrel_nshift_reg + drl_next_write_reg[$clog2(MERGE_WAYS)-1 : 0];
        end
    end

    always@(posedge clk) begin
        if(rst) begin
            drl_barrel_inshift_reg <= {($clog2(MERGE_WAYS)){1'b0}};
        end

        else begin
            drl_barrel_inshift_reg <= drl_barrel_nshift_reg;
        end
    end

    generate
        for(gen_i = 0; gen_i < MERGE_WAYS; gen_i = gen_i + 1) begin
            always@(posedge clk) begin
                if(rst) begin
                    drl_barrel_idata_reg[gen_i] = 1'b0;
                end

                else begin
                    drl_barrel_idata_reg[gen_i] = drl_ofifo_valid_filter[gen_i];
                end
            end
        end
    endgenerate
    
    always@(posedge clk) begin
        if(rst) begin
            drl_write_indata_reg <= 'b0;
        end

        else begin
            drl_write_indata_reg <= drl_write_data_reg;
        end
    end
    
    Barrel_Shifter #(.DATA_WIDTH(1),
                     .MERGE_WAYS(MERGE_WAYS))
    barrel_shifter_drl( .clk(clk),
                        .rst(rst),
                        .bs_input_data(drl_barrel_idata_reg),
                        .bs_input_nshift(drl_barrel_inshift_reg),
                        .bs_output_data(drl_barrel_odata_wire));


    // fifos for drl_fifo_in_data
    generate
        for(gen_i = 0; gen_i < MERGE_WAYS; gen_i = gen_i + 1) begin
            SyncFIFOBRAM_2 #(
                    .DEPTH(DRLO_DEPTH),
                    .DATA_WIDTH(ROW_WIDTH + 1))
            drl_fifo(
                    .clk     (clk),
                    .i_rst   (rst),
                    .i_wen   (drl_barrel_odata_wire[gen_i]),
                    .i_ren   (drl_input_ren),
                    //.i_data  (drl_write_data_reg),
                    .i_data  (drl_write_indata_reg),
                    .o_data  (drl_ofifo_out_data[gen_i]),

                    .o_empty (drl_output_empty[gen_i]),
                    .o_full  (drl_output_full[gen_i]),
                    
                    .o_rvalid(drl_ofifo_rvalid[gen_i])
            );
        end
    endgenerate

    // output data
    generate
        for(gen_i = 0; gen_i < MERGE_WAYS ; gen_i = gen_i + 1) begin
            assign drl_output_wnum[ROW_WIDTH*gen_i +: ROW_WIDTH] = drl_ofifo_out_data[gen_i][ROW_WIDTH : 1];
        end
    endgenerate

    assign drl_output_rvalid = drl_ofifo_rvalid[MERGE_WAYS-1]; 
    
    // exist_tail
    always@(posedge clk) begin
        if(rst) begin
            drl_output_exist_tail <= 0;
        end

        else begin
            drl_output_exist_tail <= drl_output_exist_tail | drl_ofifo_out_data[MERGE_WAYS-1][0];
        end
    end
endmodule
