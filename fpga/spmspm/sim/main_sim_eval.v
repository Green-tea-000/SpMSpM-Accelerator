`define LOG_TO_FILE

module MainSimEval;

    // accelerator operating frequency = f (MHz)
    // HBM channel bandwidth = b (GB/s)
    //
    // size of each rptr/cv block of matrix A & B from an HBM channel = d (bytes) = HBM_DATA_WIDTH / 8
    // size of each rptr block of matrix C to an HBM channel = p (bytes) = MT_N_WAYS * RPTR_WIDTH / 8
    // size of each cv block of matrix C to an HBM channel = c (bytes) = MT_N_WAYS * CV_WIDTH / 8
    //
    // accelerator clock cycle = CLK_CYCLE
    // HBM clock cycle = HBM_CLK_CYCLE
    // let k = HBM_CLK_CYCLE / CLK_CYCLE
    // for simplicity, we use the same clock for acclerator and HBM, that is, k = 1
    // when different clocks are used for acclerator and HBM, asynchronous FIFOs are required
    //
    // each HBM channel can provide data to accelerator at rate:
    // (b * 10^9) / (f * 10^6) = (1000 * b) / f (bytes/CLK_CYCLE)
    //                         = (1000 * b * k) / f (bytes/HBM_CLK_CYCLE)
    //
    // 1. rptr/cv of matrix A and matrix B
    //    each HBM channel can provide data to accelerator at rate:
    //    (1000 * b * k) / (f * d) (blocks/HBM_CLK_CYCLE),
    //    that is, send one data block for every (f * d) / (1000 * b * k) HBM clock cycles
    //    e.g., when f = 1GHz = 1000MHz, b = 8GB/s, d = 64 bytes, k = 1
    //          => (f * d) / (1000 * b * k) = (1000 * 64) / (1000 * 8 * 1) = 8 HBM clock cycles
    // 2. rptr of matrix C
    //    each HBM channel can provide data to accelerator at rate:
    //    (1000 * b * k) / (f * p) (blocks/HBM_CLK_CYCLE),
    //    that is, send one data block for every (f * p) / (1000 * b * k) HBM clock cycles
    //    e.g., when f = 1GHz = 1000MHz, b = 8GB/s, p = 32 bytes, k = 1
    //          => (f * p) / (1000 * b * k) = (1000 * 32) / (1000 * 8 * 1) = 4 HBM clock cycles
    // 3. cv of matrix C
    //    each HBM channel can provide data to accelerator at rate:
    //    (1000 * b * k) / (f * c) (blocks/HBM_CLK_CYCLE),
    //    that is, send one data block for every (f * c) / (1000 * b * k) HBM clock cycles
    //    e.g., when f = 1GHz = 1000MHz, b = 8GB/s, c = 64 bytes, k = 1
    //          => (f * c) / (1000 * b * k) = (1000 * 64) / (1000 * 8 * 1) = 8 HBM clock cycles


    localparam CLK_CYCLE = 20;

    reg  clk = 0;
    reg  rst;

    always #(CLK_CYCLE/2) clk = ~clk;

    initial begin
        rst = 1;
        #(CLK_CYCLE*2) rst = 0;
    end


    // e.g., when SPMDATA_MEM_ADDR_WIDTH is set to 15,
    //       HBM_DATA_WIDTH is set to 512,
    //       RPTR_WIDTH is set to 32,
    //       COL_WIDTH is set to 32,
    //       VAL_WIDTH is set to 32, we have:
    //         n_rptrs_max = 2^15 * (512/32) = 524,288
    //         n_cv_tuples_max = 2^15 * (512/64) = 262,144
    localparam SPMDATA_MEM_ADDR_WIDTH = 15;
    localparam SPMDATA_MEM_LEN        = 2**SPMDATA_MEM_ADDR_WIDTH;


    ////// HBM controller
    // data width of each HBM channel
    localparam HBM_DATA_WIDTH         = 512;
    // e.g., Alveo U55C: size of each HBM channel = 512MB (2^29B)
    //                   512-bit = 2^6B data width
    //                   => address width = 29 - 6 = 23
    //                   => HBM_ADDR_WIDTH = 1 + 23 = 24
    // HBM_ADDR_WIDTH must be a multiple of 8 (AXI stream data width)
    // addr[HBM_ADDR_WIDTH-1] = 0 => access row pointers
    //                          1 => access column-value tuples
    // addr[HBM_ADDR_WIDTH-2 : 0]: address
    localparam HBM_ADDR_WIDTH         = 24;
    ////// matrix data format
    localparam RPTR_WIDTH             = 32;
    localparam ROW_WIDTH              = 32;
    localparam COL_WIDTH              = 32;
    localparam VAL_WIDTH              = 32;
    localparam CV_WIDTH               = COL_WIDTH + VAL_WIDTH; // CV: column-value tuple
    localparam VAL_LSB                = 0;
    localparam COL_LSB                = VAL_WIDTH;
    ////// matrix A loader
    // CV_BLK_INFO_WIDTH must be larger (>) than $clog2(MT_N_WAYS+1)
    //   - [CV_BLK_INFO_WIDTH-1]     => last data block from HBM?
    //   - [CV_BLK_INFO_WIDTH-2 : 0] => number of CV tuples contained in data block from HBM
    //                                  (only used for the last data block)
    localparam CV_BLK_INFO_WIDTH      = 8;
    ////// matrix B loader
    // number of HBM channels
    localparam MBL_N_HBM_CHANNELS     = 4;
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
    localparam NNZ_MAX                = 16000000;
    localparam ROW_NNZ_MAX            = 20000;
    localparam ROW_NUM_MAX            = 5000000; // must be <= 2**ROW_WIDTH
    localparam BURST_WIDTH            = 3; // burst length max = 2**(BURST_WIDTH-1)
    localparam CV_BLK_SIZE            = HBM_DATA_WIDTH / CV_WIDTH;
    localparam CV_BLK_IDX_WIDTH       = $clog2(CV_BLK_SIZE);
    localparam CV_BLK_NUM_MAX         = (ROW_NNZ_MAX+CV_BLK_SIZE-1)/CV_BLK_SIZE + 1;
    localparam CV_BLK_NUM_WIDTH       = $clog2(CV_BLK_NUM_MAX + 1);
    localparam CV_BLK_OFFSET_WIDTH    = $clog2(CV_BLK_NUM_MAX);
    localparam CV_BLK_BASE_WIDTH      = $clog2((NNZ_MAX+CV_BLK_SIZE-1)/CV_BLK_SIZE);
    localparam RPTR_BLK_SIZE          = HBM_DATA_WIDTH / RPTR_WIDTH;
    localparam RPTR_BLK_IDX_WIDTH     = $clog2(RPTR_BLK_SIZE);
    // row pointer cache
    localparam RPTR_CACHE_ADDR_WIDTH  = $clog2(ROW_NUM_MAX + 1);
    localparam RPTR_CACHE_INDEX_WIDTH = 8;
    localparam RPTR_CACHE_TAG_WIDTH   = RPTR_CACHE_ADDR_WIDTH-RPTR_CACHE_INDEX_WIDTH-RPTR_BLK_IDX_WIDTH;
    localparam RPTR_CACHE_N_WAYS      = 2;
    // column-value cache
    localparam CV_CACHE_ADDR_WIDTH    = $clog2(NNZ_MAX);
    localparam CV_CACHE_INDEX_WIDTH   = 8;
    localparam CV_CACHE_TAG_WIDTH     = CV_CACHE_ADDR_WIDTH-CV_CACHE_INDEX_WIDTH-CV_BLK_IDX_WIDTH;
    localparam CV_CACHE_N_WAYS        = 2;
    ////// PMCUs
    // lightweight merge tree (LWMT): LWMT_N_WAYS must be a power of 2
    localparam LWMT_N_WAYS            = 4;
    localparam LWMT_IFIFO_ADDR_WIDTH  = 3;
    localparam LWMT_OFIFO_ADDR_WIDTH  = 15;//12;
    ////// high-performance merge tree (MT)
    // each merge tree way is equipped with
    // 2 input merge FIFOs of length MT_MERGE_FIFO_LEN
    // credit value returned each cycle:
    //   - two merge FIFOs are dequeued    => 2
    //   - only one merge FIFO is dequeued => 1
    //   - otherwise                       => 0
    localparam MT_DATA_WIDTH          = VAL_WIDTH + COL_WIDTH + ROW_WIDTH + 2;
    localparam MT_VAL_LSB             = 0;
    localparam MT_COL_LSB             = VAL_WIDTH;
    localparam MT_ROW_LSB             = VAL_WIDTH + COL_WIDTH;
    localparam MT_TAIL_BIT            = VAL_WIDTH + COL_WIDTH + ROW_WIDTH;
    localparam MT_VALID_BIT           = VAL_WIDTH + COL_WIDTH + ROW_WIDTH + 1;
    localparam MT_CAS_PIPELINED       = "yes";
    localparam MT_N_WAYS              = 8;
    localparam MT_MERGE_FIFO_LEN      = 4;
    localparam MT_I_CREDIT_WIDTH      = $clog2(MT_N_WAYS + 1);
    localparam MT_O_CREDIT_WIDTH      = $clog2(2 + 1);
    localparam MT_CREDIT_COUNTER_MAX  = MT_N_WAYS * MT_MERGE_FIFO_LEN;
    ////// post-processing unit
    localparam POSTP_VALUE_WIDTH               = VAL_WIDTH;
    localparam POSTP_ROW_WIDTH                 = ROW_WIDTH;
    localparam POSTP_COL_WIDTH                 = COL_WIDTH;
    localparam POSTP_ISTAIL_WIDTH              = 1;
    localparam POSTP_ISVALID_WIDTH             = 1;
    localparam POSTP_STDATA_WIDTH              = MT_DATA_WIDTH;
    //
    localparam POSTP_MERGE_WAYS                = MT_N_WAYS;
    localparam POSTP_FINAL_ELEM_WIDTH          = RPTR_WIDTH;
    localparam POSTP_VALID_DATA_CNT_WIDTH      = $clog2(MT_N_WAYS + 1);
    //
    localparam POSTP_AL_FIFO_DEPTH             = 128;
    localparam POSTP_AL_FIFO_CREDIT_WIDTH      = $clog2(MT_N_WAYS * POSTP_AL_FIFO_DEPTH + 1);
    localparam POSTP_AL_N_LAYERS               = 2;
    //
    localparam POSTP_COO_FIFO_DEPTH            = MT_MERGE_FIFO_LEN * 1;
    localparam POSTP_COO_DATA_WIDTH            = MT_DATA_WIDTH;
    localparam POSTP_COO_FIFO_CREDIT_WIDTH     = $clog2(MT_N_WAYS * POSTP_COO_FIFO_DEPTH + 1);
    //
    localparam POSTP_PIPE_LINE_STAGES          = 4;
    localparam POSTP_PIPE_LINE_STAGES2         = 4;
    localparam POSTP_CAF_FIFO_DEPTH            = 32;
    localparam POSTP_CAF_CREDIT_WIDTH          = $clog2(MT_N_WAYS * POSTP_CAF_FIFO_DEPTH + 1);
    //
    localparam POSTP_VALUE_INDEX_FIFO_DEPTH    = 8;
    localparam POSTP_OMI_FIFO_CREDIT_WIDTH     = $clog2(MT_N_WAYS * POSTP_VALUE_INDEX_FIFO_DEPTH + 1);
    //
    localparam POSTP_POINTER_FIFO_DEPTH        = 8;
    localparam POSTP_OMP_FIFO_CREDIT_WIDTH     = $clog2(MT_N_WAYS * POSTP_POINTER_FIFO_DEPTH + 1);
    //
    localparam POSTP_DRLI_DEPTH                = 8;
    localparam POSTP_DRL_IN_FIFO_CREDIT_WIDTH  = $clog2(POSTP_DRLI_DEPTH + 1);
    localparam POSTP_DRLO_DEPTH                = 8;
    localparam POSTP_DRL_OUT_FIFO_CREDIT_WIDTH = $clog2(MT_N_WAYS * POSTP_DRLO_DEPTH + 1);
    //////
    localparam CYCLE_WIDTH      = 64;
    localparam CYCLE_HALF_WIDTH = CYCLE_WIDTH / 2;


    /***********************************************************************/
    // parameters for adjusting data bandwidth from HBM to accelerator
    // see the analysis at the beginning of this file

    localparam ACCEL_FREQ  = 1000; // accelerator operating frequency (MHz)
    localparam HBM_BW_SEQ  = 8; // HBM channel bandwidth (sequential access) (GB/s)
    localparam HBM_BW_RAND = 8; // HBM channel bandwidth (random access) (GB/s)
    // note: previous studies also assume that HBM_BW_SEQ = HBM_BW_RAND

    localparam HBM_ACCESS_CYCLES_MA = (ACCEL_FREQ * (HBM_DATA_WIDTH / 8)) / (1000 * HBM_BW_SEQ * 1);
    localparam HBM_ACCESS_CYCLES_MB = (ACCEL_FREQ * (HBM_DATA_WIDTH / 8)) / (1000 * HBM_BW_RAND * 1);
    localparam HBM_ACCESS_CYCLES_MC_RPTR = (ACCEL_FREQ * ((MT_N_WAYS*RPTR_WIDTH) / 8)) / (1000 * HBM_BW_SEQ * 1);
    localparam HBM_ACCESS_CYCLES_MC_CV = (ACCEL_FREQ * ((MT_N_WAYS*CV_WIDTH) / 8)) / (1000 * HBM_BW_SEQ * 1);

    /***********************************************************************/


    reg  [ROW_WIDTH-1 : 0]                         max_row;
    wire [CYCLE_HALF_WIDTH-1 : 0]                  cycles_lsb;
    wire [CYCLE_HALF_WIDTH-1 : 0]                  cycles_msb;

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

    wire [MT_N_WAYS*RPTR_WIDTH-1 : 0]              mc_rptr_tdata;
    wire                                           mc_rptr_tvalid;
    wire                                           mc_rptr_tready;

    wire [MT_N_WAYS*CV_WIDTH-1 : 0]                mc_cv_tdata;
    wire                                           mc_cv_tvalid;
    wire                                           mc_cv_tready;

    reg  [SPMDATA_MEM_ADDR_WIDTH-1 : 0]            ma_rptr_mem_addr;
    reg  [SPMDATA_MEM_ADDR_WIDTH-1 : 0]            ma_cv_mem_addr;

    wire                                           ma_rptr_valid;
    wire                                           ma_cv_valid;
    wire                                           ma_rptr_send;
    wire                                           ma_cv_send;
    wire                                           ma_cv_last;
    wire [CV_BLK_INFO_WIDTH-2 : 0]                 ma_cv_blk_size;

    integer i;

    genvar genvar_i;


    ////// matrix A

    integer fd_ma_rptr;
    integer fd_ma_cv;
    integer ma_rptr, ma_rptr_counter;
    integer ma_col, ma_cv_counter;
    // integer ma_val; // integer value
    shortreal ma_val; // floating point (32-bit single precision) value
    integer ma_rptr_mem_len;
    integer ma_cv_mem_len, ma_cv_mem_last_blk_size;
    integer ma_mem_addr, ma_mem_offset;
    integer ma_i, ma_j;

    localparam MA_STATE_WAIT     = 1'b0;
    localparam MA_STATE_MEM_READ = 1'b1;

    localparam MA_WCOUNTER_WIDTH = $clog2(HBM_ACCESS_CYCLES_MA + 1);

    reg  [HBM_DATA_WIDTH-1 : 0]    ma_rptr_mem[SPMDATA_MEM_LEN-1 : 0];
    reg  [HBM_DATA_WIDTH-1 : 0]    ma_cv_mem[SPMDATA_MEM_LEN-1 : 0];

    reg                            ma_rptr_state;
    reg                            ma_cv_state;

    reg  [MA_WCOUNTER_WIDTH-1 : 0] ma_rptr_wait_counter;
    reg  [MA_WCOUNTER_WIDTH-1 : 0] ma_cv_wait_counter;

    initial begin
        for (ma_i = 0; ma_i < SPMDATA_MEM_LEN; ma_i = ma_i + 1) begin
            ma_rptr_mem[ma_i] = 0;
            ma_cv_mem[ma_i] = 0;
        end

        fd_ma_rptr = $fopen("datagen/spmdata/randmat_ptr.csv", "r");
        fd_ma_cv = $fopen("datagen/spmdata/randmat_idxval.csv", "r");

        if (!fd_ma_rptr || !fd_ma_cv) begin
            $display("file open error");
            $finish;
        end

        ma_rptr_counter = 0;
        ma_cv_counter = 0;

        while (!$feof(fd_ma_rptr)) begin
            if ($fscanf(fd_ma_rptr, "%d", ma_rptr) == 1) begin
                ma_mem_addr = ma_rptr_counter / RPTR_BLK_SIZE;
                ma_mem_offset = ma_rptr_counter % RPTR_BLK_SIZE;

                if (ma_mem_addr >= SPMDATA_MEM_LEN-1) begin
                    $display("please increase SPMDATA_MEM_ADDR_WIDTH");
                    $finish;
                end

                ma_rptr_mem[ma_mem_addr][ma_mem_offset*RPTR_WIDTH +: RPTR_WIDTH] = ma_rptr;

                ma_rptr_counter = ma_rptr_counter + 1;
            end
        end

        max_row = ma_rptr_counter - 1;

        ma_rptr_mem_len = (ma_rptr_counter + RPTR_BLK_SIZE - 1) / RPTR_BLK_SIZE;
        if (ma_rptr_counter % RPTR_BLK_SIZE == 0) begin // zero padding
            ma_rptr_mem_len = ma_rptr_mem_len + 1;
        end

        while (!$feof(fd_ma_cv)) begin
            // // integer value
            // if ($fscanf(fd_ma_cv, "%d,%d", ma_col, ma_val) == 2) begin
            // floating point (32-bit single precision) value
            if ($fscanf(fd_ma_cv, "%d,%e", ma_col, ma_val) == 2) begin
                ma_mem_addr = ma_cv_counter / CV_BLK_SIZE;
                ma_mem_offset = ma_cv_counter % CV_BLK_SIZE;

                if (ma_mem_addr >= SPMDATA_MEM_LEN) begin
                    $display("please increase SPMDATA_MEM_ADDR_WIDTH");
                    $finish;
                end

                ma_cv_mem[ma_mem_addr][ma_mem_offset*CV_WIDTH+COL_LSB +: COL_WIDTH] = ma_col;
                // // integer value
                // ma_cv_mem[ma_mem_addr][ma_mem_offset*CV_WIDTH+VAL_LSB +: VAL_WIDTH] = ma_val;
                // floating point (32-bit single precision) value
                ma_cv_mem[ma_mem_addr][ma_mem_offset*CV_WIDTH+VAL_LSB +: VAL_WIDTH] = $shortrealtobits(ma_val);

                ma_cv_counter = ma_cv_counter + 1;
            end
        end

        ma_cv_mem_len = (ma_cv_counter + CV_BLK_SIZE - 1) / CV_BLK_SIZE;
        ma_cv_mem_last_blk_size = (ma_cv_counter % CV_BLK_SIZE == 0)? CV_BLK_SIZE : ma_cv_counter % CV_BLK_SIZE;

        $fclose(fd_ma_rptr);
        $fclose(fd_ma_cv);
    end

    generate
        if (HBM_ACCESS_CYCLES_MA >= 2) begin
            always @(posedge clk) begin
                if (rst) begin
                    ma_rptr_wait_counter <= 0;
                    ma_cv_wait_counter <= 0;

                    ma_rptr_state <= MA_STATE_WAIT;
                    ma_cv_state <= MA_STATE_WAIT;
                end else begin
                    // ma_rptr_state
                    case (ma_rptr_state)
                        MA_STATE_WAIT: begin
                            ma_rptr_wait_counter <= ma_rptr_wait_counter + 1;
                            if (ma_rptr_wait_counter == HBM_ACCESS_CYCLES_MA - 2) begin
                                ma_rptr_state <= MA_STATE_MEM_READ;
                            end
                        end
                        default: begin // MA_STATE_MEM_READ
                            ma_rptr_wait_counter <= 0;
                            if (mal_row_pointers_request) begin
                                ma_rptr_state <= MA_STATE_WAIT;
                            end
                        end
                    endcase

                    // ma_cv_state
                    case (ma_cv_state)
                        MA_STATE_WAIT: begin
                            ma_cv_wait_counter <= ma_cv_wait_counter + 1;
                            if (ma_cv_wait_counter == HBM_ACCESS_CYCLES_MA - 2) begin
                                ma_cv_state <= MA_STATE_MEM_READ;
                            end
                        end
                        default: begin // MA_STATE_MEM_READ
                            ma_cv_wait_counter <= 0;
                            if (mal_cv_tuples_request && mal_cv_blk_info_request) begin
                                ma_cv_state <= MA_STATE_WAIT;
                            end
                        end
                    endcase
                end
            end
        end else begin
            always @(posedge clk) begin
                ma_rptr_state <= MA_STATE_MEM_READ;
                ma_cv_state <= MA_STATE_MEM_READ;
            end
        end
    endgenerate


    assign ma_rptr_valid = (ma_rptr_mem_addr < ma_rptr_mem_len) && (ma_rptr_state == MA_STATE_MEM_READ);
    assign ma_cv_valid = (ma_cv_mem_addr < ma_cv_mem_len) && (ma_cv_state == MA_STATE_MEM_READ);

    assign ma_rptr_send = mal_row_pointers_request && ma_rptr_valid;
    assign ma_cv_send = mal_cv_tuples_request && mal_cv_blk_info_request && ma_cv_valid;

    assign ma_cv_last = (ma_cv_mem_addr == ma_cv_mem_len-1);
    assign ma_cv_blk_size = (ma_cv_last)? ma_cv_mem_last_blk_size : CV_BLK_SIZE;

    always @(posedge clk) begin
        if (rst) begin
            ma_rptr_mem_addr <= 0;
            ma_cv_mem_addr <= 0;
        end else begin
            if (ma_rptr_send) begin
                ma_rptr_mem_addr <= ma_rptr_mem_addr + 1;
            end

            if (ma_cv_send) begin
                ma_cv_mem_addr <= ma_cv_mem_addr + 1;
            end
        end
    end


    ////// matrix B

    generate
        for (genvar_i = 0; genvar_i < MBL_N_HBM_CHANNELS; genvar_i = genvar_i + 1) begin
            localparam MB_STATE_WAIT     = 1'b0;
            localparam MB_STATE_MEM_READ = 1'b1;

            localparam MB_WCOUNTER_WIDTH = $clog2(HBM_ACCESS_CYCLES_MB + 1);

            reg  [511:0]                   filename_rptr, filename_cv;
            reg  [HBM_DATA_WIDTH-1 : 0]    mb_rptr_mem[SPMDATA_MEM_LEN-1 : 0];
            reg  [HBM_DATA_WIDTH-1 : 0]    mb_cv_mem[SPMDATA_MEM_LEN-1 : 0];

            wire [HBM_ADDR_WIDTH-1 : 0]    mb_mem_addr_rcv;
            reg  [HBM_DATA_WIDTH-1 : 0]    mb_mem_data_snd;
            reg                            mb_mem_data_snd_valid;

            reg                            mb_state_reg;
            wire                           mb_state;
            reg  [MB_WCOUNTER_WIDTH-1 : 0] mb_wait_counter;

            integer fd_mb_rptr;
            integer fd_mb_cv;
            integer mb_rptr, mb_rptr_counter;
            integer mb_col, mb_cv_counter;
            // integer mb_val; // integer value
            shortreal mb_val; // floating point (32-bit single precision) value
            integer mb_rptr_mem_len;
            integer mb_cv_mem_len;
            integer mb_mem_addr, mb_mem_offset;
            integer mb_i, mb_j;

            initial begin
                for (mb_i = 0; mb_i < SPMDATA_MEM_LEN; mb_i = mb_i + 1) begin
                    mb_rptr_mem[mb_i] = 0;
                    mb_cv_mem[mb_i] = 0;
                end

                $sformat(filename_rptr, "datagen/spmdata/randmat%0d_ptr.csv", genvar_i);
                $sformat(filename_cv, "datagen/spmdata/randmat%0d_idxval.csv", genvar_i);

                fd_mb_rptr = $fopen(filename_rptr, "r");
                fd_mb_cv = $fopen(filename_cv, "r");

                if (!fd_mb_rptr || !fd_mb_cv) begin
                    $display("file open error");
                    $finish;
                end

                mb_rptr_counter = 0;
                mb_cv_counter = 0;

                while (!$feof(fd_mb_rptr)) begin
                    if ($fscanf(fd_mb_rptr, "%d", mb_rptr) == 1) begin
                        mb_mem_addr = mb_rptr_counter / RPTR_BLK_SIZE;
                        mb_mem_offset = mb_rptr_counter % RPTR_BLK_SIZE;

                        if (mb_mem_addr >= SPMDATA_MEM_LEN) begin
                            $display("please increase SPMDATA_MEM_ADDR_WIDTH");
                            $finish;
                        end

                        mb_rptr_mem[mb_mem_addr][mb_mem_offset*RPTR_WIDTH +: RPTR_WIDTH] = mb_rptr;

                        mb_rptr_counter = mb_rptr_counter + 1;
                    end
                end

                mb_rptr_mem_len = (mb_rptr_counter + RPTR_BLK_SIZE - 1) / RPTR_BLK_SIZE;

                while (!$feof(fd_mb_cv)) begin
                    // // integer value
                    // if ($fscanf(fd_mb_cv, "%d,%d", mb_col, mb_val) == 2) begin
                    // floating point (32-bit single precision) value
                    if ($fscanf(fd_mb_cv, "%d,%e", mb_col, mb_val) == 2) begin
                        mb_mem_addr = mb_cv_counter / CV_BLK_SIZE;
                        mb_mem_offset = mb_cv_counter % CV_BLK_SIZE;

                        if (mb_mem_addr >= SPMDATA_MEM_LEN) begin
                            $display("please increase SPMDATA_MEM_ADDR_WIDTH");
                            $finish;
                        end

                        mb_cv_mem[mb_mem_addr][mb_mem_offset*CV_WIDTH+COL_LSB +: COL_WIDTH] = mb_col;
                        // // integer value
                        // mb_cv_mem[mb_mem_addr][mb_mem_offset*CV_WIDTH+VAL_LSB +: VAL_WIDTH] = mb_val;
                        // floating point (32-bit single precision) value
                        mb_cv_mem[mb_mem_addr][mb_mem_offset*CV_WIDTH+VAL_LSB +: VAL_WIDTH] = $shortrealtobits(mb_val);

                        mb_cv_counter = mb_cv_counter + 1;
                    end
                end

                mb_cv_mem_len = (mb_cv_counter + CV_BLK_SIZE - 1) / CV_BLK_SIZE;

                $fclose(fd_mb_rptr);
                $fclose(fd_mb_cv);
            end

            assign mb_state = (HBM_ACCESS_CYCLES_MB >= 2)? mb_state_reg : MB_STATE_MEM_READ;

            assign mbl_hbm_addr_request[genvar_i] = (mb_state == MB_STATE_MEM_READ);
            assign mbl_hbm_data[genvar_i*HBM_DATA_WIDTH +: HBM_DATA_WIDTH] = mb_mem_data_snd;
            assign mbl_hbm_data_valid[genvar_i] = mb_mem_data_snd_valid;

            assign mb_mem_addr_rcv = mbl_hbm_addr[genvar_i*HBM_ADDR_WIDTH +: HBM_ADDR_WIDTH];

            always @(posedge clk) begin
                if (mb_mem_addr_rcv[HBM_ADDR_WIDTH-1]) begin
                    mb_mem_data_snd <= mb_cv_mem[mb_mem_addr_rcv[HBM_ADDR_WIDTH-2 : 0]];
                end else begin
                    mb_mem_data_snd <= mb_rptr_mem[mb_mem_addr_rcv[HBM_ADDR_WIDTH-2 : 0]];
                end

                mb_mem_data_snd_valid <= ((mb_state == MB_STATE_MEM_READ) && mbl_hbm_addr_valid[genvar_i]);
            end

            always @(posedge clk) begin
                if (rst) begin
                    mb_state_reg <= MB_STATE_WAIT;
                    mb_wait_counter <= 0;
                end else begin
                    case (mb_state_reg)
                        MB_STATE_WAIT: begin
                            mb_wait_counter <= mb_wait_counter + 1;
                            if (mb_wait_counter == HBM_ACCESS_CYCLES_MB - 2) begin
                                mb_state_reg <= MB_STATE_MEM_READ;
                            end
                        end
                        default: begin // MB_STATE_MEM_READ
                            mb_wait_counter <= 0;

                            // assume that mbl_hbm_data_request[genvar_i] will be asserted right after
                            // the cycle at which mbl_hbm_addr_valid[genvar_i] = 1;
                            // current implementation follows the above assumption (see matrix_b_loader.v)
                            if (mbl_hbm_addr_valid[genvar_i]) begin
                                mb_state_reg <= MB_STATE_WAIT;
                            end
                        end
                    endcase
                end
            end
        end
    endgenerate


    ////// module instantiation

    assign mal_row_pointers = ma_rptr_mem[ma_rptr_mem_addr];
    assign mal_row_pointers_valid = ma_rptr_valid;
    assign mal_cv_tuples = ma_cv_mem[ma_cv_mem_addr];
    assign mal_cv_tuples_valid = ma_cv_valid;
    assign mal_cv_blk_info = {ma_cv_last, ma_cv_blk_size};
    assign mal_cv_blk_info_valid = ma_cv_valid;

    // mbl_hbm_addr_request, mbl_hbm_data, mbl_hbm_data_valid have been set above

    // mc_rptr_tready and mc_cv_tready will be set below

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
           .MT_CREDIT_COUNTER_MAX(MT_CREDIT_COUNTER_MAX),
           .POSTP_VALUE_WIDTH(POSTP_VALUE_WIDTH),
           .POSTP_ROW_WIDTH(POSTP_ROW_WIDTH),
           .POSTP_COL_WIDTH(POSTP_COL_WIDTH),
           .POSTP_ISTAIL_WIDTH(POSTP_ISTAIL_WIDTH),
           .POSTP_ISVALID_WIDTH(POSTP_ISVALID_WIDTH),
           .POSTP_STDATA_WIDTH(POSTP_STDATA_WIDTH),
           .POSTP_MERGE_WAYS(POSTP_MERGE_WAYS),
           .POSTP_FINAL_ELEM_WIDTH(POSTP_FINAL_ELEM_WIDTH),
           .POSTP_VALID_DATA_CNT_WIDTH(POSTP_VALID_DATA_CNT_WIDTH),
           .POSTP_AL_FIFO_DEPTH(POSTP_AL_FIFO_DEPTH),
           .POSTP_AL_FIFO_CREDIT_WIDTH(POSTP_AL_FIFO_CREDIT_WIDTH),
           .POSTP_AL_N_LAYERS(POSTP_AL_N_LAYERS),
           .POSTP_COO_FIFO_DEPTH(POSTP_COO_FIFO_DEPTH),
           .POSTP_COO_DATA_WIDTH(POSTP_COO_DATA_WIDTH),
           .POSTP_COO_FIFO_CREDIT_WIDTH(POSTP_COO_FIFO_CREDIT_WIDTH),
           .POSTP_PIPE_LINE_STAGES(POSTP_PIPE_LINE_STAGES),
           .POSTP_PIPE_LINE_STAGES2(POSTP_PIPE_LINE_STAGES2),
           .POSTP_CAF_FIFO_DEPTH(POSTP_CAF_FIFO_DEPTH),
           .POSTP_CAF_CREDIT_WIDTH(POSTP_CAF_CREDIT_WIDTH),
           .POSTP_VALUE_INDEX_FIFO_DEPTH(POSTP_VALUE_INDEX_FIFO_DEPTH),
           .POSTP_OMI_FIFO_CREDIT_WIDTH(POSTP_OMI_FIFO_CREDIT_WIDTH),
           .POSTP_POINTER_FIFO_DEPTH(POSTP_POINTER_FIFO_DEPTH),
           .POSTP_OMP_FIFO_CREDIT_WIDTH(POSTP_OMP_FIFO_CREDIT_WIDTH),
           .POSTP_DRLI_DEPTH(POSTP_DRLI_DEPTH),
           .POSTP_DRL_IN_FIFO_CREDIT_WIDTH(POSTP_DRL_IN_FIFO_CREDIT_WIDTH),
           .POSTP_DRLO_DEPTH(POSTP_DRLO_DEPTH),
           .POSTP_DRL_OUT_FIFO_CREDIT_WIDTH(POSTP_DRL_OUT_FIFO_CREDIT_WIDTH),
           .CYCLE_WIDTH(CYCLE_WIDTH),
           .CYCLE_HALF_WIDTH(CYCLE_HALF_WIDTH))
    main_inst (
               .clk(clk),
               .i_rst(rst),
               .i_max_row(max_row),
               .o_cycles_lsb(cycles_lsb),
               .o_cycles_msb(cycles_msb),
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
               .o_mc_rptr_tdata(mc_rptr_tdata),
               .o_mc_rptr_tvalid(mc_rptr_tvalid),
               .i_mc_rptr_tready(mc_rptr_tready),
               .o_mc_cv_tdata(mc_cv_tdata),
               .o_mc_cv_tvalid(mc_cv_tvalid),
               .i_mc_cv_tready(mc_cv_tready));


    ////// matrix C (result)

    localparam MC_STATE_WAIT      = 1'b0;
    localparam MC_STATE_MEM_WRITE = 1'b1;

    localparam MC_RPTR_WCOUNTER_WIDTH = $clog2(HBM_ACCESS_CYCLES_MC_RPTR + 1);
    localparam MC_CV_WCOUNTER_WIDTH   = $clog2(HBM_ACCESS_CYCLES_MC_CV + 1);

    reg                                 mc_rptr_state;
    reg                                 mc_cv_state;

    reg  [MC_RPTR_WCOUNTER_WIDTH-1 : 0] mc_rptr_wait_counter;
    reg  [MC_CV_WCOUNTER_WIDTH-1 : 0]   mc_cv_wait_counter;

    assign mc_rptr_tready = (mc_rptr_state == MC_STATE_MEM_WRITE);
    assign mc_cv_tready = (mc_cv_state == MC_STATE_MEM_WRITE);

    generate
        if (HBM_ACCESS_CYCLES_MC_RPTR >= 2) begin
            always @(posedge clk) begin
                if (rst) begin
                    mc_rptr_wait_counter <= 0;
                    mc_rptr_state <= MC_STATE_WAIT;
                end else begin
                    case (mc_rptr_state)
                        MC_STATE_WAIT: begin
                            mc_rptr_wait_counter <= mc_rptr_wait_counter + 1;
                            if (mc_rptr_wait_counter == HBM_ACCESS_CYCLES_MC_RPTR - 2) begin
                                mc_rptr_state <= MC_STATE_MEM_WRITE;
                            end
                        end
                        default: begin // MC_STATE_MEM_WRITE
                            mc_rptr_wait_counter <= 0;
                            if (mc_rptr_tvalid) begin
                                mc_rptr_state <= MC_STATE_WAIT;
                            end
                        end
                    endcase
                end
            end
        end else begin
            always @(posedge clk) begin
                mc_rptr_state <= MC_STATE_MEM_WRITE;
            end
        end
    endgenerate

    generate
        if (HBM_ACCESS_CYCLES_MC_CV >= 2) begin
            always @(posedge clk) begin
                if (rst) begin
                    mc_cv_wait_counter <= 0;
                    mc_cv_state <= MC_STATE_WAIT;
                end else begin
                    case (mc_cv_state)
                        MC_STATE_WAIT: begin
                            mc_cv_wait_counter <= mc_cv_wait_counter + 1;
                            if (mc_cv_wait_counter == HBM_ACCESS_CYCLES_MC_CV - 2) begin
                                mc_cv_state <= MC_STATE_MEM_WRITE;
                            end
                        end
                        default: begin // MC_STATE_MEM_WRITE
                            mc_cv_wait_counter <= 0;
                            if (mc_cv_tvalid) begin
                                mc_cv_state <= MC_STATE_WAIT;
                            end
                        end
                    endcase
                end
            end
        end else begin
            always @(posedge clk) begin
                mc_cv_state <= MC_STATE_MEM_WRITE;
            end
        end
    endgenerate


    reg  [63:0] cycle_counter;
    reg  [63:0] bcounter_mc_cv;

`ifdef LOG_TO_FILE
    integer fd_mc_rptr;
    integer fd_mc_cv;

    initial begin
        fd_mc_rptr = $fopen("hw_product_ptr.csv", "w");
        fd_mc_cv = $fopen("hw_product_idxval.csv", "w");
    end
