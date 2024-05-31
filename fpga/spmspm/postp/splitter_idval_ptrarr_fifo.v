module SPLITTER_IDVAL_PTRARR_FIFO
  #(
    parameter VALUE_WIDTH           = 32,
    parameter ROW_WIDTH             = 32,
    parameter COL_WIDTH             = 32,
    parameter MERGE_WAYS            = 8,
    parameter VALID_DATA_CNT_WIDTH  = $clog2(MERGE_WAYS + 1),
    parameter SIPF_FIFO_DEPTH       = 128,
    parameter SIPF_FIFO_DATA_WIDTH1 = VALUE_WIDTH + ROW_WIDTH + COL_WIDTH + 2, // payload
    parameter SIPF_FIFO_DATA_WIDTH2 =  VALID_DATA_CNT_WIDTH, // zero elimi valid data cnt
    // control credit counter using valid data cnt fifo
    parameter SIPF_CREDIT_WIDTH     = $clog2(SIPF_FIFO_DEPTH + 1))
    (
     input wire                                 clk,
     input wire                                 rst,

     input  wire                                sipf_input_ren,
     input  wire                                sipf_input_wen,

     // from input manager
     input  wire [VALID_DATA_CNT_WIDTH-1 : 0]   sipf_input_credit_in,

     input  wire [MERGE_WAYS*VALUE_WIDTH-1 : 0] sipf_input_val,
     input  wire [MERGE_WAYS*ROW_WIDTH-1 : 0]   sipf_input_row,
     input  wire [MERGE_WAYS*COL_WIDTH-1 : 0]   sipf_input_col,
     input  wire [MERGE_WAYS-1 : 0]             sipf_input_istail,
     input  wire [MERGE_WAYS-1 : 0]             sipf_input_isvalid,
     input  wire [VALID_DATA_CNT_WIDTH-1 : 0]   sipf_input_valid_data_cnt,

     output reg  [MERGE_WAYS*VALUE_WIDTH-1 : 0] sipf_output_val,
     output reg  [MERGE_WAYS*ROW_WIDTH-1 : 0]   sipf_output_row,
     output reg  [MERGE_WAYS*COL_WIDTH-1 : 0]   sipf_output_col,
     output reg  [MERGE_WAYS-1 : 0]             sipf_output_istail,
     output reg  [MERGE_WAYS-1 : 0]             sipf_output_isvalid,
     output reg  [VALID_DATA_CNT_WIDTH-1 : 0]   sipf_output_valid_data_cnt,

     // control valid data cnt fifo (FIFO2)
     output wire                                sipf_output_empty,
     output wire                                sipf_output_full,
    
     output wire [SIPF_CREDIT_WIDTH-1 : 0]      sipf_output_credit_counter,
     output wire [VALID_DATA_CNT_WIDTH-1 : 0]   sipf_output_credit_out);

    integer loop_i;
    genvar gen_i;
    
    reg  [SIPF_CREDIT_WIDTH-1 : 0]     sipf_credit_counter_reg;
    reg  [SIPF_CREDIT_WIDTH-1 : 0]     sipf_credit_out_reg;

    wire                               sipf_fifo_write_enable;

    wire [SIPF_FIFO_DATA_WIDTH1-1 : 0] sipf_pfifo_idata_wire [MERGE_WAYS-1:0];
    wire [SIPF_FIFO_DATA_WIDTH1-1 : 0] sipf_pfifo_odata_wire [MERGE_WAYS-1:0];
    
    wire [VALID_DATA_CNT_WIDTH-1 : 0]  sipf_vfifo_idata_wire;
    wire [VALID_DATA_CNT_WIDTH-1 : 0]  sipf_vfifo_odata_wire;

    // credit counter control (sipf_input_credit is MERGE_WAYS or 0)
    assign sipf_output_credit_counter = sipf_credit_counter_reg - 
                                        ((sipf_input_credit_in >= 1)? 1 : 0) +
                                        sipf_credit_out_reg;

    always @(posedge clk) begin
        if(rst) begin
            sipf_credit_counter_reg <= SIPF_FIFO_DEPTH;
        end else begin
            sipf_credit_counter_reg <= sipf_output_credit_counter;
        end
    end

    always @(posedge clk) begin
        if(rst) begin
            sipf_credit_out_reg <= 0;
        end else begin
            // if there is a valid element, credit counter is increased by one.
            // increase if there is a valid bundle whose all values are zero.
            sipf_credit_out_reg <= (sipf_output_isvalid[0]) +
                                   ((sipf_input_valid_data_cnt == 0) && sipf_input_isvalid[0]);
        end
    end

    //MERGE_WAYS FIFOs for payload
    generate
        for(gen_i = 0 ; gen_i < MERGE_WAYS; gen_i = gen_i + 1) begin
            assign sipf_pfifo_idata_wire[gen_i] = {sipf_input_val[gen_i*VALUE_WIDTH +: VALUE_WIDTH],
                                                   sipf_input_row[gen_i*ROW_WIDTH +: ROW_WIDTH],
                                                   sipf_input_col[gen_i*COL_WIDTH +: COL_WIDTH],
                                                   sipf_input_istail[gen_i],
                                                   sipf_input_isvalid[gen_i]};

            // SyncFIFOBRAM_2 #(
            //                  .DEPTH(SIPF_FIFO_DEPTH),
            //                  .DATA_WIDTH(SIPF_FIFO_DATA_WIDTH1))
            // sipf_payload_fifo (
            //                    .clk(clk),
            //                    .i_rst(rst),
            //                    .i_wen(sipf_input_wen),
            //                    .i_data(sipf_pfifo_idata_wire[gen_i]),
            //                    .i_ren(sipf_input_ren),
            //                    .o_data(sipf_pfifo_odata_wire[gen_i]),
            //                    .o_empty(),
            //                    .o_full(),
            //                    .o_rvalid());

            SyncFIFOPostP #(
                            .DEPTH(SIPF_FIFO_DEPTH),
                            .DATA_WIDTH(SIPF_FIFO_DATA_WIDTH1))
            sipf_payload_fifo (
                               .clk(clk),
                               .i_rst(rst),
                               .i_wen(sipf_input_wen),
                               .i_data(sipf_pfifo_idata_wire[gen_i]),
                               .i_ren(sipf_input_ren),
                               .o_data(sipf_pfifo_odata_wire[gen_i]),
                               .o_empty(),
                               .o_full(),
                               .o_rvalid());
        end
    endgenerate


    // one FIFO for valid data cnt
    assign sipf_vfifo_idata_wire = sipf_input_valid_data_cnt;

    // SyncFIFOBRAM_2 #(
    //                  .DEPTH(SIPF_FIFO_DEPTH),
    //                  .DATA_WIDTH(SIPF_FIFO_DATA_WIDTH2))
    // sipf_valid_cnt_fifo (
    //                      .clk(clk),
    //                      .i_rst(rst),
    //                      .i_wen(sipf_input_wen),
    //                      .i_data(sipf_vfifo_idata_wire),
    //                      .i_ren(sipf_input_ren),
    //                      .o_data(sipf_vfifo_odata_wire),
    //                      .o_empty(sipf_output_empty),
    //                      .o_full(sipf_output_full),
    //                      .o_rvalid());

    SyncFIFOPostP #(
                    .DEPTH(SIPF_FIFO_DEPTH),
                    .DATA_WIDTH(SIPF_FIFO_DATA_WIDTH2))
    sipf_valid_cnt_fifo (
                         .clk(clk),
                         .i_rst(rst),
                         .i_wen(sipf_input_wen),
                         .i_data(sipf_vfifo_idata_wire),
                         .i_ren(sipf_input_ren),
                         .o_data(sipf_vfifo_odata_wire),
                         .o_empty(sipf_output_empty),
                         .o_full(sipf_output_full),
                         .o_rvalid());


    // module's outputs

    generate
        for(gen_i = 0; gen_i < MERGE_WAYS; gen_i = gen_i + 1) begin
            always @(posedge clk) begin
                if (rst) begin
                    sipf_output_val[gen_i*VALUE_WIDTH +: VALUE_WIDTH] <= 0;
                    sipf_output_row[gen_i*ROW_WIDTH +: ROW_WIDTH] <= 0;
                    sipf_output_col[gen_i*COL_WIDTH +: COL_WIDTH] <= 0;
                    sipf_output_istail[gen_i] <= 1'b0;
                    sipf_output_isvalid[gen_i] <= 1'b0;
                end else begin
                    sipf_output_val[gen_i*VALUE_WIDTH +: VALUE_WIDTH] <= sipf_pfifo_odata_wire[gen_i][2+COL_WIDTH+ROW_WIDTH +: VALUE_WIDTH];
                    sipf_output_row[gen_i*ROW_WIDTH +: ROW_WIDTH] <= sipf_pfifo_odata_wire[gen_i][2+COL_WIDTH +: ROW_WIDTH];
                    sipf_output_col[gen_i*COL_WIDTH +: COL_WIDTH] <= sipf_pfifo_odata_wire[gen_i][2 +: COL_WIDTH];
                    sipf_output_istail[gen_i] <= sipf_pfifo_odata_wire[gen_i][1];
                    sipf_output_isvalid[gen_i] <= sipf_pfifo_odata_wire[gen_i][0];
                end
            end
        end
    endgenerate

    always @(posedge clk) begin
        if (rst) begin
            sipf_output_valid_data_cnt <= 0;
        end else begin
            sipf_output_valid_data_cnt <= sipf_vfifo_odata_wire;
        end
    end

    // depends on a top valid element in an output bundle
    assign sipf_output_credit_out = (sipf_pfifo_odata_wire[0][0])? MERGE_WAYS : 0;

endmodule
