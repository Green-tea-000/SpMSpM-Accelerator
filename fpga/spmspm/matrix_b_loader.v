module MatrixBLoader
  #(
    parameter MBL_ID = 0,
    ////// HBM controller
    // data width of each HBM channel
    parameter HBM_DATA_WIDTH = 512,
    // e.g., Alveo U55C: size of each HBM channel = 512MB (2^29B)
    //                   512-bit = 2^6B data width
    //                   => address width = 29 - 6 = 23
    //                   => HBM_ADDR_WIDTH = 1 + 23 = 24
    // HBM_ADDR_WIDTH must be a multiple of 8 (AXI stream data width)
    // addr[HBM_ADDR_WIDTH-1] = 0 => access row pointers
    //                          1 => access column-value tuples
    // addr[HBM_ADDR_WIDTH-2 : 0]: address
    parameter HBM_ADDR_WIDTH = 24,
    ////// matrix data format
    parameter RPTR_WIDTH = 32,
    parameter ROW_WIDTH  = 32,
    parameter COL_WIDTH  = 32,
    parameter VAL_WIDTH  = 32,
    parameter CV_WIDTH   = COL_WIDTH + VAL_WIDTH, // CV: column-value tuple
    parameter VAL_LSB    = 0,
    parameter COL_LSB    = VAL_WIDTH,
    ////// loader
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
    parameter NNZ_MAX             = 16000000,
    parameter ROW_NNZ_MAX         = 20000,
    parameter ROW_NUM_MAX         = 5000000, // must be <= 2**ROW_WIDTH
    parameter BURST_WIDTH         = 5, // burst length max = 2**(BURST_WIDTH-1)
    parameter CV_BLK_SIZE         = HBM_DATA_WIDTH / CV_WIDTH,
    parameter CV_BLK_IDX_WIDTH    = $clog2(CV_BLK_SIZE),
    parameter CV_BLK_NUM_MAX      = (ROW_NNZ_MAX+CV_BLK_SIZE-1)/CV_BLK_SIZE + 1,
    parameter CV_BLK_NUM_WIDTH    = $clog2(CV_BLK_NUM_MAX + 1),
    parameter CV_BLK_OFFSET_WIDTH = $clog2(CV_BLK_NUM_MAX),
    parameter CV_BLK_BASE_WIDTH   = $clog2((NNZ_MAX+CV_BLK_SIZE-1)/CV_BLK_SIZE),
    parameter RPTR_BLK_SIZE       = HBM_DATA_WIDTH / RPTR_WIDTH,
    parameter RPTR_BLK_IDX_WIDTH  = $clog2(RPTR_BLK_SIZE),
    // src: origin of request
    parameter SRC_WIDTH = 8,
    parameter SRC_NUM   = 2**SRC_WIDTH,
    // row pointer cache
    parameter RPTR_CACHE_ADDR_WIDTH  = $clog2(ROW_NUM_MAX + 1),
    parameter RPTR_CACHE_INDEX_WIDTH = 8,
    parameter RPTR_CACHE_TAG_WIDTH   = RPTR_CACHE_ADDR_WIDTH-RPTR_CACHE_INDEX_WIDTH-RPTR_BLK_IDX_WIDTH,
    parameter RPTR_CACHE_N_WAYS      = 2,
    // column-value cache
    parameter CV_CACHE_ADDR_WIDTH  = $clog2(NNZ_MAX),
    parameter CV_CACHE_INDEX_WIDTH = 8,
    parameter CV_CACHE_TAG_WIDTH   = CV_CACHE_ADDR_WIDTH-CV_CACHE_INDEX_WIDTH-CV_BLK_IDX_WIDTH,
    parameter CV_CACHE_N_WAYS      = 2)
    (
     input  wire                             clk,
     input  wire                             i_rst,
     ////// interface to HBM controller
     input  wire                             i_hbm_addr_request,
     output wire [HBM_ADDR_WIDTH-1 : 0]      o_hbm_addr,
     output wire                             o_hbm_addr_valid,
     input  wire [HBM_DATA_WIDTH-1 : 0]      i_hbm_data,
     input  wire                             i_hbm_data_valid,
     output wire                             o_hbm_data_request,
     ////// interface to PMCUs
     input  wire                             i_request,
     input  wire                             i_request_1st,
     input  wire [SRC_WIDTH-1 : 0]           i_request_src,
     input  wire [ROW_WIDTH-1 : 0]           i_row,
     input  wire [CV_BLK_OFFSET_WIDTH-1 : 0] i_cv_blk_offset,
     input  wire [CV_BLK_BASE_WIDTH-1 : 0]   i_cv_blk_base,
     input  wire [BURST_WIDTH-1 : 0]         i_burst_len,
     output wire                             o_ready,
     output wire [CV_BLK_BASE_WIDTH-1 : 0]   o_cv_blk_base,
     output wire [CV_BLK_NUM_WIDTH-1 : 0]    o_cv_blk_num,
     output wire [CV_BLK_IDX_WIDTH-1 : 0]    o_cv_blk_sidx,
     output wire [CV_BLK_IDX_WIDTH-1 : 0]    o_cv_blk_eidx,
     output wire [SRC_NUM-1 : 0]             o_cv_blk_info_valid,
     output wire [HBM_DATA_WIDTH-1 : 0]      o_data,
     output wire [SRC_NUM-1 : 0]             o_data_valid);


    localparam REQ_FIFO_DATA_WIDTH = 1 + SRC_WIDTH + ROW_WIDTH + CV_BLK_OFFSET_WIDTH +
                                     CV_BLK_BASE_WIDTH + BURST_WIDTH;
    localparam REQ_FIFO_ADDR_WIDTH = 3;

    localparam STATE_IDLE              = 4'h0;
    localparam STATE_PTR_CACHE_RD_REQ  = 4'h1;
    localparam STATE_PTR_CACHE_RD      = 4'h2;
    localparam STATE_PTR_CACHE_LD_REQ  = 4'h3;
    localparam STATE_PTR_CACHE_LD      = 4'h4;
    localparam STATE_CV_BLK_INFO_CALC1 = 4'h5;
    localparam STATE_CV_BLK_INFO_CALC2 = 4'h6;
    localparam STATE_CV_CACHE_RD_REQ   = 4'h7;
    localparam STATE_CV_CACHE_RD       = 4'h8;
    localparam STATE_CV_CACHE_LD_REQ   = 4'h9;
    localparam STATE_CV_CACHE_LD       = 4'hA;


    reg  [3:0]                       state;

    wire                             req_fifo_wen;
    wire [REQ_FIFO_DATA_WIDTH-1 : 0] req_fifo_din;
    wire                             req_fifo_ren;
    wire [REQ_FIFO_DATA_WIDTH-1 : 0] req_fifo_dout;
    wire                             req_fifo_empty;
    wire                             req_fifo_full;

    wire                             rfdout_request_1st;
    wire [SRC_WIDTH-1 : 0]           rfdout_request_src;
    wire [ROW_WIDTH-1 : 0]           rfdout_row;
    wire [CV_BLK_OFFSET_WIDTH-1 : 0] rfdout_cv_blk_offset;
    wire [CV_BLK_BASE_WIDTH-1 : 0]   rfdout_cv_blk_base;
    wire [BURST_WIDTH-1 : 0]         rfdout_burst_len;

    reg  [SRC_WIDTH-1 : 0]              request_src;
    reg  [RPTR_CACHE_TAG_WIDTH+RPTR_CACHE_INDEX_WIDTH-1 : 0] rpc_tag_index;
    wire [RPTR_CACHE_INDEX_WIDTH-1 : 0] rpc_index;
    wire [RPTR_CACHE_TAG_WIDTH-1 : 0]   rpc_tag;
    reg  [RPTR_BLK_IDX_WIDTH-1 : 0]     rpc_offset;
    reg  [RPTR_BLK_IDX_WIDTH-1 : 0]     rpc_offset_plus1;
    reg  [HBM_DATA_WIDTH-1 : 0]         rpc_dout;
    reg  [CV_CACHE_TAG_WIDTH+CV_CACHE_INDEX_WIDTH-1 : 0] cvc_tag_index;
    wire [CV_CACHE_INDEX_WIDTH-1 : 0]   cvc_index;
    wire [CV_CACHE_TAG_WIDTH-1 : 0]     cvc_tag;
    reg  [BURST_WIDTH-1 : 0]            cvc_burst_len;

    wire [RPTR_CACHE_INDEX_WIDTH-1 : 0] ptr_cache_index;
    wire [RPTR_CACHE_TAG_WIDTH-1 : 0]   ptr_cache_tag;
    wire                                ptr_cache_hit;
    wire [HBM_DATA_WIDTH-1 : 0]         ptr_cache_dout;
    wire [HBM_DATA_WIDTH-1 : 0]         ptr_cache_din;
    wire                                ptr_cache_din_valid;

    wire [CV_CACHE_INDEX_WIDTH-1 : 0]   cv_cache_index;
    wire [CV_CACHE_TAG_WIDTH-1 : 0]     cv_cache_tag;
    wire                                cv_cache_hit;
    wire [HBM_DATA_WIDTH-1 : 0]         cv_cache_dout;
    wire [HBM_DATA_WIDTH-1 : 0]         cv_cache_din;
    wire                                cv_cache_din_valid;

    reg  [RPTR_WIDTH-1 : 0]             curr_rptr;
    reg  [RPTR_WIDTH-1 : 0]             next_rptr;
    reg                                 rptr_ld_flag;

    reg  [HBM_ADDR_WIDTH-1 : 0]         hbm_addr;

    reg  [CV_BLK_BASE_WIDTH-1 : 0]      cv_blk_base;
    reg  [CV_BLK_NUM_WIDTH-1 : 0]       cv_blk_num;
    reg  [CV_BLK_IDX_WIDTH-1 : 0]       cv_blk_sidx;
    reg  [CV_BLK_IDX_WIDTH-1 : 0]       cv_blk_eidx;
    reg                                 cv_blk_info_valid;

    reg  [BURST_WIDTH-1 : 0]            cvc_rd_counter;
    reg  [HBM_DATA_WIDTH-1 : 0]         cvc_dout;
    reg                                 cvc_dout_valid;
    reg  [SRC_NUM-1 : 0]                request_src_onehot;

    // for debug
    integer i;


    assign o_hbm_addr = hbm_addr;
    assign o_hbm_addr_valid = (state == STATE_PTR_CACHE_LD_REQ) || (state == STATE_CV_CACHE_LD_REQ);
    assign o_hbm_data_request = (state == STATE_PTR_CACHE_LD) || (state == STATE_CV_CACHE_LD);
    assign o_ready = !req_fifo_full;
    assign o_cv_blk_base = cv_blk_base;
    assign o_cv_blk_num = cv_blk_num;
    assign o_cv_blk_sidx = cv_blk_sidx;
    assign o_cv_blk_eidx = cv_blk_eidx;
    assign o_cv_blk_info_valid = (cv_blk_info_valid)? request_src_onehot : 0;
    assign o_data = cvc_dout;
    assign o_data_valid = (cvc_dout_valid)? request_src_onehot : 0;


    assign {rpc_tag, rpc_index} = rpc_tag_index;
    assign {cvc_tag, cvc_index} = cvc_tag_index;

    always @(posedge clk) begin
        if (i_rst) begin
            state <= STATE_IDLE;
            request_src <= 0;
            rpc_tag_index <= 0;
            rpc_offset <= 0;
            rpc_offset_plus1 <= 0;
            rpc_dout <= 0;
            cvc_tag_index <= 0;
            cvc_burst_len <= 0;
            curr_rptr <= 0;
            next_rptr <= 0;
            rptr_ld_flag <= 0;
            hbm_addr <= 0;
            cv_blk_base <= 0;
            cv_blk_num <= 0;
            cv_blk_sidx <= 0;
            cv_blk_eidx <= 0;
            cv_blk_info_valid <= 0;
            cvc_rd_counter <= 0;
            cvc_dout <= 0;
            cvc_dout_valid <= 0;
        end else begin
            case (state)
                STATE_IDLE: begin
                    request_src <= rfdout_request_src;
                    {rpc_tag_index, rpc_offset} <= rfdout_row[RPTR_CACHE_ADDR_WIDTH-1 : 0];
                    cvc_tag_index <= rfdout_cv_blk_base + rfdout_cv_blk_offset;
                    cvc_burst_len <= rfdout_burst_len;
                    rptr_ld_flag <= 0;
                    cv_blk_info_valid <= 0;
                    cvc_rd_counter <= 0;
                    cvc_dout_valid <= 0;
                    if (!req_fifo_empty) begin
                        if (rfdout_request_1st) begin
                            state <= STATE_PTR_CACHE_RD_REQ;
                        end else begin
                            state <= STATE_CV_CACHE_RD_REQ;
                        end

                        // if (rfdout_request_src == 4) begin
                        //     $display("****** [matrix_b_loader.v] request from src %0d (MBL %0d)",
                        //              rfdout_request_src, MBL_ID);
                        //     $display("  first request = %0d", rfdout_request_1st);
                        //     $display("  row %0d", rfdout_row[RPTR_CACHE_ADDR_WIDTH-1 : 0]);
                        //     $display("  burst length %0d", rfdout_burst_len);
                        // end
                    end
                end
                STATE_PTR_CACHE_RD_REQ: begin
                    rpc_offset_plus1 <= rpc_offset + 1;
                    curr_rptr <= rpc_dout[rpc_offset*RPTR_WIDTH +: RPTR_WIDTH];
                    state <= STATE_PTR_CACHE_RD;
                end
                STATE_PTR_CACHE_RD: begin
                    rpc_dout <= ptr_cache_dout;
                    hbm_addr[HBM_ADDR_WIDTH-1] <= 1'b0;
                    hbm_addr[HBM_ADDR_WIDTH-2 : 0] <= rpc_tag_index;
                    if (ptr_cache_hit) begin
                        rptr_ld_flag <= 1;
                        if (!rptr_ld_flag && (rpc_offset_plus1 == 0)) begin
                            rpc_tag_index <= rpc_tag_index + 1;
                            state <= STATE_PTR_CACHE_RD_REQ;
                        end else begin
                            state <= STATE_CV_BLK_INFO_CALC1;
                        end
                        // if (request_src == 4) begin
                        //     $display("[matrix_b_loader.v] rptr cache hit (MBL %0d)", MBL_ID);
                        // end
                    end else begin
                        state <= STATE_PTR_CACHE_LD_REQ;
                        // if (request_src == 4) begin
                        //     $display("[matrix_b_loader.v] rptr cache miss (MBL %0d)", MBL_ID);
                        // end
                    end
                end
                STATE_PTR_CACHE_LD_REQ: begin
                    if (i_hbm_addr_request) begin
                        state <= STATE_PTR_CACHE_LD;
                    end
                end
                STATE_PTR_CACHE_LD: begin
                    rpc_dout <= i_hbm_data;
                    if (i_hbm_data_valid) begin
                        rptr_ld_flag <= 1;
                        if (!rptr_ld_flag && (rpc_offset_plus1 == 0)) begin
                            rpc_tag_index <= rpc_tag_index + 1;
                            state <= STATE_PTR_CACHE_RD_REQ;
                        end else begin
                            state <= STATE_CV_BLK_INFO_CALC1;
                            // if (request_src == 4) begin
                            //     $display("[matrix_b_loader.v] rptr cache: load only one block (MBL %0d)", MBL_ID);
                            // end
                        end
                    end
                end
                STATE_CV_BLK_INFO_CALC1: begin
                    next_rptr <= rpc_dout[rpc_offset_plus1*RPTR_WIDTH +: RPTR_WIDTH];
                    if (rpc_offset_plus1 != 0) begin
                        curr_rptr <= rpc_dout[rpc_offset*RPTR_WIDTH +: RPTR_WIDTH];
                    end
                    state <= STATE_CV_BLK_INFO_CALC2;
                end
                STATE_CV_BLK_INFO_CALC2: begin
                    cv_blk_base <= curr_rptr[CV_BLK_IDX_WIDTH +: CV_BLK_BASE_WIDTH];
                    cv_blk_sidx <= curr_rptr[CV_BLK_IDX_WIDTH-1 : 0];
                    cv_blk_eidx <= next_rptr[CV_BLK_IDX_WIDTH-1 : 0] - 1;
                    cv_blk_info_valid <= 1;
                    cvc_tag_index <= curr_rptr[CV_BLK_IDX_WIDTH +: CV_BLK_BASE_WIDTH];
                    if (curr_rptr == next_rptr) begin
                        cv_blk_num <= 0;
                        state <= STATE_IDLE;
                    end else begin
                        cv_blk_num <= ((next_rptr - 1) >> CV_BLK_IDX_WIDTH) -
                                      curr_rptr[CV_BLK_IDX_WIDTH +: CV_BLK_BASE_WIDTH] + 1;
                        state <= STATE_CV_CACHE_RD_REQ;
                    end
                    // if (request_src == 4) begin
                    //     $display("[matrix_b_loader.v] curr rptr = %0d, next rptr = %0d (MBL %0d)",
                    //              curr_rptr, next_rptr, MBL_ID);
                    // end
                end
                STATE_CV_CACHE_RD_REQ: begin
                    if (cv_blk_info_valid && (cv_blk_num < cvc_burst_len)) begin
                        cvc_burst_len <= cv_blk_num;
                    end
                    cv_blk_info_valid <= 0;
                    cvc_rd_counter <= cvc_rd_counter + 1;
                    cvc_dout_valid <= 0;
                    state <= STATE_CV_CACHE_RD;
                    // if (request_src == 4) begin
                    //     $display("[matrix_b_loader.v] curr burst length = %0d, blk num = %0d (MBL %0d)",
                    //              cvc_burst_len, cv_blk_num, MBL_ID);
                    // end
                end
                STATE_CV_CACHE_RD: begin
                    cvc_dout <= cv_cache_dout;
                    hbm_addr[HBM_ADDR_WIDTH-1] <= 1'b1;
                    hbm_addr[HBM_ADDR_WIDTH-2 : 0] <= cvc_tag_index;
                    if (cv_cache_hit) begin
                        cvc_dout_valid <= 1;
                        if (cvc_rd_counter == cvc_burst_len) begin
                            state <= STATE_IDLE;
                        end else begin
                            cvc_tag_index <= cvc_tag_index + 1;
                            state <= STATE_CV_CACHE_RD_REQ;
                        end
                        // if (request_src == 4) begin
                        //     $display("[matrix_b_loader.v] cv cache hit (MBL %0d), rd counter = %0d, burst length = %0d",
                        //              MBL_ID, cvc_rd_counter, cvc_burst_len);
                        //     for (i = 0; i < CV_BLK_SIZE; i = i + 1) begin
                        //         $display("  column = %0d, value = %0d",
                        //                  cv_cache_dout[i*CV_WIDTH+COL_LSB +: COL_WIDTH],
                        //                  cv_cache_dout[i*CV_WIDTH+VAL_LSB +: VAL_WIDTH]);
                        //     end
                        // end
                    end else begin
                        state <= STATE_CV_CACHE_LD_REQ;
                        // if (request_src == 4) begin
                        //     $display("[matrix_b_loader.v] cv cache miss (MBL %0d)", MBL_ID);
                        // end
                    end
                end
                STATE_CV_CACHE_LD_REQ: begin
                    if (i_hbm_addr_request) begin
                        state <= STATE_CV_CACHE_LD;
                    end
                end
                default: begin // STATE_CV_CACHE_LD
                    cvc_dout <= i_hbm_data;
                    if (i_hbm_data_valid) begin
                        cvc_dout_valid <= 1;
                        if (cvc_rd_counter == cvc_burst_len) begin
                            state <= STATE_IDLE;
                        end else begin
                            cvc_tag_index <= cvc_tag_index + 1;
                            state <= STATE_CV_CACHE_RD_REQ;
                        end
                        // if (request_src == 4) begin
                        //     $display("[matrix_b_loader.v] data from HBM (MBL %0d), rd counter = %0d, burst length = %0d",
                        //              MBL_ID, cvc_rd_counter, cvc_burst_len);
                        //     for (i = 0; i < CV_BLK_SIZE; i = i + 1) begin
                        //         $display("  column = %0d, value = %0d",
                        //                  i_hbm_data[i*CV_WIDTH+COL_LSB +: COL_WIDTH],
                        //                  i_hbm_data[i*CV_WIDTH+VAL_LSB +: VAL_WIDTH]);
                        //     end
                        // end
                    end
                end
            endcase
        end
    end


    always @(posedge clk) begin
        request_src_onehot <= (1 << request_src);
    end


    ////// request fifo

    assign req_fifo_wen = i_request;
    assign req_fifo_din = {i_request_1st, i_request_src, i_row, i_cv_blk_offset, i_cv_blk_base, i_burst_len};
    assign req_fifo_ren = !req_fifo_empty && (state == STATE_IDLE);

    SyncFIFOSRL #(
                  .DATA_WIDTH(REQ_FIFO_DATA_WIDTH),
                  .ADDR_WIDTH(REQ_FIFO_ADDR_WIDTH))
    req_fifo (
              .clk(clk),
              .i_rst(i_rst),
              .i_wen(req_fifo_wen),
              .i_data(req_fifo_din),
              .i_ren(req_fifo_ren),
              .o_data(req_fifo_dout),
              .o_empty(req_fifo_empty),
              .o_full(req_fifo_full));

    assign {rfdout_request_1st, rfdout_request_src, rfdout_row, rfdout_cv_blk_offset,
            rfdout_cv_blk_base, rfdout_burst_len} = req_fifo_dout;


    ////// row pointer cache

    assign ptr_cache_index = rpc_index;
    assign ptr_cache_tag = rpc_tag;
    assign ptr_cache_din = i_hbm_data;
    assign ptr_cache_din_valid = i_hbm_data_valid && (state == STATE_PTR_CACHE_LD);

    Cache #(
            .INDEX_WIDTH(RPTR_CACHE_INDEX_WIDTH),
            .TAG_WIDTH(RPTR_CACHE_TAG_WIDTH),
            .LINE_WIDTH(HBM_DATA_WIDTH),
            .N_WAYS(RPTR_CACHE_N_WAYS),
            .MEM_TYPE("BRAM"))
    ptr_cache (
               .clk(clk),
               .i_rst(i_rst),
               .i_index(ptr_cache_index),
               .i_tag(ptr_cache_tag),
               .o_hit(ptr_cache_hit),
               .o_data(ptr_cache_dout),
               .i_data(ptr_cache_din),
               .i_data_valid(ptr_cache_din_valid));


    ////// column-value cache

    assign cv_cache_index = cvc_index;
    assign cv_cache_tag = cvc_tag;
    assign cv_cache_din = i_hbm_data;
    assign cv_cache_din_valid = i_hbm_data_valid && (state == STATE_CV_CACHE_LD);

    Cache #(
            .INDEX_WIDTH(CV_CACHE_INDEX_WIDTH),
            .TAG_WIDTH(CV_CACHE_TAG_WIDTH),
            .LINE_WIDTH(HBM_DATA_WIDTH),
            .N_WAYS(CV_CACHE_N_WAYS),
            .MEM_TYPE("BRAM"))
    cv_cache (
              .clk(clk),
              .i_rst(i_rst),
              .i_index(cv_cache_index),
              .i_tag(cv_cache_tag),
              .o_hit(cv_cache_hit),
              .o_data(cv_cache_dout),
              .i_data(cv_cache_din),
              .i_data_valid(cv_cache_din_valid));


endmodule
