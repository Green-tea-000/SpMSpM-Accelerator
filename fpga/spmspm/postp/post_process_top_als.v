module PostProcess#( 
    parameter VALUE_WIDTH          = 32,
    parameter ROW_WIDTH            = 32,
    parameter COL_WIDTH            = 32,
    parameter ISTAIL_WIDTH         = 8,
    parameter ISVALID_WIDTH        = 8,
    parameter STDATA_WIDTH         = VALUE_WIDTH + ROW_WIDTH + COL_WIDTH + ISTAIL_WIDTH + ISVALID_WIDTH,

    parameter MERGE_WAYS           = 8,
    parameter FINAL_ELEM_WIDTH     = 32,
    parameter VALID_DATA_CNT_WIDTH = $clog2(MERGE_WAYS + 1),

    parameter AL_FIFO_DEPTH        = 128,
    parameter AL_FIFO_CREDIT_WIDTH = $clog2(MERGE_WAYS * AL_FIFO_DEPTH + 1),
    parameter AL_N_LAYERS          = 2,

    parameter COO_FIFO_DEPTH         = 4,
    parameter COO_DATA_WIDTH         = VALUE_WIDTH + ROW_WIDTH + COL_WIDTH + 2,
    parameter COO_FIFO_CREDIT_WIDTH  = $clog2(MERGE_WAYS * COO_FIFO_DEPTH + 1),

    parameter PIPE_LINE_STAGES     = 8,
    parameter PIPE_LINE_STAGES2    = 8,
    parameter CAF_FIFO_DEPTH       = 16,
    parameter CAF_CREDIT_WIDTH     = $clog2(MERGE_WAYS*CAF_FIFO_DEPTH + 1),
    
    parameter VALUE_INDEX_FIFO_DEPTH = 16,
    parameter OMI_FIFO_CREDIT_WIDTH  = $clog2(MERGE_WAYS * VALUE_INDEX_FIFO_DEPTH + 1),

    parameter POINTER_FIFO_DEPTH     = 16,
    parameter OMP_FIFO_CREDIT_WIDTH  = $clog2(MERGE_WAYS * POINTER_FIFO_DEPTH + 1),

    parameter DRLI_DEPTH                = 8,
    parameter DRL_IN_FIFO_CREDIT_WIDTH  = $clog2(DRLI_DEPTH + 1),
    parameter DRLO_DEPTH                = 8,
    parameter DRL_OUT_FIFO_CREDIT_WIDTH = $clog2(MERGE_WAYS*DRLO_DEPTH + 1))
    (
        input  wire clk,
        input  wire rst,

        output wire                                                  output_impm_rvalid,  // to tell impm sent some data
        output reg                                                   output_spmm_finish,
        
        // from axi lite
        input  wire [ROW_WIDTH-1 : 0]                                input_max_row_id,
        output wire [32-1 : 0]                                       output_detect_tail,

        // from axi stream
        input  wire                                                  input_slave_tvalid,
        output wire                                                  output_slave_tready,
        input  wire [STDATA_WIDTH * MERGE_WAYS - 1 : 0]              input_slave_tdata,

        output wire                                                  output_master_ptrarr_tvalid,
        input  wire                                                  input_master_ptrarr_tready,
        output wire [MERGE_WAYS * (FINAL_ELEM_WIDTH) - 1 : 0]        output_master_ptrarr,

        output wire                                                  output_master_idval_tvalid,
        input  wire                                                  input_master_idval_tready,
        output wire [MERGE_WAYS * (COL_WIDTH + VALUE_WIDTH) - 1 : 0] output_master_idval
    );
    
    integer loop_i;

    wire                                       input_manager_pm_ren;
    wire                                       input_manager_pm_wen;
    //wire [MERGE_WAYS * COO_DATA_WIDTH - 1 : 0] input_manager_pm_input_data;
    reg  [MERGE_WAYS * COO_DATA_WIDTH - 1 : 0] input_manager_pm_input_data_reg;


    wire [MERGE_WAYS - 1 : 0]                 input_manager_pm_output_empty;
    wire [MERGE_WAYS - 1 : 0]                 input_manager_pm_output_full;

    wire [COO_FIFO_CREDIT_WIDTH-1 : 0]        input_manager_pm_output_credit_counter;
    wire [VALID_DATA_CNT_WIDTH-1 : 0]         input_manager_pm_output_credit_out;
    wire                                      input_manager_pm_output_rvalid;

    wire                                      als_input_ren;
    wire [VALID_DATA_CNT_WIDTH-1 : 0]         als_input_credit_in;

    wire [VALUE_WIDTH * MERGE_WAYS - 1 : 0]   als_output_val;
    wire [ROW_WIDTH * MERGE_WAYS - 1 : 0]     als_output_row;
    wire [COL_WIDTH * MERGE_WAYS - 1 : 0]     als_output_col;
    wire [MERGE_WAYS - 1 : 0]                 als_output_istail;
    wire [MERGE_WAYS - 1 : 0]                 als_output_isvalid;
    wire [MERGE_WAYS - 1 : 0]                 als_output_empty;
    wire [MERGE_WAYS - 1 : 0]                 als_output_full;
    wire [MERGE_WAYS - 1 : 0]                 als_output_rvalid;
    wire [VALID_DATA_CNT_WIDTH-1 : 0]         als_output_credit_out;
    wire [AL_FIFO_CREDIT_WIDTH-1 : 0]         als_output_credit_counter;

    wire [VALUE_WIDTH * MERGE_WAYS - 1 : 0]   an_input_val;
    wire [ROW_WIDTH * MERGE_WAYS - 1 : 0]     an_input_row;
    wire [COL_WIDTH * MERGE_WAYS - 1 : 0]     an_input_col;
    wire [MERGE_WAYS-1:0]                     an_input_istail;
    wire [MERGE_WAYS-1:0]                     an_input_isvalid;

    wire [VALUE_WIDTH * MERGE_WAYS - 1 : 0]   an_output_val;
    wire [ROW_WIDTH * MERGE_WAYS - 1 : 0]     an_output_row;
    wire [COL_WIDTH * MERGE_WAYS - 1 : 0]     an_output_col;
    wire [MERGE_WAYS-1:0]                     an_output_istail;
    wire [MERGE_WAYS-1:0]                     an_output_isvalid;
    wire [VALID_DATA_CNT_WIDTH - 1 : 0]       an_output_credit_out;

    wire [VALUE_WIDTH * MERGE_WAYS - 1 : 0]   zero_elimi_output_val;
    wire [ROW_WIDTH * MERGE_WAYS - 1 : 0]     zero_elimi_output_row;
    wire [COL_WIDTH * MERGE_WAYS - 1 : 0]     zero_elimi_output_col;
    wire [MERGE_WAYS-1:0]                     zero_elimi_output_istail;
    wire [MERGE_WAYS-1:0]                     zero_elimi_output_isvalid;
    wire [VALID_DATA_CNT_WIDTH-1:0]           zero_elimi_output_valid_count;

    wire                                      coo_adder_input_ren;
    wire [VALUE_WIDTH * MERGE_WAYS - 1 : 0]   coo_adder_output_val;
    wire [ROW_WIDTH * MERGE_WAYS - 1 : 0]     coo_adder_output_row;
    wire [COL_WIDTH * MERGE_WAYS - 1 : 0]     coo_adder_output_col;
    wire [MERGE_WAYS-1:0]                     coo_adder_output_istail;
    wire [MERGE_WAYS-1:0]                     coo_adder_output_isvalid;
    wire [MERGE_WAYS-1:0]                     coo_adder_output_empty;
    wire [MERGE_WAYS-1:0]                     coo_adder_output_full;
    wire [CAF_CREDIT_WIDTH-1:0]               coo_adder_output_credit_counter;
    wire [VALID_DATA_CNT_WIDTH-1:0]           coo_adder_output_valid_num;
    wire                                      coo_adder_output_valid_num_valid;
    wire [VALID_DATA_CNT_WIDTH-1:0]           coo_adder_output_credit_out;
    
    wire [MERGE_WAYS * (COL_WIDTH + VALUE_WIDTH) - 1 : 0] fifo_output_idval;
    wire [MERGE_WAYS-1:0]                                 fifo_output_idval_empty;
    wire [MERGE_WAYS-1:0]                                 fifo_output_idval_full;
    wire                                                  fifo_output_idval_exist_tail;
    wire                                                  fifo_output_idval_rvalid;
    wire [OMI_FIFO_CREDIT_WIDTH-1 : 0]                    omi_output_credit_counter;

    wire [MERGE_WAYS * FINAL_ELEM_WIDTH - 1 : 0] write_counter_output_ptrarr_cnt;
    wire [MERGE_WAYS *        ROW_WIDTH - 1 : 0] write_counter_output_ptrarr_nwrr;
    wire [MERGE_WAYS-1:0]                        write_counter_output_ptrarr_istail;
    wire [MERGE_WAYS-1:0]                        write_counter_output_ptrarr_isvalid;
    wire                                         write_counter_output_ptrarr_iszero;

    wire [ROW_WIDTH * MERGE_WAYS - 1 : 0]     zero_elimi_ptrarr_output_nwrr;
    wire [ROW_WIDTH * MERGE_WAYS - 1 : 0]     zero_elimi_ptrarr_output_cnt;
    wire [(ROW_WIDTH+ROW_WIDTH) * MERGE_WAYS - 1 : 0] zero_elimi_ptrarr;
    wire [MERGE_WAYS-1:0]                     zero_elimi_ptrarr_output_istail;
    wire [MERGE_WAYS-1:0]                     zero_elimi_ptrarr_output_isvalid;
    wire [VALID_DATA_CNT_WIDTH-1:0]           zero_elimi_ptrarr_output_valid_count;

    wire [ROW_WIDTH-1 : 0]                    omp_output_nwrr;
    wire [ROW_WIDTH-1 : 0]                    omp_output_cnt;
    wire                                      omp_output_istail;
    wire                                      omp_output_isvalid;
    wire [MERGE_WAYS-1 : 0]                   omp_output_empty;
    wire [MERGE_WAYS-1 : 0]                   omp_output_full;
    wire [OMP_FIFO_CREDIT_WIDTH-1 : 0]        omp_output_credit_counter;
    wire [MERGE_WAYS-1 : 0]                   omp_output_fifo_out_valid;

    wire [MERGE_WAYS * (ROW_WIDTH + ROW_WIDTH) - 1 : 0] fifo_output_ptrarr;
    wire [MERGE_WAYS-1:0]                          fifo_output_ptrarr_empty;
    wire [MERGE_WAYS-1:0]                          fifo_output_ptrarr_full;
    wire                                           fifo_output_ptrarr_rvalid;

    wire                              drl_input_ren;
    wire                              drl_output_wen;
    wire [MERGE_WAYS*ROW_WIDTH-1 : 0] drl_output_wnum;
    wire [MERGE_WAYS-1 : 0]           drl_output_empty;
    wire [MERGE_WAYS-1 : 0]           drl_output_full;
    wire                              drl_output_rvalid;
    wire                              drl_output_exist_tail;

    reg [MERGE_WAYS*(COL_WIDTH+VALUE_WIDTH) - 1 : 0] output_idval_reg;
    reg                                              output_idval_tvalid_reg;
    wire                                             output_idval_oreg_ren_wire;
    wire                                             output_idval_ofifo_ren_wire;


    reg [MERGE_WAYS*ROW_WIDTH - 1 : 0]               output_ptrarr_reg;
    reg                                              output_ptrarr_tvalid_reg;
    wire                                             output_ptrarr_oreg_ren_wire;
    wire                                             output_ptrarr_ofifo_ren_wire;




    // control 
    reg [3:0]                              fifo_idval_tail_existed_reg;
    reg [3:0]                              fifo_ptrarr_tail_existed_reg;
    localparam TAIL_COUNT = 3;

    wire omi_input_wen;
    wire omi_input_ren;

    wire omp_input_wen;
    wire omp_input_ren;
    
