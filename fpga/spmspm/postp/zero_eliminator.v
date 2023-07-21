module Zero_Eliminator #(parameter VALUE_WIDTH = 64,
                         parameter ROW_WIDTH = 32,
                         parameter COL_WIDTH = 32,
                         parameter MERGE_WAYS = 8,
                         parameter VALID_DATA_CNT_WIDTH = $clog2(MERGE_WAYS + 1)
                        )
                        (input wire clk,
                         input wire rst,

                         input wire [VALUE_WIDTH * MERGE_WAYS - 1 : 0] ze_input_val,
                         input wire [ROW_WIDTH * MERGE_WAYS - 1 : 0]   ze_input_row,
                         input wire [COL_WIDTH * MERGE_WAYS - 1 : 0]   ze_input_col,
                         input wire [MERGE_WAYS - 1 : 0]               ze_input_istail,
                         input wire [MERGE_WAYS - 1 : 0]               ze_input_isvalid,

                         output reg [VALUE_WIDTH * MERGE_WAYS - 1 : 0] ze_output_val,
                         output reg [ROW_WIDTH * MERGE_WAYS - 1 : 0]   ze_output_row,
                         output reg [COL_WIDTH * MERGE_WAYS - 1 : 0]   ze_output_col,
                         output reg [MERGE_WAYS - 1 : 0]               ze_output_istail,
                         output reg [MERGE_WAYS - 1 : 0]               ze_output_isvalid,
                         output reg [VALID_DATA_CNT_WIDTH-1:0]         ze_output_valid_count
                        );
    
    localparam ZE_N_STAGES =          $clog2(MERGE_WAYS);
    
    wire [VALUE_WIDTH * MERGE_WAYS - 1 : 0] ze_wires_val      [ZE_N_STAGES-1:0];
    wire [ROW_WIDTH * MERGE_WAYS - 1 : 0]   ze_wires_row      [ZE_N_STAGES-1:0];
    wire [COL_WIDTH * MERGE_WAYS - 1 : 0]   ze_wires_col      [ZE_N_STAGES-1:0];
    wire [MERGE_WAYS - 1 : 0]               ze_wires_istail   [ZE_N_STAGES-1:0];
    wire [MERGE_WAYS - 1 : 0]               ze_wires_isvalid  [ZE_N_STAGES-1:0];
    wire [VALID_DATA_CNT_WIDTH - 1 : 0]     ze_wires_valid_cnt[ZE_N_STAGES-1:0];

 //**************************************************************************************************************
 /*
// initialization
    always@(posedge clk) begin
        if(rst) begin
                ze_output_val       <= {(VALUE_WIDTH * MERGE_WAYS){1'b0}};
                ze_output_row       <= {(ROW_WIDTH * MERGE_WAYS){1'b0}};
                ze_output_col       <= {(COL_WIDTH * MERGE_WAYS){1'b0}};
                ze_output_istail    <= {MERGE_WAYS{1'b0}};
                ze_output_isvalid   <= {MERGE_WAYS{1'b0}};
                ze_output_valid_count <= 0;
        end
    end
*/

//**************************************************************************************************************

    generate
        for(genvar i = 0; i < ZE_N_STAGES ; i = i + 1) begin
            if(i == 0)begin
                Zero_Counter #(.VALUE_WIDTH          (VALUE_WIDTH),
                                .ROW_WIDTH           (ROW_WIDTH),
                                .COL_WIDTH           (COL_WIDTH),
                                .MERGE_WAYS          (MERGE_WAYS),
                                .ZERO_CNT_ID         (i),
                                .VALID_DATA_CNT_WIDTH(VALID_DATA_CNT_WIDTH))
                        ZC_A (.clk(clk),
                                .rst(rst),
                                .zr_input_val            (ze_input_val),
                                .zr_input_row            (ze_input_row),
                                .zr_input_col            (ze_input_col),
                                .zr_input_istail         (ze_input_istail),
                                .zr_input_isvalid        (ze_input_isvalid),
                                .zr_output_val           (ze_wires_val[i]),
                                .zr_output_row           (ze_wires_row[i]),
                                .zr_output_col           (ze_wires_col[i]),
                                .zr_output_istail        (ze_wires_istail[i]),
                                .zr_output_isvalid       (ze_wires_isvalid[i]),
                                .zr_output_valid_data_cnt(ze_wires_valid_cnt[i]));
            end

            else begin
                Zero_Counter #(.VALUE_WIDTH          (VALUE_WIDTH),
                                .ROW_WIDTH           (ROW_WIDTH),
                                .COL_WIDTH           (COL_WIDTH),
                                .MERGE_WAYS          (MERGE_WAYS),
                                .ZERO_CNT_ID         (i),
                                .VALID_DATA_CNT_WIDTH(VALID_DATA_CNT_WIDTH))
                        ZC_B (.clk(clk),
                                .rst(rst),
                                .zr_input_val            (ze_wires_val[i - 1]),
                                .zr_input_row            (ze_wires_row[i - 1]),
                                .zr_input_col            (ze_wires_col[i - 1]),
                                .zr_input_istail         (ze_wires_istail[i - 1]),
                                .zr_input_isvalid        (ze_wires_isvalid[i - 1]),
                                .zr_output_val           (ze_wires_val[i]),
                                .zr_output_row           (ze_wires_row[i]),
                                .zr_output_col           (ze_wires_col[i]),
                                .zr_output_istail        (ze_wires_istail[i]),
                                .zr_output_isvalid       (ze_wires_isvalid[i]),
                                .zr_output_valid_data_cnt(ze_wires_valid_cnt[i]));
            end
        end
    endgenerate

    always@(posedge clk)begin
        if(rst) begin
            ze_output_val       <= {(VALUE_WIDTH * MERGE_WAYS){1'b0}};
            ze_output_row       <= {(ROW_WIDTH * MERGE_WAYS){1'b0}};
            ze_output_col       <= {(COL_WIDTH * MERGE_WAYS){1'b0}};
            ze_output_istail    <= {MERGE_WAYS{1'b0}};
            ze_output_isvalid   <= {MERGE_WAYS{1'b0}};
            ze_output_valid_count <= 0;
        end

        else begin
            ze_output_val         <= ze_wires_val      [ZE_N_STAGES - 1];
            ze_output_row         <= ze_wires_row      [ZE_N_STAGES - 1];
            ze_output_col         <= ze_wires_col      [ZE_N_STAGES - 1];
            ze_output_istail      <= ze_wires_istail   [ZE_N_STAGES - 1];
            ze_output_isvalid     <= ze_wires_isvalid  [ZE_N_STAGES - 1];
            ze_output_valid_count <= ze_wires_valid_cnt[ZE_N_STAGES - 1];
        end
    end
endmodule

