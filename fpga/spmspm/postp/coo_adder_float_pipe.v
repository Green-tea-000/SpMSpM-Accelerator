module Coo_Adder_Float_Pipe #(
    parameter VALUE_WIDTH = 32,
    parameter ROW_WIDTH = 32,
    parameter COL_WIDTH = 32,
    parameter MERGE_WAYS = 8,
    parameter PIPE_LINE_STAGES2 = 8)
   (input wire clk,
    input wire rst,

    input  wire                               cafp_input_tvalid,

    input  wire [VALUE_WIDTH-1 : 0]           cafp_input_last_val,
    
    input  wire [MERGE_WAYS*VALUE_WIDTH-1 : 0] cafp_input_val,
    input  wire [MERGE_WAYS*ROW_WIDTH  -1 : 0] cafp_input_row,
    input  wire [MERGE_WAYS*COL_WIDTH  -1 : 0] cafp_input_col,
    input  wire [MERGE_WAYS            -1 : 0] cafp_input_istail,
    input  wire [MERGE_WAYS            -1 : 0] cafp_input_isvalid,

    output wire  [MERGE_WAYS-1 : 0]            cafp_output_islast,
    output wire                                cafp_output_tvalid,

    output wire [MERGE_WAYS*VALUE_WIDTH-1 : 0] cafp_output_val,
    output wire [MERGE_WAYS*ROW_WIDTH  -1 : 0] cafp_output_row,
    output wire [MERGE_WAYS*COL_WIDTH  -1 : 0] cafp_output_col,
    output wire [MERGE_WAYS            -1 : 0] cafp_output_istail,
    output wire [MERGE_WAYS            -1 : 0] cafp_output_isvalid
    );

    reg [ROW_WIDTH-1 : 0]  cafp_added_row_reg;
    reg [COL_WIDTH-1 : 0]  cafp_added_col_reg;
    reg                    cafp_added_istail_reg;
    reg                    cafp_added_isvalid_reg;

    reg [VALUE_WIDTH-1:0]  cafp_pipe_regs_val     [PIPE_LINE_STAGES2-1:0][MERGE_WAYS-1:1];
    reg [ROW_WIDTH-1:0]    cafp_pipe_regs_row     [PIPE_LINE_STAGES2-1:0][MERGE_WAYS-1:1];
    reg [COL_WIDTH-1:0]    cafp_pipe_regs_col     [PIPE_LINE_STAGES2-1:0][MERGE_WAYS-1:1];
    reg                    cafp_pipe_regs_istail  [PIPE_LINE_STAGES2-1:0][MERGE_WAYS-1:1];
    reg                    cafp_pipe_regs_isvalid [PIPE_LINE_STAGES2-1:0][MERGE_WAYS-1:1];

    wire                   cafp_axis_a_tvalid;
    wire                   cafp_axis_a_tready;
    wire [VALUE_WIDTH-1:0] cafp_axis_a_tdata;

    wire                   cafp_axis_b_tvalid;
    wire                   cafp_axis_b_tready;
    wire [VALUE_WIDTH-1:0] cafp_axis_b_tdata;
    
    wire                   cafp_axis_ab_tvalid;
    wire                   cafp_axis_ab_tready;
    wire [VALUE_WIDTH-1:0] cafp_axis_ab_tdata;

    genvar gen_i;
    genvar gen_j;