//**************************************************************************************************************
    
    // Merge Tree and Post Process
    generate
        for(genvar i = 0; i < MERGE_WAYS; i = i + 1) begin
            always@(posedge clk) begin
                input_manager_pm_input_data_reg[i * COO_DATA_WIDTH +: COO_DATA_WIDTH] 
                       <= {input_slave_tdata[COO_DATA_WIDTH * i +: VALUE_WIDTH],
                           input_slave_tdata[COO_DATA_WIDTH * i + VALUE_WIDTH + COL_WIDTH +: ROW_WIDTH],
                           input_slave_tdata[COO_DATA_WIDTH * i + VALUE_WIDTH +: COL_WIDTH],
                           input_slave_tdata[COO_DATA_WIDTH * i + VALUE_WIDTH + ROW_WIDTH + COL_WIDTH],
                           input_slave_tdata[COO_DATA_WIDTH * i + VALUE_WIDTH + ROW_WIDTH + COL_WIDTH + 1]
                        };
            end
        end
    endgenerate
    assign input_manager_pm_wen        = (input_manager_pm_input_data_reg[0]);
    /*
    assign input_manager_pm_ren        = ((~input_manager_pm_output_empty[0])) &&
                                           (coo_adder_output_credit_counter >= MERGE_WAYS);
    */
    assign input_manager_pm_ren        = ((~input_manager_pm_output_empty[0])) &&
                                           (als_output_credit_counter >= MERGE_WAYS);
    assign output_impm_rvalid          = input_manager_pm_output_rvalid;
    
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
    
     .impm_input_ren            (input_manager_pm_ren),
     .impm_input_wen            (input_manager_pm_wen),

     .impm_input_coo_data       (input_manager_pm_input_data_reg), 
     
     .impm_output_value         (an_input_val),
     .impm_output_row           (an_input_row),
     .impm_output_col           (an_input_col),
     .impm_output_istail        (an_input_istail),
     .impm_output_isvalid       (an_input_isvalid),
    
     .impm_output_empty         (input_manager_pm_output_empty),
     .impm_output_full          (input_manager_pm_output_full),

     .impm_output_credit_counter(input_manager_pm_output_credit_counter),
     .impm_output_credit_out    (input_manager_pm_output_credit_out),
     .impm_output_rvalid        (input_manager_pm_output_rvalid));

