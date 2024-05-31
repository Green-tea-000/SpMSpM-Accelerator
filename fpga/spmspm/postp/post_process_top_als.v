module PostProcess
  #(
    parameter VALUE_WIDTH               = 32,
    parameter ROW_WIDTH                 = 32,
    parameter COL_WIDTH                 = 32,
    parameter ISTAIL_WIDTH              = 8,
    parameter ISVALID_WIDTH             = 8,
    parameter STDATA_WIDTH              = VALUE_WIDTH+ROW_WIDTH+COL_WIDTH+ISTAIL_WIDTH+ISVALID_WIDTH,

    parameter MERGE_WAYS                = 8,
    parameter FINAL_ELEM_WIDTH          = 32,
    parameter VALID_DATA_CNT_WIDTH      = $clog2(MERGE_WAYS+1),

    parameter COO_FIFO_DEPTH            = 4,
    parameter COO_DATA_WIDTH            = VALUE_WIDTH+ROW_WIDTH+COL_WIDTH+2,
    parameter COO_FIFO_CREDIT_WIDTH     = $clog2(MERGE_WAYS*COO_FIFO_DEPTH + 1),

    parameter SIPF_FIFO_DEPTH           = 64,

    parameter VALUE_INDEX_FIFO_DEPTH    = 16,
    parameter OMI_FIFO_CREDIT_WIDTH     = $clog2(MERGE_WAYS*VALUE_INDEX_FIFO_DEPTH + 1),

    parameter POINTER_FIFO_DEPTH        = 16,
    parameter OMP_FIFO_CREDIT_WIDTH     = $clog2(MERGE_WAYS*POINTER_FIFO_DEPTH + 1),

    parameter DRLI_DEPTH                = 8,
    parameter DRL_IN_FIFO_CREDIT_WIDTH  = $clog2(DRLI_DEPTH + 1),
    parameter DRLO_DEPTH                = 8,
    parameter DRL_OUT_FIFO_CREDIT_WIDTH = $clog2(MERGE_WAYS*DRLO_DEPTH + 1))
    (
     input  wire                                            clk,
     input  wire                                            rst,

     output wire                                            output_impm_rvalid,
     output reg                                             output_spmm_finish,

     // from axi lite
     input  wire [ROW_WIDTH-1 : 0]                          input_max_row_id,
     output wire [32-1 : 0]                                 output_detect_tail,

     // from axi stream
     input  wire                                            input_slave_tvalid,
     output wire                                            output_slave_tready,
     input  wire [STDATA_WIDTH*MERGE_WAYS-1 : 0]            input_slave_tdata,

     output wire                                            output_master_ptrarr_tvalid,
     input  wire                                            input_master_ptrarr_tready,
     output wire [MERGE_WAYS*(FINAL_ELEM_WIDTH)-1 : 0]      output_master_ptrarr,

     output wire                                            output_master_idval_tvalid,
     input  wire                                            input_master_idval_tready,
     output wire [MERGE_WAYS*(COL_WIDTH+VALUE_WIDTH)-1 : 0] output_master_idval);


    localparam SIPF_FIFO_DATA_WIDTH1 = VALUE_WIDTH + ROW_WIDTH + COL_WIDTH + 2;
    localparam SIPF_FIFO_DATA_WIDTH2 = VALID_DATA_CNT_WIDTH;
    localparam SIPF_CREDIT_WIDTH = $clog2(SIPF_FIFO_DEPTH + 1);

    localparam TAIL_COUNT = 3;

    integer loop_i;


    wire                                   input_manager_pm_ren;
    wire                                   input_manager_pm_wen;
    reg  [MERGE_WAYS*COO_DATA_WIDTH-1 : 0] input_manager_pm_input_data_reg;
    wire                                   input_manager_pm_output_empty;
    wire                                   input_manager_pm_output_full;
    wire [VALID_DATA_CNT_WIDTH-1 : 0]      input_manager_pm_output_credit_out;
    wire                                   input_manager_pm_output_rvalid;

    wire [VALUE_WIDTH*MERGE_WAYS-1 : 0] an_input_val;
    wire [ROW_WIDTH*MERGE_WAYS-1 : 0]   an_input_row;
    wire [COL_WIDTH*MERGE_WAYS-1 : 0]   an_input_col;
    wire [MERGE_WAYS-1 : 0]             an_input_istail;
    wire [MERGE_WAYS-1 : 0]             an_input_isvalid;
    wire                                an_input_ready;

    wire [VALUE_WIDTH*MERGE_WAYS-1 : 0] an_output_val;
    wire [ROW_WIDTH*MERGE_WAYS-1 : 0]   an_output_row;
    wire [COL_WIDTH*MERGE_WAYS-1 : 0]   an_output_col;
    wire [MERGE_WAYS-1 : 0]             an_output_istail;
    wire [MERGE_WAYS-1 : 0]             an_output_isvalid;
    wire [VALID_DATA_CNT_WIDTH-1 : 0]   an_output_credit_out;

    wire [VALUE_WIDTH*MERGE_WAYS-1 : 0] zero_elimi_output_val;
    wire [ROW_WIDTH*MERGE_WAYS-1 : 0]   zero_elimi_output_row;
    wire [COL_WIDTH*MERGE_WAYS-1 : 0]   zero_elimi_output_col;
    wire [MERGE_WAYS-1 : 0]             zero_elimi_output_istail;
    wire [MERGE_WAYS-1 : 0]             zero_elimi_output_isvalid;
    wire [VALID_DATA_CNT_WIDTH-1 : 0]   zero_elimi_output_valid_count;

    wire                                sipf_input_ren;
    wire                                sipf_input_wen;
    wire [MERGE_WAYS*VALUE_WIDTH-1 : 0] sipf_output_val;
    wire [MERGE_WAYS*ROW_WIDTH-1 : 0]   sipf_output_row;
    wire [MERGE_WAYS*COL_WIDTH-1 : 0]   sipf_output_col;
    wire [MERGE_WAYS-1 : 0]             sipf_output_istail;
    wire [MERGE_WAYS-1 : 0]             sipf_output_isvalid;
    wire [VALID_DATA_CNT_WIDTH-1 : 0]   sipf_output_valid_data_cnt;
    wire                                sipf_output_empty;
    wire                                sipf_output_full;
    wire [SIPF_CREDIT_WIDTH-1 : 0]      sipf_output_credit_counter;
    wire [VALID_DATA_CNT_WIDTH-1 : 0]   sipf_output_credit_out;
    
    wire [MERGE_WAYS*(COL_WIDTH+VALUE_WIDTH)-1 : 0] fifo_output_idval;
    wire [MERGE_WAYS-1 : 0]                         fifo_output_idval_empty;
    wire [MERGE_WAYS-1 : 0]                         fifo_output_idval_full;
    wire                                            fifo_output_idval_exist_tail;
    wire                                            fifo_output_idval_rvalid;
    wire [OMI_FIFO_CREDIT_WIDTH-1 : 0]              omi_output_credit_counter;

    wire [MERGE_WAYS*FINAL_ELEM_WIDTH-1 : 0] write_counter_output_ptrarr_cnt;
    wire [MERGE_WAYS*ROW_WIDTH-1 : 0]        write_counter_output_ptrarr_nwrr;
    wire [MERGE_WAYS-1 : 0]                  write_counter_output_ptrarr_istail;
    wire [MERGE_WAYS-1 : 0]                  write_counter_output_ptrarr_isvalid;
    wire                                     write_counter_output_ptrarr_iszero;

    wire [ROW_WIDTH*MERGE_WAYS-1 : 0]             zero_elimi_ptrarr_output_nwrr;
    wire [ROW_WIDTH*MERGE_WAYS-1 : 0]             zero_elimi_ptrarr_output_cnt;
    wire [(ROW_WIDTH+ROW_WIDTH)*MERGE_WAYS-1 : 0] zero_elimi_ptrarr;
    wire [MERGE_WAYS-1 : 0]                       zero_elimi_ptrarr_output_istail;
    wire [MERGE_WAYS-1 : 0]                       zero_elimi_ptrarr_output_isvalid;
    wire [VALID_DATA_CNT_WIDTH-1 : 0]             zero_elimi_ptrarr_output_valid_count;

    wire [ROW_WIDTH-1 : 0]             omp_output_nwrr;
    wire [ROW_WIDTH-1 : 0]             omp_output_cnt;
    wire                               omp_output_istail;
    wire                               omp_output_isvalid;
    wire [MERGE_WAYS-1 : 0]            omp_output_empty;
    wire [MERGE_WAYS-1 : 0]            omp_output_full;
    wire [OMP_FIFO_CREDIT_WIDTH-1 : 0] omp_output_credit_counter;
    wire [MERGE_WAYS-1 : 0]            omp_output_fifo_out_valid;

    wire [MERGE_WAYS*(ROW_WIDTH+ROW_WIDTH)-1 : 0] fifo_output_ptrarr;
    wire [MERGE_WAYS-1 : 0]                       fifo_output_ptrarr_empty;
    wire [MERGE_WAYS-1 : 0]                       fifo_output_ptrarr_full;
    wire                                          fifo_output_ptrarr_rvalid;

    wire                              drl_input_ren;
    wire                              drl_output_wen;
    wire [MERGE_WAYS*ROW_WIDTH-1 : 0] drl_output_wnum;
    wire [MERGE_WAYS-1 : 0]           drl_output_empty;
    wire [MERGE_WAYS-1 : 0]           drl_output_full;
    wire                              drl_output_rvalid;
    wire                              drl_output_exist_tail;

    reg  [MERGE_WAYS*(COL_WIDTH+VALUE_WIDTH)-1 : 0] output_idval_reg;
    reg                                             output_idval_tvalid_reg;
    wire                                            output_idval_oreg_ren_wire;
    wire                                            output_idval_ofifo_ren_wire;


    reg  [MERGE_WAYS*ROW_WIDTH-1 : 0] output_ptrarr_reg;
    reg                               output_ptrarr_tvalid_reg;
    wire                              output_ptrarr_oreg_ren_wire;
    wire                              output_ptrarr_ofifo_ren_wire;

    reg  [3:0] fifo_idval_tail_existed_reg;
    reg  [3:0] fifo_ptrarr_tail_existed_reg;

    wire omi_input_wen;
    wire omi_input_ren;

    wire omp_input_wen;
    wire omp_input_ren;


    // **********************************************

    generate
        for(genvar i = 0; i < MERGE_WAYS; i = i + 1) begin
            always @(posedge clk) begin
                input_manager_pm_input_data_reg[i*COO_DATA_WIDTH +: COO_DATA_WIDTH]
              <= {input_slave_tdata[COO_DATA_WIDTH*i +: VALUE_WIDTH],
                  input_slave_tdata[COO_DATA_WIDTH*i+VALUE_WIDTH+ COL_WIDTH +: ROW_WIDTH],
                  input_slave_tdata[COO_DATA_WIDTH*i+VALUE_WIDTH +: COL_WIDTH],
                  input_slave_tdata[COO_DATA_WIDTH*i+VALUE_WIDTH+ROW_WIDTH+COL_WIDTH],
                  input_slave_tdata[COO_DATA_WIDTH*i+VALUE_WIDTH+ROW_WIDTH+COL_WIDTH+1]};
            end
        end
    endgenerate

    assign input_manager_pm_wen = (input_manager_pm_input_data_reg[0]);
    assign input_manager_pm_ren = !input_manager_pm_output_empty &&
                                  an_input_ready &&
                                  (sipf_output_credit_counter >= 1);
    assign output_impm_rvalid = input_manager_pm_output_rvalid;
    
    InputManagerPostMerge #(
                            .MATRIX_FORMAT("CSR"),
                            .VALUE_WIDTH(VALUE_WIDTH),
                            .ROW_WIDTH(ROW_WIDTH),
                            .COL_WIDTH(COL_WIDTH),
                            .MERGE_WAYS(MERGE_WAYS),
                            .VALID_DATA_CNT_WIDTH(VALID_DATA_CNT_WIDTH),
                            .COO_FIFO_DEPTH(COO_FIFO_DEPTH),
                            .COO_DATA_WIDTH(COO_DATA_WIDTH),
                            .COO_FIFO_CREDIT_WIDTH(COO_FIFO_CREDIT_WIDTH))
    IMPM(
         .clk(clk),
         .rst(rst),

         .impm_input_ren(input_manager_pm_ren),
         .impm_input_wen(input_manager_pm_wen),

         .impm_input_coo_data(input_manager_pm_input_data_reg), 

         .impm_output_value(an_input_val),
         .impm_output_row(an_input_row),
         .impm_output_col(an_input_col),
         .impm_output_istail(an_input_istail),
         .impm_output_isvalid(an_input_isvalid),

         .impm_output_empty(input_manager_pm_output_empty),
         .impm_output_full(input_manager_pm_output_full),

         .impm_output_credit_out(input_manager_pm_output_credit_out),
         .impm_output_rvalid(input_manager_pm_output_rvalid));


    // **********************************************

    AdderNetworkFloat #(
                        .VALUE_WIDTH(VALUE_WIDTH),
                        .ROW_WIDTH(ROW_WIDTH),
                        .COL_WIDTH(COL_WIDTH),
                        .MERGE_WAYS(MERGE_WAYS),
                        .VALID_DATA_CNT_WIDTH(VALID_DATA_CNT_WIDTH))
    AN (
        .clk(clk),
        .rst(rst),

        .ad_input_val(an_input_val),
        .ad_input_row(an_input_row),
        .ad_input_col(an_input_col),
        .ad_input_istail(an_input_istail),
        .ad_input_isvalid(an_input_isvalid),
        .ad_input_ready(an_input_ready),

        .ad_output_val(an_output_val),
        .ad_output_row(an_output_row),
        .ad_output_col(an_output_col),
        .ad_output_istail(an_output_istail),
        .ad_output_isvalid(an_output_isvalid),
        .ad_output_credit_out(an_output_credit_out));


    // **********************************************

    Zero_Eliminator #(
                      .VALUE_WIDTH(VALUE_WIDTH),
                      .ROW_WIDTH(ROW_WIDTH),
                      .COL_WIDTH(COL_WIDTH),
                      .MERGE_WAYS(MERGE_WAYS),
                      .VALID_DATA_CNT_WIDTH(VALID_DATA_CNT_WIDTH))
    zero_elim (
               .clk(clk),
               .rst(rst),
               .ze_input_val(an_output_val),
               .ze_input_row(an_output_row),
               .ze_input_col(an_output_col),
               .ze_input_istail(an_output_istail),
               .ze_input_isvalid(an_output_isvalid),
               .ze_output_val(zero_elimi_output_val),
               .ze_output_row(zero_elimi_output_row),
               .ze_output_col(zero_elimi_output_col),
               .ze_output_istail(zero_elimi_output_istail),
               .ze_output_isvalid(zero_elimi_output_isvalid),
               .ze_output_valid_count(zero_elimi_output_valid_count));


    // **********************************************
   
    assign sipf_input_ren = ((!sipf_output_empty) &&
                             (omi_output_credit_counter >= MERGE_WAYS) &&
                             (omp_output_credit_counter >= MERGE_WAYS));

    // if the top element is a tail or non-zero element, allow to input
    assign sipf_input_wen = (zero_elimi_output_istail[0]) || 
                            (zero_elimi_output_isvalid[0] &&
                             zero_elimi_output_val[VALUE_WIDTH-1:0] != {(VALUE_WIDTH){1'b0}});

    SPLITTER_IDVAL_PTRARR_FIFO #(
                                 .VALUE_WIDTH(VALUE_WIDTH),
                                 .ROW_WIDTH(ROW_WIDTH),
                                 .COL_WIDTH(COL_WIDTH),
                                 .MERGE_WAYS(MERGE_WAYS),
                                 .VALID_DATA_CNT_WIDTH(VALID_DATA_CNT_WIDTH),
                                 .SIPF_FIFO_DEPTH(SIPF_FIFO_DEPTH),
                                 // payload
                                 .SIPF_FIFO_DATA_WIDTH1(SIPF_FIFO_DATA_WIDTH1),
                                 // zero elimi valid data cnt
                                 .SIPF_FIFO_DATA_WIDTH2(SIPF_FIFO_DATA_WIDTH2),
                                 // conrtol credit coutner using valid data cnt fifo
                                 .SIPF_CREDIT_WIDTH(SIPF_CREDIT_WIDTH))
    sipf (
          .clk(clk),
          .rst(rst),

          .sipf_input_ren(sipf_input_ren),
          .sipf_input_wen(sipf_input_wen),

          .sipf_input_credit_in(input_manager_pm_output_credit_out), // from input manager
        
          .sipf_input_val(zero_elimi_output_val),
          .sipf_input_row(zero_elimi_output_row),
          .sipf_input_col(zero_elimi_output_col),
          .sipf_input_istail(zero_elimi_output_istail),
          .sipf_input_isvalid(zero_elimi_output_isvalid),
          .sipf_input_valid_data_cnt(zero_elimi_output_valid_count),

          .sipf_output_val(sipf_output_val),
          .sipf_output_row(sipf_output_row),
          .sipf_output_col(sipf_output_col),
          .sipf_output_istail(sipf_output_istail),
          .sipf_output_isvalid(sipf_output_isvalid),
          .sipf_output_valid_data_cnt(sipf_output_valid_data_cnt),

          // control valid data cnt fifo (FIFO2)
          .sipf_output_empty(sipf_output_empty),
          .sipf_output_full(sipf_output_full),

          .sipf_output_credit_counter(sipf_output_credit_counter),
          .sipf_output_credit_out(sipf_output_credit_out));


    // **********************************************

    assign omi_input_wen = sipf_output_isvalid[0];
    assign omi_input_ren = (~fifo_output_idval_empty[MERGE_WAYS-1]) && 
                           ((~output_idval_tvalid_reg && ~fifo_output_idval_rvalid) ||
                            ((output_idval_tvalid_reg && output_idval_oreg_ren_wire)) ||
                            (output_idval_ofifo_ren_wire));
    
    OutputManagerIdval #(
                         .MATRIX_FORMAT("CSR"),
                         .VALUE_WIDTH(VALUE_WIDTH),
                         .ROW_WIDTH(ROW_WIDTH),
                         .COL_WIDTH(COL_WIDTH),
                         .MERGE_WAYS(MERGE_WAYS),
                         .VALID_DATA_CNT_WIDTH(VALID_DATA_CNT_WIDTH),
                         .VALUE_INDEX_FIFO_DEPTH(VALUE_INDEX_FIFO_DEPTH),
                         .IDVAL_WIDTH(VALUE_WIDTH + COL_WIDTH + 1),
                         .OMI_FIFO_CREDIT_WIDTH(OMI_FIFO_CREDIT_WIDTH))
    omid (
          .clk(clk),
          .rst(rst),

          .omi_input_ren(omi_input_ren),
          .omi_input_wen(omi_input_wen),

          .omi_input_credit_in(sipf_output_credit_out),
          // # of valid data after zero eliminator
          .omi_input_valid_num(sipf_output_valid_data_cnt),

          .omi_input_val(sipf_output_val),
          .omi_input_id(sipf_output_col),
          .omi_input_istail(sipf_output_istail),
          .omi_input_isvalid(sipf_output_isvalid),

          .omi_output_data(fifo_output_idval),
          .omi_output_empty(fifo_output_idval_empty),
          .omi_output_full(fifo_output_idval_full),

          .omi_output_exist_tail(fifo_output_idval_exist_tail),
          .omi_output_rvalid(fifo_output_idval_rvalid),
          .omi_output_credit_counter(omi_output_credit_counter));


    // **********************************************

    Write_Counter #(
                    .VALUE_WIDTH(VALUE_WIDTH),
                    .ROW_WIDTH(ROW_WIDTH),
                    .COL_WIDTH(COL_WIDTH),
                    .MERGE_WAYS(MERGE_WAYS),
                    .VALID_DATA_CNT_WIDTH(VALID_DATA_CNT_WIDTH),
                    .FINAL_ELEM_WIDTH(FINAL_ELEM_WIDTH))
    write_c (
             .clk(clk),
             .rst(rst),

             .wc_max_row_id(input_max_row_id),

             .wc_input_row(sipf_output_row),
             .wc_input_istail(sipf_output_istail),
             .wc_input_isvalid(sipf_output_isvalid),
             .wc_input_valid_num(sipf_output_valid_data_cnt),
             .wc_input_valid_num_valid(sipf_output_isvalid[0]),

             .wc_output_ptrarr_cnt(write_counter_output_ptrarr_cnt),
             .wc_output_ptrarr_nwrr(write_counter_output_ptrarr_nwrr),
             .wc_output_ptrarr_istail(write_counter_output_ptrarr_istail),
             .wc_output_ptrarr_isvalid(write_counter_output_ptrarr_isvalid),
             .wc_output_ptrarr_iszero(write_counter_output_ptrarr_iszero));


    // **********************************************

    Zero_Eliminator #(
                      .VALUE_WIDTH(ROW_WIDTH),
                      .ROW_WIDTH(ROW_WIDTH),
                      .COL_WIDTH(ROW_WIDTH),
                      .MERGE_WAYS(MERGE_WAYS),
                      .VALID_DATA_CNT_WIDTH(VALID_DATA_CNT_WIDTH))
    zero_elim_for_ptrarr (
                          .clk(clk),
                          .rst(rst),
                          .ze_input_val(write_counter_output_ptrarr_nwrr),
                          .ze_input_row(write_counter_output_ptrarr_nwrr),
                          .ze_input_col(write_counter_output_ptrarr_cnt),
                          .ze_input_istail(write_counter_output_ptrarr_istail),
                          .ze_input_isvalid(write_counter_output_ptrarr_isvalid),
                          .ze_output_val(),
                          .ze_output_row(zero_elimi_ptrarr_output_nwrr),
                          .ze_output_col(zero_elimi_ptrarr_output_cnt),
                          .ze_output_istail(zero_elimi_ptrarr_output_istail),
                          .ze_output_isvalid(zero_elimi_ptrarr_output_isvalid),
                          .ze_output_valid_count(zero_elimi_ptrarr_output_valid_count));


    // **********************************************

    assign omp_input_wen = zero_elimi_ptrarr_output_isvalid[0];
    assign omp_input_ren = drl_output_wen;

    OutputManagerPtrarr #(
                          .MATRIX_FORMAT("CSR"),
                          .ROW_WIDTH(ROW_WIDTH),
                          .MERGE_WAYS(MERGE_WAYS),
                          .VALID_DATA_CNT_WIDTH(VALID_DATA_CNT_WIDTH),
                          .POINTER_FIFO_DEPTH(POINTER_FIFO_DEPTH),
                          .OMP_FIFO_CREDIT_WIDTH(OMP_FIFO_CREDIT_WIDTH))
    ompt (
          .clk(clk),
          .rst(rst),

          .omp_input_ren(omp_input_ren),
          .omp_input_wen(omp_input_wen),
          .omp_input_credit_in(sipf_output_credit_out),
          .omp_input_valid_num(zero_elimi_ptrarr_output_valid_count),

          // all elements are valid, but have value = 0
          .omp_input_iszero(write_counter_output_ptrarr_iszero),

          .omp_input_nwrr(zero_elimi_ptrarr_output_nwrr),
          .omp_input_cnt(zero_elimi_ptrarr_output_cnt),
          .omp_input_istail(zero_elimi_ptrarr_output_istail),
          .omp_input_isvalid(zero_elimi_ptrarr_output_isvalid),

          .omp_output_nwrr(omp_output_nwrr),
          .omp_output_cnt(omp_output_cnt),
          .omp_output_istail(omp_output_istail),
          .omp_output_isvalid(omp_output_isvalid),

          .omp_output_empty(omp_output_empty),
          .omp_output_full(omp_output_full),

          .omp_output_credit_counter(omp_output_credit_counter),
          .omp_output_fifo_out_valid(omp_output_fifo_out_valid));


    // **********************************************

    assign drl_input_ren = (~drl_output_empty[MERGE_WAYS-1]) && 
                           ((~output_ptrarr_tvalid_reg && ~drl_output_rvalid) ||
                            ((output_ptrarr_tvalid_reg && output_ptrarr_oreg_ren_wire)) ||
                            (output_ptrarr_ofifo_ren_wire));

    De_RunLen #(
                .VALUE_WIDTH(VALUE_WIDTH),
                .ROW_WIDTH(ROW_WIDTH),
                .COL_WIDTH(COL_WIDTH),
                .MERGE_WAYS(MERGE_WAYS),
                .DRLI_DEPTH(DRLI_DEPTH),
                .DRL_IN_FIFO_CREDIT_WIDTH(DRL_IN_FIFO_CREDIT_WIDTH),
                .DRLO_DEPTH(DRLO_DEPTH),
                .DRL_OUT_FIFO_CREDIT_WIDTH(DRL_OUT_FIFO_CREDIT_WIDTH))
    drl (
         .clk(clk),
         .rst(rst),

         .drl_input_ren(drl_input_ren),
         .drl_input_rvalid(omp_output_fifo_out_valid),
         .drl_output_wen(drl_output_wen),

         .drl_input_cnt(omp_output_cnt),
         .drl_input_nwrr(omp_output_nwrr),
         .drl_input_istail(omp_output_istail),
         .drl_input_isvalid(omp_output_isvalid),

         .drl_output_wnum(drl_output_wnum),
         .drl_output_rvalid(drl_output_rvalid),

         .drl_output_empty(drl_output_empty),
         .drl_output_full(drl_output_full),
         .drl_output_exist_tail(drl_output_exist_tail));


    // **********************************************

    // exist_tail_reg
    always @(posedge clk) begin
        if (rst) begin
            fifo_idval_tail_existed_reg <= 0;
        end else if (fifo_idval_tail_existed_reg <= TAIL_COUNT) begin
            fifo_idval_tail_existed_reg <= (fifo_idval_tail_existed_reg) + (fifo_output_idval_exist_tail);
        end
    end

    always @(posedge clk) begin
        if (rst) begin
            fifo_ptrarr_tail_existed_reg <= 0;
        end else if (fifo_ptrarr_tail_existed_reg <= TAIL_COUNT) begin
            fifo_ptrarr_tail_existed_reg <= (fifo_ptrarr_tail_existed_reg) + (drl_output_exist_tail);
        end
    end

    always@(posedge clk) begin
        if(rst) begin
            output_spmm_finish <= 0;
        end else begin
            output_spmm_finish <= (fifo_ptrarr_tail_existed_reg >= TAIL_COUNT) &
                                  (fifo_idval_tail_existed_reg >= 1);
        end
    end


    // output
    assign output_detect_tail = output_spmm_finish;


    // currently not used in merge tree (instead, a credit-based mechanism is used)
    assign output_slave_tready = !input_manager_pm_output_full;


    // idval
    assign output_idval_oreg_ren_wire = (input_master_idval_tready && output_idval_tvalid_reg);
    assign output_idval_ofifo_ren_wire = (input_master_idval_tready && fifo_output_idval_rvalid);


    always @(posedge clk) begin
        if (rst) begin
            output_idval_reg <= 0;
            output_idval_tvalid_reg <= 0;
        end else if (fifo_output_idval_rvalid) begin
            output_idval_reg <= (output_idval_ofifo_ren_wire ? 0 : fifo_output_idval);
            output_idval_tvalid_reg <= (output_idval_ofifo_ren_wire ? 0 : fifo_output_idval_rvalid);
        end else if (output_idval_oreg_ren_wire) begin
            output_idval_reg <= 0;
            output_idval_tvalid_reg <= 0;
        end else begin
            output_idval_reg <= output_idval_reg;
            output_idval_tvalid_reg <= output_idval_tvalid_reg;
        end
    end


    assign output_master_idval = (fifo_idval_tail_existed_reg >= 1)? -1 :
                                 (output_idval_oreg_ren_wire)? output_idval_reg :
                                 (output_idval_ofifo_ren_wire)? fifo_output_idval : 0;

    assign output_master_idval_tvalid  = (fifo_idval_tail_existed_reg >= 1)? 1 :
                                         (output_idval_oreg_ren_wire)? output_idval_tvalid_reg :
                                         (output_idval_ofifo_ren_wire)? fifo_output_idval_rvalid : 0;


    // ptrarr
    assign output_ptrarr_oreg_ren_wire = (input_master_ptrarr_tready && output_ptrarr_tvalid_reg);
    assign output_ptrarr_ofifo_ren_wire = (input_master_ptrarr_tready && drl_output_rvalid);

    always @(posedge clk) begin
        if (rst) begin
            output_ptrarr_reg <= 0;
            output_ptrarr_tvalid_reg <= 0;
        end else if (drl_output_rvalid) begin
            output_ptrarr_reg <= (output_ptrarr_ofifo_ren_wire)? 0 : drl_output_wnum;
            output_ptrarr_tvalid_reg <= (output_ptrarr_ofifo_ren_wire)? 0 : drl_output_rvalid;
        end else if (output_ptrarr_oreg_ren_wire) begin
            output_ptrarr_reg <= 0;
            output_ptrarr_tvalid_reg <= 0;
        end else begin
            output_ptrarr_reg <= output_ptrarr_reg;
            output_ptrarr_tvalid_reg <= output_ptrarr_tvalid_reg;
        end
    end


    assign output_master_ptrarr = (fifo_ptrarr_tail_existed_reg >= (TAIL_COUNT - 1))? -1 :
                                  (output_ptrarr_oreg_ren_wire)? output_ptrarr_reg :
                                  (output_ptrarr_ofifo_ren_wire)? drl_output_wnum : 0;

    assign output_master_ptrarr_tvalid = (fifo_ptrarr_tail_existed_reg >= (TAIL_COUNT - 1))? 1 :
                                         (output_ptrarr_oreg_ren_wire)? output_ptrarr_tvalid_reg :
                                         (output_ptrarr_ofifo_ren_wire)? drl_output_rvalid : 0;

endmodule
