module PMCU #(
              parameter PMCU_ID = 0,
              ////// data width of each HBM channel
              parameter HBM_DATA_WIDTH = 512,
              ////// matrix data format
              parameter ROW_WIDTH = 32,
              parameter COL_WIDTH = 32,
              parameter VAL_WIDTH = 32,
              parameter CV_WIDTH  = COL_WIDTH + VAL_WIDTH, // CV: column-value tuple
              parameter VAL_LSB   = 0,
              parameter COL_LSB   = VAL_WIDTH,
              ////// matrix B loader:
              // - matrix B:
              //   - maximum number of nonzeros (nnz)
              //   - maximum number of nonzeros (nnz) in a row
              // - burst length max
              // - # of (column, value) tuples (CV tuples) stored in each HBM data block
              // - if the CV tuples of a row is stored in multiple HBM data blocks,
              //   then it may be necessary to send multiple requests to the matrix loader;
              //   to support this, two signals are added:
              //     - # of HBM data blocks: to determine whether more requests are required;
              //     - offset: to determine the starting HBM data block of a request
              parameter MBL_NNZ_MAX             = 16000000,
              parameter MBL_ROW_NNZ_MAX         = 20000,
              parameter MBL_BURST_WIDTH         = 5, // burst length max = 2**(MBL_BURST_WIDTH-1)
              parameter MBL_CV_BLK_SIZE         = HBM_DATA_WIDTH / CV_WIDTH,
              parameter MBL_CV_BLK_IDX_WIDTH    = $clog2(MBL_CV_BLK_SIZE),
              parameter MBL_CV_BLK_NUM_MAX      = (MBL_ROW_NNZ_MAX+MBL_CV_BLK_SIZE-1)/MBL_CV_BLK_SIZE + 1,
              parameter MBL_CV_BLK_NUM_WIDTH    = $clog2(MBL_CV_BLK_NUM_MAX + 1),
              parameter MBL_CV_BLK_OFFSET_WIDTH = $clog2(MBL_CV_BLK_NUM_MAX),
              parameter MBL_CV_BLK_BASE_WIDTH   = $clog2((MBL_NNZ_MAX+MBL_CV_BLK_SIZE-1)/MBL_CV_BLK_SIZE),
              ////// FIFOs storing nonzeros from matrix A loader
              //   - length = 2^MA_FIFO_ADDR_WIDTH
              //   - let n be the maximum number of nonzeros in a row of matrix A
              //   - MA_FIFO_ADDR_WIDTH should be set so that the following condition is satisfied:
              //     (LWMT_N_WAYS + 2^MA_FIFO_ADDR_WIDTH) * MT_N_WAYS > n
              //   - ref: see https://artic-hq.slack.com/archives/C01SGD9B3B3/p1692846401196419
              parameter MA_FIFO_ADDR_WIDTH    = 6,
              ////// lightweight merge tree (LWMT)
              // LWMT_N_WAYS must be a power of 2
              parameter LWMT_N_WAYS           = 4,
              parameter LWMT_IFIFO_ADDR_WIDTH = 3,
              parameter LWMT_OFIFO_ADDR_WIDTH = 10,
              ////// high-performance merge tree (MT)
              // each merge tree way is equipped with
              // 2 input merge FIFOs of length MT_MERGE_FIFO_LEN
              // credit value returned each cycle:
              //   - two merge FIFOs are dequeued    => 2
              //   - only one merge FIFO is dequeued => 1
              //   - otherwise                       => 0
              parameter MT_MERGE_FIFO_LEN     = 4,
              parameter MT_O_CREDIT_WIDTH     = $clog2(2 + 1))
    (
     input  wire clk,
     input  wire i_rst,
     // interface to matrix A loader
     input  wire [ROW_WIDTH-1 : 0] i_mal_row,
     input  wire                   i_mal_row_valid,
     input  wire                   i_mal_row_last,
     output wire                   o_mal_row_request,
     input  wire [COL_WIDTH-1 : 0] i_mal_col,
     input  wire                   i_mal_col_valid,
     output wire                   o_mal_col_request,
     input  wire [VAL_WIDTH-1 : 0] i_mal_val,
     input  wire                   i_mal_val_valid,
     output wire                   o_mal_val_request,
     input  wire                   i_mal_col_val_last,
     // interface to matrix B loader
     output wire [LWMT_N_WAYS-1 : 0]                         o_mbl_request,
     output wire [LWMT_N_WAYS-1 : 0]                         o_mbl_request_1st,
     output wire [LWMT_N_WAYS*ROW_WIDTH-1 : 0]               o_mbl_row,
     output wire [LWMT_N_WAYS*MBL_CV_BLK_OFFSET_WIDTH-1 : 0] o_mbl_cv_blk_offset,
     output wire [LWMT_N_WAYS*MBL_CV_BLK_BASE_WIDTH-1 : 0]   o_mbl_cv_blk_base,
     output wire [LWMT_N_WAYS*MBL_BURST_WIDTH-1 : 0]         o_mbl_burst_len,
     input  wire [LWMT_N_WAYS-1 : 0]                         i_mbl_grant,
     input  wire [LWMT_N_WAYS*MBL_CV_BLK_BASE_WIDTH-1 : 0]   i_mbl_cv_blk_base,
     input  wire [LWMT_N_WAYS*MBL_CV_BLK_NUM_WIDTH-1 : 0]    i_mbl_cv_blk_num,
     input  wire [LWMT_N_WAYS*MBL_CV_BLK_IDX_WIDTH-1 : 0]    i_mbl_cv_blk_sidx,
     input  wire [LWMT_N_WAYS*MBL_CV_BLK_IDX_WIDTH-1 : 0]    i_mbl_cv_blk_eidx,
     input  wire [LWMT_N_WAYS-1 : 0]                         i_mbl_cv_blk_info_valid,
     input  wire [LWMT_N_WAYS*HBM_DATA_WIDTH-1 : 0]          i_mbl_data,
     input  wire [LWMT_N_WAYS-1 : 0]                         i_mbl_data_valid,
     // interface to merge tree
     output wire [ROW_WIDTH-1 : 0]         o_mt_row,
     output wire [COL_WIDTH-1 : 0]         o_mt_col,
     output wire [VAL_WIDTH-1 : 0]         o_mt_val,
     output wire                           o_mt_valid,
     output wire                           o_mt_tail,
     input  wire [MT_O_CREDIT_WIDTH-1 : 0] i_mt_credit);


    localparam RFIFO_ADDR_WIDTH = 6;


    // pmcu mul:
    //   1. interface to matrix A loader
    wire [ROW_WIDTH-1 : 0] mul_mal_row;
    wire                   mul_mal_row_valid;
    wire                   mul_mal_row_last;
    wire                   mul_mal_row_request;
    wire [COL_WIDTH-1 : 0] mul_mal_col;
    wire                   mul_mal_col_valid;
    wire                   mul_mal_col_request;
    wire [VAL_WIDTH-1 : 0] mul_mal_val;
    wire                   mul_mal_val_valid;
    wire                   mul_mal_val_request;
    wire                   mul_mal_col_val_last;
    //   2. interface to output row index FIFO
    wire [ROW_WIDTH-1 : 0] mul_rfifo_din;
    wire                   mul_rfifo_din_valid;
    wire                   mul_rfifo_ready;
    //   3. interface to matrix B loader
    wire [LWMT_N_WAYS-1 : 0]                         mul_mbl_request;
    wire [LWMT_N_WAYS-1 : 0]                         mul_mbl_request_1st;
    wire [LWMT_N_WAYS*ROW_WIDTH-1 : 0]               mul_mbl_row;
    wire [LWMT_N_WAYS*MBL_CV_BLK_OFFSET_WIDTH-1 : 0] mul_mbl_cv_blk_offset;
    wire [LWMT_N_WAYS*MBL_CV_BLK_BASE_WIDTH-1 : 0]   mul_mbl_cv_blk_base_in;
    wire [LWMT_N_WAYS*MBL_BURST_WIDTH-1 : 0]         mul_mbl_burst_len;
    wire [LWMT_N_WAYS-1 : 0]                         mul_mbl_grant;
    wire [LWMT_N_WAYS*MBL_CV_BLK_BASE_WIDTH-1 : 0]   mul_mbl_cv_blk_base_out;
    wire [LWMT_N_WAYS*MBL_CV_BLK_NUM_WIDTH-1 : 0]    mul_mbl_cv_blk_num;
    wire [LWMT_N_WAYS*MBL_CV_BLK_IDX_WIDTH-1 : 0]    mul_mbl_cv_blk_sidx;
    wire [LWMT_N_WAYS*MBL_CV_BLK_IDX_WIDTH-1 : 0]    mul_mbl_cv_blk_eidx;
    wire [LWMT_N_WAYS-1 : 0]                         mul_mbl_cv_blk_info_valid;
    wire [LWMT_N_WAYS*HBM_DATA_WIDTH-1 : 0]          mul_mbl_data;
    wire [LWMT_N_WAYS-1 : 0]                         mul_mbl_data_valid;
    //   4. interface to pmcu merge
    wire                               mul_merge_ctrl_feedback_prev;
    wire                               mul_merge_ctrl_feedback;
    wire                               mul_merge_ctrl_last_round;
    wire                               mul_merge_ctrl_valid;
    wire                               mul_merge_ctrl_fifo_ready;
    wire [LWMT_N_WAYS*COL_WIDTH-1 : 0] mul_merge_col;
    wire [LWMT_N_WAYS-1 : 0]           mul_merge_col_fbit;
    wire [LWMT_N_WAYS-1 : 0]           mul_merge_col_valid;
    wire [LWMT_N_WAYS-1 : 0]           mul_merge_col_fifo_ready;
    wire [LWMT_N_WAYS*VAL_WIDTH-1 : 0] mul_merge_val;
    wire [LWMT_N_WAYS-1 : 0]           mul_merge_val_valid;
    wire [LWMT_N_WAYS-1 : 0]           mul_merge_val_fifo_ready;

    // pmcu merge
    wire                               merge_ctrl_feedback_prev;
    wire                               merge_ctrl_feedback;
    wire                               merge_ctrl_last_round;
    wire                               merge_ctrl_valid;
    wire                               merge_ctrl_fifo_ready;
    wire [LWMT_N_WAYS*COL_WIDTH-1 : 0] merge_col;
    wire [LWMT_N_WAYS-1 : 0]           merge_col_fbit; // finish bit
    wire [LWMT_N_WAYS-1 : 0]           merge_col_valid;
    wire [LWMT_N_WAYS-1 : 0]           merge_col_fifo_ready;
    wire [LWMT_N_WAYS*VAL_WIDTH-1 : 0] merge_val;
    wire [LWMT_N_WAYS-1 : 0]           merge_val_valid;
    wire [LWMT_N_WAYS-1 : 0]           merge_val_fifo_ready;
    wire [COL_WIDTH-1 : 0]             merge_out_col;
    wire [VAL_WIDTH-1 : 0]             merge_out_val;
    wire                               merge_out_valid;
    wire                               merge_next;
    wire                               merge_tail;
    wire [MT_O_CREDIT_WIDTH-1 : 0]     merge_credit;

    // row index FIFO
    wire                   rfifo_wen;
    wire [ROW_WIDTH-1 : 0] rfifo_din;
    wire                   rfifo_ren;
    wire [ROW_WIDTH-1 : 0] rfifo_dout;
    wire                   rfifo_empty;
    wire                   rfifo_full;


    ////// output signals

    assign o_mal_row_request = mul_mal_row_request;
    assign o_mal_col_request = mul_mal_col_request;
    assign o_mal_val_request = mul_mal_val_request;
    //
    assign o_mbl_request = mul_mbl_request;
    assign o_mbl_request_1st = mul_mbl_request_1st;
    assign o_mbl_row = mul_mbl_row;
    assign o_mbl_cv_blk_offset = mul_mbl_cv_blk_offset;
    assign o_mbl_cv_blk_base = mul_mbl_cv_blk_base_in;
    assign o_mbl_burst_len = mul_mbl_burst_len;
    //
    assign o_mt_row = rfifo_dout;
    assign o_mt_col = merge_out_col;
    assign o_mt_val = merge_out_val;
    assign o_mt_valid = merge_out_valid;
    assign o_mt_tail = merge_tail;


    ////// pmcu mul

    assign mul_mal_row = i_mal_row;
    assign mul_mal_row_valid = i_mal_row_valid;
    assign mul_mal_row_last = i_mal_row_last;
    assign mul_mal_col = i_mal_col;
    assign mul_mal_col_valid = i_mal_col_valid;
    assign mul_mal_val = i_mal_val;
    assign mul_mal_val_valid = i_mal_val_valid;
    assign mul_mal_col_val_last = i_mal_col_val_last;
    //
    assign mul_rfifo_ready = !rfifo_full;
    //
    assign mul_mbl_grant = i_mbl_grant;
    assign mul_mbl_cv_blk_base_out = i_mbl_cv_blk_base;
    assign mul_mbl_cv_blk_num = i_mbl_cv_blk_num;
    assign mul_mbl_cv_blk_sidx = i_mbl_cv_blk_sidx;
    assign mul_mbl_cv_blk_eidx = i_mbl_cv_blk_eidx;
    assign mul_mbl_cv_blk_info_valid = i_mbl_cv_blk_info_valid;
    assign mul_mbl_data = i_mbl_data;
    assign mul_mbl_data_valid = i_mbl_data_valid;
    //
    // assign mul_merge_ready = merge_ready;
    assign mul_merge_ctrl_fifo_ready = merge_ctrl_fifo_ready;
    assign mul_merge_col_fifo_ready = merge_col_fifo_ready;
    assign mul_merge_val_fifo_ready = merge_val_fifo_ready;

    PMCUMul #(
              .PMCU_ID(PMCU_ID),
              .HBM_DATA_WIDTH(HBM_DATA_WIDTH),
              .ROW_WIDTH(ROW_WIDTH),
              .COL_WIDTH(COL_WIDTH),
              .VAL_WIDTH(VAL_WIDTH),
              .CV_WIDTH(CV_WIDTH),
              .VAL_LSB(VAL_LSB),
              .COL_LSB(COL_LSB),
              .MBL_BURST_WIDTH(MBL_BURST_WIDTH),
              .MBL_NNZ_MAX(MBL_NNZ_MAX),
              .MBL_ROW_NNZ_MAX(MBL_ROW_NNZ_MAX),
              .MBL_CV_BLK_SIZE(MBL_CV_BLK_SIZE),
              .MBL_CV_BLK_IDX_WIDTH(MBL_CV_BLK_IDX_WIDTH),
              .MBL_CV_BLK_NUM_MAX(MBL_CV_BLK_NUM_MAX),
              .MBL_CV_BLK_NUM_WIDTH(MBL_CV_BLK_NUM_WIDTH),
              .MBL_CV_BLK_OFFSET_WIDTH(MBL_CV_BLK_OFFSET_WIDTH),
              .MBL_CV_BLK_BASE_WIDTH(MBL_CV_BLK_BASE_WIDTH),
              .MA_FIFO_ADDR_WIDTH(MA_FIFO_ADDR_WIDTH),
              .LWMT_N_WAYS(LWMT_N_WAYS))
    pmcu_mul (
              .clk(clk),
              .i_rst(i_rst),
              // interface to matrix A loader
              .i_mal_row(mul_mal_row),
              .i_mal_row_valid(mul_mal_row_valid),
              .i_mal_row_last(mul_mal_row_last),
              .o_mal_row_request(mul_mal_row_request),
              .i_mal_col(mul_mal_col),
              .i_mal_col_valid(mul_mal_col_valid),
              .o_mal_col_request(mul_mal_col_request),
              .i_mal_val(mul_mal_val),
              .i_mal_val_valid(mul_mal_val_valid),
              .o_mal_val_request(mul_mal_val_request),
              .i_mal_col_val_last(mul_mal_col_val_last),
              // interface to output row index FIFO
              .o_rfifo_din(mul_rfifo_din),
              .o_rfifo_din_valid(mul_rfifo_din_valid),
              .i_rfifo_ready(mul_rfifo_ready),
              // interface to matrix B loader
              .o_mbl_request(mul_mbl_request),
              .o_mbl_request_1st(mul_mbl_request_1st),
              .o_mbl_row(mul_mbl_row),
              .o_mbl_cv_blk_offset(mul_mbl_cv_blk_offset),
              .o_mbl_cv_blk_base(mul_mbl_cv_blk_base_in),
              .o_mbl_burst_len(mul_mbl_burst_len),
              .i_mbl_grant(mul_mbl_grant),
              .i_mbl_cv_blk_base(mul_mbl_cv_blk_base_out),
              .i_mbl_cv_blk_num(mul_mbl_cv_blk_num),
              .i_mbl_cv_blk_sidx(mul_mbl_cv_blk_sidx),
              .i_mbl_cv_blk_eidx(mul_mbl_cv_blk_eidx),
              .i_mbl_cv_blk_info_valid(mul_mbl_cv_blk_info_valid),
              .i_mbl_data(mul_mbl_data),
              .i_mbl_data_valid(mul_mbl_data_valid),
              // interface to pmcu merge
              .o_merge_ctrl_feedback_prev(mul_merge_ctrl_feedback_prev),
              .o_merge_ctrl_feedback(mul_merge_ctrl_feedback),
              .o_merge_ctrl_last_round(mul_merge_ctrl_last_round),
              .o_merge_ctrl_valid(mul_merge_ctrl_valid),
              .i_merge_ctrl_fifo_ready(mul_merge_ctrl_fifo_ready),
              .o_merge_col(mul_merge_col),
              .o_merge_col_fbit(mul_merge_col_fbit),
              .o_merge_col_valid(mul_merge_col_valid),
              .i_merge_col_fifo_ready(mul_merge_col_fifo_ready),
              .o_merge_val(mul_merge_val),
              .o_merge_val_valid(mul_merge_val_valid),
              .i_merge_val_fifo_ready(mul_merge_val_fifo_ready));


    ////// output row index FIFO

    assign rfifo_wen = mul_rfifo_din_valid;
    assign rfifo_din = mul_rfifo_din;
    assign rfifo_ren = merge_next;

    SyncFIFOSRL #(
                  .DATA_WIDTH(ROW_WIDTH),
                  .ADDR_WIDTH(RFIFO_ADDR_WIDTH))
    rfifo (
           .clk(clk),
           .i_rst(i_rst),
           .i_wen(rfifo_wen),
           .i_data(rfifo_din),
           .i_ren(rfifo_ren),
           .o_data(rfifo_dout),
           .o_empty(rfifo_empty),
           .o_full(rfifo_full));


    ////// pmcu merge

    assign merge_ctrl_feedback_prev = mul_merge_ctrl_feedback_prev;
    assign merge_ctrl_feedback = mul_merge_ctrl_feedback;
    assign merge_ctrl_last_round = mul_merge_ctrl_last_round;
    assign merge_ctrl_valid = mul_merge_ctrl_valid;
    assign merge_col = mul_merge_col;
    assign merge_col_fbit = mul_merge_col_fbit;
    assign merge_col_valid = mul_merge_col_valid;
    assign merge_val = mul_merge_val;
    assign merge_val_valid = mul_merge_val_valid;
    assign merge_credit = i_mt_credit;

    PMCUMerge #(
                .PMCU_ID(PMCU_ID),
                .IDX_WIDTH(COL_WIDTH),
                .VAL_WIDTH(VAL_WIDTH),
                .LWMT_N_WAYS(LWMT_N_WAYS),
                .LWMT_IFIFO_ADDR_WIDTH(LWMT_IFIFO_ADDR_WIDTH),
                .LWMT_OFIFO_ADDR_WIDTH(LWMT_OFIFO_ADDR_WIDTH),
                .MT_MERGE_FIFO_LEN(MT_MERGE_FIFO_LEN),
                .MT_O_CREDIT_WIDTH(MT_O_CREDIT_WIDTH))
    pmcu_merge (
                .clk(clk),
                .i_rst(i_rst),
                .i_ctrl_feedback_prev(merge_ctrl_feedback_prev),
                .i_ctrl_feedback(merge_ctrl_feedback),
                .i_ctrl_last_round(merge_ctrl_last_round),
                .i_ctrl_valid(merge_ctrl_valid),
                .o_ctrl_fifo_ready(merge_ctrl_fifo_ready),
                .i_idx(merge_col),
                .i_idx_fbit(merge_col_fbit),
                .i_idx_valid(merge_col_valid),
                .o_idx_fifo_ready(merge_col_fifo_ready),
                .i_val(merge_val),
                .i_val_valid(merge_val_valid),
                .o_val_fifo_ready(merge_val_fifo_ready),
                .o_idx(merge_out_col),
                .o_val(merge_out_val),
                .o_idx_val_valid(merge_out_valid),
                .o_next(merge_next),
                .o_tail(merge_tail),
                .i_credit(merge_credit));

endmodule