//**************************************************************************************************************
    assign als_input_ren = (~als_output_empty[MERGE_WAYS-1]) && (coo_adder_output_credit_counter >= MERGE_WAYS); 

    Adder_Layers #( .VALUE_WIDTH(VALUE_WIDTH),
                    .ROW_WIDTH(ROW_WIDTH),
                    .COL_WIDTH(COL_WIDTH),
                    .COO_DATA_WIDTH(COO_DATA_WIDTH),
                    .MERGE_WAYS(MERGE_WAYS),
                    .PIPE_LINE_STAGES(PIPE_LINE_STAGES),
                    .VALID_DATA_CNT_WIDTH(VALID_DATA_CNT_WIDTH),
                      
                    .AL_FIFO_DEPTH(AL_FIFO_DEPTH),
                    .AL_FIFO_CREDIT_WIDTH(AL_FIFO_CREDIT_WIDTH),
                    .AL_N_LAYERS(AL_N_LAYERS)
                )
    adder_layers_inst(.clk(clk),
                      .rst(rst),
                      
                      .als_input_ren(als_input_ren),
                      .als_input_credit_in(input_manager_pm_output_credit_out),

                      .als_input_val(an_input_val),
                      .als_input_row(an_input_row),
                      .als_input_col(an_input_col),
                      .als_input_istail(an_input_istail),
                      .als_input_isvalid(an_input_isvalid),

                      .als_output_val(als_output_val),
                      .als_output_row(als_output_row),
                      .als_output_col(als_output_col),
                      .als_output_istail(als_output_istail),
                      .als_output_isvalid(als_output_isvalid),
                      
                      .als_output_empty(als_output_empty),
                      .als_output_full(als_output_full),
                      .als_output_rvalid(als_output_rvalid),
                      .als_output_credit_out(als_output_credit_out),
                      .als_output_credit_counter(als_output_credit_counter));

