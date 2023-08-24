module Main
  #(
    ////// HBM controller
    // data width of each HBM channel
    parameter HBM_DATA_WIDTH         = 512,
    // e.g., Alveo U55C: size of each HBM channel = 512MB (2^29B)
    //                   512-bit = 2^6B data width
    //                   => address width = 29 - 6 = 23
    //                   => HBM_ADDR_WIDTH = 1 + 23 = 24
    // HBM_ADDR_WIDTH must be a multiple of 8 (AXI stream data width)
    // addr[HBM_ADDR_WIDTH-1] = 0 => access row pointers
    //                          1 => access column-value tuples
    // addr[HBM_ADDR_WIDTH-2 : 0]: address
    parameter HBM_ADDR_WIDTH         = 24,
    ////// matrix data format
    parameter RPTR_WIDTH             = 32,
    parameter ROW_WIDTH              = 32,
    parameter COL_WIDTH              = 32,
    parameter VAL_WIDTH              = 32,
    parameter CV_WIDTH               = COL_WIDTH + VAL_WIDTH, // CV: column-value tuple
    parameter VAL_LSB                = 0,
    parameter COL_LSB                = VAL_WIDTH,
    ////// matrix A loader
    // CV_BLK_INFO_WIDTH must be larger (>) than $clog2(MT_N_WAYS+1)
    //   - [CV_BLK_INFO_WIDTH-1]     => last data block from HBM?
    //   - [CV_BLK_INFO_WIDTH-2 : 0] => number of CV tuples contained in data block from HBM
    //                                  (only used for the last data block)
    parameter CV_BLK_INFO_WIDTH      = 8,
    ////// matrix B loader
    // number of HBM channels
    parameter MBL_N_HBM_CHANNELS     = 4,
    // - matrix B
    //   - maximum number of nonzeros (nnz)
    //   - maximum number of nonzeros (nnz) in a row
    //   - maximum number of rows
    // - burst length max
    // - # of (column, value) tuples (CV tuples) stored in each HBM data block
    // - if the CV tuples of a row is stored in multiple HBM data blocks,
    //   then it may be necessary to send multiple requests to the matrix loader;
    //   to support this, two signals are added:
    //     - # of HBM data blocks: to determine whether more requests are required;
    //     - offset: to determine the starting HBM data block of a request
    parameter NNZ_MAX                = 16000000,
    parameter ROW_NNZ_MAX            = 20000,
    parameter ROW_NUM_MAX            = 5000000, // must be <= 2**ROW_WIDTH
    parameter BURST_WIDTH            = 5, // burst length max = 2**(BURST_WIDTH-1)
    parameter CV_BLK_SIZE            = HBM_DATA_WIDTH / CV_WIDTH,
    parameter CV_BLK_IDX_WIDTH       = $clog2(CV_BLK_SIZE),
    parameter CV_BLK_NUM_MAX         = (ROW_NNZ_MAX+CV_BLK_SIZE-1)/CV_BLK_SIZE + 1,
    parameter CV_BLK_NUM_WIDTH       = $clog2(CV_BLK_NUM_MAX + 1),
    parameter CV_BLK_OFFSET_WIDTH    = $clog2(CV_BLK_NUM_MAX),
    parameter CV_BLK_BASE_WIDTH      = $clog2((NNZ_MAX+CV_BLK_SIZE-1)/CV_BLK_SIZE),
    parameter RPTR_BLK_SIZE          = HBM_DATA_WIDTH / RPTR_WIDTH,
    parameter RPTR_BLK_IDX_WIDTH     = $clog2(RPTR_BLK_SIZE),
    // row pointer cache
    parameter RPTR_CACHE_ADDR_WIDTH  = $clog2(ROW_NUM_MAX + 1),
    parameter RPTR_CACHE_INDEX_WIDTH = 8,
    parameter RPTR_CACHE_TAG_WIDTH   = RPTR_CACHE_ADDR_WIDTH-RPTR_CACHE_INDEX_WIDTH-RPTR_BLK_IDX_WIDTH,
    parameter RPTR_CACHE_N_WAYS      = 2,
    // column-value cache
    parameter CV_CACHE_ADDR_WIDTH    = $clog2(NNZ_MAX),
    parameter CV_CACHE_INDEX_WIDTH   = 8,
    parameter CV_CACHE_TAG_WIDTH     = CV_CACHE_ADDR_WIDTH-CV_CACHE_INDEX_WIDTH-CV_BLK_IDX_WIDTH,
    parameter CV_CACHE_N_WAYS        = 2,
    ////// PMCUs
    // FIFOs storing nonzeros from matrix A loader
    //   - length = 2^MA_FIFO_ADDR_WIDTH
    //   - let n be the maximum number of nonzeros in a row of matrix A
    //   - MA_FIFO_ADDR_WIDTH should be set so that the following condition is satisfied:
    //     (LWMT_N_WAYS + 2^MA_FIFO_ADDR_WIDTH) * MT_N_WAYS > n
    //   - ref: https://artic-hq.slack.com/archives/C01SGD9B3B3/p1692846401196419
    parameter MA_FIFO_ADDR_WIDTH     = 6,
    // lightweight merge tree (LWMT): LWMT_N_WAYS must be a power of 2
    parameter LWMT_N_WAYS            = 4,
    parameter LWMT_IFIFO_ADDR_WIDTH  = 3,
    parameter LWMT_OFIFO_ADDR_WIDTH  = 12,
    ////// high-performance merge tree (MT)
    // each merge tree way is equipped with
    // 2 input merge FIFOs of length MT_MERGE_FIFO_LEN
    // credit value returned each cycle:
    //   - two merge FIFOs are dequeued    => 2
    //   - only one merge FIFO is dequeued => 1
    //   - otherwise                       => 0
    parameter MT_DATA_WIDTH          = VAL_WIDTH + COL_WIDTH + ROW_WIDTH + 2,
    parameter MT_VAL_LSB             = 0,
    parameter MT_COL_LSB             = VAL_WIDTH,
    parameter MT_ROW_LSB             = VAL_WIDTH + COL_WIDTH,
    parameter MT_TAIL_BIT            = VAL_WIDTH + COL_WIDTH + ROW_WIDTH,
    parameter MT_VALID_BIT           = VAL_WIDTH + COL_WIDTH + ROW_WIDTH + 1,
    parameter MT_CAS_PIPELINED       = "yes",
    parameter MT_N_WAYS              = 8,
    parameter MT_MERGE_FIFO_LEN      = 4,
    parameter MT_I_CREDIT_WIDTH      = $clog2(MT_N_WAYS + 1),
    parameter MT_O_CREDIT_WIDTH      = $clog2(2 + 1),
    parameter MT_CREDIT_COUNTER_MAX  = MT_N_WAYS * MT_MERGE_FIFO_LEN,
    ////// post-processing unit
    parameter POSTP_VALUE_WIDTH               = VAL_WIDTH,
    parameter POSTP_ROW_WIDTH                 = ROW_WIDTH,
    parameter POSTP_COL_WIDTH                 = COL_WIDTH,
    parameter POSTP_ISTAIL_WIDTH              = 1,
    parameter POSTP_ISVALID_WIDTH             = 1,
    parameter POSTP_STDATA_WIDTH              = MT_DATA_WIDTH,
    //
    parameter POSTP_MERGE_WAYS                = MT_N_WAYS,
    parameter POSTP_FINAL_ELEM_WIDTH          = RPTR_WIDTH,
    parameter POSTP_VALID_DATA_CNT_WIDTH      = $clog2(MT_N_WAYS + 1),
    //
    parameter POSTP_AL_FIFO_DEPTH             = 128,
    parameter POSTP_AL_FIFO_CREDIT_WIDTH      = $clog2(MT_N_WAYS * POSTP_AL_FIFO_DEPTH + 1),
    parameter POSTP_AL_N_LAYERS               = 2,
    //
    parameter POSTP_COO_FIFO_DEPTH            = MT_MERGE_FIFO_LEN * 1,
    parameter POSTP_COO_DATA_WIDTH            = MT_DATA_WIDTH,
    parameter POSTP_COO_FIFO_CREDIT_WIDTH     = $clog2(MT_N_WAYS * POSTP_COO_FIFO_DEPTH + 1),
    //
    parameter POSTP_PIPE_LINE_STAGES          = 4,
    parameter POSTP_PIPE_LINE_STAGES2         = 4,
    parameter POSTP_CAF_FIFO_DEPTH            = 32,
    parameter POSTP_CAF_CREDIT_WIDTH          = $clog2(MT_N_WAYS * POSTP_CAF_FIFO_DEPTH + 1),
    //
    parameter POSTP_VALUE_INDEX_FIFO_DEPTH    = 8,
    parameter POSTP_OMI_FIFO_CREDIT_WIDTH     = $clog2(MT_N_WAYS * POSTP_VALUE_INDEX_FIFO_DEPTH + 1),
    //
    parameter POSTP_POINTER_FIFO_DEPTH        = 8,
    parameter POSTP_OMP_FIFO_CREDIT_WIDTH     = $clog2(MT_N_WAYS * POSTP_POINTER_FIFO_DEPTH + 1),
    //
    parameter POSTP_DRLI_DEPTH                = 8,
    parameter POSTP_DRL_IN_FIFO_CREDIT_WIDTH  = $clog2(POSTP_DRLI_DEPTH + 1),
    parameter POSTP_DRLO_DEPTH                = 8,
    parameter POSTP_DRL_OUT_FIFO_CREDIT_WIDTH = $clog2(MT_N_WAYS * POSTP_DRLO_DEPTH + 1),
    ////// for measuring number of execution cycles
    parameter CYCLE_WIDTH      = 64,
    parameter CYCLE_HALF_WIDTH = CYCLE_WIDTH / 2)
    (
     input  wire                                           clk,
     input  wire                                           i_rst,
     ////// number of rows of matrix A
     input  wire [ROW_WIDTH-1 : 0]                         i_max_row,
     ////// number of execution cycles
     output wire [CYCLE_HALF_WIDTH-1 : 0]                  o_cycles_lsb,
     output wire [CYCLE_HALF_WIDTH-1 : 0]                  o_cycles_msb,
     ////// interface to HBM controller (matrix A)
     input  wire [HBM_DATA_WIDTH-1 : 0]                    i_mal_row_pointers,
     input  wire                                           i_mal_row_pointers_valid,
     output wire                                           o_mal_row_pointers_request,
     input  wire [HBM_DATA_WIDTH-1 : 0]                    i_mal_cv_tuples,
     input  wire                                           i_mal_cv_tuples_valid,
     output wire                                           o_mal_cv_tuples_request,
     // i_mal_cv_blk_info[CV_BLK_INFO_WIDTH-1]     => last data block from HBM?
     // i_mal_cv_blk_info[CV_BLK_INFO_WIDTH-2 : 0] => number of CV tuples contained in data block from HBM
     //                                               (only used for the last data block)
     input  wire [CV_BLK_INFO_WIDTH-1 : 0]                 i_mal_cv_blk_info,
     input  wire                                           i_mal_cv_blk_info_valid,
     output wire                                           o_mal_cv_blk_info_request,
     ////// interface to HBM controller (matrix B)
     input  wire [MBL_N_HBM_CHANNELS-1 : 0]                i_mbl_hbm_addr_request,
     output wire [MBL_N_HBM_CHANNELS*HBM_ADDR_WIDTH-1 : 0] o_mbl_hbm_addr,
     output wire [MBL_N_HBM_CHANNELS-1 : 0]                o_mbl_hbm_addr_valid,
     input  wire [MBL_N_HBM_CHANNELS*HBM_DATA_WIDTH-1 : 0] i_mbl_hbm_data,
     input  wire [MBL_N_HBM_CHANNELS-1 : 0]                i_mbl_hbm_data_valid,
     output wire [MBL_N_HBM_CHANNELS-1 : 0]                o_mbl_hbm_data_request,
     ////// interface to HBM controller (matrix C)
     output wire [MT_N_WAYS*RPTR_WIDTH-1 : 0]              o_mc_rptr_tdata,
     output wire                                           o_mc_rptr_tvalid,
     input  wire                                           i_mc_rptr_tready,
     output wire [MT_N_WAYS*CV_WIDTH-1 : 0]                o_mc_cv_tdata,
     output wire                                           o_mc_cv_tvalid,
     input  wire                                           i_mc_cv_tready);


    localparam MT_WAY_WIDTH = $clog2(MT_N_WAYS);
    localparam LWMT_WAY_WIDTH = $clog2(LWMT_N_WAYS);

    localparam MBL_REQUEST_SRC_WIDTH = MT_WAY_WIDTH + LWMT_WAY_WIDTH;
    localparam MBL_REQUEST_SRC_NUM   = 2**MBL_REQUEST_SRC_WIDTH;

    localparam MBL_HBM_CHANNEL_WIDTH = (MBL_N_HBM_CHANNELS == 1)? 1 : $clog2(MBL_N_HBM_CHANNELS);

    localparam MBL_ROW_WIDTH = (MBL_N_HBM_CHANNELS == 1)? ROW_WIDTH : ROW_WIDTH - MBL_HBM_CHANNEL_WIDTH;


    reg  [CYCLE_WIDTH-1 : 0]         cycles_full;

    // matrix A loader
    wire [HBM_DATA_WIDTH-1 : 0]      mal_row_pointers;
    wire                             mal_row_pointers_valid;
    wire                             mal_row_pointers_request;
    wire [HBM_DATA_WIDTH-1 : 0]      mal_cv_tuples;
    wire                             mal_cv_tuples_valid;
    wire                             mal_cv_tuples_request;
    wire [CV_BLK_INFO_WIDTH-1 : 0]   mal_cv_blk_info;
    wire                             mal_cv_blk_info_valid;
    wire                             mal_cv_blk_info_request;
    wire                             mal_rows_request;
    wire [MT_N_WAYS*ROW_WIDTH-1 : 0] mal_rows;
    wire                             mal_rows_valid;
    wire [MT_N_WAYS-1 : 0]           mal_rows_last;
    wire                             mal_cols_request;
    wire [MT_N_WAYS*COL_WIDTH-1 : 0] mal_cols;
    wire                             mal_cols_valid;
    wire                             mal_vals_request;
    wire [MT_N_WAYS*VAL_WIDTH-1 : 0] mal_vals;
    wire                             mal_vals_valid;
    wire [MT_N_WAYS-1 : 0]           mal_cols_vals_last;

    wire                             mal_cols_transfer;
    wire                             mal_vals_transfer;

    // matrix B loaders
    wire [MBL_N_HBM_CHANNELS-1 : 0]    mbl_hbm_addr_request;
    wire [HBM_ADDR_WIDTH-1 : 0]        mbl_hbm_addr[MBL_N_HBM_CHANNELS-1 : 0];
    wire [MBL_N_HBM_CHANNELS-1 : 0]    mbl_hbm_addr_valid;
    wire [HBM_DATA_WIDTH-1 : 0]        mbl_hbm_data[MBL_N_HBM_CHANNELS-1 : 0];
    wire [MBL_N_HBM_CHANNELS-1 : 0]    mbl_hbm_data_valid;
    wire [MBL_N_HBM_CHANNELS-1 : 0]    mbl_hbm_data_request;
    wire [MBL_N_HBM_CHANNELS-1 : 0]    mbl_request;
    wire [MBL_N_HBM_CHANNELS-1 : 0]    mbl_request_1st;
    wire [MBL_REQUEST_SRC_WIDTH-1 : 0] mbl_request_src[MBL_N_HBM_CHANNELS-1 : 0];
    wire [MBL_ROW_WIDTH-1 : 0]         mbl_row[MBL_N_HBM_CHANNELS-1 : 0];
    wire [CV_BLK_OFFSET_WIDTH-1 : 0]   mbl_cv_blk_offset[MBL_N_HBM_CHANNELS-1 : 0];
    wire [CV_BLK_BASE_WIDTH-1 : 0]     mbl_cv_blk_base_in[MBL_N_HBM_CHANNELS-1 : 0];
    wire [BURST_WIDTH-1 : 0]           mbl_burst_len[MBL_N_HBM_CHANNELS-1 : 0];
    wire [MBL_N_HBM_CHANNELS-1 : 0]    mbl_ready;
    wire [CV_BLK_BASE_WIDTH-1 : 0]     mbl_cv_blk_base_out[MBL_N_HBM_CHANNELS-1 : 0];
    wire [CV_BLK_NUM_WIDTH-1 : 0]      mbl_cv_blk_num[MBL_N_HBM_CHANNELS-1 : 0];
    wire [CV_BLK_IDX_WIDTH-1 : 0]      mbl_cv_blk_sidx[MBL_N_HBM_CHANNELS-1 : 0];
    wire [CV_BLK_IDX_WIDTH-1 : 0]      mbl_cv_blk_eidx[MBL_N_HBM_CHANNELS-1 : 0];
    wire [MBL_REQUEST_SRC_NUM-1 : 0]   mbl_cv_blk_info_valid[MBL_N_HBM_CHANNELS-1 : 0];
    wire [HBM_DATA_WIDTH-1 : 0]        mbl_data[MBL_N_HBM_CHANNELS-1 : 0];
    wire [MBL_REQUEST_SRC_NUM-1 : 0]   mbl_data_valid[MBL_N_HBM_CHANNELS-1 : 0];

    // PMCUs
    wire [ROW_WIDTH-1 : 0] pmcu_mal_row[MT_N_WAYS-1 : 0];
    wire [MT_N_WAYS-1 : 0] pmcu_mal_row_valid;
    wire [MT_N_WAYS-1 : 0] pmcu_mal_row_last;
    wire [MT_N_WAYS-1 : 0] pmcu_mal_row_request;
    wire [COL_WIDTH-1 : 0] pmcu_mal_col[MT_N_WAYS-1 : 0];
    wire [MT_N_WAYS-1 : 0] pmcu_mal_col_valid;
    wire [MT_N_WAYS-1 : 0] pmcu_mal_col_request;
    wire [VAL_WIDTH-1 : 0] pmcu_mal_val[MT_N_WAYS-1 : 0];
    wire [MT_N_WAYS-1 : 0] pmcu_mal_val_valid;
    wire [MT_N_WAYS-1 : 0] pmcu_mal_val_request;
    wire [MT_N_WAYS-1 : 0] pmcu_mal_col_val_last;
    wire [LWMT_N_WAYS-1 : 0]                     pmcu_mbl_request[MT_N_WAYS-1 : 0];
    wire [LWMT_N_WAYS-1 : 0]                     pmcu_mbl_request_1st[MT_N_WAYS-1 : 0];
    wire [LWMT_N_WAYS*ROW_WIDTH-1 : 0]           pmcu_mbl_row[MT_N_WAYS-1 : 0];
    wire [LWMT_N_WAYS*CV_BLK_OFFSET_WIDTH-1 : 0] pmcu_mbl_cv_blk_offset[MT_N_WAYS-1 : 0];
    wire [LWMT_N_WAYS*CV_BLK_BASE_WIDTH-1 : 0]   pmcu_mbl_cv_blk_base_in[MT_N_WAYS-1 : 0];
    wire [LWMT_N_WAYS*BURST_WIDTH-1 : 0]         pmcu_mbl_burst_len[MT_N_WAYS-1 : 0];
    wire [LWMT_N_WAYS-1 : 0]                     pmcu_mbl_grant[MT_N_WAYS-1 : 0];
    wire [LWMT_N_WAYS*CV_BLK_BASE_WIDTH-1 : 0]   pmcu_mbl_cv_blk_base_out[MT_N_WAYS-1 : 0];
    wire [LWMT_N_WAYS*CV_BLK_NUM_WIDTH-1 : 0]    pmcu_mbl_cv_blk_num[MT_N_WAYS-1 : 0];
    wire [LWMT_N_WAYS*CV_BLK_IDX_WIDTH-1 : 0]    pmcu_mbl_cv_blk_sidx[MT_N_WAYS-1 : 0];
    wire [LWMT_N_WAYS*CV_BLK_IDX_WIDTH-1 : 0]    pmcu_mbl_cv_blk_eidx[MT_N_WAYS-1 : 0];
    wire [LWMT_N_WAYS-1 : 0]                     pmcu_mbl_cv_blk_info_valid[MT_N_WAYS-1 : 0];
    wire [LWMT_N_WAYS*HBM_DATA_WIDTH-1 : 0]      pmcu_mbl_data[MT_N_WAYS-1 : 0];
    wire [LWMT_N_WAYS-1 : 0]                     pmcu_mbl_data_valid[MT_N_WAYS-1 : 0];
    wire [ROW_WIDTH-1 : 0]         pmcu_mt_row[MT_N_WAYS-1 : 0];
    wire [COL_WIDTH-1 : 0]         pmcu_mt_col[MT_N_WAYS-1 : 0];
    wire [VAL_WIDTH-1 : 0]         pmcu_mt_val[MT_N_WAYS-1 : 0];
    wire [MT_N_WAYS-1 : 0]         pmcu_mt_valid;
    wire [MT_N_WAYS-1 : 0]         pmcu_mt_tail;
    wire [MT_O_CREDIT_WIDTH-1 : 0] pmcu_mt_credit[MT_N_WAYS-1 : 0];

    wire [MBL_N_HBM_CHANNELS-1 : 0]  pmcu2mbl_request[MT_N_WAYS-1 : 0];
    wire [MBL_N_HBM_CHANNELS-1 : 0]  pmcu2mbl_grant[MT_N_WAYS-1 : 0];
    wire [MT_N_WAYS-1 : 0]           pmcu2mbl_request_1st;
    wire [MBL_ROW_WIDTH-1 : 0]       pmcu2mbl_row[MT_N_WAYS-1 : 0];
    wire [CV_BLK_OFFSET_WIDTH-1 : 0] pmcu2mbl_cv_blk_offset[MT_N_WAYS-1 : 0];
    wire [CV_BLK_BASE_WIDTH-1 : 0]   pmcu2mbl_cv_blk_base[MT_N_WAYS-1 : 0];
    wire [BURST_WIDTH-1 : 0]         pmcu2mbl_burst_len[MT_N_WAYS-1 : 0];
    wire [LWMT_WAY_WIDTH-1 : 0]      pmcu2mbl_src_lwmt_way[MT_N_WAYS-1 : 0];

    wire [MT_N_WAYS-1 : 0] rra_pmcu2mbl_request[MBL_N_HBM_CHANNELS-1 : 0];
    wire [MT_N_WAYS-1 : 0] rra_pmcu2mbl_grant[MBL_N_HBM_CHANNELS-1 : 0];

    wire [MT_N_WAYS*MT_DATA_WIDTH-1 : 0]     mt_din;
    wire [MT_I_CREDIT_WIDTH-1 : 0]           mt_credit_in;
    wire [MT_N_WAYS*MT_DATA_WIDTH-1 : 0]     mt_dout;
    wire [MT_N_WAYS*MT_O_CREDIT_WIDTH-1 : 0] mt_credit_out;

    wire                                                              postp_output_impm_rvalid;
    wire                                                              postp_output_spmm_finish;
    wire [POSTP_ROW_WIDTH-1 : 0]                                      postp_input_max_row_id;
    wire [31:0]                                                       postp_output_detect_tail;
    wire                                                              postp_input_slave_tvalid;
    wire                                                              postp_output_slave_tready;
    wire [POSTP_STDATA_WIDTH*POSTP_MERGE_WAYS-1 : 0]                  postp_input_slave_tdata;
    wire                                                              postp_output_master_ptrarr_tvalid;
    wire                                                              postp_input_master_ptrarr_tready;
    wire [POSTP_MERGE_WAYS*POSTP_FINAL_ELEM_WIDTH-1 : 0]              postp_output_master_ptrarr;
    wire                                                              postp_output_master_idval_tvalid;
    wire                                                              postp_input_master_idval_tready;
    wire [POSTP_MERGE_WAYS*(POSTP_COL_WIDTH+POSTP_VALUE_WIDTH)-1 : 0] postp_output_master_idval;

    reg  [MT_I_CREDIT_WIDTH-1 : 0]                                    postp_credit_to_mt;

    genvar genvar_i;
    genvar genvar_j;


    assign o_cycles_lsb = cycles_full[CYCLE_HALF_WIDTH-1 : 0];
    assign o_cycles_msb = cycles_full[CYCLE_WIDTH-1 : CYCLE_HALF_WIDTH];

    assign o_mal_row_pointers_request = mal_row_pointers_request;
    assign o_mal_cv_tuples_request = mal_cv_tuples_request;
    assign o_mal_cv_blk_info_request = mal_cv_blk_info_request;

    generate
        for (genvar_i = 0; genvar_i < MBL_N_HBM_CHANNELS; genvar_i = genvar_i + 1) begin
            assign o_mbl_hbm_addr[genvar_i*HBM_ADDR_WIDTH +: HBM_ADDR_WIDTH] = mbl_hbm_addr[genvar_i];
            assign o_mbl_hbm_addr_valid[genvar_i] = mbl_hbm_addr_valid[genvar_i];
            assign o_mbl_hbm_data_request[genvar_i] = mbl_hbm_data_request[genvar_i];
        end
    endgenerate

    assign o_mc_rptr_tdata = postp_output_master_ptrarr;
    assign o_mc_rptr_tvalid = postp_output_master_ptrarr_tvalid;
    assign o_mc_cv_tdata = postp_output_master_idval;
    assign o_mc_cv_tvalid = postp_output_master_idval_tvalid;


    ////// matrix A loader

    assign mal_row_pointers = i_mal_row_pointers;
    assign mal_row_pointers_valid = i_mal_row_pointers_valid;
    assign mal_cv_tuples = i_mal_cv_tuples;
    assign mal_cv_tuples_valid = i_mal_cv_tuples_valid;
    assign mal_cv_blk_info = i_mal_cv_blk_info;
    assign mal_cv_blk_info_valid = i_mal_cv_blk_info_valid;
    assign mal_rows_request = &pmcu_mal_row_request;
    assign mal_cols_request = &pmcu_mal_col_request;
    // col fifos and val fifos in PMCUs have the same size and the same behavior; otherwise:
    // assign mal_vals_request = &pmcu_mal_val_request;
    assign mal_vals_request = mal_cols_request;

    MatrixALoader #(
                    .HBM_DATA_WIDTH(HBM_DATA_WIDTH),
                    .RPTR_WIDTH(RPTR_WIDTH),
                    .ROW_WIDTH(ROW_WIDTH),
                    .COL_WIDTH(COL_WIDTH),
                    .VAL_WIDTH(VAL_WIDTH),
                    .CV_WIDTH(CV_WIDTH),
                    .VAL_LSB(VAL_LSB),
                    .COL_LSB(COL_LSB),
                    .CV_BLK_INFO_WIDTH(CV_BLK_INFO_WIDTH),
                    .MT_N_WAYS(MT_N_WAYS))
    matrix_a_loader (
                     .clk(clk),
                     .i_rst(i_rst),
                     ////// interface to HBM controller
                     .i_row_pointers(mal_row_pointers),
                     .i_row_pointers_valid(mal_row_pointers_valid),
                     .o_row_pointers_request(mal_row_pointers_request),
                     .i_cv_tuples(mal_cv_tuples),
                     .i_cv_tuples_valid(mal_cv_tuples_valid),
                     .o_cv_tuples_request(mal_cv_tuples_request),
                     .i_cv_blk_info(mal_cv_blk_info),
                     .i_cv_blk_info_valid(mal_cv_blk_info_valid),
                     .o_cv_blk_info_request(mal_cv_blk_info_request),
                     ////// interface to PMCUs
                     .i_rows_request(mal_rows_request),
                     .o_rows(mal_rows),
                     .o_rows_valid(mal_rows_valid),
                     .o_rows_last(mal_rows_last),
                     .i_cols_request(mal_cols_request),
                     .o_cols(mal_cols),
                     .o_cols_valid(mal_cols_valid),
                     .i_vals_request(mal_vals_request),
                     .o_vals(mal_vals),
                     .o_vals_valid(mal_vals_valid),
                     .o_cols_vals_last(mal_cols_vals_last));


    ////// matrix B loaders

    for (genvar_i = 0; genvar_i < MBL_N_HBM_CHANNELS; genvar_i = genvar_i + 1) begin
        assign mbl_hbm_addr_request[genvar_i] = i_mbl_hbm_addr_request[genvar_i];
        assign mbl_hbm_data[genvar_i] = i_mbl_hbm_data[genvar_i*HBM_DATA_WIDTH +: HBM_DATA_WIDTH];
        assign mbl_hbm_data_valid[genvar_i] = i_mbl_hbm_data_valid[genvar_i];
        // mbl_request, mbl_request_1st, mbl_request_src, mbl_row,
        // mbl_cv_blk_offset, mbl_cv_blk_base_in, mbl_burst_len will be set below

        MatrixBLoader #(
                        .MBL_ID(genvar_i),
                        .HBM_DATA_WIDTH(HBM_DATA_WIDTH),
                        .HBM_ADDR_WIDTH(HBM_ADDR_WIDTH),
                        .RPTR_WIDTH(RPTR_WIDTH),
                        .ROW_WIDTH(MBL_ROW_WIDTH),
                        .COL_WIDTH(COL_WIDTH),
                        .VAL_WIDTH(VAL_WIDTH),
                        .CV_WIDTH(CV_WIDTH),
                        .VAL_LSB(VAL_LSB),
                        .COL_LSB(COL_LSB),
                        .NNZ_MAX(NNZ_MAX),
                        .ROW_NNZ_MAX(ROW_NNZ_MAX),
                        .ROW_NUM_MAX(ROW_NUM_MAX),
                        .BURST_WIDTH(BURST_WIDTH),
                        .CV_BLK_SIZE(CV_BLK_SIZE),
                        .CV_BLK_IDX_WIDTH(CV_BLK_IDX_WIDTH),
                        .CV_BLK_NUM_MAX(CV_BLK_NUM_MAX),
                        .CV_BLK_NUM_WIDTH(CV_BLK_NUM_WIDTH),
                        .CV_BLK_OFFSET_WIDTH(CV_BLK_OFFSET_WIDTH),
                        .CV_BLK_BASE_WIDTH(CV_BLK_BASE_WIDTH),
                        .RPTR_BLK_SIZE(RPTR_BLK_SIZE),
                        .RPTR_BLK_IDX_WIDTH(RPTR_BLK_IDX_WIDTH),
                        .SRC_WIDTH(MBL_REQUEST_SRC_WIDTH),
                        .SRC_NUM(MBL_REQUEST_SRC_NUM),
                        .RPTR_CACHE_ADDR_WIDTH(RPTR_CACHE_ADDR_WIDTH),
                        .RPTR_CACHE_INDEX_WIDTH(RPTR_CACHE_INDEX_WIDTH),
                        .RPTR_CACHE_TAG_WIDTH(RPTR_CACHE_TAG_WIDTH),
                        .RPTR_CACHE_N_WAYS(RPTR_CACHE_N_WAYS),
                        .CV_CACHE_ADDR_WIDTH(CV_CACHE_ADDR_WIDTH),
                        .CV_CACHE_INDEX_WIDTH(CV_CACHE_INDEX_WIDTH),
                        .CV_CACHE_TAG_WIDTH(CV_CACHE_TAG_WIDTH),
                        .CV_CACHE_N_WAYS(CV_CACHE_N_WAYS))
        matrix_b_loader (
                         .clk(clk),
                         .i_rst(i_rst),
                         ////// interface to HBM controller
                         .i_hbm_addr_request(mbl_hbm_addr_request[genvar_i]),
                         .o_hbm_addr(mbl_hbm_addr[genvar_i]),
                         .o_hbm_addr_valid(mbl_hbm_addr_valid[genvar_i]),
                         .i_hbm_data(mbl_hbm_data[genvar_i]),
                         .i_hbm_data_valid(mbl_hbm_data_valid[genvar_i]),
                         .o_hbm_data_request(mbl_hbm_data_request[genvar_i]),
                         ////// interface to PMCUs
                         .i_request(mbl_request[genvar_i]),
                         .i_request_1st(mbl_request_1st[genvar_i]),
                         .i_request_src(mbl_request_src[genvar_i]),
                         .i_row(mbl_row[genvar_i]),
                         .i_cv_blk_offset(mbl_cv_blk_offset[genvar_i]),
                         .i_cv_blk_base(mbl_cv_blk_base_in[genvar_i]),
                         .i_burst_len(mbl_burst_len[genvar_i]),
                         .o_ready(mbl_ready[genvar_i]),
                         .o_cv_blk_base(mbl_cv_blk_base_out[genvar_i]),
                         .o_cv_blk_num(mbl_cv_blk_num[genvar_i]),
                         .o_cv_blk_sidx(mbl_cv_blk_sidx[genvar_i]),
                         .o_cv_blk_eidx(mbl_cv_blk_eidx[genvar_i]),
                         .o_cv_blk_info_valid(mbl_cv_blk_info_valid[genvar_i]),
                         .o_data(mbl_data[genvar_i]),
                         .o_data_valid(mbl_data_valid[genvar_i]));
    end


    ////// connect MBL_N_HBM_CHANNELS matrix B loaders with MT_N_WAYS PMCUs
    ////// PMCUs => matrix B loaders

    // for each PMCU, select one among LWMT_N_WAYS requesters

    generate
        for (genvar_i = 0; genvar_i < MT_N_WAYS; genvar_i = genvar_i + 1) begin
            localparam STATE_PMCU2MBL_STAGE1 = 1'b0;
            localparam STATE_PMCU2MBL_STAGE2 = 1'b1;

            wire [LWMT_N_WAYS-1 : 0]         rra_pmcu2mbl_stage1_request;
            wire [LWMT_N_WAYS-1 : 0]         rra_pmcu2mbl_stage1_grant;

            reg  [MBL_N_HBM_CHANNELS-1 : 0]  pmcu2mbl_stage2_request;
            reg                              pmcu2mbl_stage2_request_1st;
            reg  [ROW_WIDTH-1 : 0]           pmcu2mbl_stage2_row;
            reg  [CV_BLK_OFFSET_WIDTH-1 : 0] pmcu2mbl_stage2_cv_blk_offset;
            reg  [CV_BLK_BASE_WIDTH-1 : 0]   pmcu2mbl_stage2_cv_blk_base;
            reg  [BURST_WIDTH-1 : 0]         pmcu2mbl_stage2_burst_len;
            reg  [LWMT_WAY_WIDTH-1 : 0]      pmcu2mbl_stage2_src_lwmt_way;

            reg  [MBL_N_HBM_CHANNELS-1 : 0]  pmcu2mbl_stage2_request_reg;
            reg                              pmcu2mbl_stage2_request_1st_reg;
            reg  [MBL_ROW_WIDTH-1 : 0]       pmcu2mbl_stage2_row_reg;
            reg  [CV_BLK_OFFSET_WIDTH-1 : 0] pmcu2mbl_stage2_cv_blk_offset_reg;
            reg  [CV_BLK_BASE_WIDTH-1 : 0]   pmcu2mbl_stage2_cv_blk_base_reg;
            reg  [BURST_WIDTH-1 : 0]         pmcu2mbl_stage2_burst_len_reg;
            reg  [LWMT_WAY_WIDTH-1 : 0]      pmcu2mbl_stage2_src_lwmt_way_reg;

            wire                             pmcu2mbl_stage2_grant;

            reg                              state_pmcu2mbl;

            integer i;


            assign pmcu2mbl_request[genvar_i] = pmcu2mbl_stage2_request_reg;
            assign pmcu2mbl_request_1st[genvar_i] = pmcu2mbl_stage2_request_1st_reg;
            assign pmcu2mbl_row[genvar_i] = pmcu2mbl_stage2_row_reg;
            assign pmcu2mbl_cv_blk_offset[genvar_i] = pmcu2mbl_stage2_cv_blk_offset_reg;
            assign pmcu2mbl_cv_blk_base[genvar_i] = pmcu2mbl_stage2_cv_blk_base_reg;
            assign pmcu2mbl_burst_len[genvar_i] = pmcu2mbl_stage2_burst_len_reg;
            assign pmcu2mbl_src_lwmt_way[genvar_i] = pmcu2mbl_stage2_src_lwmt_way_reg;

            assign pmcu2mbl_stage2_grant = |pmcu2mbl_grant[genvar_i];


            always @(posedge clk) begin
                if (i_rst) begin
                    state_pmcu2mbl <= STATE_PMCU2MBL_STAGE1;
                    pmcu2mbl_stage2_request_reg <= 0;
                    pmcu2mbl_stage2_request_1st_reg <= 0;
                    pmcu2mbl_stage2_row_reg <= 0;
                    pmcu2mbl_stage2_cv_blk_offset_reg <= 0;
                    pmcu2mbl_stage2_cv_blk_base_reg <= 0;
                    pmcu2mbl_stage2_burst_len_reg <= 0;
                    pmcu2mbl_stage2_src_lwmt_way_reg <= 0;
                end else begin
                    case (state_pmcu2mbl)
                        STATE_PMCU2MBL_STAGE1: begin
                            pmcu2mbl_stage2_request_reg <= pmcu2mbl_stage2_request;
                            pmcu2mbl_stage2_request_1st_reg <= pmcu2mbl_stage2_request_1st;
                            pmcu2mbl_stage2_row_reg <= pmcu2mbl_stage2_row[$clog2(MBL_N_HBM_CHANNELS) +: MBL_ROW_WIDTH];
                            pmcu2mbl_stage2_cv_blk_offset_reg <= pmcu2mbl_stage2_cv_blk_offset;
                            pmcu2mbl_stage2_cv_blk_base_reg <= pmcu2mbl_stage2_cv_blk_base;
                            pmcu2mbl_stage2_burst_len_reg <= pmcu2mbl_stage2_burst_len;
                            pmcu2mbl_stage2_src_lwmt_way_reg <= pmcu2mbl_stage2_src_lwmt_way;
                            if (|pmcu_mbl_request[genvar_i]) begin
                                state_pmcu2mbl <= STATE_PMCU2MBL_STAGE2;
                            end
                        end
                        default: begin // STATE_PMCU2MBL_STAGE2
                            if (pmcu2mbl_stage2_grant) begin // 2nd stage arbitration granted
                                pmcu2mbl_stage2_request_reg <= 0;
                                state_pmcu2mbl <= STATE_PMCU2MBL_STAGE1;
                            end
                        end
                    endcase
                end
            end


            assign rra_pmcu2mbl_stage1_request = (state_pmcu2mbl == STATE_PMCU2MBL_STAGE1)?
                                                 pmcu_mbl_request[genvar_i] : 0;
            assign pmcu_mbl_grant[genvar_i] = rra_pmcu2mbl_stage1_grant;

            RoundRobinArbiter #(
                                .NUM_INPUT(LWMT_N_WAYS))
            rra_pmcu2mbl_stage1 (
                                 .clk(clk),
                                 .i_rst(i_rst),
                                 .i_request_v(rra_pmcu2mbl_stage1_request),
                                 .o_grant_v(rra_pmcu2mbl_stage1_grant));


            always @(*) begin
                pmcu2mbl_stage2_row = 0;
                pmcu2mbl_stage2_request = 0;
                pmcu2mbl_stage2_request_1st = 0;
                pmcu2mbl_stage2_cv_blk_offset = 0;
                pmcu2mbl_stage2_cv_blk_base = 0;
                pmcu2mbl_stage2_burst_len = 0;
                pmcu2mbl_stage2_src_lwmt_way = 0;
                for (i = 0; i < LWMT_N_WAYS; i = i + 1) begin
                    if (rra_pmcu2mbl_stage1_grant[i]) begin
                        pmcu2mbl_stage2_row = pmcu_mbl_row[genvar_i][i*ROW_WIDTH +: ROW_WIDTH];
                        pmcu2mbl_stage2_request = (MBL_N_HBM_CHANNELS == 1)? 1 : (1 << pmcu2mbl_stage2_row[MBL_HBM_CHANNEL_WIDTH-1 : 0]);
                        pmcu2mbl_stage2_request_1st = pmcu_mbl_request_1st[genvar_i][i];
                        pmcu2mbl_stage2_cv_blk_offset = pmcu_mbl_cv_blk_offset[genvar_i][i*CV_BLK_OFFSET_WIDTH +: CV_BLK_OFFSET_WIDTH];
                        pmcu2mbl_stage2_cv_blk_base = pmcu_mbl_cv_blk_base_in[genvar_i][i*CV_BLK_BASE_WIDTH +: CV_BLK_BASE_WIDTH];
                        pmcu2mbl_stage2_burst_len = pmcu_mbl_burst_len[genvar_i][i*BURST_WIDTH +: BURST_WIDTH];
                        pmcu2mbl_stage2_src_lwmt_way = i;
                    end
                end
            end
        end
    endgenerate

    // for each HBM channel, select one among MT_N_WAYS requesters

    generate
        for (genvar_i = 0; genvar_i < MBL_N_HBM_CHANNELS; genvar_i = genvar_i + 1) begin
            for (genvar_j = 0; genvar_j < MT_N_WAYS; genvar_j = genvar_j + 1) begin
                assign rra_pmcu2mbl_request[genvar_i][genvar_j] = pmcu2mbl_request[genvar_j][genvar_i];
                assign pmcu2mbl_grant[genvar_j][genvar_i] = rra_pmcu2mbl_grant[genvar_i][genvar_j];
            end
        end
    endgenerate

    generate
        for (genvar_i = 0; genvar_i < MBL_N_HBM_CHANNELS; genvar_i = genvar_i + 1) begin
            wire [MT_N_WAYS-1 : 0]           rra_pmcu2mbl_stage2_request;
            wire [MT_N_WAYS-1 : 0]           rra_pmcu2mbl_stage2_grant;

            reg                              pmcu2mbl_request_1st_sel;
            reg  [MBL_ROW_WIDTH-1 : 0]       pmcu2mbl_row_sel;
            reg  [CV_BLK_OFFSET_WIDTH-1 : 0] pmcu2mbl_cv_blk_offset_sel;
            reg  [CV_BLK_BASE_WIDTH-1 : 0]   pmcu2mbl_cv_blk_base_sel;
            reg  [BURST_WIDTH-1 : 0]         pmcu2mbl_burst_len_sel;
            reg  [LWMT_WAY_WIDTH-1 : 0]      pmcu2mbl_src_lwmt_way_sel;
            reg  [MT_WAY_WIDTH-1 : 0]        pmcu2mbl_src_mt_way_sel;

            integer i;

            assign mbl_request[genvar_i] = |rra_pmcu2mbl_stage2_request;
            assign mbl_request_1st[genvar_i] = pmcu2mbl_request_1st_sel;
            assign mbl_request_src[genvar_i] = {pmcu2mbl_src_mt_way_sel, pmcu2mbl_src_lwmt_way_sel};
            assign mbl_row[genvar_i] = pmcu2mbl_row_sel;
            assign mbl_cv_blk_offset[genvar_i] = pmcu2mbl_cv_blk_offset_sel;
            assign mbl_cv_blk_base_in[genvar_i] = pmcu2mbl_cv_blk_base_sel;
            assign mbl_burst_len[genvar_i] = pmcu2mbl_burst_len_sel;

            assign rra_pmcu2mbl_stage2_request = (mbl_ready[genvar_i])? rra_pmcu2mbl_request[genvar_i] : 0;
            assign rra_pmcu2mbl_grant[genvar_i] = rra_pmcu2mbl_stage2_grant;

            RoundRobinArbiter #(
                                .NUM_INPUT(MT_N_WAYS))
            rra_pmcu2mbl_stage2 (
                                 .clk(clk),
                                 .i_rst(i_rst),
                                 .i_request_v(rra_pmcu2mbl_stage2_request),
                                 .o_grant_v(rra_pmcu2mbl_stage2_grant));

            always @(*) begin
                pmcu2mbl_request_1st_sel = 0;
                pmcu2mbl_row_sel = 0;
                pmcu2mbl_cv_blk_offset_sel = 0;
                pmcu2mbl_cv_blk_base_sel = 0;
                pmcu2mbl_burst_len_sel = 0;
                pmcu2mbl_src_lwmt_way_sel = 0;
                pmcu2mbl_src_mt_way_sel = 0;
                for (i = 0; i < MT_N_WAYS; i = i + 1) begin
                    if (rra_pmcu2mbl_stage2_grant[i]) begin
                        pmcu2mbl_request_1st_sel = pmcu2mbl_request_1st[i];
                        pmcu2mbl_row_sel = pmcu2mbl_row[i];
                        pmcu2mbl_cv_blk_offset_sel = pmcu2mbl_cv_blk_offset[i];
                        pmcu2mbl_cv_blk_base_sel = pmcu2mbl_cv_blk_base[i];
                        pmcu2mbl_burst_len_sel = pmcu2mbl_burst_len[i];
                        pmcu2mbl_src_lwmt_way_sel = pmcu2mbl_src_lwmt_way[i];
                        pmcu2mbl_src_mt_way_sel = i;
                    end
                end
            end
        end
    endgenerate


    ////// connect MBL_N_HBM_CHANNELS matrix B loaders with MT_N_WAYS PMCUs
    ////// matrix B loaders => PMCUs

    generate
        for (genvar_i = 0; genvar_i < MT_N_WAYS; genvar_i = genvar_i + 1) begin
            for (genvar_j = 0; genvar_j < LWMT_N_WAYS; genvar_j = genvar_j + 1) begin
                localparam SRC_ID = genvar_i * LWMT_N_WAYS + genvar_j;

                reg  [CV_BLK_BASE_WIDTH-1 : 0] mbl2pmcu_cv_blk_base;
                reg  [CV_BLK_NUM_WIDTH-1 : 0]  mbl2pmcu_cv_blk_num;
                reg  [CV_BLK_IDX_WIDTH-1 : 0]  mbl2pmcu_cv_blk_sidx;
                reg  [CV_BLK_IDX_WIDTH-1 : 0]  mbl2pmcu_cv_blk_eidx;
                reg                            mbl2pmcu_cv_blk_info_valid;
                reg  [HBM_DATA_WIDTH-1 : 0]    mbl2pmcu_data;
                reg                            mbl2pmcu_data_valid;

                integer i;

                assign pmcu_mbl_cv_blk_base_out[genvar_i][genvar_j*CV_BLK_BASE_WIDTH +: CV_BLK_BASE_WIDTH] = mbl2pmcu_cv_blk_base;
                assign pmcu_mbl_cv_blk_num[genvar_i][genvar_j*CV_BLK_NUM_WIDTH +: CV_BLK_NUM_WIDTH] = mbl2pmcu_cv_blk_num;
                assign pmcu_mbl_cv_blk_sidx[genvar_i][genvar_j*CV_BLK_IDX_WIDTH +: CV_BLK_IDX_WIDTH] = mbl2pmcu_cv_blk_sidx;
                assign pmcu_mbl_cv_blk_eidx[genvar_i][genvar_j*CV_BLK_IDX_WIDTH +: CV_BLK_IDX_WIDTH] = mbl2pmcu_cv_blk_eidx;
                assign pmcu_mbl_cv_blk_info_valid[genvar_i][genvar_j] = mbl2pmcu_cv_blk_info_valid;
                assign pmcu_mbl_data[genvar_i][genvar_j*HBM_DATA_WIDTH +: HBM_DATA_WIDTH] = mbl2pmcu_data;
                assign pmcu_mbl_data_valid[genvar_i][genvar_j] = mbl2pmcu_data_valid;

                always @(*) begin
                    mbl2pmcu_cv_blk_base = 0;
                    mbl2pmcu_cv_blk_num = 0;
                    mbl2pmcu_cv_blk_sidx = 0;
                    mbl2pmcu_cv_blk_eidx = 0;
                    mbl2pmcu_cv_blk_info_valid = 0;
                    for (i = 0; i < MBL_N_HBM_CHANNELS; i = i + 1) begin
                        if (mbl_cv_blk_info_valid[i][SRC_ID]) begin
                            mbl2pmcu_cv_blk_base = mbl_cv_blk_base_out[i];
                            mbl2pmcu_cv_blk_num = mbl_cv_blk_num[i];
                            mbl2pmcu_cv_blk_sidx = mbl_cv_blk_sidx[i];
                            mbl2pmcu_cv_blk_eidx = mbl_cv_blk_eidx[i];
                            mbl2pmcu_cv_blk_info_valid = 1;
                        end
                    end
                end

                always @(*) begin
                    mbl2pmcu_data = 0;
                    mbl2pmcu_data_valid = 0;
                    for (i = 0; i < MBL_N_HBM_CHANNELS; i = i + 1) begin
                        if (mbl_data_valid[i][SRC_ID]) begin
                            mbl2pmcu_data = mbl_data[i];
                            mbl2pmcu_data_valid = 1;
                        end
                    end
                end

            end
        end
    endgenerate


    ////// PMCUs

    // col fifos and val fifos in PMCUs have the same size and the same behavior; otherwise:
    // assign mal_cols_transfer = mal_cols_valid && mal_cols_request && mal_vals_request;
    // assign mal_cols_transfer = mal_vals_valid && mal_vals_request && mal_cols_request;
    assign mal_cols_transfer = mal_cols_valid && mal_cols_request;
    assign mal_vals_transfer = mal_cols_transfer;

    for (genvar_i = 0; genvar_i < MT_N_WAYS; genvar_i = genvar_i + 1) begin
        assign pmcu_mal_row[genvar_i] = mal_rows[genvar_i*ROW_WIDTH +: ROW_WIDTH];
        assign pmcu_mal_row_valid[genvar_i] = mal_rows_valid && mal_rows_request;
        assign pmcu_mal_row_last[genvar_i] = mal_rows_last[genvar_i];
        assign pmcu_mal_col[genvar_i] = mal_cols[genvar_i*COL_WIDTH +: COL_WIDTH];
        assign pmcu_mal_col_valid[genvar_i] = mal_cols_transfer;
        assign pmcu_mal_val[genvar_i] = mal_vals[genvar_i*VAL_WIDTH +: VAL_WIDTH];
        assign pmcu_mal_val_valid[genvar_i] = mal_vals_transfer;
        assign pmcu_mal_col_val_last[genvar_i] = mal_cols_vals_last[genvar_i];

        // pmcu_mbl_grant, pmcu_mbl_cv_blk_base_out, pmcu_mbl_cv_blk_num,
        // pmcu_mbl_cv_blk_sidx, pmcu_mbl_cv_blk_eidx, pmcu_mbl_cv_blk_info_valid,
        // pmcu_mbl_data, pmcu_mbl_data_valid have been set above

        assign pmcu_mt_credit[genvar_i] = mt_credit_out[genvar_i*MT_O_CREDIT_WIDTH +: MT_O_CREDIT_WIDTH];

        PMCU #(
               .PMCU_ID(genvar_i),
               .HBM_DATA_WIDTH(HBM_DATA_WIDTH),
               .ROW_WIDTH(ROW_WIDTH),
               .COL_WIDTH(COL_WIDTH),
               .VAL_WIDTH(VAL_WIDTH),
               .CV_WIDTH(CV_WIDTH),
               .VAL_LSB(VAL_LSB),
               .COL_LSB(COL_LSB),
               .MBL_NNZ_MAX(NNZ_MAX),
               .MBL_ROW_NNZ_MAX(ROW_NNZ_MAX),
               .MBL_BURST_WIDTH(BURST_WIDTH),
               .MBL_CV_BLK_SIZE(CV_BLK_SIZE),
               .MBL_CV_BLK_IDX_WIDTH(CV_BLK_IDX_WIDTH),
               .MBL_CV_BLK_NUM_MAX(CV_BLK_NUM_MAX),
               .MBL_CV_BLK_NUM_WIDTH(CV_BLK_NUM_WIDTH),
               .MBL_CV_BLK_OFFSET_WIDTH(CV_BLK_OFFSET_WIDTH),
               .MBL_CV_BLK_BASE_WIDTH(CV_BLK_BASE_WIDTH),
               .MA_FIFO_ADDR_WIDTH(MA_FIFO_ADDR_WIDTH),
               .LWMT_N_WAYS(LWMT_N_WAYS),
               .LWMT_IFIFO_ADDR_WIDTH(LWMT_IFIFO_ADDR_WIDTH),
               .LWMT_OFIFO_ADDR_WIDTH(LWMT_OFIFO_ADDR_WIDTH),
               .MT_MERGE_FIFO_LEN(MT_MERGE_FIFO_LEN),
               .MT_O_CREDIT_WIDTH(MT_O_CREDIT_WIDTH))
        pmat_calcu (
                    .clk(clk),
                    .i_rst(i_rst),
                    // interface to matrix A loader
                    .i_mal_row(pmcu_mal_row[genvar_i]),
                    .i_mal_row_valid(pmcu_mal_row_valid[genvar_i]),
                    .i_mal_row_last(pmcu_mal_row_last[genvar_i]),
                    .o_mal_row_request(pmcu_mal_row_request[genvar_i]),
                    .i_mal_col(pmcu_mal_col[genvar_i]),
                    .i_mal_col_valid(pmcu_mal_col_valid[genvar_i]),
                    .o_mal_col_request(pmcu_mal_col_request[genvar_i]),
                    .i_mal_val(pmcu_mal_val[genvar_i]),
                    .i_mal_val_valid(pmcu_mal_val_valid[genvar_i]),
                    .o_mal_val_request(pmcu_mal_val_request[genvar_i]),
                    .i_mal_col_val_last(pmcu_mal_col_val_last[genvar_i]),
                    // interface to matrix B loader
                    .o_mbl_request(pmcu_mbl_request[genvar_i]),
                    .o_mbl_request_1st(pmcu_mbl_request_1st[genvar_i]),
                    .o_mbl_row(pmcu_mbl_row[genvar_i]),
                    .o_mbl_cv_blk_offset(pmcu_mbl_cv_blk_offset[genvar_i]),
                    .o_mbl_cv_blk_base(pmcu_mbl_cv_blk_base_in[genvar_i]),
                    .o_mbl_burst_len(pmcu_mbl_burst_len[genvar_i]),
                    .i_mbl_grant(pmcu_mbl_grant[genvar_i]),
                    .i_mbl_cv_blk_base(pmcu_mbl_cv_blk_base_out[genvar_i]),
                    .i_mbl_cv_blk_num(pmcu_mbl_cv_blk_num[genvar_i]),
                    .i_mbl_cv_blk_sidx(pmcu_mbl_cv_blk_sidx[genvar_i]),
                    .i_mbl_cv_blk_eidx(pmcu_mbl_cv_blk_eidx[genvar_i]),
                    .i_mbl_cv_blk_info_valid(pmcu_mbl_cv_blk_info_valid[genvar_i]),
                    .i_mbl_data(pmcu_mbl_data[genvar_i]),
                    .i_mbl_data_valid(pmcu_mbl_data_valid[genvar_i]),
                    // interface to merge tree
                    .o_mt_row(pmcu_mt_row[genvar_i]),
                    .o_mt_col(pmcu_mt_col[genvar_i]),
                    .o_mt_val(pmcu_mt_val[genvar_i]),
                    .o_mt_valid(pmcu_mt_valid[genvar_i]),
                    .o_mt_tail(pmcu_mt_tail[genvar_i]),
                    .i_mt_credit(pmcu_mt_credit[genvar_i]));
    end


    ////// merge tree

    generate
        for (genvar_i = 0; genvar_i < MT_N_WAYS; genvar_i = genvar_i + 1) begin
            assign mt_din[genvar_i*MT_DATA_WIDTH+MT_ROW_LSB +: ROW_WIDTH] = pmcu_mt_row[genvar_i];
            assign mt_din[genvar_i*MT_DATA_WIDTH+MT_COL_LSB +: COL_WIDTH] = pmcu_mt_col[genvar_i];
            assign mt_din[genvar_i*MT_DATA_WIDTH+MT_VAL_LSB +: VAL_WIDTH] = pmcu_mt_val[genvar_i];
            assign mt_din[genvar_i*MT_DATA_WIDTH+MT_TAIL_BIT] = pmcu_mt_tail[genvar_i];
            assign mt_din[genvar_i*MT_DATA_WIDTH+MT_VALID_BIT] = pmcu_mt_valid[genvar_i];
        end
    endgenerate

    assign mt_credit_in = postp_credit_to_mt;

    MergeTree #(
                .ROW_WIDTH(ROW_WIDTH),
                .COL_WIDTH(COL_WIDTH),
                .VAL_WIDTH(VAL_WIDTH),
                .DATA_WIDTH(MT_DATA_WIDTH),
                .VAL_LSB(MT_VAL_LSB),
                .COL_LSB(MT_COL_LSB),
                .ROW_LSB(MT_ROW_LSB),
                .TAIL_BIT(MT_TAIL_BIT),
                .VALID_BIT(MT_VALID_BIT),
                .CAS_PIPELINED(MT_CAS_PIPELINED),
                .N_WAYS(MT_N_WAYS),
                .MERGE_FIFO_LEN(MT_MERGE_FIFO_LEN),
                .I_CREDIT_WIDTH(MT_I_CREDIT_WIDTH),
                .O_CREDIT_WIDTH(MT_O_CREDIT_WIDTH),
                .CREDIT_COUNTER_MAX(MT_CREDIT_COUNTER_MAX))
    mt (
        .clk(clk),
        .i_rst(i_rst),
        .i_in(mt_din),
        .i_credit(mt_credit_in),
        .o_out(mt_dout),
        .o_credit(mt_credit_out));


    ////// post-processing unit

    assign postp_input_max_row_id = i_max_row;
    assign postp_input_slave_tvalid = mt_dout[MT_VALID_BIT];
    assign postp_input_slave_tdata = mt_dout;
    assign postp_input_master_ptrarr_tready = i_mc_rptr_tready;
    assign postp_input_master_idval_tready = i_mc_cv_tready;

    PostProcess #(
                  .VALUE_WIDTH(POSTP_VALUE_WIDTH),
                  .ROW_WIDTH(POSTP_ROW_WIDTH),
                  .COL_WIDTH(POSTP_COL_WIDTH),
                  .ISTAIL_WIDTH(POSTP_ISTAIL_WIDTH),
                  .ISVALID_WIDTH(POSTP_ISVALID_WIDTH),
                  .STDATA_WIDTH(POSTP_STDATA_WIDTH),
                  .MERGE_WAYS(POSTP_MERGE_WAYS),
                  .FINAL_ELEM_WIDTH(POSTP_FINAL_ELEM_WIDTH),
                  .VALID_DATA_CNT_WIDTH(POSTP_VALID_DATA_CNT_WIDTH),
                  .AL_FIFO_DEPTH(POSTP_AL_FIFO_DEPTH),
                  .AL_FIFO_CREDIT_WIDTH(POSTP_AL_FIFO_CREDIT_WIDTH),
                  .AL_N_LAYERS(POSTP_AL_N_LAYERS),
                  .COO_FIFO_DEPTH(POSTP_COO_FIFO_DEPTH),
                  .COO_DATA_WIDTH(POSTP_COO_DATA_WIDTH),
                  .COO_FIFO_CREDIT_WIDTH(POSTP_COO_FIFO_CREDIT_WIDTH),
                  .PIPE_LINE_STAGES(POSTP_PIPE_LINE_STAGES),
                  .PIPE_LINE_STAGES2(POSTP_PIPE_LINE_STAGES2),
                  .CAF_FIFO_DEPTH(POSTP_CAF_FIFO_DEPTH),
                  .CAF_CREDIT_WIDTH(POSTP_CAF_CREDIT_WIDTH),
                  .VALUE_INDEX_FIFO_DEPTH(POSTP_VALUE_INDEX_FIFO_DEPTH),
                  .OMI_FIFO_CREDIT_WIDTH(POSTP_OMI_FIFO_CREDIT_WIDTH),
                  .POINTER_FIFO_DEPTH(POSTP_POINTER_FIFO_DEPTH),
                  .OMP_FIFO_CREDIT_WIDTH(POSTP_OMP_FIFO_CREDIT_WIDTH),
                  .DRLI_DEPTH(POSTP_DRLI_DEPTH),
                  .DRL_IN_FIFO_CREDIT_WIDTH(POSTP_DRL_IN_FIFO_CREDIT_WIDTH),
                  .DRLO_DEPTH(POSTP_DRLO_DEPTH),
                  .DRL_OUT_FIFO_CREDIT_WIDTH(POSTP_DRL_OUT_FIFO_CREDIT_WIDTH))
    postp (
           .clk(clk),
           .rst(i_rst),
           .output_impm_rvalid(postp_output_impm_rvalid),
           .output_spmm_finish(postp_output_spmm_finish),
           .input_max_row_id(postp_input_max_row_id),
           .output_detect_tail(postp_output_detect_tail),
           .output_slave_tready(postp_output_slave_tready),
           .input_slave_tvalid(postp_input_slave_tvalid),
           .input_slave_tdata(postp_input_slave_tdata),
           .input_master_idval_tready(postp_input_master_idval_tready),
           .output_master_idval_tvalid(postp_output_master_idval_tvalid),
           .output_master_idval(postp_output_master_idval),
           .input_master_ptrarr_tready(postp_input_master_ptrarr_tready), 
           .output_master_ptrarr_tvalid(postp_output_master_ptrarr_tvalid),
           .output_master_ptrarr(postp_output_master_ptrarr));

    // credit to merge tree
    always @(posedge clk) begin
        if (i_rst) begin
            postp_credit_to_mt <= 0;
        end else begin
            postp_credit_to_mt <= (postp_output_impm_rvalid)? MT_N_WAYS : 0;
        end
    end


    ////// execution cycle counter

    reg  done_flag;
    reg  running_flag;

    always @(posedge clk) begin
        if (i_rst) begin
            done_flag <= 0;
        end else begin
            if (postp_output_detect_tail) begin
                done_flag <= 1;
            end
        end
    end

    always @(posedge clk) begin
        if (i_rst) begin
            running_flag <= 0;
        end else begin
            if (mal_row_pointers_valid || mal_cv_tuples_valid) begin
                running_flag <= 1;
            end
        end
    end

    always @(posedge clk) begin
        if (i_rst) begin
            cycles_full <= 0;
        end else begin
            if (running_flag) begin
                cycles_full <= (done_flag)? cycles_full : (cycles_full + 1);
            end else begin
                cycles_full <= 1;
            end
        end
    end

endmodule
