module MainWrapper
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
    parameter MT_CREDIT_COUNTER_MAX  = MT_N_WAYS * MT_MERGE_FIFO_LEN)
    (
     input  wire    clk,
     input  wire    i_rst,
     axis_if.SLAVE  axis_if_mal_rptr,
     axis_if.SLAVE  axis_if_mal_cv,
     axis_if.SLAVE  axis_if_mal_cv_info,
     axis_if.MASTER axis_if_mbl_addr[MBL_N_HBM_CHANNELS],
     axis_if.SLAVE  axis_if_mbl_data[MBL_N_HBM_CHANNELS],
     axis_if.MASTER axis_if_dout[MT_N_WAYS]);


    wire [HBM_DATA_WIDTH-1 : 0]                    mal_row_pointers;
    wire                                           mal_row_pointers_valid;
    wire                                           mal_row_pointers_request;
    wire [HBM_DATA_WIDTH-1 : 0]                    mal_cv_tuples;
    wire                                           mal_cv_tuples_valid;
    wire                                           mal_cv_tuples_request;
    wire [CV_BLK_INFO_WIDTH-1 : 0]                 mal_cv_blk_info;
    wire                                           mal_cv_blk_info_valid;
    wire                                           mal_cv_blk_info_request;

    wire [MBL_N_HBM_CHANNELS-1 : 0]                mbl_hbm_addr_request;
    wire [MBL_N_HBM_CHANNELS*HBM_ADDR_WIDTH-1 : 0] mbl_hbm_addr;
    wire [MBL_N_HBM_CHANNELS-1 : 0]                mbl_hbm_addr_valid;
    wire [MBL_N_HBM_CHANNELS*HBM_DATA_WIDTH-1 : 0] mbl_hbm_data;
    wire [MBL_N_HBM_CHANNELS-1 : 0]                mbl_hbm_data_valid;
    wire [MBL_N_HBM_CHANNELS-1 : 0]                mbl_hbm_data_request;

    wire [MT_N_WAYS*ROW_WIDTH-1 : 0]               mt_row;
    wire [MT_N_WAYS*COL_WIDTH-1 : 0]               mt_col;
    wire [MT_N_WAYS*VAL_WIDTH-1 : 0]               mt_val;
    wire [MT_N_WAYS-1 : 0]                         mt_valid;
    wire [MT_N_WAYS-1 : 0]                         mt_tail;
    wire [MT_N_WAYS*MT_O_CREDIT_WIDTH-1 : 0]       mt_credit;

    genvar genvar_i;


    assign mal_row_pointers = axis_if_mal_rptr.tdata;
    assign mal_row_pointers_valid = axis_if_mal_rptr.tvalid;
    assign axis_if_mal_rptr.tready = mal_row_pointers_request;

    assign mal_cv_tuples = axis_if_mal_cv.tdata;
    assign mal_cv_tuples_valid = axis_if_mal_cv.tvalid;
    assign axis_if_mal_cv.tready = mal_cv_tuples_request;

    assign mal_cv_blk_info = axis_if_mal_cv_info.tdata;
    assign mal_cv_blk_info_valid = axis_if_mal_cv_info.tvalid;
    assign axis_if_mal_cv_info.tready = mal_cv_blk_info_request;


    generate
        for (genvar_i = 0; genvar_i < MBL_N_HBM_CHANNELS; genvar_i = genvar_i + 1) begin
            assign axis_if_mbl_addr[genvar_i].tdata = mbl_hbm_addr[genvar_i*HBM_ADDR_WIDTH +: HBM_ADDR_WIDTH];
            assign axis_if_mbl_addr[genvar_i].tvalid = mbl_hbm_addr_valid[genvar_i];
            assign mbl_hbm_addr_request[genvar_i] = axis_if_mbl_addr[genvar_i].tready;

            assign mbl_hbm_data[genvar_i*HBM_DATA_WIDTH +: HBM_DATA_WIDTH] = axis_if_mbl_data[genvar_i].tdata;
            assign mbl_hbm_data_valid[genvar_i] = axis_if_mbl_data[genvar_i].tvalid;
            assign axis_if_mbl_data[genvar_i].tready = mbl_hbm_data_request[genvar_i];
        end
    endgenerate


    generate
        for (genvar_i = 0; genvar_i < MT_N_WAYS; genvar_i = genvar_i + 1) begin
            localparam OFIFO_DATA_WIDTH = ROW_WIDTH + COL_WIDTH + VAL_WIDTH + 2;
            localparam OFIFO_LEN        = 2 * MT_MERGE_FIFO_LEN;
            localparam OFIFO_ADDR_WIDTH = $clog2(OFIFO_LEN);

            wire                           ofifo_wen;
            wire [OFIFO_DATA_WIDTH-1 : 0]  ofifo_din;
            wire                           ofifo_ren;
            wire [OFIFO_DATA_WIDTH-1 : 0]  ofifo_dout;
            wire                           ofifo_empty;

            wire                           ofifo_valid;

            wire [OFIFO_DATA_WIDTH-1 : 0]  axis_dout_tdata;
            wire                           axis_dout_tvalid;
            wire                           axis_dout_tready;

            reg  [MT_O_CREDIT_WIDTH-1 : 0] ofifo_credit;


            assign axis_if_dout[genvar_i].tdata = axis_dout_tdata;
            assign axis_if_dout[genvar_i].tvalid = axis_dout_tvalid;
            assign axis_dout_tready = axis_if_dout[genvar_i].tready;


            assign axis_dout_tdata = ofifo_dout;
            assign axis_dout_tvalid = ofifo_valid;


            assign ofifo_valid = !ofifo_empty;

            assign ofifo_wen = mt_valid[genvar_i];
            assign ofifo_din[MT_VALID_BIT] = mt_valid[genvar_i];
            assign ofifo_din[MT_TAIL_BIT] = mt_tail[genvar_i];
            assign ofifo_din[MT_ROW_LSB +: ROW_WIDTH] = mt_row[genvar_i*ROW_WIDTH +: ROW_WIDTH];
            assign ofifo_din[MT_COL_LSB +: COL_WIDTH] = mt_col[genvar_i*COL_WIDTH +: COL_WIDTH];
            assign ofifo_din[MT_VAL_LSB +: VAL_WIDTH] = mt_val[genvar_i*VAL_WIDTH +: VAL_WIDTH];
            assign ofifo_ren = ofifo_valid && axis_dout_tready;

            SyncFIFOSRL #(
                          .DATA_WIDTH(OFIFO_DATA_WIDTH),
                          .ADDR_WIDTH(OFIFO_ADDR_WIDTH))
            ofifo (
                   .clk(clk),
                   .i_rst(i_rst),
                   .i_wen(ofifo_wen),
                   .i_data(ofifo_din),
                   .i_ren(ofifo_ren),
                   .o_data(ofifo_dout),
                   .o_empty(ofifo_empty),
                   .o_full());

            assign mt_credit[genvar_i*MT_O_CREDIT_WIDTH +: MT_O_CREDIT_WIDTH] = ofifo_credit;

            always @(posedge clk) begin
                if (i_rst) begin
                    ofifo_credit <= 0;
                end else begin
                    ofifo_credit <= (ofifo_ren)? 1 : 0;
                end
            end
        end
    endgenerate


    Main #(
           .HBM_DATA_WIDTH(HBM_DATA_WIDTH),
           .HBM_ADDR_WIDTH(HBM_ADDR_WIDTH),
           .RPTR_WIDTH(RPTR_WIDTH),
           .ROW_WIDTH(ROW_WIDTH),
           .COL_WIDTH(COL_WIDTH),
           .VAL_WIDTH(VAL_WIDTH),
           .CV_WIDTH(CV_WIDTH),
           .VAL_LSB(VAL_LSB),
           .COL_LSB(COL_LSB),
           .CV_BLK_INFO_WIDTH(CV_BLK_INFO_WIDTH),
           .MBL_N_HBM_CHANNELS(MBL_N_HBM_CHANNELS),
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
           .RPTR_CACHE_ADDR_WIDTH(RPTR_CACHE_ADDR_WIDTH),
           .RPTR_CACHE_INDEX_WIDTH(RPTR_CACHE_INDEX_WIDTH),
           .RPTR_CACHE_TAG_WIDTH(RPTR_CACHE_TAG_WIDTH),
           .RPTR_CACHE_N_WAYS(RPTR_CACHE_N_WAYS),
           .CV_CACHE_ADDR_WIDTH(CV_CACHE_ADDR_WIDTH),
           .CV_CACHE_INDEX_WIDTH(CV_CACHE_INDEX_WIDTH),
           .CV_CACHE_TAG_WIDTH(CV_CACHE_TAG_WIDTH),
           .CV_CACHE_N_WAYS(CV_CACHE_N_WAYS),
           .LWMT_N_WAYS(LWMT_N_WAYS),
           .LWMT_IFIFO_ADDR_WIDTH(LWMT_IFIFO_ADDR_WIDTH),
           .LWMT_OFIFO_ADDR_WIDTH(LWMT_OFIFO_ADDR_WIDTH),
           .MT_DATA_WIDTH(MT_DATA_WIDTH),
           .MT_VAL_LSB(MT_VAL_LSB),
           .MT_COL_LSB(MT_COL_LSB),
           .MT_ROW_LSB(MT_ROW_LSB),
           .MT_TAIL_BIT(MT_TAIL_BIT),
           .MT_VALID_BIT(MT_VALID_BIT),
           .MT_CAS_PIPELINED(MT_CAS_PIPELINED),
           .MT_N_WAYS(MT_N_WAYS),
           .MT_MERGE_FIFO_LEN(MT_MERGE_FIFO_LEN),
           .MT_I_CREDIT_WIDTH(MT_I_CREDIT_WIDTH),
           .MT_O_CREDIT_WIDTH(MT_O_CREDIT_WIDTH),
           .MT_CREDIT_COUNTER_MAX(MT_CREDIT_COUNTER_MAX))
    main_inst (
               .clk(clk),
               .i_rst(i_rst),
               .i_mal_row_pointers(mal_row_pointers),
               .i_mal_row_pointers_valid(mal_row_pointers_valid),
               .o_mal_row_pointers_request(mal_row_pointers_request),
               .i_mal_cv_tuples(mal_cv_tuples),
               .i_mal_cv_tuples_valid(mal_cv_tuples_valid),
               .o_mal_cv_tuples_request(mal_cv_tuples_request),
               .i_mal_cv_blk_info(mal_cv_blk_info),
               .i_mal_cv_blk_info_valid(mal_cv_blk_info_valid),
               .o_mal_cv_blk_info_request(mal_cv_blk_info_request),
               .i_mbl_hbm_addr_request(mbl_hbm_addr_request),
               .o_mbl_hbm_addr(mbl_hbm_addr),
               .o_mbl_hbm_addr_valid(mbl_hbm_addr_valid),
               .i_mbl_hbm_data(mbl_hbm_data),
               .i_mbl_hbm_data_valid(mbl_hbm_data_valid),
               .o_mbl_hbm_data_request(mbl_hbm_data_request),
               .o_mt_row(mt_row),
               .o_mt_col(mt_col),
               .o_mt_val(mt_val),
               .o_mt_valid(mt_valid),
               .o_mt_tail(mt_tail),
               .i_mt_credit(mt_credit));

endmodule