//**************************************************************************************************************
    AdderNetworkFloat #(.VALUE_WIDTH(VALUE_WIDTH),
                      .ROW_WIDTH(ROW_WIDTH),
                      .COL_WIDTH(COL_WIDTH),
                      .MERGE_WAYS(MERGE_WAYS),
                      .VALID_DATA_CNT_WIDTH(VALID_DATA_CNT_WIDTH),
                      .PIPE_LINE_STAGES(PIPE_LINE_STAGES))
    AN(
    .clk(clk),
    .rst(rst),
    .ad_input_val(als_output_val),
    .ad_input_row(als_output_row),
    .ad_input_col(als_output_col),
    .ad_input_istail(als_output_istail),
    .ad_input_isvalid(als_output_isvalid),

    .ad_output_val(an_output_val),
    .ad_output_row(an_output_row),
    .ad_output_col(an_output_col),
    .ad_output_istail(an_output_istail),
    .ad_output_isvalid(an_output_isvalid),
    .ad_output_credit_out(an_output_credit_out));

//**************************************************************************************************************
    Zero_Eliminator #(.VALUE_WIDTH(VALUE_WIDTH),
                    .ROW_WIDTH    (ROW_WIDTH),
                    .COL_WIDTH    (COL_WIDTH),
                    .MERGE_WAYS   (MERGE_WAYS),
                    .VALID_DATA_CNT_WIDTH(VALID_DATA_CNT_WIDTH))
    zero_elim (.clk           (clk),
        .rst                  (rst),
        .ze_input_val         (an_output_val),
        .ze_input_row         (an_output_row),
        .ze_input_col         (an_output_col),
        .ze_input_istail      (an_output_istail),
        .ze_input_isvalid     (an_output_isvalid),
        .ze_output_val        (zero_elimi_output_val),
        .ze_output_row        (zero_elimi_output_row),
        .ze_output_col        (zero_elimi_output_col),
        .ze_output_istail     (zero_elimi_output_istail),
        .ze_output_isvalid    (zero_elimi_output_isvalid),
        .ze_output_valid_count(zero_elimi_output_valid_count));

