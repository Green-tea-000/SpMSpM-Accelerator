module PMCUMul #(
                 parameter PMCU_ID = 0,
                 // data width of each HBM channel
                 parameter HBM_DATA_WIDTH = 512,
                 parameter ROW_WIDTH = 32,
                 parameter COL_WIDTH = 32,
                 parameter VAL_WIDTH = 32,
                 parameter CV_WIDTH  = COL_WIDTH + VAL_WIDTH, // CV: column-value tuple
                 parameter VAL_LSB   = 0,
                 parameter COL_LSB   = VAL_WIDTH,
                 // for matrix B loader:
                 //   - burst length max
                 //   - maximum number of nonzeros (nnz) in a row
                 //   - # of (column, value) tuples (CV tuples) stored in each HBM data block
                 //   - if the CV tuples of a row is stored in multiple HBM data blocks,
                 //     then it may be necessary to send multiple requests to the matrix loader;
                 //     to support this, two signals are added:
                 //       - # of HBM data blocks: to determine whether more requests are required;
                 //       - offset: to determine the starting HBM data block of a request
                 parameter MBL_BURST_WIDTH = 5, // burst length max = 2**(MBL_BURST_WIDTH-1)
                 parameter MBL_NNZ_MAX = 16000000,
                 parameter MBL_ROW_NNZ_MAX = 20000,
                 parameter MBL_CV_BLK_SIZE = HBM_DATA_WIDTH / (COL_WIDTH+VAL_WIDTH),
                 parameter MBL_CV_BLK_IDX_WIDTH = $clog2(MBL_CV_BLK_SIZE),
                 parameter MBL_CV_BLK_NUM_MAX = (MBL_ROW_NNZ_MAX+MBL_CV_BLK_SIZE-1)/MBL_CV_BLK_SIZE + 1,
                 parameter MBL_CV_BLK_NUM_WIDTH = $clog2(MBL_CV_BLK_NUM_MAX + 1),
                 parameter MBL_CV_BLK_OFFSET_WIDTH = $clog2(MBL_CV_BLK_NUM_MAX),
                 parameter MBL_CV_BLK_BASE_WIDTH = $clog2((MBL_NNZ_MAX+MBL_CV_BLK_SIZE-1)/MBL_CV_BLK_SIZE),
                 // FIFOs storing nonzeros from matrix A loader
                 //   - length = 2^MA_FIFO_ADDR_WIDTH
                 //   - let n be the maximum number of nonzeros in a row of matrix A
                 //   - MA_FIFO_ADDR_WIDTH should be set so that the following condition is satisfied:
                 //     (LWMT_N_WAYS + 2^MA_FIFO_ADDR_WIDTH) * MT_N_WAYS > n
                 //   - ref: https://artic-hq.slack.com/archives/C01SGD9B3B3/p1692846401196419
                 parameter MA_FIFO_ADDR_WIDTH = 6,
                 // LWMT_N_WAYS must be a power of 2
                 parameter LWMT_N_WAYS = 4)
    (
     input  wire                               clk,
     input  wire                               i_rst,
     // interface to matrix A loader
     input  wire [ROW_WIDTH-1 : 0]             i_mal_row,
     input  wire                               i_mal_row_valid,
     input  wire                               i_mal_row_last,
     output wire                               o_mal_row_request,
     input  wire [COL_WIDTH-1 : 0]             i_mal_col,
     input  wire                               i_mal_col_valid,
     output wire                               o_mal_col_request,
     input  wire [VAL_WIDTH-1 : 0]             i_mal_val,
     input  wire                               i_mal_val_valid,
     output wire                               o_mal_val_request,
     input  wire                               i_mal_col_val_last,
     // interface to output row index FIFO
     output wire [ROW_WIDTH-1 : 0]             o_rfifo_din,
     output wire                               o_rfifo_din_valid,
     input  wire                               i_rfifo_ready,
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
     // interface to pmcu merge
     output wire                               o_merge_ctrl_feedback_prev,
     output wire                               o_merge_ctrl_feedback,
     output wire                               o_merge_ctrl_last_round,
     output wire                               o_merge_ctrl_valid,
     input  wire                               i_merge_ctrl_fifo_ready,
     output wire [LWMT_N_WAYS*COL_WIDTH-1 : 0] o_merge_col,
     output wire [LWMT_N_WAYS-1 : 0]           o_merge_col_fbit,
     output wire [LWMT_N_WAYS-1 : 0]           o_merge_col_valid,
     input  wire [LWMT_N_WAYS-1 : 0]           i_merge_col_fifo_ready,
     output wire [LWMT_N_WAYS*VAL_WIDTH-1 : 0] o_merge_val,
     output wire [LWMT_N_WAYS-1 : 0]           o_merge_val_valid,
     input  wire [LWMT_N_WAYS-1 : 0]           i_merge_val_fifo_ready);


    localparam STATE_INIT0    = 2'h0;
    localparam STATE_INIT1    = 2'h1;
    localparam STATE_READY    = 2'h2;
    localparam STATE_WAIT_MBL = 2'h3;

    localparam LWMT_WAY_COUNTER_WIDTH = $clog2(LWMT_N_WAYS);

    // burst length max = 2**(MBL_BURST_WIDTH-1)
    // current implementation: MB_FIFO_ADDR_WIDTH_L must be equal to (MBL_BURST_WIDTH-1)
    // to support MB_FIFO_ADDR_WIDTH_L larger than (MBL_BURST_WIDTH-1),
    // it is necessary to compare mbfl_credit_counter (or mbfl_credit_counter-1) and (MBL_BURST_WIDTH-1)
    // when setting mbl_burst_len (in interface to matrix B loader)
    localparam MB_FIFO_ADDR_WIDTH_L = MBL_BURST_WIDTH-1; // store data from matrix B loader
    // MB_FIFO_ADDR_WIDTH_S must be larger than MBL_CV_BLK_IDX_WIDTH, so that
    // MBFS (i.e. fifo after data serializer, S = Small) can store
    // all data serialized from an entry of MBFL (i.e. fifo before data serializer, L = Large)
    localparam MB_FIFO_ADDR_WIDTH_S = 4; // store serialized data

    localparam MBFL_DATA_WIDTH = HBM_DATA_WIDTH + MBL_CV_BLK_IDX_WIDTH*2 + 1;
    localparam MBFL_CREDIT_COUNTER_MAX = 2**MB_FIFO_ADDR_WIDTH_L;
    localparam MBFL_CREDIT_COUNTER_WIDTH = $clog2(MBFL_CREDIT_COUNTER_MAX + 1);

    localparam MBFS_DATA_WIDTH = CV_WIDTH + 1;

    // store values from matrix A loader (for each way of lightweight merge tree)
    localparam MAVF_ADDR_WIDTH = 3;

    localparam SER_CREDIT_COUNTER_MAX = 2**MB_FIFO_ADDR_WIDTH_S;
    localparam SER_CREDIT_COUNTER_WIDTH = $clog2(SER_CREDIT_COUNTER_MAX + 1);

    localparam MUL_SYNC_FIFO_ADDR_WIDTH = 4;


    // matrix A row FIFO
    wire                   mar_fifo_wen;
    wire [ROW_WIDTH-1 : 0] mar_fifo_din;
    wire                   mar_fifo_ren;
    wire [ROW_WIDTH-1 : 0] mar_fifo_dout;
    wire                   mar_fifo_empty;
    wire                   mar_fifo_full;

    // matrix A column FIFO
    wire                   mac_fifo_wen;
    wire [COL_WIDTH-1 : 0] mac_fifo_din;
    wire                   mac_fifo_ren;
    wire [COL_WIDTH-1 : 0] mac_fifo_dout;
    wire                   mac_fifo_empty;
    wire                   mac_fifo_full;

    // matrix A value FIFO
    wire                   mav_fifo_wen;
    wire [VAL_WIDTH-1 : 0] mav_fifo_din;
    wire                   mav_fifo_ren;
    wire [VAL_WIDTH-1 : 0] mav_fifo_dout;
    wire                   mav_fifo_empty;
    wire                   mav_fifo_full;

    wire                   ma_fifos_ren;

    reg  [ROW_WIDTH-1 : 0]   mar_reg;
    reg  [COL_WIDTH-1 : 0]   mac_reg;
    reg  [VAL_WIDTH-1 : 0]   mav_reg;
    reg  [ROW_WIDTH-1 : 0]   mar_reg_out;
    reg  [COL_WIDTH-1 : 0]   mac_reg_file[LWMT_N_WAYS-1 : 0];
    reg  [VAL_WIDTH-1 : 0]   mav_reg_file[LWMT_N_WAYS-1 : 0];
    reg  [LWMT_N_WAYS-1 : 0] macv_rf_valid;

    reg  [LWMT_WAY_COUNTER_WIDTH-1 : 0] lwmt_wcounter;
    reg                                 lwmt_feedback;
    reg                                 lwmt_feedback_prev;

    reg  [1:0]             state;

    wire                   ma_data_ready;
    reg                    mar_last_arrived;
    reg                    mac_last_arrived;
    reg                    mav_last_arrived;
    wire                   ma_data_last_arrived;
    reg                    ma_data_all_processed;
    reg                    mbl_start;

    wire [LWMT_N_WAYS*HBM_DATA_WIDTH-1 : 0]       ser_din;
    wire [LWMT_N_WAYS*MBL_CV_BLK_IDX_WIDTH-1 : 0] ser_din_sidx;
    wire [LWMT_N_WAYS*MBL_CV_BLK_IDX_WIDTH-1 : 0] ser_din_eidx;
    wire [LWMT_N_WAYS-1 : 0]                      ser_din_valid;
    wire [LWMT_N_WAYS-1 : 0]                      ser_din_fbit;
    wire [LWMT_N_WAYS-1 : 0]                      ser_din_ren;
    wire [CV_WIDTH-1 : 0]                         ser_dout;
    wire                                          ser_dout_fbit;
    wire [LWMT_N_WAYS-1 : 0]                      ser_dout_valid;
    wire [LWMT_N_WAYS-1 : 0]                      ser_dout_credit;

    wire [LWMT_N_WAYS-1 : 0]                      curr_round_data_all_loaded;

    wire [LWMT_N_WAYS-1 : 0]                      mavf_ready;

    integer i;

    genvar genvar_i;


    ////////////////// interface to matrix A (ma) loader

    // always @(posedge clk) begin
    //     if (PMCU_ID == 1) begin
    //         if (ma_fifos_ren) begin
    //             $display("[pmcu_mul.v] PMCU %0d: (%0d, %0d, %0d)", PMCU_ID,
    //                      mar_fifo_dout, mac_fifo_dout, mav_fifo_dout);
    //         end
    //     end
    // end

    assign o_mal_row_request = !mar_fifo_full;
    assign o_mal_col_request = !mac_fifo_full;
    assign o_mal_val_request = !mav_fifo_full;

    assign ma_fifos_ren = (state == STATE_INIT0 || state == STATE_INIT1) && ma_data_ready;

    // row FIFO
    assign mar_fifo_wen = i_mal_row_valid && !i_mal_row_last;
    assign mar_fifo_din = i_mal_row;
    assign mar_fifo_ren = ma_fifos_ren;

    SyncFIFOSRL #(
                  .DATA_WIDTH(ROW_WIDTH),
                  .ADDR_WIDTH(MA_FIFO_ADDR_WIDTH))
    mar_fifo (
              .clk(clk),
              .i_rst(i_rst),
              .i_wen(mar_fifo_wen),
              .i_data(mar_fifo_din),
              .i_ren(mar_fifo_ren),
              .o_data(mar_fifo_dout),
              .o_empty(mar_fifo_empty),
              .o_full(mar_fifo_full));


    // column FIFO
    assign mac_fifo_wen = i_mal_col_valid && !i_mal_col_val_last;
    assign mac_fifo_din = i_mal_col;
    assign mac_fifo_ren = ma_fifos_ren;

    SyncFIFOSRL #(
                  .DATA_WIDTH(COL_WIDTH),
                  .ADDR_WIDTH(MA_FIFO_ADDR_WIDTH))
    mac_fifo (
              .clk(clk),
              .i_rst(i_rst),
              .i_wen(mac_fifo_wen),
              .i_data(mac_fifo_din),
              .i_ren(mac_fifo_ren),
              .o_data(mac_fifo_dout),
              .o_empty(mac_fifo_empty),
              .o_full(mac_fifo_full));


    // value FIFO
    assign mav_fifo_wen = i_mal_val_valid && !i_mal_col_val_last;
    assign mav_fifo_din = i_mal_val;
    assign mav_fifo_ren = ma_fifos_ren;

    SyncFIFOSRL #(
                  .DATA_WIDTH(VAL_WIDTH),
                  .ADDR_WIDTH(MA_FIFO_ADDR_WIDTH))
    mav_fifo (
              .clk(clk),
              .i_rst(i_rst),
              .i_wen(mav_fifo_wen),
              .i_data(mav_fifo_din),
              .i_ren(mav_fifo_ren),
              .o_data(mav_fifo_dout),
              .o_empty(mav_fifo_empty),
              .o_full(mav_fifo_full));


    ////////////////// state machine

    assign ma_data_ready = !mar_fifo_empty && !mac_fifo_empty && !mav_fifo_empty;
    assign ma_data_last_arrived = mar_last_arrived && mac_last_arrived && mav_last_arrived;

    always @(posedge clk) begin
        if (i_rst) begin
            mar_last_arrived <= 0;
            mac_last_arrived <= 0;
            mav_last_arrived <= 0;
        end else begin
            if (i_mal_row_valid && i_mal_row_last) begin
                mar_last_arrived <= 1;
            end else if (state == STATE_INIT0) begin
                mar_last_arrived <= 0;
            end

            if (i_mal_col_valid && i_mal_col_val_last) begin
                mac_last_arrived <= 1;
            end else if (state == STATE_INIT0) begin
                mac_last_arrived <= 0;
            end

            if (i_mal_val_valid && i_mal_col_val_last) begin
                mav_last_arrived <= 1;
            end else if (state == STATE_INIT0) begin
                mav_last_arrived <= 0;
            end
        end
    end

    always @(posedge clk) begin
        if (i_rst) begin
            mar_reg <= 0;
            mac_reg <= 0;
            mav_reg <= 0;
            mar_reg_out <= 0;
            for (i = 0; i < LWMT_N_WAYS; i = i + 1) begin
                mac_reg_file[i] <= 0;
                mav_reg_file[i] <= 0;
            end
            macv_rf_valid <= 0;
            lwmt_wcounter <= 0;
            lwmt_feedback <= 0;
            lwmt_feedback_prev <= 0;
            ma_data_all_processed <= 0;
            mbl_start <= 0;
            state <= STATE_INIT0;
        end else begin
            case (state)
                STATE_INIT0: begin
                    mar_reg <= mar_fifo_dout;
                    mac_reg <= mac_fifo_dout;
                    mav_reg <= mav_fifo_dout;

                    macv_rf_valid <= 0;

                    lwmt_wcounter <= 0;
                    lwmt_feedback <= 0;
                    lwmt_feedback_prev <= 0;

                    ma_data_all_processed <= 0;

                    if (ma_data_ready) begin
                        state <= STATE_INIT1;
                    end
                end
                STATE_INIT1: begin
                    if (ma_data_ready) begin
                        mar_reg <= mar_fifo_dout;
                        mac_reg <= mac_fifo_dout;
                        mav_reg <= mav_fifo_dout;

                        mar_reg_out <= mar_reg;
                        mac_reg_file[lwmt_wcounter] <= mac_reg;
                        mav_reg_file[lwmt_wcounter] <= mav_reg;
                        macv_rf_valid[lwmt_wcounter] <= 1;
                        lwmt_wcounter <= lwmt_wcounter + 1;

                        if (mar_reg != mar_fifo_dout) begin
                            lwmt_feedback_prev <= lwmt_feedback;
                            lwmt_feedback <= 0;
                            state <= STATE_READY;
                        end else if ((lwmt_feedback && (lwmt_wcounter == LWMT_N_WAYS-2)) ||
                                     (!lwmt_feedback && (lwmt_wcounter == LWMT_N_WAYS-1))) begin
                            lwmt_feedback_prev <= lwmt_feedback;
                            lwmt_feedback <= 1;
                            state <= STATE_READY;
                        end
                    end else if (ma_data_last_arrived) begin // all data of matrix A have arrived
                        mar_reg_out <= mar_reg;
                        mac_reg_file[lwmt_wcounter] <= mac_reg;
                        mav_reg_file[lwmt_wcounter] <= mav_reg;
                        macv_rf_valid[lwmt_wcounter] <= 1;
                        lwmt_wcounter <= lwmt_wcounter + 1;

                        lwmt_feedback_prev <= lwmt_feedback;
                        lwmt_feedback <= 0;

                        ma_data_all_processed <= 1;

                        state <= STATE_READY;
                    end
                end
                STATE_READY: begin
                    if (i_merge_ctrl_fifo_ready && i_rfifo_ready && (&mavf_ready)) begin
                        mbl_start <= 1;
                        state <= STATE_WAIT_MBL;
                    end
                end
                default: begin // STATE_WAIT_MBL
                    lwmt_wcounter <= 0;

                    mbl_start <= 0;

                    // return to STATE_INIT1 to start a new round
                    // or to STATE_INIT0 in case this is the last round
                    if (&curr_round_data_all_loaded) begin
                        macv_rf_valid <= 0;
                        state <= (ma_data_all_processed)? STATE_INIT0 : STATE_INIT1;
                    end
                end
            endcase
        end
    end


    ////////////////// interface to output row index FIFO
    
    assign o_rfifo_din = mar_reg_out;
    assign o_rfifo_din_valid = mbl_start && !lwmt_feedback;


    ////////////////// interface to matrix B (mb) loader

    generate
        for (genvar_i = 0; genvar_i < LWMT_N_WAYS; genvar_i = genvar_i + 1) begin
            localparam STATE_MBL_IDLE          = 3'h0;
            localparam STATE_MBL_REQUEST_1ST   = 3'h1;
            localparam STATE_MBL_REQUEST_NEXT  = 3'h2;
            localparam STATE_MBL_WAIT_BLK_INFO = 3'h3;
            localparam STATE_MBL_WAIT_BLK_DATA = 3'h4;
            localparam STATE_MBL_FINISH        = 3'h5;
            localparam STATE_MBL_JOIN          = 3'h6;
            localparam STATE_MBL_RESET         = 3'h7;

            reg  [2:0]                         state_mbl;

            wire                               mbl_grant;
            wire [MBL_CV_BLK_BASE_WIDTH-1 : 0] mbl_cv_blk_base;
            wire [MBL_CV_BLK_NUM_WIDTH-1 : 0]  mbl_cv_blk_num;
            wire [MBL_CV_BLK_IDX_WIDTH-1 : 0]  mbl_cv_blk_sidx;
            wire [MBL_CV_BLK_IDX_WIDTH-1 : 0]  mbl_cv_blk_eidx;
            wire                               mbl_cv_blk_info_valid;
            wire [HBM_DATA_WIDTH-1 : 0]        mbl_data;
            wire                               mbl_data_valid;

            // # of HBM data blocks of (column, value) tuples that will be loaded for current request
            reg  [MBL_BURST_WIDTH-1 : 0]       mbl_burst_len;

            // information for loading (column, value) tuples of current rows
            //   - base address
            //   - number of HBM data blocks
            //   - start index in first HBM data block
            //   - end index in last HBM data block
            reg  [MBL_CV_BLK_BASE_WIDTH-1 : 0] blk_base;
            reg  [MBL_CV_BLK_NUM_WIDTH-1 : 0]  blk_num;
            reg  [MBL_CV_BLK_IDX_WIDTH-1 : 0]  blk_sidx;
            reg  [MBL_CV_BLK_IDX_WIDTH-1 : 0]  blk_eidx;

            reg  [MBL_BURST_WIDTH-1 : 0]       blk_counter;
            reg  [MBL_CV_BLK_NUM_WIDTH-1 : 0]  blk_num_got;
            reg  [MBL_CV_BLK_NUM_WIDTH-1 : 0]  blk_num_remained;

            reg  [MBFL_CREDIT_COUNTER_WIDTH-1 : 0] mbfl_credit_counter;

            wire [MBL_CV_BLK_IDX_WIDTH-1 : 0] mbfl_sidx;
            wire [MBL_CV_BLK_IDX_WIDTH-1 : 0] mbfl_eidx;

            wire                              mbfl_padding;
            wire [HBM_DATA_WIDTH-1 : 0]       mbfl_padding_data;
            wire [MBL_CV_BLK_IDX_WIDTH-1 : 0] mbfl_padding_sidx;
            wire [MBL_CV_BLK_IDX_WIDTH-1 : 0] mbfl_padding_eidx;

            wire                              mbfl_wen;
            wire [MBFL_DATA_WIDTH-1 : 0]      mbfl_din;
            wire                              mbfl_ren;
            wire [MBFL_DATA_WIDTH-1 : 0]      mbfl_dout;
            wire                              mbfl_empty;

            wire [HBM_DATA_WIDTH-1 : 0]       mbfl_dout_data;
            wire [MBL_CV_BLK_IDX_WIDTH-1 : 0] mbfl_dout_sidx;
            wire [MBL_CV_BLK_IDX_WIDTH-1 : 0] mbfl_dout_eidx;
            wire                              mbfl_dout_fbit;

            reg                               mb_data_all_loaded;


            // from matrix B data loader
            assign mbl_grant = i_mbl_grant[genvar_i];
            assign mbl_cv_blk_base = i_mbl_cv_blk_base[genvar_i*MBL_CV_BLK_BASE_WIDTH +: MBL_CV_BLK_BASE_WIDTH];
            assign mbl_cv_blk_num = i_mbl_cv_blk_num[genvar_i*MBL_CV_BLK_NUM_WIDTH +: MBL_CV_BLK_NUM_WIDTH];
            assign mbl_cv_blk_sidx = i_mbl_cv_blk_sidx[genvar_i*MBL_CV_BLK_IDX_WIDTH +: MBL_CV_BLK_IDX_WIDTH];
            assign mbl_cv_blk_eidx = i_mbl_cv_blk_eidx[genvar_i*MBL_CV_BLK_IDX_WIDTH +: MBL_CV_BLK_IDX_WIDTH];
            assign mbl_cv_blk_info_valid = i_mbl_cv_blk_info_valid[genvar_i];
            assign mbl_data = i_mbl_data[genvar_i*HBM_DATA_WIDTH +: HBM_DATA_WIDTH];
            assign mbl_data_valid = i_mbl_data_valid[genvar_i];


            // to matrix B data loader
            assign o_mbl_request[genvar_i] = ((state_mbl == STATE_MBL_REQUEST_1ST) ||
                                              (state_mbl == STATE_MBL_REQUEST_NEXT)) &&
                                             (mbl_burst_len > 0);
            assign o_mbl_request_1st[genvar_i] = (state_mbl == STATE_MBL_REQUEST_1ST);
            assign o_mbl_row[genvar_i*ROW_WIDTH +: ROW_WIDTH] = mac_reg_file[genvar_i];
            assign o_mbl_cv_blk_offset[genvar_i*MBL_CV_BLK_OFFSET_WIDTH +: MBL_CV_BLK_OFFSET_WIDTH] = blk_num_got;
            assign o_mbl_cv_blk_base[genvar_i*MBL_CV_BLK_BASE_WIDTH +: MBL_CV_BLK_BASE_WIDTH] = blk_base;
            assign o_mbl_burst_len[genvar_i*MBL_BURST_WIDTH +: MBL_BURST_WIDTH] = mbl_burst_len;


            // to data serializer
            assign ser_din[genvar_i*HBM_DATA_WIDTH +: HBM_DATA_WIDTH] = mbfl_dout_data;
            assign ser_din_sidx[genvar_i*MBL_CV_BLK_IDX_WIDTH +: MBL_CV_BLK_IDX_WIDTH] = mbfl_dout_sidx;
            assign ser_din_eidx[genvar_i*MBL_CV_BLK_IDX_WIDTH +: MBL_CV_BLK_IDX_WIDTH] = mbfl_dout_eidx;
            assign ser_din_valid[genvar_i] = !mbfl_empty;
            assign ser_din_fbit[genvar_i] = mbfl_dout_fbit;


            // control signal
            assign curr_round_data_all_loaded[genvar_i] = mb_data_all_loaded;


            always @(posedge clk) begin
                if (i_rst) begin
                    state_mbl <= STATE_MBL_IDLE;
                    mbl_burst_len <= 0;
                    blk_base <= 0;
                    blk_num <= 0;
                    blk_sidx <= 0;
                    blk_eidx <= 0;
                    blk_counter <= 0;
                    blk_num_got <= 0;
                    blk_num_remained <= 0;
                    mb_data_all_loaded <= 0;
                end else begin
                    case (state_mbl)
                        STATE_MBL_IDLE: begin
                            mbl_burst_len <= 0;

                            blk_base <= 0;
                            blk_num <= 0;
                            blk_sidx <= 0;
                            blk_eidx <= 0;

                            blk_counter <= 0;
                            blk_num_got <= 0;
                            blk_num_remained <= 0;

                            mbl_burst_len <= mbfl_credit_counter;

                            if (mbl_start) begin
                                if (macv_rf_valid[genvar_i]) begin
                                    state_mbl <= STATE_MBL_REQUEST_1ST;
                                end else if (!(genvar_i == LWMT_N_WAYS-1 && lwmt_feedback_prev)) begin
                                    state_mbl <= STATE_MBL_FINISH;
                                end else begin
                                    state_mbl <= STATE_MBL_JOIN;
                                end
                                // if (PMCU_ID == 1) begin
                                //     $display("[pmcu_mul.v] PMCU %0d, LWMT way %0d", PMCU_ID, genvar_i);
                                //     $display("  column-value valid = %0d", macv_rf_valid[genvar_i]);
                                //     $display("  column = %0d", mac_reg_file[genvar_i]);
                                //     $display("  value  = %0d", mav_reg_file[genvar_i]);
                                // end
                            end
                        end
                        STATE_MBL_REQUEST_1ST: begin
                            if (mbl_burst_len == 0) begin
                                mbl_burst_len <= mbfl_credit_counter;
                            end

                            if (mbl_grant) begin
                                state_mbl <= STATE_MBL_WAIT_BLK_INFO;
                            end
                        end
                        STATE_MBL_REQUEST_NEXT: begin
                            blk_counter <= 0;

                            if (mbl_burst_len == 0) begin
                                mbl_burst_len <= mbfl_credit_counter;
                            end

                            if (mbl_grant) begin
                                state_mbl <= STATE_MBL_WAIT_BLK_DATA;
                            end
                        end
                        STATE_MBL_WAIT_BLK_INFO: begin
                            blk_base <= mbl_cv_blk_base;
                            blk_num <= mbl_cv_blk_num;
                            blk_sidx <= mbl_cv_blk_sidx;
                            blk_eidx <= mbl_cv_blk_eidx;

                            blk_num_remained <= mbl_cv_blk_num;

                            if (mbl_cv_blk_info_valid) begin
                                if (mbl_burst_len > mbl_cv_blk_num) begin
                                    mbl_burst_len <= mbl_cv_blk_num;
                                end

                                if (mbl_cv_blk_num == 0) begin
                                    state_mbl <= STATE_MBL_FINISH;
                                end else begin
                                    state_mbl <= STATE_MBL_WAIT_BLK_DATA;
                                end

                                // if (PMCU_ID == 1) begin
                                //     $display("[pmcu_mul.v] blk info (PMCU %0d, lwmt way %0d):",
                                //              PMCU_ID, genvar_i);
                                //     $display("  blk base = %0d", mbl_cv_blk_base);
                                //     $display("  blk num  = %0d", mbl_cv_blk_num);
                                //     $display("  blk sidx = %0d", mbl_cv_blk_sidx);
                                //     $display("  blk eidx = %0d", mbl_cv_blk_eidx);
                                //     $display("  burst length = %0d",
                                //              ((mbl_burst_len > mbl_cv_blk_num)?
                                //               mbl_cv_blk_num : mbl_burst_len));
                                // end
                            end
                        end
                        STATE_MBL_WAIT_BLK_DATA: begin
                            if (mbl_data_valid) begin
                                blk_counter <= blk_counter + 1;
                                blk_num_got <= blk_num_got + 1;
                                blk_num_remained <= blk_num_remained - 1;

                                if (blk_counter == mbl_burst_len-1) begin
                                    if (blk_num_remained == 1) begin
                                        state_mbl <= STATE_MBL_FINISH;
                                    end else begin
                                        state_mbl <= STATE_MBL_REQUEST_NEXT;

                                        if (mbfl_credit_counter > blk_num_remained) begin
                                            mbl_burst_len <= blk_num_remained - 1;
                                        end else begin
                                            mbl_burst_len <= mbfl_credit_counter - 1;
                                        end
                                    end
                                end

                                // if (PMCU_ID == 1) begin
                                //     $display("[pmcu_mul.v] data from mbl (PMCU %0d, lwmt way %0d):",
                                //              PMCU_ID, genvar_i);
                                //     $display("  row = %0d, weight = %0d",
                                //              mac_reg_file[genvar_i], mav_reg_file[genvar_i]);

                                //     for (i = 0; i < MBL_CV_BLK_SIZE; i = i + 1) begin
                                //         $display("  column = %0d, value = %0d",
                                //                  mbl_data[i*CV_WIDTH+COL_LSB +: COL_WIDTH],
                                //                  mbl_data[i*CV_WIDTH+VAL_LSB +: VAL_WIDTH]);
                                //     end
                                // end
                            end
                        end
                        STATE_MBL_FINISH: begin
                            if (mbfl_credit_counter > 0) begin
                                state_mbl <= STATE_MBL_JOIN;
                            end
                        end
                        STATE_MBL_JOIN: begin
                            mb_data_all_loaded <= 1;
                            if (&curr_round_data_all_loaded) begin
                                state_mbl <= STATE_MBL_RESET;
                            end
                        end
                        default: begin  // STATE_MBL_RESET
                            mb_data_all_loaded <= 0;
                            state_mbl <= STATE_MBL_IDLE;
                        end
                    endcase
                end
            end


            // credit counter of FIFO storing data from matrix B loader
            always @(posedge clk) begin
                if (i_rst) begin
                    mbfl_credit_counter <= MBFL_CREDIT_COUNTER_MAX;
                end else begin
                    if (mbfl_wen && !mbfl_ren) begin
                        mbfl_credit_counter <= mbfl_credit_counter - 1;
                    end else if (!mbfl_wen && mbfl_ren) begin
                        mbfl_credit_counter <= mbfl_credit_counter + 1;
                    end
                end
            end


            // start index and end index of valid data in HBM data block
            assign mbfl_sidx = (blk_num_got == 0)? blk_sidx : 0;
            assign mbfl_eidx = (blk_num_remained == 1)? blk_eidx : MBL_CV_BLK_SIZE-1;

            // padding data to FIFO storing data from matrix B loader
            assign mbfl_padding = (state_mbl == STATE_MBL_FINISH) && (mbfl_credit_counter > 0);
            assign mbfl_padding_data = 0;
            assign mbfl_padding_sidx = 0;
            assign mbfl_padding_eidx = 0;


            // FIFO storing data from matrix B loader
            assign mbfl_wen = mbl_data_valid || mbfl_padding;
            assign mbfl_din = (state_mbl == STATE_MBL_FINISH)?
                              {mbfl_padding_data, mbfl_padding_sidx, mbfl_padding_eidx, 1'b1} :
                              {mbl_data, mbfl_sidx, mbfl_eidx, 1'b0};
            assign mbfl_ren = ser_din_ren[genvar_i]; // from data serializer

            SyncFIFOSRL #(
                          .DATA_WIDTH(MBFL_DATA_WIDTH),
                          .ADDR_WIDTH(MB_FIFO_ADDR_WIDTH_L))
            mbfl (
                  .clk(clk),
                  .i_rst(i_rst),
                  .i_wen(mbfl_wen),
                  .i_data(mbfl_din),
                  .i_ren(mbfl_ren),
                  .o_data(mbfl_dout),
                  .o_empty(mbfl_empty),
                  .o_full());

            assign {mbfl_dout_data, mbfl_dout_sidx, mbfl_dout_eidx, mbfl_dout_fbit} = mbfl_dout;

            // always @(posedge clk) begin
            //     if (PMCU_ID == 1) begin
            //         if (mbfl_ren) begin
            //             $display("++++++ [pmcu_mul.v] data read from mbfl fifo (PMCU %0d, lwmt way %0d)",
            //                      PMCU_ID, genvar_i);
            //             $display("  padding = %0d", mbfl_dout[0]);
            //             $display("  eidx    = %0d", mbfl_dout[1 +: MBL_CV_BLK_IDX_WIDTH]);
            //             $display("  sidx    = %0d", mbfl_dout[1+MBL_CV_BLK_IDX_WIDTH +: MBL_CV_BLK_IDX_WIDTH]);
            //             $display("  data");
            //             for (i = 0; i < MBL_CV_BLK_SIZE; i = i + 1) begin
            //                 $display("    %0d, %0d",
            //                          mbfl_dout[1+2*MBL_CV_BLK_IDX_WIDTH+i*CV_WIDTH+COL_LSB +: COL_WIDTH],
            //                          mbfl_dout[1+2*MBL_CV_BLK_IDX_WIDTH+i*CV_WIDTH+VAL_LSB +: VAL_WIDTH]);
            //             end
            //         end
            //     end
            // end

        end
    endgenerate


    ////////////////// data serializer

    DataSerializer #(
                     .DIN_WIDTH(HBM_DATA_WIDTH),
                     .DOUT_WIDTH(CV_WIDTH),
                     .N_IO_STREAMS(LWMT_N_WAYS),
                     .CREDIT_COUNTER_MAX(SER_CREDIT_COUNTER_MAX))
    ser (
         .clk(clk),
         .i_rst(i_rst),
         .i_din(ser_din),
         .i_din_sidx(ser_din_sidx),
         .i_din_eidx(ser_din_eidx),
         .i_din_valid(ser_din_valid),
         .i_din_fbit(ser_din_fbit),
         .o_din_ren(ser_din_ren),
         .o_dout(ser_dout),
         .o_dout_fbit(ser_dout_fbit),
         .o_dout_valid(ser_dout_valid),
         .i_dout_credit(ser_dout_credit));

    // always @(posedge clk) begin
    //     if (PMCU_ID == 1) begin
    //         if (|ser_dout_valid) begin
    //             $display("------ [pmcu_mul.v] output data of data serializer (PMCU %0d)", PMCU_ID);
    //             for (i = 0; i < LWMT_N_WAYS; i = i + 1) begin
    //                 if (ser_dout_valid[i]) begin
    //                     $display("  lwmt way = %0d", i);
    //                     $display("  column = %0d, value = %0d",
    //                              ser_dout[COL_LSB +: COL_WIDTH], ser_dout[VAL_LSB +: VAL_WIDTH]);
    //                     $display("  fbit = %0d", ser_dout_fbit);
    //                 end
    //             end
    //         end
    //     end
    // end


    ////// interface to pmcu merge

    assign o_merge_ctrl_feedback_prev = lwmt_feedback_prev;
    assign o_merge_ctrl_feedback = lwmt_feedback;
    assign o_merge_ctrl_last_round = ma_data_all_processed;
    assign o_merge_ctrl_valid = mbl_start;

    generate
        for (genvar_i = 0; genvar_i < LWMT_N_WAYS; genvar_i = genvar_i + 1) begin
            wire                         mbfs_wen;
            wire [MBFS_DATA_WIDTH-1 : 0] mbfs_din;
            wire                         mbfs_ren;
            wire [MBFS_DATA_WIDTH-1 : 0] mbfs_dout;
            wire                         mbfs_empty;

            wire [CV_WIDTH-1 : 0]        mbfs_dout_data;
            wire                         mbfs_dout_fbit;

            wire                         mavf_wen;
            wire [VAL_WIDTH-1 : 0]       mavf_din;
            wire                         mavf_ren;
            wire [VAL_WIDTH-1 : 0]       mavf_dout;
            wire                         mavf_full;

            wire [VAL_WIDTH-1 : 0]       mul_a;
            wire                         mul_a_valid;
            wire                         mul_a_ready;
            wire [VAL_WIDTH-1 : 0]       mul_b;
            wire                         mul_b_valid;
            wire                         mul_b_ready;
            wire [VAL_WIDTH-1 : 0]       mul_p;
            wire                         mul_p_valid;
            wire                         mul_p_ready;


            assign o_merge_col[genvar_i*COL_WIDTH +: COL_WIDTH] = mbfs_dout_data[COL_LSB +: COL_WIDTH];
            assign o_merge_col_fbit[genvar_i] = mbfs_dout_fbit;
            assign o_merge_col_valid[genvar_i] = !mbfs_empty && mul_a_ready && mul_b_ready;
            assign o_merge_val[genvar_i*VAL_WIDTH +: VAL_WIDTH] = mul_p;
            assign o_merge_val_valid[genvar_i] = mul_p_valid;


            // to data serializer

            assign ser_dout_credit[genvar_i] = mbfs_ren;


            // FIFO storing data from data serializer

            assign mbfs_wen = ser_dout_valid[genvar_i];
            assign mbfs_din = {ser_dout, ser_dout_fbit};
            assign mbfs_ren = !mbfs_empty && i_merge_col_fifo_ready[genvar_i] && mul_a_ready && mul_b_ready;

            assign {mbfs_dout_data, mbfs_dout_fbit} = mbfs_dout;

            SyncFIFOSRL #(
                          .DATA_WIDTH(MBFS_DATA_WIDTH),
                          .ADDR_WIDTH(MB_FIFO_ADDR_WIDTH_S))
            mbfs (
                  .clk(clk),
                  .i_rst(i_rst),
                  .i_wen(mbfs_wen),
                  .i_data(mbfs_din),
                  .i_ren(mbfs_ren),
                  .o_data(mbfs_dout),
                  .o_empty(mbfs_empty),
                  .o_full());

            // always @(posedge clk) begin
            //     if (PMCU_ID == 1) begin
            //         if (mbfs_ren) begin
            //             $display("====== [pmcu_mul.v] output of mbfs (PMCU %0d, lwmt way %0d)",
            //                      PMCU_ID, genvar_i);
            //             $display("  fbit = %0d", mbfs_dout_fbit);
            //             $display("  column = %0d, value = %0d",
            //                      mbfs_dout_data[COL_LSB +: COL_WIDTH],
            //                      mbfs_dout_data[VAL_LSB +: VAL_WIDTH]);
            //         end
            //     end
            // end


            // FIFO storing values from matrix A loader

            assign mavf_ready[genvar_i] = (genvar_i == LWMT_N_WAYS-1 && lwmt_feedback_prev)? 1 : !mavf_full;

            assign mavf_wen = (genvar_i == LWMT_N_WAYS-1 && lwmt_feedback_prev)? 0 : mbl_start;
            assign mavf_din = mav_reg_file[genvar_i];
            assign mavf_ren = mbfs_ren && mbfs_dout_fbit;

            SyncFIFOSRL #(
                          .DATA_WIDTH(VAL_WIDTH),
                          .ADDR_WIDTH(MAVF_ADDR_WIDTH))
            mavf (
                  .clk(clk),
                  .i_rst(i_rst),
                  .i_wen(mavf_wen),
                  .i_data(mavf_din),
                  .i_ren(mavf_ren),
                  .o_data(mavf_dout),
                  .o_empty(),
                  .o_full(mavf_full));


            // multiplier

            assign mul_a = mavf_dout;
            assign mul_a_valid = mul_b_valid;
            assign mul_b = mbfs_dout_data[VAL_LSB +: VAL_WIDTH];
            assign mul_b_valid = !mbfs_empty && i_merge_col_fifo_ready[genvar_i];
            assign mul_p_ready = i_merge_val_fifo_ready[genvar_i];

            Multiplier #(
                         .VAL_WIDTH(VAL_WIDTH))
            mul (
                 .clk(clk),
                 .i_rst(i_rst),
                 .i_a(mul_a),
                 .i_a_valid(mul_a_valid),
                 .o_a_ready(mul_a_ready),
                 .i_b(mul_b),
                 .i_b_valid(mul_b_valid),
                 .o_b_ready(mul_b_ready),
                 .o_p(mul_p),
                 .o_p_valid(mul_p_valid),
                 .i_p_ready(mul_p_ready));

            // always @(posedge clk) begin
            //     if (PMCU_ID == 1) begin
            //         if (mul_p_ready && mul_p_valid) begin
            //             $display("!!!!!! [pmcu_mul.v] multiplier result (PMCU %0d, lwmt way %0d) = %0d",
            //                      PMCU_ID, genvar_i, mul_p);
            //         end
            //     end
            // end

        end
    endgenerate

endmodule
