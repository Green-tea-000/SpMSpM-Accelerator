module FloatAdderPipe #(parameter VALUE_WIDTH = 32,
                      parameter ROW_WIDTH = 32,
                      parameter COL_WIDTH = 32,
                      parameter MERGE_WAYS = 8,
                      parameter PIPE_LINE_STAGES = 8)
                     (input  wire clk,
                      input  wire rst,
                      
                      input  wire                     fap_input_isadd,

                      input  wire [VALUE_WIDTH-1 : 0] fap_input_val_a,
                      input  wire [ROW_WIDTH-1   : 0] fap_input_row_a,
                      input  wire [COL_WIDTH-1   : 0] fap_input_col_a,
                      input  wire                     fap_input_istail_a,
                      input  wire                     fap_input_isvalid_a,

                      input  wire [VALUE_WIDTH-1 : 0] fap_input_val_b,
                      input  wire [ROW_WIDTH-1   : 0] fap_input_row_b,
                      input  wire [COL_WIDTH-1   : 0] fap_input_col_b,
                      input  wire                     fap_input_istail_b,
                      input  wire                     fap_input_isvalid_b,

                      output wire [VALUE_WIDTH-1 : 0] fap_output_val_a,
                      output wire [ROW_WIDTH-1   : 0] fap_output_row_a,
                      output wire [COL_WIDTH-1   : 0] fap_output_col_a,
                      output wire                     fap_output_istail_a,
                      output wire                     fap_output_isvalid_a,

                      output wire [VALUE_WIDTH-1 : 0] fap_output_val_b,
                      output wire [ROW_WIDTH-1   : 0] fap_output_row_b,
                      output wire [COL_WIDTH-1   : 0] fap_output_col_b,
                      output wire                     fap_output_istail_b,
                      output wire                     fap_output_isvalid_b
                      );

    reg [PIPE_LINE_STAGES:0] fap_pipe_regs_isadd;

    reg [VALUE_WIDTH-1:0]  fap_pipe_regs_val_a     [PIPE_LINE_STAGES:0];
    reg [ROW_WIDTH-1:0]    fap_pipe_regs_row_a     [PIPE_LINE_STAGES:0];
    reg [COL_WIDTH-1:0]    fap_pipe_regs_col_a     [PIPE_LINE_STAGES:0];
    reg                    fap_pipe_regs_istail_a  [PIPE_LINE_STAGES:0];
    reg                    fap_pipe_regs_isvalid_a [PIPE_LINE_STAGES:0];


    reg [VALUE_WIDTH-1:0]  fap_pipe_regs_val_b     [PIPE_LINE_STAGES:0];
    reg [ROW_WIDTH-1:0]    fap_pipe_regs_row_b     [PIPE_LINE_STAGES:0];
    reg [COL_WIDTH-1:0]    fap_pipe_regs_col_b     [PIPE_LINE_STAGES:0];
    reg                    fap_pipe_regs_istail_b  [PIPE_LINE_STAGES:0];
    reg                    fap_pipe_regs_isvalid_b [PIPE_LINE_STAGES:0];

    wire [VALUE_WIDTH-1:0] fap_added_val_ab;
    wire                   fap_axis_a_tready;
    wire                   fap_axis_b_tready;
    wire                   fap_axis_ab_tvalid;

    genvar gen_i;

    generate
        for(gen_i = 0; gen_i <= PIPE_LINE_STAGES; gen_i = gen_i + 1) begin
            if(gen_i == 0) begin    
                always@(posedge clk) begin
                    if(rst) begin
                        fap_pipe_regs_isadd[gen_i] <= 1'b0;
                    end

                    else begin
                        fap_pipe_regs_isadd[gen_i] <= fap_input_isadd;
                    end
                end                
            end

            else begin
                always@(posedge clk) begin
                    if(rst) begin
                        fap_pipe_regs_isadd[gen_i] <= 1'b0;
                    end

                    else begin
                        fap_pipe_regs_isadd[gen_i] <= fap_pipe_regs_isadd[gen_i-1];
                    end
                end                
            end
        end
    endgenerate

    generate
        for(gen_i = 0; gen_i <= PIPE_LINE_STAGES; gen_i = gen_i + 1) begin
            if(gen_i == 0) begin
                always@(posedge clk) begin
                    if(rst) begin
                        fap_pipe_regs_val_a    [0] <= {(VALUE_WIDTH){1'b0}};
                        fap_pipe_regs_row_a    [0] <= {(ROW_WIDTH){1'b0}};
                        fap_pipe_regs_col_a    [0] <= {(COL_WIDTH){1'b0}};
                        fap_pipe_regs_istail_a [0] <= 1'b0;
                        fap_pipe_regs_isvalid_a[0] <= 1'b0;

                        fap_pipe_regs_val_b    [0] <= {(VALUE_WIDTH){1'b0}};
                        fap_pipe_regs_row_b    [0] <= {(ROW_WIDTH){1'b0}};
                        fap_pipe_regs_col_b    [0] <= {(COL_WIDTH){1'b0}};
                        fap_pipe_regs_istail_b [0] <= 1'b0;
                        fap_pipe_regs_isvalid_b[0] <= 1'b0;
                    end

                    else begin
                        fap_pipe_regs_val_a    [0] <= fap_input_val_a;
                        fap_pipe_regs_row_a    [0] <= fap_input_row_a;
                        fap_pipe_regs_col_a    [0] <= fap_input_col_a;
                        fap_pipe_regs_istail_a [0] <= fap_input_istail_a;
                        fap_pipe_regs_isvalid_a[0] <= fap_input_isvalid_a;

                        fap_pipe_regs_val_b    [0] <= fap_input_val_b;
                        fap_pipe_regs_row_b    [0] <= fap_input_row_b;
                        fap_pipe_regs_col_b    [0] <= fap_input_col_b;
                        fap_pipe_regs_istail_b [0] <= fap_input_istail_b;
                        fap_pipe_regs_isvalid_b[0] <= fap_input_isvalid_b;
                    end
                end
            end

            else begin
                    always@(posedge clk) begin
                    if(rst) begin
                        fap_pipe_regs_val_a    [gen_i] <= {(VALUE_WIDTH){1'b0}};
                        fap_pipe_regs_row_a    [gen_i] <= {(ROW_WIDTH){1'b0}};
                        fap_pipe_regs_col_a    [gen_i] <= {(COL_WIDTH){1'b0}};
                        fap_pipe_regs_istail_a [gen_i] <= 1'b0;
                        fap_pipe_regs_isvalid_a[gen_i] <= 1'b0;

                        fap_pipe_regs_val_b    [gen_i] <= {(VALUE_WIDTH){1'b0}};
                        fap_pipe_regs_row_b    [gen_i] <= {(ROW_WIDTH){1'b0}};
                        fap_pipe_regs_col_b    [gen_i] <= {(COL_WIDTH){1'b0}};
                        fap_pipe_regs_istail_b [gen_i] <= 1'b0;
                        fap_pipe_regs_isvalid_b[gen_i] <= 1'b0;
                    end

                    else begin
                        fap_pipe_regs_val_a    [gen_i] <= fap_pipe_regs_val_a     [gen_i-1];
                        fap_pipe_regs_row_a    [gen_i] <= fap_pipe_regs_row_a     [gen_i-1];
                        fap_pipe_regs_col_a    [gen_i] <= fap_pipe_regs_col_a     [gen_i-1];
                        fap_pipe_regs_istail_a [gen_i] <= fap_pipe_regs_istail_a  [gen_i-1];
                        fap_pipe_regs_isvalid_a[gen_i] <= fap_pipe_regs_isvalid_a [gen_i-1];

                        fap_pipe_regs_val_b    [gen_i] <= fap_pipe_regs_val_b     [gen_i-1];
                        fap_pipe_regs_row_b    [gen_i] <= fap_pipe_regs_row_b     [gen_i-1];
                        fap_pipe_regs_col_b    [gen_i] <= fap_pipe_regs_col_b     [gen_i-1];
                        fap_pipe_regs_istail_b [gen_i] <= fap_pipe_regs_istail_b  [gen_i-1];
                        fap_pipe_regs_isvalid_b[gen_i] <= fap_pipe_regs_isvalid_b [gen_i-1];
                    end
                end
            end
        end
    endgenerate

    assign fap_output_val_a     = (fap_pipe_regs_isadd[PIPE_LINE_STAGES] ? {(VALUE_WIDTH){1'b0}} : fap_pipe_regs_val_a    [PIPE_LINE_STAGES]);
    assign fap_output_row_a     = fap_pipe_regs_row_a    [PIPE_LINE_STAGES];
    assign fap_output_col_a     = fap_pipe_regs_col_a    [PIPE_LINE_STAGES];
    assign fap_output_istail_a  = fap_pipe_regs_istail_a [PIPE_LINE_STAGES];
    assign fap_output_isvalid_a = fap_pipe_regs_isvalid_a[PIPE_LINE_STAGES];
    
    assign fap_output_val_b     = (fap_pipe_regs_isadd[PIPE_LINE_STAGES] ? fap_added_val_ab     : fap_pipe_regs_val_b    [PIPE_LINE_STAGES]);
    assign fap_output_row_b     = fap_pipe_regs_row_b    [PIPE_LINE_STAGES];
    assign fap_output_col_b     = fap_pipe_regs_col_b    [PIPE_LINE_STAGES];
    assign fap_output_istail_b  = fap_pipe_regs_istail_b [PIPE_LINE_STAGES];
    assign fap_output_isvalid_b = fap_pipe_regs_isvalid_b[PIPE_LINE_STAGES];


 addfp32_0 addfp32_0_inst (
  .aclk                (clk),
  .aresetn             (~rst),
  .s_axis_a_tvalid     (1'b1),
  .s_axis_a_tready     (fap_axis_a_tready),
  .s_axis_a_tdata      (fap_pipe_regs_val_a[0]),
  .s_axis_b_tvalid     (1'b1),
  .s_axis_b_tready     (fap_axis_b_tready),
  .s_axis_b_tdata      (fap_pipe_regs_val_b[0]),
  .m_axis_result_tvalid(fap_axis_ab_tvalid),
  .m_axis_result_tready(1'b1),
  .m_axis_result_tdata (fap_added_val_ab)
);

endmodule