//**************************************************************************************************************
   
//**************************************************************************************************************   
    assign coo_adder_input_ren = (~coo_adder_output_empty[0]) && 
                                 (omi_output_credit_counter >= MERGE_WAYS) &&
                                 (omp_output_credit_counter >= MERGE_WAYS);

    Coo_Adder_Float #(
    .VALUE_WIDTH(VALUE_WIDTH),
    .ROW_WIDTH(ROW_WIDTH),
    .COL_WIDTH(COL_WIDTH),
    .MERGE_WAYS(MERGE_WAYS),
    .COO_DATA_WIDTH(COO_DATA_WIDTH),
    .PIPE_LINE_STAGES2(PIPE_LINE_STAGES2),
    .CAF_FIFO_DEPTH(CAF_FIFO_DEPTH),
    .VALID_DATA_CNT_WIDTH(VALID_DATA_CNT_WIDTH),
    .CAF_CREDIT_WIDTH(CAF_CREDIT_WIDTH))
   coad(
    .clk(clk),
    .rst(rst),

    .ca_input_wen(1'b1),
    .ca_input_ren(coo_adder_input_ren),

    .ca_input_credit_in(als_output_credit_out),
    .ca_input_credit_in_an(an_output_credit_out),

    .ca_input_val     (zero_elimi_output_val),
    .ca_input_row     (zero_elimi_output_row),
    .ca_input_col     (zero_elimi_output_col),
    .ca_input_istail  (zero_elimi_output_istail),
    .ca_input_isvalid (zero_elimi_output_isvalid),

    .ca_output_val    (coo_adder_output_val),
    .ca_output_row    (coo_adder_output_row),
    .ca_output_col    (coo_adder_output_col),
    .ca_output_istail (coo_adder_output_istail),
    .ca_output_isvalid(coo_adder_output_isvalid),

    .ca_output_empty(coo_adder_output_empty),
    .ca_output_full (coo_adder_output_full),
    
    .ca_output_credit_counter (coo_adder_output_credit_counter),
    .ca_output_valid_num      (coo_adder_output_valid_num),
    .ca_output_valid_num_valid(coo_adder_output_valid_num_valid),
    .ca_output_credit_out     (coo_adder_output_credit_out)
    );
//**************************************************************************************************************
    
    assign omi_input_wen = coo_adder_output_isvalid[0] ;    //(fifo_after_ze_output_credit_counter != 0);
    assign omi_input_ren = (~fifo_output_idval_empty[MERGE_WAYS-1]) && 
                           ((~output_idval_tvalid_reg && ~fifo_output_idval_rvalid) ||
                            ((output_idval_tvalid_reg && output_idval_oreg_ren_wire)) ||
                            (output_idval_ofifo_ren_wire));
    
    OutputManagerIdval #(.MATRIX_FORMAT("CSR"),
                         .VALUE_WIDTH         (VALUE_WIDTH),
                         .ROW_WIDTH           (ROW_WIDTH),
                         .COL_WIDTH           (COL_WIDTH),
                         .MERGE_WAYS          (MERGE_WAYS),
                         .VALID_DATA_CNT_WIDTH(VALID_DATA_CNT_WIDTH),
                         .VALUE_INDEX_FIFO_DEPTH(VALUE_INDEX_FIFO_DEPTH),
                         .IDVAL_WIDTH(VALUE_WIDTH + COL_WIDTH + 1),
                         .OMI_FIFO_CREDIT_WIDTH(OMI_FIFO_CREDIT_WIDTH)
                        )
                   omid(.clk(clk),
                        .rst(rst),
                        .omi_input_ren        (omi_input_ren),
                        .omi_input_wen        (omi_input_wen),
                        .omi_input_valid_num_valid (coo_adder_output_valid_num_valid),
                        .omi_input_credit_in  (coo_adder_output_credit_out),   // from input manager
                        .omi_input_valid_num  (coo_adder_output_valid_num),   // from coo adder. 

                        .omi_input_val        (coo_adder_output_val),
                        .omi_input_id         (coo_adder_output_col),
                        .omi_input_istail     (coo_adder_output_istail),
                        .omi_input_isvalid    (coo_adder_output_isvalid),

                        .omi_output_data      (fifo_output_idval),
                        .omi_output_empty     (fifo_output_idval_empty),
                        .omi_output_full      (fifo_output_idval_full),

                        .omi_output_exist_tail(fifo_output_idval_exist_tail),
                        .omi_output_rvalid    (fifo_output_idval_rvalid),
                        .omi_output_credit_counter(omi_output_credit_counter)
                        );