// regs
    always@(posedge clk) begin
        if(rst) begin
            cafp_added_row_reg     <= {(ROW_WIDTH){1'b0}};
            cafp_added_col_reg     <= {(COL_WIDTH){1'b0}};
            cafp_added_istail_reg  <= 1'b0;
            cafp_added_isvalid_reg <= 1'b0;
        end

        else if (cafp_input_tvalid) begin
            cafp_added_row_reg     <= cafp_input_row[ROW_WIDTH-1 : 0];
            cafp_added_col_reg     <= cafp_input_col[COL_WIDTH-1 : 0];
            cafp_added_istail_reg  <= cafp_input_istail[0];
            cafp_added_isvalid_reg <= cafp_input_isvalid[0];
        end
    end
    
    generate
        for(gen_i = 0; gen_i < PIPE_LINE_STAGES2; gen_i = gen_i + 1) begin
            for(gen_j = 1; gen_j < MERGE_WAYS ; gen_j = gen_j + 1) begin
                if(gen_i == 0) begin
                    always@(posedge clk) begin
                        if(rst) begin
                            cafp_pipe_regs_val    [0][gen_j] <= {(VALUE_WIDTH){1'b0}};
                            cafp_pipe_regs_row    [0][gen_j] <= {(ROW_WIDTH){1'b0}};
                            cafp_pipe_regs_col    [0][gen_j] <= {(COL_WIDTH){1'b0}};
                            cafp_pipe_regs_istail [0][gen_j] <= 1'b0;
                            cafp_pipe_regs_isvalid[0][gen_j] <= 1'b0;
                        end

                        else begin
                            cafp_pipe_regs_val    [0][gen_j] <= cafp_input_val[gen_j*VALUE_WIDTH +: VALUE_WIDTH];
                            cafp_pipe_regs_row    [0][gen_j] <= cafp_input_row[gen_j*ROW_WIDTH +: ROW_WIDTH];
                            cafp_pipe_regs_col    [0][gen_j] <= cafp_input_col[gen_j*COL_WIDTH +: COL_WIDTH];
                            cafp_pipe_regs_istail [0][gen_j] <= cafp_input_istail[gen_j];
                            cafp_pipe_regs_isvalid[0][gen_j] <= cafp_input_isvalid[gen_j];
                        end
                    end
                end

                else begin
                        always@(posedge clk) begin
                        if(rst) begin
                            cafp_pipe_regs_val    [gen_i][gen_j] <= {(VALUE_WIDTH){1'b0}};
                            cafp_pipe_regs_row    [gen_i][gen_j] <= {(ROW_WIDTH){1'b0}};
                            cafp_pipe_regs_col    [gen_i][gen_j] <= {(COL_WIDTH){1'b0}};
                            cafp_pipe_regs_istail [gen_i][gen_j] <= 1'b0;
                            cafp_pipe_regs_isvalid[gen_i][gen_j] <= 1'b0;
                        end

                        else begin
                            cafp_pipe_regs_val    [gen_i][gen_j] <= cafp_pipe_regs_val     [gen_i-1][gen_j];
                            cafp_pipe_regs_row    [gen_i][gen_j] <= cafp_pipe_regs_row     [gen_i-1][gen_j];
                            cafp_pipe_regs_col    [gen_i][gen_j] <= cafp_pipe_regs_col     [gen_i-1][gen_j];
                            cafp_pipe_regs_istail [gen_i][gen_j] <= cafp_pipe_regs_istail  [gen_i-1][gen_j];
                            cafp_pipe_regs_isvalid[gen_i][gen_j] <= cafp_pipe_regs_isvalid [gen_i-1][gen_j];
                        end
                    end
                end
            end
        end
    endgenerate

//  fp instance
    assign cafp_axis_a_tvalid  = cafp_input_tvalid;
    assign cafp_axis_a_tdata   = cafp_input_last_val;

    assign cafp_axis_b_tvalid  = cafp_input_tvalid;
    assign cafp_axis_b_tdata   = cafp_input_val[VALUE_WIDTH-1 : 0]; 

    assign cafp_axis_ab_tready = 1'b1;
    
    addfp32_1 addfp32_1_inst (
    .aclk                (clk),
    .aresetn             (~rst),
    .s_axis_a_tvalid     (cafp_axis_a_tvalid),
    .s_axis_a_tready     (cafp_axis_a_tready),
    .s_axis_a_tdata      (cafp_axis_a_tdata),
    .s_axis_b_tvalid     (cafp_axis_b_tvalid),
    .s_axis_b_tready     (cafp_axis_b_tready),
    .s_axis_b_tdata      (cafp_axis_b_tdata),
    .m_axis_result_tvalid(cafp_axis_ab_tvalid),
    .m_axis_result_tready(cafp_axis_ab_tready),
    .m_axis_result_tdata (cafp_axis_ab_tdata)
    );

// output
    generate
        for(gen_i = 0; gen_i < MERGE_WAYS; gen_i = gen_i + 1) begin
            if(gen_i == 0) begin
                assign cafp_output_val[VALUE_WIDTH-1 : 0] = cafp_axis_ab_tdata;
                assign cafp_output_row[ROW_WIDTH-1 : 0]   = cafp_added_row_reg;
                assign cafp_output_col[COL_WIDTH-1 : 0]   = cafp_added_col_reg;
                assign cafp_output_istail[0]              = cafp_added_istail_reg;
                assign cafp_output_isvalid[0]             = cafp_added_isvalid_reg;
            end
            
            else begin
                assign cafp_output_val[gen_i*VALUE_WIDTH +: VALUE_WIDTH] = cafp_pipe_regs_val    [PIPE_LINE_STAGES2-1][gen_i];
                assign cafp_output_row[gen_i*ROW_WIDTH   +: ROW_WIDTH]   = cafp_pipe_regs_row    [PIPE_LINE_STAGES2-1][gen_i];
                assign cafp_output_col[gen_i*COL_WIDTH   +: COL_WIDTH]   = cafp_pipe_regs_col    [PIPE_LINE_STAGES2-1][gen_i];
                assign cafp_output_istail[gen_i]                         = cafp_pipe_regs_istail [PIPE_LINE_STAGES2-1][gen_i];
                assign cafp_output_isvalid[gen_i]                        = cafp_pipe_regs_isvalid[PIPE_LINE_STAGES2-1][gen_i];
            end            
        end
    endgenerate


    generate
        for(gen_i = 0; gen_i < MERGE_WAYS; gen_i = gen_i + 1) begin
            if(gen_i != MERGE_WAYS - 1) begin
                assign cafp_output_islast[gen_i] = (cafp_output_isvalid[gen_i] ^ cafp_output_isvalid[gen_i+1]);
            end

            else begin
                assign cafp_output_islast[gen_i] = (cafp_output_isvalid[gen_i]);
            end
        end
    endgenerate
    
    assign cafp_output_tvalid = cafp_axis_ab_tvalid;

endmodule

