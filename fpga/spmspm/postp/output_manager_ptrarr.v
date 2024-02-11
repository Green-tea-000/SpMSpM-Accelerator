module OutputManagerPtrarr #(
                       parameter MATRIX_FORMAT    = "CSR",
                       parameter ROW_WIDTH        = 32,
                       parameter MERGE_WAYS       = 8,
                       parameter VALID_DATA_CNT_WIDTH = $clog2(MERGE_WAYS + 1),
                      
                       parameter POINTER_FIFO_DEPTH = 16,
                       parameter OMP_FIFO_CREDIT_WIDTH = $clog2(MERGE_WAYS * POINTER_FIFO_DEPTH + 1))
    (input  wire clk,
     input  wire rst,
     
     input  wire                              omp_input_ren,
     input  wire                              omp_input_wen,
     
     input  wire [VALID_DATA_CNT_WIDTH-1 : 0] omp_input_credit_in,  // from input manager
     input  wire [VALID_DATA_CNT_WIDTH-1 : 0] omp_input_valid_num, // from zero elimi 
     input  wire                              omp_input_iszero,    // isvalid, but all nwrr = 0 

     input  wire [VALID_DATA_CNT_WIDTH-1 : 0] omp_input_cacredit_in, // credit in from zero elimi
     input  wire                              omp_input_cacredit_valid,  

     input  wire [MERGE_WAYS*ROW_WIDTH-1 : 0] omp_input_nwrr,
     input  wire [MERGE_WAYS*ROW_WIDTH-1 : 0] omp_input_cnt,
     input  wire [MERGE_WAYS-1:0]             omp_input_istail,
     input  wire [MERGE_WAYS-1:0]             omp_input_isvalid,

     output wire [ROW_WIDTH-1:0]              omp_output_nwrr,
     output wire [ROW_WIDTH-1:0]              omp_output_cnt,
     output wire                              omp_output_istail,
     output wire                              omp_output_isvalid,

     output wire [MERGE_WAYS-1:0]             omp_output_empty,
     output wire [MERGE_WAYS-1:0]             omp_output_full,

     output wire [OMP_FIFO_CREDIT_WIDTH-1:0]  omp_output_credit_counter,
     output wire [MERGE_WAYS-1 : 0]           omp_output_fifo_out_valid
    );

    genvar gen_i;
    integer loop_i;
    localparam ROTATE_OFFSET_WIDTH = $clog2(MERGE_WAYS);
    localparam PTRARR_DATA_WIDTH = ROW_WIDTH + ROW_WIDTH + 2;
    
    reg  [OMP_FIFO_CREDIT_WIDTH-1 : 0]        omp_credit_out_zero_elimi_reg;
    reg  [OMP_FIFO_CREDIT_WIDTH-1 : 0]        omp_credit_out_omptr_reg;
    reg  [OMP_FIFO_CREDIT_WIDTH-1 : 0]        omp_credit_out_wc_reg;
    reg  [OMP_FIFO_CREDIT_WIDTH-1 : 0]        omp_credit_out_ca_reg;
    reg  [OMP_FIFO_CREDIT_WIDTH-1 : 0]        omp_credit_out_reg0;
    reg  [OMP_FIFO_CREDIT_WIDTH-1 : 0]        omp_credit_out_reg1;
    reg  [OMP_FIFO_CREDIT_WIDTH-1 : 0]        omp_credit_out_reg2;

    reg  [$clog2(MERGE_WAYS)-1 : 0]           omp_barrel_nshift_reg;
    reg  [$clog2(MERGE_WAYS)-1 : 0]           omp_barrel_inshift_reg;
    reg  [MERGE_WAYS*PTRARR_DATA_WIDTH-1 : 0] omp_barrel_idata_reg;
    wire [MERGE_WAYS*PTRARR_DATA_WIDTH-1 : 0] omp_barrel_odata_wire;

    reg [ROW_WIDTH-1 : 0] omp_onwrr_reg;
    reg [ROW_WIDTH-1 : 0] omp_ocnt_reg;
    reg                   omp_oistail_reg;
    reg                   omp_oisvalid_reg;

    reg  [OMP_FIFO_CREDIT_WIDTH-1 : 0] omp_credit_counter_reg;
    reg  [ROTATE_OFFSET_WIDTH-1 : 0]   omp_orotate_reg;
    reg  [ROTATE_OFFSET_WIDTH-1 : 0]   omp_norotate_reg;
    reg  [MERGE_WAYS-1 : 0]            omp_ofilter_reg; // when omp_ofilter_reg[i] = 1, ith fifo outputs next data  
    wire [ROTATE_OFFSET_WIDTH-1 : 0]   omp_orotate_next_wire;
    
    wire [ROW_WIDTH+ROW_WIDTH+1:0]     ptrarr_fifo_data  [MERGE_WAYS-1:0];
    wire [MERGE_WAYS-1:0]              ptrarr_fifo_rvalid;

    reg                                omp_exist_tail_reg;

    // credit counter
    /*
    assign omp_output_credit_counter = omp_exist_tail_reg ? (MERGE_WAYS * POINTER_FIFO_DEPTH) :
                                      (omp_credit_counter_reg 
                                     - omp_input_credit_in // input manager
                                     + omp_credit_out_zero_elimi_reg // number of eliminated elements in zero elimi 
                                     + omp_credit_out_omptr_reg // output elem   
                                     + omp_credit_out_wc_reg // write counter input (all row ids are same)
                                     + omp_credit_out_ca_reg); // when coo adder output is valid, but all 0
    */

    assign omp_output_credit_counter = omp_exist_tail_reg ? (MERGE_WAYS * POINTER_FIFO_DEPTH) :
                                      (omp_credit_counter_reg 
                                     - omp_input_credit_in // input manager
                                     + omp_credit_out_reg2); // when coo adder output is valid, but all 0

    always @(posedge clk) begin
        if(rst) begin
            omp_credit_counter_reg <= MERGE_WAYS * POINTER_FIFO_DEPTH;
        end

        else begin
            omp_credit_counter_reg <= omp_output_credit_counter;
        end
    end

    always@(posedge clk) begin
        if(rst) begin
            omp_credit_out_zero_elimi_reg <= {(OMP_FIFO_CREDIT_WIDTH){1'b0}};
            omp_credit_out_omptr_reg      <= {(OMP_FIFO_CREDIT_WIDTH){1'b0}};
            omp_credit_out_wc_reg         <= {(OMP_FIFO_CREDIT_WIDTH){1'b0}};
            omp_credit_out_ca_reg         <= {(OMP_FIFO_CREDIT_WIDTH){1'b0}};
            omp_credit_out_reg0           <= {(OMP_FIFO_CREDIT_WIDTH){1'b0}};
            omp_credit_out_reg1           <= {(OMP_FIFO_CREDIT_WIDTH){1'b0}};
            omp_credit_out_reg2           <= {(OMP_FIFO_CREDIT_WIDTH){1'b0}};
        end

        else begin
            omp_credit_out_zero_elimi_reg <= (omp_input_nwrr[ROW_WIDTH-1: 0] != 0 ? (MERGE_WAYS - omp_input_valid_num) : 0);
            omp_credit_out_omptr_reg      <= (omp_output_isvalid   ? 1'b1 : 1'b0);
            omp_credit_out_wc_reg         <= (omp_input_iszero     ? MERGE_WAYS : 0);
            omp_credit_out_ca_reg         <= (omp_input_cacredit_valid && (omp_input_cacredit_in == {(VALID_DATA_CNT_WIDTH+1){1'b0}})) ? MERGE_WAYS : 0;
            omp_credit_out_reg0           <= omp_credit_out_zero_elimi_reg + omp_credit_out_omptr_reg;
            omp_credit_out_reg1           <= omp_credit_out_wc_reg + omp_credit_out_ca_reg;
            omp_credit_out_reg2           <= omp_credit_out_reg0 + omp_credit_out_reg1;
        end
    end

    // in rotate
    always@(posedge clk) begin
        if(rst) begin
            omp_barrel_nshift_reg <= 'b0;
        end
        
        else begin
            omp_barrel_nshift_reg <= omp_barrel_nshift_reg + omp_input_valid_num;
        end
    end

    always@(posedge clk) begin
        if(rst) begin
            omp_barrel_inshift_reg <= 'b0;
        end
        
        else begin
            omp_barrel_inshift_reg <= omp_barrel_nshift_reg;
        end
    end

    generate
        for(gen_i = 0; gen_i < MERGE_WAYS; gen_i = gen_i + 1) begin
            always@(posedge clk) begin
                if(rst) begin
                    omp_barrel_idata_reg[gen_i*PTRARR_DATA_WIDTH +:PTRARR_DATA_WIDTH] <= {(PTRARR_DATA_WIDTH){1'b0}};
                end

                else begin
                    omp_barrel_idata_reg[gen_i*PTRARR_DATA_WIDTH +:PTRARR_DATA_WIDTH] <= {omp_input_nwrr [gen_i*ROW_WIDTH +: ROW_WIDTH],
                                                                                          omp_input_cnt  [gen_i*ROW_WIDTH +: ROW_WIDTH],
                                                                                          omp_input_istail[gen_i],
                                                                                          omp_input_isvalid[gen_i]};
                end
            end
        end
    endgenerate

    Barrel_Shifter #(.DATA_WIDTH(PTRARR_DATA_WIDTH),
                     .MERGE_WAYS(MERGE_WAYS))
    barrel_shifter_ptrarr(.clk(clk),
                         .rst(rst),
                         .bs_input_data(omp_barrel_idata_reg),
                         .bs_input_nshift(omp_barrel_inshift_reg),
                         .bs_output_data(omp_barrel_odata_wire));
 
    // out rotate
    assign omp_orotate_next_wire = omp_orotate_reg + 1;
    

    always @(posedge clk) begin
        if(rst) begin
            omp_norotate_reg  <= 0;
        end

        else begin
            omp_norotate_reg <= omp_orotate_reg;
        end
    end

    always @(posedge clk) begin
        if(rst) begin
            omp_orotate_reg  <= 0;
        end

        else if(~omp_output_empty[omp_orotate_reg] && omp_input_ren) begin
            omp_orotate_reg  <= omp_orotate_reg + 1;
        end
    end

    always@(posedge clk) begin
        if(rst) begin
            omp_ofilter_reg <= 1'b1;
        end

        else if(~omp_output_empty[omp_orotate_reg] && omp_input_ren) begin // rotate
            for(loop_i = 0; loop_i < MERGE_WAYS; loop_i = loop_i + 1) begin
                if(loop_i < MERGE_WAYS - 1) begin
                    omp_ofilter_reg[loop_i+1] <= omp_ofilter_reg[loop_i];
                end

                else begin
                    omp_ofilter_reg[0]        <= omp_ofilter_reg[MERGE_WAYS-1];
                end
            end
        end
    end

    // ptrarr
    generate
        for(gen_i = 0 ; gen_i < MERGE_WAYS; gen_i = gen_i + 1) begin
            wire omp_fifo_wen;
            assign omp_fifo_wen = omp_barrel_odata_wire[gen_i*PTRARR_DATA_WIDTH+1] | 
                                (omp_barrel_odata_wire [gen_i*PTRARR_DATA_WIDTH] && (omp_barrel_odata_wire[gen_i*PTRARR_DATA_WIDTH+ROW_WIDTH+2 +: ROW_WIDTH] != 0));
            
            SyncFIFOBRAM_2  #(.INIT_FILE(""),
                            .DEPTH(POINTER_FIFO_DEPTH),
                            .DATA_WIDTH(PTRARR_DATA_WIDTH),
                            .ADDR_WIDTH($clog2(POINTER_FIFO_DEPTH))
                           )
            ptrarr_fifo( .clk   (clk),
                        .i_rst  (rst),
                        .i_wen  (omp_fifo_wen),
                        .i_data (omp_barrel_odata_wire[gen_i*PTRARR_DATA_WIDTH +: PTRARR_DATA_WIDTH]),
                        .i_ren  (omp_input_ren && omp_ofilter_reg[gen_i]),
                        .o_data (ptrarr_fifo_data[gen_i]),
                        .o_empty(omp_output_empty[gen_i]),
                        .o_full (omp_output_full[gen_i]),
                        .o_rvalid(ptrarr_fifo_rvalid[gen_i])
                        );
        end
    endgenerate

    // output data
    assign omp_output_fifo_out_valid = ptrarr_fifo_rvalid;

    always@(posedge clk) begin
        if(rst) begin
            omp_onwrr_reg    <= {(ROW_WIDTH){1'b0}};
            omp_ocnt_reg     <= {(ROW_WIDTH){1'b0}};
            omp_oistail_reg  <= 1'b0;
            omp_oisvalid_reg <= 1'b0;
        end

        else begin
            omp_onwrr_reg    <= ptrarr_fifo_data[omp_norotate_reg][ROW_WIDTH + 2 +: ROW_WIDTH];
            omp_ocnt_reg     <= ptrarr_fifo_data[omp_norotate_reg][            2 +: ROW_WIDTH];
            omp_oistail_reg  <= ptrarr_fifo_data[omp_norotate_reg][1];
            omp_oisvalid_reg <= ptrarr_fifo_data[omp_norotate_reg][0];
        end
    end

    assign omp_output_nwrr    = omp_onwrr_reg;
    assign omp_output_cnt     = omp_ocnt_reg;
    assign omp_output_istail  = omp_oistail_reg;
    assign omp_output_isvalid = omp_oisvalid_reg;

    // exist tail
    always@(posedge clk) begin
        if(rst) begin
            omp_exist_tail_reg <= 0;
        end

        else begin
            omp_exist_tail_reg <= omp_exist_tail_reg | omp_input_istail[0];
        end
    end
/*
    always@(posedge clk) begin
        if(omp_output_isvalid & ~omp_input_istail) begin
            $display("%d %d %d %d", omp_output_nwrr, omp_output_cnt, omp_output_istail, omp_output_isvalid);
        end
    end
*/
endmodule