//**************************************************************************************************************
    Write_Counter #(.VALUE_WIDTH     (VALUE_WIDTH),
                    .ROW_WIDTH       (ROW_WIDTH),
                    .COL_WIDTH       (COL_WIDTH),
                    .MERGE_WAYS      (MERGE_WAYS),
                    .VALID_DATA_CNT_WIDTH(VALID_DATA_CNT_WIDTH),
                    .FINAL_ELEM_WIDTH(FINAL_ELEM_WIDTH))
    write_c(.clk                      (clk),
            .rst                      (rst),
            .wc_max_row_id            (input_max_row_id),
        
            .wc_input_row             (coo_adder_output_row),
            .wc_input_istail          (coo_adder_output_istail),
            .wc_input_isvalid         (coo_adder_output_isvalid),
            .wc_input_valid_num       (coo_adder_output_valid_num),
            .wc_input_valid_num_valid (coo_adder_output_valid_num_valid),

            .wc_output_ptrarr_cnt     (write_counter_output_ptrarr_cnt),
            .wc_output_ptrarr_nwrr    (write_counter_output_ptrarr_nwrr),
            .wc_output_ptrarr_istail  (write_counter_output_ptrarr_istail),
            .wc_output_ptrarr_isvalid (write_counter_output_ptrarr_isvalid),
            .wc_output_ptrarr_iszero  (write_counter_output_ptrarr_iszero)
           );

//**************************************************************************************************************
    Zero_Eliminator #(.VALUE_WIDTH(ROW_WIDTH),
                    .ROW_WIDTH    (ROW_WIDTH),
                    .COL_WIDTH    (ROW_WIDTH),
                    .MERGE_WAYS   (MERGE_WAYS),
                    .VALID_DATA_CNT_WIDTH(VALID_DATA_CNT_WIDTH))
    zero_elim_for_ptrarr(
        .clk                  (clk),
        .rst                  (rst),
        .ze_input_val         (write_counter_output_ptrarr_nwrr),
        .ze_input_row         (write_counter_output_ptrarr_nwrr),
        .ze_input_col         (write_counter_output_ptrarr_cnt),
        .ze_input_istail      (write_counter_output_ptrarr_istail),
        .ze_input_isvalid     (write_counter_output_ptrarr_isvalid),
        .ze_output_val        (),
        //.ze_output_row        ({zero_elimi_ptrarr_output_nwrr, zero_elimi_ptrarr_output_cnt}),
        .ze_output_row        (zero_elimi_ptrarr_output_nwrr),
        .ze_output_col        (zero_elimi_ptrarr_output_cnt),
        .ze_output_istail     (zero_elimi_ptrarr_output_istail),
        .ze_output_isvalid    (zero_elimi_ptrarr_output_isvalid),
        .ze_output_valid_count(zero_elimi_ptrarr_output_valid_count)
    );

//**************************************************************************************************************
   assign omp_input_wen = zero_elimi_ptrarr_output_isvalid[0];    //(fifo_after_ze_output_credit_counter != 0);
   assign omp_input_ren = drl_output_wen;
    
    OutputManagerPtrarr#(.MATRIX_FORMAT("CSR"),
                        .ROW_WIDTH           (ROW_WIDTH),
                        .MERGE_WAYS           (MERGE_WAYS),
                        .VALID_DATA_CNT_WIDTH (VALID_DATA_CNT_WIDTH),
                        .POINTER_FIFO_DEPTH   (POINTER_FIFO_DEPTH),
                        .OMP_FIFO_CREDIT_WIDTH(OMP_FIFO_CREDIT_WIDTH)
                        )
                    ompt(.clk(clk),
                        .rst(rst),
                        .omp_input_ren        (omp_input_ren),
                        .omp_input_wen        (omp_input_wen),
                        .omp_input_credit_in  (coo_adder_output_credit_out),   // from input manager
                        .omp_input_valid_num  (zero_elimi_ptrarr_output_valid_count),   // from zero elimi 
                        //.omp_input_iszero     (write_counter_output_ptrarr_iszero),
                        .omp_input_iszero         (write_counter_output_ptrarr_iszero),
                        .omp_input_cacredit_in    (coo_adder_output_valid_num),
                        .omp_input_cacredit_valid (coo_adder_output_valid_num_valid),


                        .omp_input_nwrr       (zero_elimi_ptrarr_output_nwrr),
                        .omp_input_cnt        (zero_elimi_ptrarr_output_cnt),
                        .omp_input_istail     (zero_elimi_ptrarr_output_istail),
                        .omp_input_isvalid    (zero_elimi_ptrarr_output_isvalid),

                        .omp_output_nwrr      (omp_output_nwrr),
                        .omp_output_cnt       (omp_output_cnt),
                        .omp_output_istail    (omp_output_istail),
                        .omp_output_isvalid   (omp_output_isvalid),

                        .omp_output_empty     (omp_output_empty),
                        .omp_output_full      (omp_output_full),

                        .omp_output_credit_counter(omp_output_credit_counter),
                        .omp_output_fifo_out_valid(omp_output_fifo_out_valid)
                        );

