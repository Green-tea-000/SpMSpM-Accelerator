module KrnlMainSim;
    // *************************************************************

    localparam real CLK_CYCLE  = 3.333; // 300MHz
    localparam real RST_PERIOD = CLK_CYCLE * 2;

    reg  ap_clk = 0;
    reg  ap_rst_n;

    always #(CLK_CYCLE/2) ap_clk = ~ap_clk;

    initial begin
        ap_rst_n = 0;
        #(RST_PERIOD) ap_rst_n = 1;
    end


    // *************************************************************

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
    ////// AXI stream
    localparam AXIS_MAL_RPTR_WIDTH    = HBM_DATA_WIDTH;
    localparam AXIS_MAL_CV_WIDTH      = HBM_DATA_WIDTH;
    localparam AXIS_MAL_CV_INFO_WIDTH = CV_BLK_INFO_WIDTH;
    localparam AXIS_MBL_ADDR_WIDTH    = HBM_ADDR_WIDTH;
    localparam AXIS_MBL_DATA_WIDTH    = HBM_DATA_WIDTH;
    localparam AXIS_DOUT_WIDTH        = 2**($clog2(MT_DATA_WIDTH));
    ///// AXI lite
    localparam AXIL_ADDR_WIDTH        = 12;
    // only AXIL_DATA_WIDTH=32 is supported
    localparam AXIL_DATA_WIDTH        = 32;
    // each write strobe signal corresponds to
    // one byte of the write data bus
    // WSTRB[i] = 1 => WDATA[8*i +: 8] contains
    // valid information to be updated in memory
    localparam AXIL_WSTRB_WIDTH       = AXIL_DATA_WIDTH / 8;
    // write/read response code
    //   2'b00 (OKAY): normal access success
    //   2'b01 (EXOKAY): exclusive access okay
    //   2'b10 (SLVERR): slave error
    //   2'b11 (DECERR): decode error
    localparam AXIL_RESP_WIDTH        = 2;


    // *************************************************************

    wire                                           axis_mal_rptr_tvalid;
    wire                                           axis_mal_rptr_tready;
    wire [AXIS_MAL_RPTR_WIDTH-1 : 0]               axis_mal_rptr_tdata;
    wire                                           axis_mal_cv_tvalid;
    wire                                           axis_mal_cv_tready;
    wire [AXIS_MAL_CV_WIDTH-1 : 0]                 axis_mal_cv_tdata;
    wire                                           axis_mal_cv_info_tvalid;
    wire                                           axis_mal_cv_info_tready;
    wire [AXIS_MAL_CV_INFO_WIDTH-1 : 0]            axis_mal_cv_info_tdata;
    wire                                           axis_mbl_addr0_tvalid;
    wire                                           axis_mbl_addr0_tready;
    wire [AXIS_MBL_ADDR_WIDTH-1 : 0]               axis_mbl_addr0_tdata;
    wire                                           axis_mbl_addr1_tvalid;
    wire                                           axis_mbl_addr1_tready;
    wire [AXIS_MBL_ADDR_WIDTH-1 : 0]               axis_mbl_addr1_tdata;
    wire                                           axis_mbl_addr2_tvalid;
    wire                                           axis_mbl_addr2_tready;
    wire [AXIS_MBL_ADDR_WIDTH-1 : 0]               axis_mbl_addr2_tdata;
    wire                                           axis_mbl_addr3_tvalid;
    wire                                           axis_mbl_addr3_tready;
    wire [AXIS_MBL_ADDR_WIDTH-1 : 0]               axis_mbl_addr3_tdata;
    wire                                           axis_mbl_data0_tvalid;
    wire                                           axis_mbl_data0_tready;
    wire [AXIS_MBL_DATA_WIDTH-1 : 0]               axis_mbl_data0_tdata;
    wire                                           axis_mbl_data1_tvalid;
    wire                                           axis_mbl_data1_tready;
    wire [AXIS_MBL_DATA_WIDTH-1 : 0]               axis_mbl_data1_tdata;
    wire                                           axis_mbl_data2_tvalid;
    wire                                           axis_mbl_data2_tready;
    wire [AXIS_MBL_DATA_WIDTH-1 : 0]               axis_mbl_data2_tdata;
    wire                                           axis_mbl_data3_tvalid;
    wire                                           axis_mbl_data3_tready;
    wire [AXIS_MBL_DATA_WIDTH-1 : 0]               axis_mbl_data3_tdata;
    wire                                           axis_dout0_tvalid;
    wire                                           axis_dout0_tready;
    wire [AXIS_DOUT_WIDTH-1 : 0]                   axis_dout0_tdata;
    wire                                           axis_dout1_tvalid;
    wire                                           axis_dout1_tready;
    wire [AXIS_DOUT_WIDTH-1 : 0]                   axis_dout1_tdata;
    wire                                           axis_dout2_tvalid;
    wire                                           axis_dout2_tready;
    wire [AXIS_DOUT_WIDTH-1 : 0]                   axis_dout2_tdata;
    wire                                           axis_dout3_tvalid;
    wire                                           axis_dout3_tready;
    wire [AXIS_DOUT_WIDTH-1 : 0]                   axis_dout3_tdata;
    wire                                           axis_dout4_tvalid;
    wire                                           axis_dout4_tready;
    wire [AXIS_DOUT_WIDTH-1 : 0]                   axis_dout4_tdata;
    wire                                           axis_dout5_tvalid;
    wire                                           axis_dout5_tready;
    wire [AXIS_DOUT_WIDTH-1 : 0]                   axis_dout5_tdata;
    wire                                           axis_dout6_tvalid;
    wire                                           axis_dout6_tready;
    wire [AXIS_DOUT_WIDTH-1 : 0]                   axis_dout6_tdata;
    wire                                           axis_dout7_tvalid;
    wire                                           axis_dout7_tready;
    wire [AXIS_DOUT_WIDTH-1 : 0]                   axis_dout7_tdata;
    wire                                           axil_awvalid;
    wire                                           axil_awready;
    wire [AXIL_ADDR_WIDTH-1 : 0]                   axil_awaddr;
    wire                                           axil_wvalid;
    wire                                           axil_wready;
    wire [AXIL_DATA_WIDTH-1 : 0]                   axil_wdata;
    wire [AXIL_WSTRB_WIDTH-1 : 0]                  axil_wstrb;
    wire                                           axil_arvalid;
    wire                                           axil_arready;
    wire [AXIL_ADDR_WIDTH-1 : 0]                   axil_araddr;
    wire                                           axil_rvalid;
    wire                                           axil_rready;
    wire [AXIL_DATA_WIDTH-1 : 0]                   axil_rdata;
    wire [AXIL_RESP_WIDTH-1 : 0]                   axil_rresp;
    wire                                           axil_bvalid;
    wire                                           axil_bready;
    wire [AXIL_RESP_WIDTH-1 : 0]                   axil_bresp;


    // *************************************************************

    wire                                           clk;
    wire                                           rst;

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

    wire [MT_DATA_WIDTH-1 : 0]                     mt_data[MT_N_WAYS-1 : 0];

    reg  [SPMDATA_MEM_ADDR_WIDTH-1 : 0]            ma_rptr_mem_addr;
    reg  [SPMDATA_MEM_ADDR_WIDTH-1 : 0]            ma_cv_mem_addr;

    wire                                           ma_rptr_valid;
    wire                                           ma_cv_valid;
    wire                                           ma_rptr_send;
    wire                                           ma_cv_send;
    wire                                           ma_cv_last;
    wire [CV_BLK_INFO_WIDTH-2 : 0]                 ma_cv_blk_size;

    reg  [MT_N_WAYS-1 : 0]                         tail_bit;
    wire                                           sim_done;

    integer fd_ma_rptr;
    integer fd_ma_cv;
    integer fd_partial[MT_N_WAYS-1 : 0];
    integer ma_rptr, ma_rptr_counter;
    integer ma_col, ma_val, ma_cv_counter;
    integer ma_rptr_mem_len;
    integer ma_cv_mem_len, ma_cv_mem_last_blk_size;
    integer ma_mem_addr, ma_mem_offset;
    integer ma_i, ma_j;
    integer i;

    genvar genvar_i;


    assign clk = ap_clk;
    assign rst = !ap_rst_n;


    ////// matrix A

    localparam MA_STATE_IDLE     = 2'h0;
    localparam MA_STATE_WAIT     = 2'h1;
    localparam MA_STATE_MEM_READ = 2'h2;

    localparam MA_WCOUNTER_MAX   = 16;
    localparam MA_WCOUNTER_WIDTH = $clog2(MA_WCOUNTER_MAX + 1);

    reg  [HBM_DATA_WIDTH-1 : 0]    ma_rptr_mem[SPMDATA_MEM_LEN-1 : 0];
    reg  [HBM_DATA_WIDTH-1 : 0]    ma_cv_mem[SPMDATA_MEM_LEN-1 : 0];

    reg  [1:0]                     ma_rptr_state;
    reg  [1:0]                     ma_cv_state;

    reg  [MA_WCOUNTER_WIDTH-1 : 0] ma_rptr_wait_cycles;
    reg  [MA_WCOUNTER_WIDTH-1 : 0] ma_rptr_wait_counter;
    reg  [MA_WCOUNTER_WIDTH-1 : 0] ma_cv_wait_cycles;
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

        ma_rptr_mem_len = (ma_rptr_counter + RPTR_BLK_SIZE - 1) / RPTR_BLK_SIZE;
        if (ma_rptr_counter % RPTR_BLK_SIZE == 0) begin // zero padding
            ma_rptr_mem_len = ma_rptr_mem_len + 1;
        end

        while (!$feof(fd_ma_cv)) begin
            if ($fscanf(fd_ma_cv, "%d,%d", ma_col, ma_val) == 2) begin
                ma_mem_addr = ma_cv_counter / CV_BLK_SIZE;
                ma_mem_offset = ma_cv_counter % CV_BLK_SIZE;

                if (ma_mem_addr >= SPMDATA_MEM_LEN) begin
                    $display("please increase SPMDATA_MEM_ADDR_WIDTH");
                    $finish;
                end

                ma_cv_mem[ma_mem_addr][ma_mem_offset*CV_WIDTH+COL_LSB +: COL_WIDTH] = ma_col;
                ma_cv_mem[ma_mem_addr][ma_mem_offset*CV_WIDTH+VAL_LSB +: VAL_WIDTH] = ma_val;

                ma_cv_counter = ma_cv_counter + 1;
            end
        end

        ma_cv_mem_len = (ma_cv_counter + CV_BLK_SIZE - 1) / CV_BLK_SIZE;
        ma_cv_mem_last_blk_size = (ma_cv_counter % CV_BLK_SIZE == 0)? CV_BLK_SIZE : ma_cv_counter % CV_BLK_SIZE;

        $fclose(fd_ma_rptr);
        $fclose(fd_ma_cv);
    end

    always @(posedge clk) begin
        if (rst) begin
            ma_rptr_state <= MA_STATE_IDLE;
            ma_cv_state <= MA_STATE_IDLE;
        end else begin
            // ma_rptr_state
            case (ma_rptr_state)
                MA_STATE_IDLE: begin
                    // random number from 1 to MA_WCOUNTER_MAX
                    ma_rptr_wait_cycles <= $urandom_range(MA_WCOUNTER_MAX, 1);
                    ma_rptr_wait_counter <= 0;

                    ma_rptr_state <= MA_STATE_WAIT;
                end
                MA_STATE_WAIT: begin
                    ma_rptr_wait_counter <= ma_rptr_wait_counter + 1;
                    if (ma_rptr_wait_counter == ma_rptr_wait_cycles - 1) begin
                        ma_rptr_state <= MA_STATE_MEM_READ;
                    end
                end
                default: begin // MA_STATE_MEM_READ
                    if (mal_row_pointers_request) begin
                        ma_rptr_state <= MA_STATE_IDLE;
                    end
                end
            endcase

            // ma_cv_state
            case (ma_cv_state)
                MA_STATE_IDLE: begin
                    // random number from 1 to MA_WCOUNTER_MAX
                    ma_cv_wait_cycles <= $urandom_range(MA_WCOUNTER_MAX, 1);
                    ma_cv_wait_counter <= 0;
                    ma_cv_state <= MA_STATE_WAIT;
                end
                MA_STATE_WAIT: begin
                    ma_cv_wait_counter <= ma_cv_wait_counter + 1;
                    if (ma_cv_wait_counter == ma_cv_wait_cycles - 1) begin
                        ma_cv_state <= MA_STATE_MEM_READ;
                    end
                end
                default: begin // MA_STATE_MEM_READ
                    if (mal_cv_tuples_request && mal_cv_blk_info_request) begin
                        ma_cv_state <= MA_STATE_IDLE;
                    end
                end
            endcase
        end
    end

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
            localparam MB_STATE_IDLE     = 2'h0;
            localparam MB_STATE_WAIT     = 2'h1;
            localparam MB_STATE_MEM_READ = 2'h2;

            localparam MB_WCOUNTER_MAX   = 16;
            localparam MB_WCOUNTER_WIDTH = $clog2(MB_WCOUNTER_MAX + 1);

            reg  [511:0]                   filename_rptr, filename_cv;
            reg  [HBM_DATA_WIDTH-1 : 0]    mb_rptr_mem[SPMDATA_MEM_LEN-1 : 0];
            reg  [HBM_DATA_WIDTH-1 : 0]    mb_cv_mem[SPMDATA_MEM_LEN-1 : 0];

            wire [HBM_ADDR_WIDTH-1 : 0]    mb_mem_addr_rcv;
            reg  [HBM_DATA_WIDTH-1 : 0]    mb_mem_data_snd;

            reg  [1:0]                     mb_state;
            reg  [MB_WCOUNTER_WIDTH-1 : 0] mb_wait_cycles;
            reg  [MB_WCOUNTER_WIDTH-1 : 0] mb_wait_counter;

            integer fd_mb_rptr;
            integer fd_mb_cv;
            integer mb_rptr, mb_rptr_counter;
            integer mb_col, mb_val, mb_cv_counter;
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
                    if ($fscanf(fd_mb_cv, "%d,%d", mb_col, mb_val) == 2) begin
                        mb_mem_addr = mb_cv_counter / CV_BLK_SIZE;
                        mb_mem_offset = mb_cv_counter % CV_BLK_SIZE;

                        if (mb_mem_addr >= SPMDATA_MEM_LEN) begin
                            $display("please increase SPMDATA_MEM_ADDR_WIDTH");
                            $finish;
                        end

                        mb_cv_mem[mb_mem_addr][mb_mem_offset*CV_WIDTH+COL_LSB +: COL_WIDTH] = mb_col;
                        mb_cv_mem[mb_mem_addr][mb_mem_offset*CV_WIDTH+VAL_LSB +: VAL_WIDTH] = mb_val;

                        mb_cv_counter = mb_cv_counter + 1;
                    end
                end

                mb_cv_mem_len = (mb_cv_counter + CV_BLK_SIZE - 1) / CV_BLK_SIZE;

                $fclose(fd_mb_rptr);
                $fclose(fd_mb_cv);
            end

            assign mbl_hbm_addr_request[genvar_i] = (mb_state == MB_STATE_IDLE);
            assign mbl_hbm_data[genvar_i*HBM_DATA_WIDTH +: HBM_DATA_WIDTH] = mb_mem_data_snd;
            assign mbl_hbm_data_valid[genvar_i] = (mb_state == MB_STATE_MEM_READ);

            assign mb_mem_addr_rcv = mbl_hbm_addr[genvar_i*HBM_ADDR_WIDTH +: HBM_ADDR_WIDTH];

            always @(posedge clk) begin
                if (rst) begin
                    mb_state <= MB_STATE_IDLE;
                    mb_wait_counter <= 0;
                    mb_wait_cycles <= 0;
                end else begin
                    case (mb_state)
                        MB_STATE_IDLE: begin
                            if (mb_mem_addr_rcv[HBM_ADDR_WIDTH-1]) begin
                                mb_mem_data_snd <= mb_cv_mem[mb_mem_addr_rcv[HBM_ADDR_WIDTH-2 : 0]];
                            end else begin
                                mb_mem_data_snd <= mb_rptr_mem[mb_mem_addr_rcv[HBM_ADDR_WIDTH-2 : 0]];
                            end

                            // random number from 1 to MB_WCOUNTER_MAX
                            mb_wait_cycles <= $urandom_range(MB_WCOUNTER_MAX, 1);
                            mb_wait_counter <= 0;

                            if (mbl_hbm_addr_valid[genvar_i]) begin
                                mb_state <= MB_STATE_WAIT;
                            end
                        end
                        MB_STATE_WAIT: begin
                            mb_wait_counter <= mb_wait_counter + 1;
                            if (mb_wait_counter == mb_wait_cycles - 1) begin
                                mb_state <= MB_STATE_MEM_READ;
                            end
                        end
                        default: begin // MB_STATE_MEM_READ
                            if (mbl_hbm_data_request[genvar_i]) begin
                                mb_state <= MB_STATE_IDLE;
                            end
                        end
                    endcase
                end
            end
        end
    endgenerate


    ////// signals input into kernel

    assign mal_row_pointers = ma_rptr_mem[ma_rptr_mem_addr];
    assign mal_row_pointers_valid = ma_rptr_valid;
    assign mal_cv_tuples = ma_cv_mem[ma_cv_mem_addr];
    assign mal_cv_tuples_valid = ma_cv_valid;
    assign mal_cv_blk_info = {ma_cv_last, ma_cv_blk_size};
    assign mal_cv_blk_info_valid = ma_cv_valid;

    // mbl_hbm_addr_request, mbl_hbm_data, mbl_hbm_data_valid have been set above


    ////// output data

    assign sim_done = &tail_bit;

    always @(posedge clk) begin
        if (sim_done) begin
            $display("simulation finished");
            for (i = 0; i < MT_N_WAYS; i = i + 1) begin
                $fclose(fd_partial[i]);
            end
            $finish;
        end
    end

    generate
        for (genvar_i = 0; genvar_i < MT_N_WAYS; genvar_i = genvar_i + 1) begin
            reg  [511:0] filename_partial;
            reg  [63:0]  counter;

            initial begin
                $sformat(filename_partial, "hw_partial%0d_coo.csv", genvar_i);
                fd_partial[genvar_i] = $fopen(filename_partial, "w");
            end

            always @(posedge clk) begin
                if (rst) begin
                    tail_bit[genvar_i] <= 0;
                    counter <= 0;
                end else begin
                    if (mt_valid[genvar_i] && mt_tail[genvar_i]) begin
                        tail_bit[genvar_i] <= 1;
                    end

                    if (mt_valid[genvar_i]) begin
                        if (!mt_tail[genvar_i]) begin
                            counter <= counter + 1;
                            if ((counter + 1) % 1000 == 0) begin
                                $display("[mt way %0d] number of output records (excl tails) = %0d",
                                         genvar_i, counter + 1);
                            end
                        end else if (!tail_bit[genvar_i]) begin
                            $display("[mt way %0d] number of output records (excl tails) = %0d [done]",
                                     genvar_i, counter);
                        end
                    end
                end
            end

            always @(posedge clk) begin
                if (mt_valid[genvar_i]) begin
                    if (genvar_i == 1) begin
                        // $display("PMCU %0d: row = %0d, column = %0d, value = %0d", genvar_i,
                        //          mt_row[genvar_i*ROW_WIDTH +: ROW_WIDTH],
                        //          mt_col[genvar_i*COL_WIDTH +: COL_WIDTH],
                        //          mt_val[genvar_i*VAL_WIDTH +: VAL_WIDTH]);
                    end
                    if (!mt_tail[genvar_i]) begin
                        $fdisplay(fd_partial[genvar_i], "%0d,%0d,%0d",
                                  mt_row[genvar_i*ROW_WIDTH +: ROW_WIDTH],
                                  mt_col[genvar_i*COL_WIDTH +: COL_WIDTH],
                                  mt_val[genvar_i*VAL_WIDTH +: VAL_WIDTH]);
                    end
                end
            end
        end
    endgenerate


    ////// kernel

    assign axis_mal_rptr_tvalid = mal_row_pointers_valid;
    assign axis_mal_rptr_tdata = mal_row_pointers;
    assign mal_row_pointers_request = axis_mal_rptr_tready;

    assign axis_mal_cv_tvalid = mal_cv_tuples_valid;
    assign axis_mal_cv_tdata = mal_cv_tuples;
    assign mal_cv_tuples_request = axis_mal_cv_tready;

    assign axis_mal_cv_info_tvalid = mal_cv_blk_info_valid;
    assign axis_mal_cv_info_tdata = mal_cv_blk_info;
    assign mal_cv_blk_info_request = axis_mal_cv_info_tready;

    assign mbl_hbm_addr_valid[0] = axis_mbl_addr0_tvalid;
    assign mbl_hbm_addr[0*HBM_ADDR_WIDTH +: HBM_ADDR_WIDTH] = axis_mbl_addr0_tdata;
    assign axis_mbl_addr0_tready = mbl_hbm_addr_request[0];

    assign mbl_hbm_addr_valid[1] = axis_mbl_addr1_tvalid;
    assign mbl_hbm_addr[1*HBM_ADDR_WIDTH +: HBM_ADDR_WIDTH] = axis_mbl_addr1_tdata;
    assign axis_mbl_addr1_tready = mbl_hbm_addr_request[1];

    assign mbl_hbm_addr_valid[2] = axis_mbl_addr2_tvalid;
    assign mbl_hbm_addr[2*HBM_ADDR_WIDTH +: HBM_ADDR_WIDTH] = axis_mbl_addr2_tdata;
    assign axis_mbl_addr2_tready = mbl_hbm_addr_request[2];

    assign mbl_hbm_addr_valid[3] = axis_mbl_addr3_tvalid;
    assign mbl_hbm_addr[3*HBM_ADDR_WIDTH +: HBM_ADDR_WIDTH] = axis_mbl_addr3_tdata;
    assign axis_mbl_addr3_tready = mbl_hbm_addr_request[3];

    assign axis_mbl_data0_tvalid = mbl_hbm_data_valid[0];
    assign axis_mbl_data0_tdata = mbl_hbm_data[0*HBM_DATA_WIDTH +: HBM_DATA_WIDTH];
    assign mbl_hbm_data_request[0] = axis_mbl_data0_tready;

    assign axis_mbl_data1_tvalid = mbl_hbm_data_valid[1];
    assign axis_mbl_data1_tdata = mbl_hbm_data[1*HBM_DATA_WIDTH +: HBM_DATA_WIDTH];
    assign mbl_hbm_data_request[1] = axis_mbl_data1_tready;

    assign axis_mbl_data2_tvalid = mbl_hbm_data_valid[2];
    assign axis_mbl_data2_tdata = mbl_hbm_data[2*HBM_DATA_WIDTH +: HBM_DATA_WIDTH];
    assign mbl_hbm_data_request[2] = axis_mbl_data2_tready;

    assign axis_mbl_data3_tvalid = mbl_hbm_data_valid[3];
    assign axis_mbl_data3_tdata = mbl_hbm_data[3*HBM_DATA_WIDTH +: HBM_DATA_WIDTH];
    assign mbl_hbm_data_request[3] = axis_mbl_data3_tready;

    assign mt_valid[0] = axis_dout0_tvalid && axis_dout0_tready;
    assign mt_data[0] = axis_dout0_tdata[MT_DATA_WIDTH-1 : 0];
    assign axis_dout0_tready = 1;

    assign mt_valid[1] = axis_dout1_tvalid && axis_dout1_tready;
    assign mt_data[1] = axis_dout1_tdata[MT_DATA_WIDTH-1 : 0];
    assign axis_dout1_tready = 1;

    assign mt_valid[2] = axis_dout2_tvalid && axis_dout2_tready;
    assign mt_data[2] = axis_dout2_tdata[MT_DATA_WIDTH-1 : 0];
    assign axis_dout2_tready = 1;

    assign mt_valid[3] = axis_dout3_tvalid && axis_dout3_tready;
    assign mt_data[3] = axis_dout3_tdata[MT_DATA_WIDTH-1 : 0];
    assign axis_dout3_tready = 1;

    assign mt_valid[4] = axis_dout4_tvalid && axis_dout4_tready;
    assign mt_data[4] = axis_dout4_tdata[MT_DATA_WIDTH-1 : 0];
    assign axis_dout4_tready = 1;

    assign mt_valid[5] = axis_dout5_tvalid && axis_dout5_tready;
    assign mt_data[5] = axis_dout5_tdata[MT_DATA_WIDTH-1 : 0];
    assign axis_dout5_tready = 1;

    assign mt_valid[6] = axis_dout6_tvalid && axis_dout6_tready;
    assign mt_data[6] = axis_dout6_tdata[MT_DATA_WIDTH-1 : 0];
    assign axis_dout6_tready = 1;

    assign mt_valid[7] = axis_dout7_tvalid && axis_dout7_tready;
    assign mt_data[7] = axis_dout7_tdata[MT_DATA_WIDTH-1 : 0];
    assign axis_dout7_tready = 1;

    generate
        for (genvar_i = 0; genvar_i < MT_N_WAYS; genvar_i = genvar_i + 1) begin
            assign mt_row[genvar_i*ROW_WIDTH +: ROW_WIDTH] = mt_data[genvar_i][MT_ROW_LSB +: ROW_WIDTH];
            assign mt_col[genvar_i*COL_WIDTH +: COL_WIDTH] = mt_data[genvar_i][MT_COL_LSB +: COL_WIDTH];
            assign mt_val[genvar_i*VAL_WIDTH +: VAL_WIDTH] = mt_data[genvar_i][MT_VAL_LSB +: VAL_WIDTH];
            assign mt_tail[genvar_i] = mt_data[genvar_i][MT_TAIL_BIT];
        end
    endgenerate

    assign axil_awvalid = 0;
    assign axil_awaddr = 0;
    assign axil_wvalid = 0;
    assign axil_wdata = 0;
    assign axil_wstrb = 0;
    assign axil_arvalid = 0;
    assign axil_araddr = 0;
    assign axil_rready = 0;
    assign axil_bready = 0;

    KrnlMain #(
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
               .AXIS_MAL_RPTR_WIDTH(AXIS_MAL_RPTR_WIDTH),
               .AXIS_MAL_CV_WIDTH(AXIS_MAL_CV_WIDTH),
               .AXIS_MAL_CV_INFO_WIDTH(AXIS_MAL_CV_INFO_WIDTH),
               .AXIS_MBL_ADDR_WIDTH(AXIS_MBL_ADDR_WIDTH),
               .AXIS_MBL_DATA_WIDTH(AXIS_MBL_DATA_WIDTH),
               .AXIS_DOUT_WIDTH(AXIS_DOUT_WIDTH),
               .AXIL_ADDR_WIDTH(AXIL_ADDR_WIDTH),
               .AXIL_DATA_WIDTH(AXIL_DATA_WIDTH),
               .AXIL_WSTRB_WIDTH(AXIL_WSTRB_WIDTH),
               .AXIL_RESP_WIDTH(AXIL_RESP_WIDTH))
    krnl_main (
               .ap_clk(ap_clk),
               .ap_rst_n(ap_rst_n),
               // AXI stream interfaces
               .axis_mal_rptr_tvalid(axis_mal_rptr_tvalid),
               .axis_mal_rptr_tready(axis_mal_rptr_tready),
               .axis_mal_rptr_tdata(axis_mal_rptr_tdata),
               .axis_mal_cv_tvalid(axis_mal_cv_tvalid),
               .axis_mal_cv_tready(axis_mal_cv_tready),
               .axis_mal_cv_tdata(axis_mal_cv_tdata),
               .axis_mal_cv_info_tvalid(axis_mal_cv_info_tvalid),
               .axis_mal_cv_info_tready(axis_mal_cv_info_tready),
               .axis_mal_cv_info_tdata(axis_mal_cv_info_tdata),
               .axis_mbl_addr0_tvalid(axis_mbl_addr0_tvalid),
               .axis_mbl_addr0_tready(axis_mbl_addr0_tready),
               .axis_mbl_addr0_tdata(axis_mbl_addr0_tdata),
               .axis_mbl_addr1_tvalid(axis_mbl_addr1_tvalid),
               .axis_mbl_addr1_tready(axis_mbl_addr1_tready),
               .axis_mbl_addr1_tdata(axis_mbl_addr1_tdata),
               .axis_mbl_addr2_tvalid(axis_mbl_addr2_tvalid),
               .axis_mbl_addr2_tready(axis_mbl_addr2_tready),
               .axis_mbl_addr2_tdata(axis_mbl_addr2_tdata),
               .axis_mbl_addr3_tvalid(axis_mbl_addr3_tvalid),
               .axis_mbl_addr3_tready(axis_mbl_addr3_tready),
               .axis_mbl_addr3_tdata(axis_mbl_addr3_tdata),
               .axis_mbl_data0_tvalid(axis_mbl_data0_tvalid),
               .axis_mbl_data0_tready(axis_mbl_data0_tready),
               .axis_mbl_data0_tdata(axis_mbl_data0_tdata),
               .axis_mbl_data1_tvalid(axis_mbl_data1_tvalid),
               .axis_mbl_data1_tready(axis_mbl_data1_tready),
               .axis_mbl_data1_tdata(axis_mbl_data1_tdata),
               .axis_mbl_data2_tvalid(axis_mbl_data2_tvalid),
               .axis_mbl_data2_tready(axis_mbl_data2_tready),
               .axis_mbl_data2_tdata(axis_mbl_data2_tdata),
               .axis_mbl_data3_tvalid(axis_mbl_data3_tvalid),
               .axis_mbl_data3_tready(axis_mbl_data3_tready),
               .axis_mbl_data3_tdata(axis_mbl_data3_tdata),
               .axis_dout0_tvalid(axis_dout0_tvalid),
               .axis_dout0_tready(axis_dout0_tready),
               .axis_dout0_tdata(axis_dout0_tdata),
               .axis_dout1_tvalid(axis_dout1_tvalid),
               .axis_dout1_tready(axis_dout1_tready),
               .axis_dout1_tdata(axis_dout1_tdata),
               .axis_dout2_tvalid(axis_dout2_tvalid),
               .axis_dout2_tready(axis_dout2_tready),
               .axis_dout2_tdata(axis_dout2_tdata),
               .axis_dout3_tvalid(axis_dout3_tvalid),
               .axis_dout3_tready(axis_dout3_tready),
               .axis_dout3_tdata(axis_dout3_tdata),
               .axis_dout4_tvalid(axis_dout4_tvalid),
               .axis_dout4_tready(axis_dout4_tready),
               .axis_dout4_tdata(axis_dout4_tdata),
               .axis_dout5_tvalid(axis_dout5_tvalid),
               .axis_dout5_tready(axis_dout5_tready),
               .axis_dout5_tdata(axis_dout5_tdata),
               .axis_dout6_tvalid(axis_dout6_tvalid),
               .axis_dout6_tready(axis_dout6_tready),
               .axis_dout6_tdata(axis_dout6_tdata),
               .axis_dout7_tvalid(axis_dout7_tvalid),
               .axis_dout7_tready(axis_dout7_tready),
               .axis_dout7_tdata(axis_dout7_tdata),
               // AXI lite interface
               .axil_slv_awvalid(axil_awvalid),
               .axil_slv_awready(axil_awready),
               .axil_slv_awaddr(axil_awaddr),
               .axil_slv_wvalid(axil_wvalid),
               .axil_slv_wready(axil_wready),
               .axil_slv_wdata(axil_wdata),
               .axil_slv_wstrb(axil_wstrb),
               .axil_slv_arvalid(axil_arvalid),
               .axil_slv_arready(axil_arready),
               .axil_slv_araddr(axil_araddr),
               .axil_slv_rvalid(axil_rvalid),
               .axil_slv_rready(axil_rready),
               .axil_slv_rdata(axil_rdata),
               .axil_slv_rresp(axil_rresp),
               .axil_slv_bvalid(axil_bvalid),
               .axil_slv_bready(axil_bready),
               .axil_slv_bresp(axil_bresp));

endmodule
