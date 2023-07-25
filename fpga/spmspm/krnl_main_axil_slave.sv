module KrnlMainAXILSlave #(
                           parameter ADDR_WIDTH  = 12,
                           // AXI lite => only DATA_WIDTH=32 is supported
                           parameter DATA_WIDTH  = 32,
                           // each write strobe signal corresponds to
                           // one byte of the write data bus
                           // WSTRB[i] = 1 => WDATA[8*i +: 8] contains
                           // valid information to be updated in memory
                           parameter WSTRB_WIDTH = DATA_WIDTH / 8,
                           // write/read response code
                           //   2'b00 (OKAY): normal access success
                           //   2'b01 (EXOKAY): exclusive access okay
                           //   2'b10 (SLVERR): slave error
                           //   2'b11 (DECERR): decode error
                           parameter RESP_WIDTH  = 2)
    (
     input  wire                     ACLK,
     input  wire                     ARESETn,
     // AXI signals
     input  wire [ADDR_WIDTH-1 : 0]  AWADDR,
     input  wire                     AWVALID,
     output wire                     AWREADY,
     input  wire [DATA_WIDTH-1 : 0]  WDATA,
     input  wire [WSTRB_WIDTH-1 : 0] WSTRB,
     input  wire                     WVALID,
     output wire                     WREADY,
     output wire [RESP_WIDTH-1 : 0]  BRESP,
     output wire                     BVALID,
     input  wire                     BREADY,
     input  wire [ADDR_WIDTH-1 : 0]  ARADDR,
     input  wire                     ARVALID,
     output wire                     ARREADY,
     output wire [DATA_WIDTH-1 : 0]  RDATA,
     output wire [RESP_WIDTH-1 : 0]  RRESP,
     output wire                     RVALID,
     input  wire                     RREADY,
     // control signals
     output wire                     ap_start,
     input  wire                     ap_done,
     output wire [DATA_WIDTH-1 : 0]  max_row,
     input  wire [DATA_WIDTH-1 : 0]  cycles_lsb,
     input  wire [DATA_WIDTH-1 : 0]  cycles_msb);

    // register address map (e.g., (ADDR_WIDTH=12) 0x000, 0x004, 0x008, ...)
    //   0x000: CTRL
    //   0x100: MXROW
    //   0x104: CYCLES_LSB
    //   0x108: CYCLES_MSB
    //   custom addresses are set from 0x100 to avoid (possible) conflict with reserved addresses
    //   (see https://docs.xilinx.com/r/en-US/ug1399-vitis-hls/S_AXILITE-Control-Register-Map)
    localparam ADDR_CTRL       = 12'h000;
    localparam ADDR_MXROW      = 12'h100;
    localparam ADDR_CYCLES_LSB = 12'h104;
    localparam ADDR_CYCLES_MSB = 12'h108;

    // registers write state machine
    localparam STATE_WIDLE  = 2'd0;
    localparam STATE_WDATA  = 2'd1;
    localparam STATE_WRESP  = 2'd2;
    localparam STATE_WRESET = 2'd3;

    // registers read state machine
    localparam STATE_RIDLE  = 2'd0;
    localparam STATE_RDATA  = 2'd1;
    localparam STATE_RRESET = 2'd2;

    reg  [1:0]              wstate;
    reg  [1:0]              wstate_next;
    reg  [ADDR_WIDTH-1 : 0] waddr;
    wire [DATA_WIDTH-1 : 0] wmask;
    wire                    aw_hs;
    wire                    w_hs;

    reg  [1:0]              rstate;
    reg  [1:0]              rstate_next;
    reg  [DATA_WIDTH-1 : 0] rdata;
    wire                    ar_hs;
    wire [ADDR_WIDTH-1 : 0] raddr;
    
    // control register bit
    // ref: https://xilinx.github.io/XRT/2022.2/html/xrt_kernel_executions.html
    reg                     reg_ctrl_ap_idle;
    reg                     reg_ctrl_ap_done;
    wire                    reg_ctrl_ap_ready;
    reg                     reg_ctrl_ap_start;
    reg                     reg_ctrl_ap_continue; // not used in ap_ctrl_hs mode
    wire                    ap_ready; // same as ap_done

    reg  [DATA_WIDTH-1 : 0] reg_max_row;
    reg  [DATA_WIDTH-1 : 0] reg_cycles_lsb;
    reg  [DATA_WIDTH-1 : 0] reg_cycles_msb;

    genvar genvar_i;


    assign ap_start = reg_ctrl_ap_start;
    assign ap_ready = ap_done;
    assign max_row = reg_max_row;


    // AXI write signals
    assign AWREADY = (wstate == STATE_WIDLE);
    assign WREADY  = (wstate == STATE_WDATA);
    assign BRESP   = 2'b00; // write response code = OKAY
    assign BVALID  = (wstate == STATE_WRESP);
    assign aw_hs   = AWVALID & AWREADY;
    assign w_hs    = WVALID & WREADY;
    // write mask
    generate
        for (genvar_i = 0; genvar_i < DATA_WIDTH / 8; genvar_i = genvar_i + 1) begin
            assign wmask[genvar_i*8 +: 8] = (WSTRB[genvar_i])? 8'hff : 8'h00;
        end
    endgenerate

    // wstate
    always @(posedge ACLK) begin
        if (!ARESETn) begin
            wstate <= STATE_WRESET;
        end else begin
            wstate <= wstate_next;
        end
    end
    
    // wstate_next
    always @(*) begin
        case (wstate)
            STATE_WIDLE: begin
                if (AWVALID) begin
                    wstate_next = STATE_WDATA;
                end else begin
                    wstate_next = STATE_WIDLE;
                end
            end
            STATE_WDATA: begin
                if (WVALID) begin
                    wstate_next = STATE_WRESP;
                end else begin
                    wstate_next = STATE_WDATA;
                end
            end
            STATE_WRESP: begin
                if (BREADY) begin
                    wstate_next = STATE_WIDLE;
                end else begin
                    wstate_next = STATE_WRESP;
                end
            end
            default: begin
                wstate_next = STATE_WIDLE;
            end
        endcase
    end
    
    // waddr
    always @(posedge ACLK) begin
        if (aw_hs) begin
            waddr <= AWADDR;
        end
    end


    // AXI read signals
    assign ARREADY = (rstate == STATE_RIDLE);
    assign RDATA   = rdata;
    assign RRESP   = 2'b00; // read response code = OKAY
    assign RVALID  = (rstate == STATE_RDATA);
    assign ar_hs   = ARVALID & ARREADY;
    assign raddr   = ARADDR;

    // rstate
    always @(posedge ACLK) begin
        if (!ARESETn) begin
            rstate <= STATE_RRESET;
        end else begin
            rstate <= rstate_next;
        end
    end
    
    // rstate_next
    always @(*) begin
        case (rstate)
            STATE_RIDLE: begin
                if (ARVALID) begin
                    rstate_next = STATE_RDATA;
                end else begin
                    rstate_next = STATE_RIDLE;
                end
            end
            STATE_RDATA: begin
                if (RREADY & RVALID) begin
                    rstate_next = STATE_RIDLE;
                end else begin
                    rstate_next = STATE_RDATA;
                end
            end
            default: begin
                rstate_next = STATE_RIDLE;
            end
        endcase
    end
    
    // rdata
    always @(posedge ACLK) begin
        if (ar_hs) begin
            case (raddr)
                ADDR_CTRL: begin
                    rdata[0] <= reg_ctrl_ap_start;
                    rdata[1] <= reg_ctrl_ap_done;
                    rdata[2] <= reg_ctrl_ap_idle;
                    rdata[3] <= reg_ctrl_ap_ready;  
                    rdata[4] <= reg_ctrl_ap_continue;
                    rdata[DATA_WIDTH-1 : 5] <= 'h0;
                end
                ADDR_MXROW: begin
                    rdata <= reg_max_row;
                end
                ADDR_CYCLES_LSB: begin
                    rdata <= reg_cycles_lsb;
                end
                ADDR_CYCLES_MSB: begin
                    rdata <= reg_cycles_msb;
                end
            endcase
        end
    end


    // reg_ctrl_ap_start
    always @(posedge ACLK) begin
        if (!ARESETn) begin
            reg_ctrl_ap_start <= 1'b0;
        end else begin
            if (w_hs && waddr == ADDR_CTRL && WSTRB[0] && WDATA[0]) begin
                reg_ctrl_ap_start <= 1'b1;
            end else if (ap_ready) begin
                reg_ctrl_ap_start <= 1'b0; // clear when ap_ready asserted
            end
        end
    end
    
    // reg_ctrl_ap_done
    always @(posedge ACLK) begin
        if (!ARESETn) begin
            reg_ctrl_ap_done <= 1'b0;
        end else begin
            if (ap_done) begin
                reg_ctrl_ap_done <= 1'b1;
            end else if (ar_hs && raddr == ADDR_CTRL) begin
                reg_ctrl_ap_done <= 1'b0; // clear on read
            end
        end
    end

    // reg_ctrl_ap_ready: set to the same as reg_ctrl_ap_done
    assign reg_ctrl_ap_ready = reg_ctrl_ap_done;

    // reg_ctrl_ap_idle
    always @(posedge ACLK) begin
        if (!ARESETn) begin
            reg_ctrl_ap_idle <= 1'b1;
        end else if (!reg_ctrl_ap_idle && ap_done) begin
            reg_ctrl_ap_idle <= 1'b1;
        end else if (reg_ctrl_ap_start) begin
            reg_ctrl_ap_idle <= 1'b0;
        end
    end

    // reg_ctrl_ap_continue
    always @(posedge ACLK) begin
        if (!ARESETn) begin
            reg_ctrl_ap_continue <= 1'b0;
        end else begin
            if (w_hs && waddr == ADDR_CTRL && WSTRB[0] && WDATA[4]) begin
                reg_ctrl_ap_continue <= 1'b1;
            end else begin
                reg_ctrl_ap_continue <= 1'b0; // self clear
            end
        end
    end

    // reg_max_row
`ifndef RUN_SIM_KRNL
    always @(posedge ACLK) begin
        if (!ARESETn) begin
            reg_max_row <= 0;
        end else begin
            if (w_hs && waddr == ADDR_MXROW) begin
                reg_max_row <= (WDATA & wmask) | (reg_max_row & (~wmask));
            end
        end
    end
`endif

    // reg_cycles_lsb
    always @(posedge ACLK) begin
        if (!ARESETn) begin
            reg_cycles_lsb <= 0;
        end else begin
            reg_cycles_lsb <= cycles_lsb;
        end
    end

    // reg_cycles_msb
    always @(posedge ACLK) begin
        if (!ARESETn) begin
            reg_cycles_msb <= 0;
        end else begin
            reg_cycles_msb <= cycles_msb;
        end
    end

endmodule