//**************************************************************************************************************
   //assign drl_input_ren =(~drl_output_empty[MERGE_WAYS-1]) && input_master_ptrarr_tready;
    assign drl_input_ren = (~drl_output_empty[MERGE_WAYS-1]) && 
                           ((~output_ptrarr_tvalid_reg && ~drl_output_rvalid) ||
                            ((output_ptrarr_tvalid_reg && output_ptrarr_oreg_ren_wire)) ||
                            (output_ptrarr_ofifo_ren_wire));

    De_RunLen #(.VALUE_WIDTH(VALUE_WIDTH),
                .ROW_WIDTH(ROW_WIDTH),
                .COL_WIDTH(COL_WIDTH),
                .MERGE_WAYS(MERGE_WAYS),
                .DRLI_DEPTH(DRLI_DEPTH),
                .DRL_IN_FIFO_CREDIT_WIDTH(DRL_IN_FIFO_CREDIT_WIDTH),
                .DRLO_DEPTH(DRLO_DEPTH),
                .DRL_OUT_FIFO_CREDIT_WIDTH(DRL_OUT_FIFO_CREDIT_WIDTH)
               )
            drl(.clk(clk),
                .rst(rst),

                .drl_input_ren        (drl_input_ren),
                .drl_input_rvalid     (omp_output_fifo_out_valid),
                .drl_output_wen       (drl_output_wen),

                .drl_input_cnt        (omp_output_cnt),
                .drl_input_nwrr       (omp_output_nwrr),
                .drl_input_istail     (omp_output_istail),
                .drl_input_isvalid    (omp_output_isvalid),

                .drl_output_wnum      (drl_output_wnum),
                .drl_output_rvalid    (drl_output_rvalid),

                .drl_output_empty     (drl_output_empty),
                .drl_output_full      (drl_output_full),
                //.drl_output_credit_count (drl_output_credit_count),
                .drl_output_exist_tail(drl_output_exist_tail)
            );

//**************************************************************************************************************
    // exist_tail_reg
    always@(posedge clk) begin
        if(rst) begin
            fifo_idval_tail_existed_reg  <= 0;
        end    

        else if (fifo_idval_tail_existed_reg  <= TAIL_COUNT)begin
            fifo_idval_tail_existed_reg  <= (fifo_idval_tail_existed_reg)  + (fifo_output_idval_exist_tail);
        end
    end

     always@(posedge clk) begin
        if(rst) begin
            fifo_ptrarr_tail_existed_reg  <= 0;
        end    

        else if (fifo_ptrarr_tail_existed_reg  <= TAIL_COUNT)begin
            fifo_ptrarr_tail_existed_reg  <= (fifo_ptrarr_tail_existed_reg)  + (drl_output_exist_tail);
        end
    end

    always@(posedge clk) begin
        if(rst) begin
            output_spmm_finish     <= 0;

        end

        else begin
            output_spmm_finish     <= (fifo_ptrarr_tail_existed_reg >= TAIL_COUNT) & (fifo_idval_tail_existed_reg >= TAIL_COUNT);
        end
    end

// output
    assign output_detect_tail          = output_spmm_finish;

    assign output_slave_tready         = (input_manager_pm_output_credit_counter >= MERGE_WAYS * 2);