`endif

    always @(posedge clk) begin
        if (rst) begin
            cycle_counter <= 0;
            bcounter_mc_cv <= 0;
        end else begin
            cycle_counter <= cycle_counter + 1;

            if (mc_rptr_tvalid && mc_rptr_tready) begin
`ifdef LOG_TO_FILE
                for (i = 0; i < MT_N_WAYS; i = i + 1) begin
                    $fdisplay(fd_mc_rptr, "%0d", mc_rptr_tdata[i*RPTR_WIDTH +: RPTR_WIDTH]);
                end
`endif
            end

            if (mc_cv_tvalid && mc_cv_tready) begin
`ifdef LOG_TO_FILE
                for (i = 0; i < MT_N_WAYS; i = i + 1) begin
                    $fdisplay(fd_mc_cv, "%0d,%.6e",
                              mc_cv_tdata[i*CV_WIDTH+COL_LSB +: COL_WIDTH],
                              $bitstoshortreal(mc_cv_tdata[i*CV_WIDTH+VAL_LSB +: VAL_WIDTH]));
                end
`endif

                bcounter_mc_cv <= bcounter_mc_cv + 1;
                if ((bcounter_mc_cv + 1) % 20 == 0) begin
                    $display("number of output column-value tuples (incl tails) = %0d",
                             (bcounter_mc_cv + 1) * MT_N_WAYS);
                end
            end

            if(main_inst.postp_output_detect_tail) begin
                $display("*************************************************************");
                $display("[done] number of simulation cycles = %0d", cycle_counter);
`ifdef LOG_TO_FILE
                $fclose(fd_mc_rptr);
                $fclose(fd_mc_cv);
`endif
                $finish;
            end
        end
    end

endmodule
