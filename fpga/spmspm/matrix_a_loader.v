module MatrixALoader
  #(
    ////// data width of each HBM channel
    parameter HBM_DATA_WIDTH    = 512,
    ////// matrix data format
    parameter RPTR_WIDTH        = 32,
    parameter ROW_WIDTH         = 32,
    parameter COL_WIDTH         = 32,
    parameter VAL_WIDTH         = 32,
    parameter CV_WIDTH          = COL_WIDTH + VAL_WIDTH, // CV: column-value tuple
    parameter VAL_LSB           = 0,
    parameter COL_LSB           = VAL_WIDTH,
    ////// loader
    // CV_BLK_INFO_WIDTH must be larger (>) than $clog2(MT_N_WAYS+1)
    //   - [CV_BLK_INFO_WIDTH-1]     => last data block from HBM?
    //   - [CV_BLK_INFO_WIDTH-2 : 0] => number of CV tuples contained in data block from HBM
    //                                  (only used for the last data block)
    parameter CV_BLK_INFO_WIDTH = 8,
    ////// merge tree
    parameter MT_N_WAYS         = 8)
    (
     input  wire                             clk,
     input  wire                             i_rst,
     ////// interface to HBM controller
     input  wire [HBM_DATA_WIDTH-1 : 0]      i_row_pointers,
     input  wire                             i_row_pointers_valid,
     output wire                             o_row_pointers_request,
     input  wire [HBM_DATA_WIDTH-1 : 0]      i_cv_tuples,
     input  wire                             i_cv_tuples_valid,
     output wire                             o_cv_tuples_request,
     // i_cv_blk_info[CV_BLK_INFO_WIDTH-1]     => last data block from HBM?
     // i_cv_blk_info[CV_BLK_INFO_WIDTH-2 : 0] => number of CV tuples contained in data block from HBM
     //                                           (only used for the last data block)
     input  wire [CV_BLK_INFO_WIDTH-1 : 0]   i_cv_blk_info,
     input  wire                             i_cv_blk_info_valid,
     output wire                             o_cv_blk_info_request,
     ////// interface to PMCUs
     input  wire                             i_rows_request,
     output wire [MT_N_WAYS*ROW_WIDTH-1 : 0] o_rows,
     output wire                             o_rows_valid,
     output wire [MT_N_WAYS-1 : 0]           o_rows_last,
     input  wire                             i_cols_request,
     output wire [MT_N_WAYS*COL_WIDTH-1 : 0] o_cols,
     output wire                             o_cols_valid,
     input  wire                             i_vals_request,
     output wire [MT_N_WAYS*VAL_WIDTH-1 : 0] o_vals,
     output wire                             o_vals_valid,
     output wire [MT_N_WAYS-1 : 0]           o_cols_vals_last);


    localparam CV_BLK_SIZE = HBM_DATA_WIDTH / CV_WIDTH;


    // pointer-to-row converter
    wire [HBM_DATA_WIDTH-1 : 0]        prc_pointers;
    wire                               prc_pointers_valid;
    wire                               prc_pointers_request;
    wire                               prc_rows_request;
    wire [MT_N_WAYS*ROW_WIDTH-1 : 0]   prc_rows;
    wire                               prc_rows_valid;
    wire [MT_N_WAYS-1 : 0]             prc_rows_last;

    // column-value distributor
    wire [HBM_DATA_WIDTH-1 : 0]        cvd_cv_tuples;
    wire                               cvd_cv_tuples_valid;
    wire                               cvd_cv_tuples_last;
    wire [$clog2(CV_BLK_SIZE+1)-1 : 0] cvd_cv_tuples_num;
    wire                               cvd_cv_tuples_request;
    wire                               cvd_cols_request;
    wire [MT_N_WAYS*COL_WIDTH-1 : 0]   cvd_cols;
    wire                               cvd_cols_valid;
    wire                               cvd_vals_request;
    wire [MT_N_WAYS*VAL_WIDTH-1 : 0]   cvd_vals;
    wire                               cvd_vals_valid;
    wire [MT_N_WAYS-1 : 0]             cvd_cols_vals_last;


    assign o_row_pointers_request = prc_pointers_request;

    assign o_cv_tuples_request = cvd_cv_tuples_request && i_cv_blk_info_valid;
    assign o_cv_blk_info_request = cvd_cv_tuples_request && i_cv_tuples_valid;

    assign o_rows = prc_rows;
    assign o_rows_valid = prc_rows_valid;
    assign o_rows_last = prc_rows_last;

    assign o_cols = cvd_cols;
    assign o_cols_valid = cvd_cols_valid;
    assign o_vals = cvd_vals;
    assign o_vals_valid = cvd_vals_valid;
    assign o_cols_vals_last = cvd_cols_vals_last;


    // integer tmp_i;
    // integer tmp_counter;
    // always @(posedge clk) begin
    //     if (i_rst) begin
    //         tmp_counter <= 0;
    //     end else begin
    //         if (prc_rows_request && prc_rows_valid) begin
    //             $display("batch %0d:", tmp_counter);
    //             tmp_counter <= tmp_counter + 1;
    //             for (tmp_i = 0; tmp_i < MT_N_WAYS; tmp_i = tmp_i + 1) begin
    //                 $display("  row %0d, last bit = %0d", prc_rows[tmp_i*ROW_WIDTH +: ROW_WIDTH],
    //                          prc_rows_last[tmp_i]);
    //             end
    //         end

    //         // if (cvd_cols_request && cvd_cols_valid) begin
    //         //     $display("batch %0d:", tmp_counter);
    //         //     tmp_counter <= tmp_counter + 1;
    //         //     for (tmp_i = 0; tmp_i < MT_N_WAYS; tmp_i = tmp_i + 1) begin
    //         //         $display("  (%0d, %0d), last bit = %0d", cvd_cols[tmp_i*COL_WIDTH +: COL_WIDTH],
    //         //                  cvd_vals[tmp_i*VAL_WIDTH +: VAL_WIDTH],
    //         //                  cvd_cols_vals_last[tmp_i]);
    //         //     end
    //         // end
    //     end
    // end


    ////// pointer-to-row converter

    assign prc_pointers = i_row_pointers;
    assign prc_pointers_valid = i_row_pointers_valid;
    assign prc_rows_request = i_rows_request;

    PointerIndexConverter #(
                            .POINTER_WIDTH(RPTR_WIDTH),
                            .N_POINTERS(HBM_DATA_WIDTH/RPTR_WIDTH),
                            .INDEX_WIDTH(ROW_WIDTH),
                            .N_INDICES(MT_N_WAYS))
    prc (
         .clk(clk),
         .i_rst(i_rst),
         .i_pointers(prc_pointers),
         .i_pointers_valid(prc_pointers_valid),
         .o_pointers_request(prc_pointers_request),
         .i_indices_request(prc_rows_request),
         .o_indices(prc_rows),
         .o_indices_valid(prc_rows_valid),
         .o_indices_last(prc_rows_last));


    ////// column-value distributor

    assign cvd_cv_tuples = i_cv_tuples;
    assign cvd_cv_tuples_valid = i_cv_tuples_valid && i_cv_blk_info_valid;
    assign cvd_cv_tuples_last = i_cv_blk_info[CV_BLK_INFO_WIDTH-1];
    assign cvd_cv_tuples_num = i_cv_blk_info[$clog2(CV_BLK_SIZE+1)-1 : 0];
    assign cvd_cols_request = i_cols_request;
    assign cvd_vals_request = i_vals_request;

    IndexValDistributor #(
                          .INDEX_WIDTH(COL_WIDTH),
                          .VAL_WIDTH(VAL_WIDTH),
                          .TUPLE_WIDTH(CV_WIDTH),
                          .VAL_LSB(VAL_LSB),
                          .INDEX_LSB(COL_LSB),
                          .N_TUPLES(CV_BLK_SIZE),
                          .N_WAYS(MT_N_WAYS))
    cvd (
         .clk(clk),
         .i_rst(i_rst),
         .i_index_val_tuples(cvd_cv_tuples),
         .i_index_val_tuples_valid(cvd_cv_tuples_valid),
         .i_index_val_tuples_last(cvd_cv_tuples_last),
         .i_index_val_tuples_num(cvd_cv_tuples_num),
         .o_index_val_tuples_request(cvd_cv_tuples_request),
         .i_indices_request(cvd_cols_request),
         .o_indices(cvd_cols),
         .o_indices_valid(cvd_cols_valid),
         .i_vals_request(cvd_vals_request),
         .o_vals(cvd_vals),
         .o_vals_valid(cvd_vals_valid),
         .o_indices_vals_last(cvd_cols_vals_last));

endmodule