// idval
    assign output_idval_oreg_ren_wire  = (input_master_idval_tready && output_idval_tvalid_reg);
    assign output_idval_ofifo_ren_wire = (input_master_idval_tready && fifo_output_idval_rvalid);
    
    always@(posedge clk) begin
        if(rst) begin
            output_idval_reg        <= 0;
            output_idval_tvalid_reg <= 0;
        end
        
        else if (fifo_output_idval_rvalid) begin
            output_idval_reg        <= (output_idval_ofifo_ren_wire ? 0 : fifo_output_idval);
            output_idval_tvalid_reg <= (output_idval_ofifo_ren_wire ? 0 : fifo_output_idval_rvalid);
        end

        else if (output_idval_oreg_ren_wire) begin
            output_idval_reg        <= 0;
            output_idval_tvalid_reg <= 0;
        end

        else begin
            output_idval_reg        <= output_idval_reg;
            output_idval_tvalid_reg <= output_idval_tvalid_reg;
        end
    end

    assign output_master_idval         = fifo_idval_tail_existed_reg >= (TAIL_COUNT - 1) ? -1 :
                                          (output_idval_oreg_ren_wire  ? output_idval_reg :
                                           (output_idval_ofifo_ren_wire ? fifo_output_idval : 0)); 
    
    assign output_master_idval_tvalid  = fifo_idval_tail_existed_reg >= (TAIL_COUNT - 1) ? 1 :
                                          (output_idval_oreg_ren_wire  ? output_idval_tvalid_reg :
                                           (output_idval_ofifo_ren_wire ? fifo_output_idval_rvalid : 0)); 

// ptrarr
    assign output_ptrarr_oreg_ren_wire       = (input_master_ptrarr_tready && output_ptrarr_tvalid_reg);
    assign output_ptrarr_ofifo_ren_wire = (input_master_ptrarr_tready && drl_output_rvalid);
    
    always@(posedge clk) begin
        if(rst) begin
            output_ptrarr_reg        <= 0;
            output_ptrarr_tvalid_reg <= 0;
        end
        
        else if (drl_output_rvalid) begin
            output_ptrarr_reg        <= (output_ptrarr_ofifo_ren_wire ? 0 : drl_output_wnum);
            output_ptrarr_tvalid_reg <= (output_ptrarr_ofifo_ren_wire ? 0 : drl_output_rvalid);
        end

        else if (output_ptrarr_oreg_ren_wire) begin
            output_ptrarr_reg        <= 0;
            output_ptrarr_tvalid_reg <= 0;
        end

        else begin
            output_ptrarr_reg        <= output_ptrarr_reg;
            output_ptrarr_tvalid_reg <= output_ptrarr_tvalid_reg;
        end
    end

    assign output_master_ptrarr         = fifo_ptrarr_tail_existed_reg >= (TAIL_COUNT - 1) ? -1 :
                                          (output_ptrarr_oreg_ren_wire  ? output_ptrarr_reg :
                                           (output_ptrarr_ofifo_ren_wire ? drl_output_wnum : 0)); 

    assign output_master_ptrarr_tvalid  = fifo_ptrarr_tail_existed_reg >= (TAIL_COUNT - 1) ? 1 :
                                          (output_ptrarr_oreg_ren_wire  ? output_ptrarr_tvalid_reg :
                                           (output_ptrarr_ofifo_ren_wire ? drl_output_rvalid : 0)); 
/*
    assign output_master_idval         = (fifo_idval_tail_existed_reg ? -1 : fifo_output_idval);
    assign output_master_idval_tvalid  = (fifo_idval_tail_existed_reg  ? 1 : fifo_output_idval_rvalid);

    assign output_master_ptrarr        = (fifo_ptrarr_tail_existed_reg ? -1 : drl_output_wnum);
    assign output_master_ptrarr_tvalid = (fifo_ptrarr_tail_existed_reg ? 1 : drl_output_rvalid);
*/

//**************************************************************************************************************
    /*
    // Debug
    integer n_impm_credit_full = 0;
    integer n_coo_adder_full = 0;
    integer n_omi_fifo_full = 0;
    integer n_omp_fifo_full = 0;
    integer n_drli_fifo_full = 0;
    integer n_dlro_fifo_full = 0;
    

    always@(posedge clk) begin
        if(rst) begin
            n_impm_credit_full <= 0;
            n_coo_adder_full   <= 0;
            n_omi_fifo_full    <= 0;
            n_omp_fifo_full    <= 0;
            n_drli_fifo_full   <= 0;
            n_dlro_fifo_full   <= 0;
        end

        else begin
            n_impm_credit_full <= ()
            n_coo_adder_full   <= n_coo_adder_full + (coo_adder_output_credit_counter == 0 && );
            n_omi_fifo_full    <= n_omi_fifo_full  + (omi_output_credit_counter == 0);
            n_omp_fifo_full    <= n_omp_fifo_full  + (omp_output_credit_counter == 0);
            n_drli_fifo_full   <= n_drli_fifo_full + ( == 0);
            n_dlro_fifo_full   <= n_dlro_fifo_full + ( == 0);
        end
    end
    */

endmodule
