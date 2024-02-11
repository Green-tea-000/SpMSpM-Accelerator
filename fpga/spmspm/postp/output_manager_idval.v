module OutputManagerIdval #(
                       parameter MATRIX_FORMAT    = "CSR",
                       parameter VALUE_WIDTH      = 32,
                       parameter ROW_WIDTH        = 32,
                       parameter COL_WIDTH        = 32,
                       parameter MERGE_WAYS       = 8,
                       parameter VALID_DATA_CNT_WIDTH = $clog2(MERGE_WAYS + 1),
                      
                       parameter VALUE_INDEX_FIFO_DEPTH = 16,
                       parameter IDVAL_WIDTH          = VALUE_WIDTH      + COL_WIDTH + 1,
                       parameter OMI_FIFO_CREDIT_WIDTH = $clog2(MERGE_WAYS * VALUE_INDEX_FIFO_DEPTH + 1))
    (input  wire clk,
     input  wire rst,
     
     input  wire                                                   omi_input_ren,
     input  wire                                                   omi_input_wen,

     input  wire                                                   omi_input_valid_num_valid,
     input  wire [VALID_DATA_CNT_WIDTH-1 : 0]                      omi_input_credit_in,   // from input manager
     input  wire [VALID_DATA_CNT_WIDTH-1 : 0]                      omi_input_valid_num, // from coo adder. 

     input  wire [MERGE_WAYS*VALUE_WIDTH-1:0]                      omi_input_val,
     input  wire [MERGE_WAYS*COL_WIDTH-1:0]                        omi_input_id,
     input  wire [MERGE_WAYS-1:0]                                  omi_input_istail,
     input  wire [MERGE_WAYS-1:0]                                  omi_input_isvalid,

     output wire [MERGE_WAYS*(COL_WIDTH + VALUE_WIDTH)-1:0]        omi_output_data,
     output wire [MERGE_WAYS-1:0]                                  omi_output_empty,
     output wire [MERGE_WAYS-1:0]                                  omi_output_full,

     output wire                                                   omi_output_exist_tail,
     output wire                                                   omi_output_rvalid,
     output wire   [OMI_FIFO_CREDIT_WIDTH-1:0]                     omi_output_credit_counter
    );

    genvar gen_i;
    integer loop_i;
    localparam ROTATE_OFFSET_WIDTH = $clog2(MERGE_WAYS);
    
    reg  [OMI_FIFO_CREDIT_WIDTH-1 : 0]      omi_credit_out_ca_reg;
    reg  [OMI_FIFO_CREDIT_WIDTH-1 : 0]      omi_credit_out_omid_reg;
    reg  [OMI_FIFO_CREDIT_WIDTH-1 : 0]      omi_credit_out_reg;

    reg  [$clog2(MERGE_WAYS)-1 : 0]         omi_barrel_nshift_reg;
    reg  [$clog2(MERGE_WAYS)-1 : 0]         omi_barrel_inshift_reg;
    reg  [MERGE_WAYS*(IDVAL_WIDTH+1)-1 : 0] omi_barrel_idata_reg;
    wire [MERGE_WAYS*(IDVAL_WIDTH+1)-1 : 0] omi_barrel_odata_wire;
    
    reg  [OMI_FIFO_CREDIT_WIDTH-1 : 0] omi_credit_counter_reg;
    reg                                omi_exist_tail_reg;
    
    wire [IDVAL_WIDTH-1:0] idval_fifo_data  [MERGE_WAYS-1:0];
    wire [MERGE_WAYS-1:0]  idval_fifo_exist_tail;
    wire [MERGE_WAYS-1:0]  idval_fifo_rvalid;

    // credit counter
    assign omi_output_credit_counter = omi_exist_tail_reg ? (MERGE_WAYS * VALUE_INDEX_FIFO_DEPTH) :
                                      (omi_credit_counter_reg
                                     - omi_input_credit_in
                                     + omi_credit_out_reg);
    

    always @(posedge clk) begin
        if(rst) begin
            omi_credit_counter_reg <= MERGE_WAYS * VALUE_INDEX_FIFO_DEPTH;
        end

        else begin
            omi_credit_counter_reg <= omi_output_credit_counter;
        end
    end

    always @(posedge clk) begin
        if(rst) begin
            omi_credit_out_ca_reg   <= {(OMI_FIFO_CREDIT_WIDTH){1'b0}};
            omi_credit_out_omid_reg <= {(OMI_FIFO_CREDIT_WIDTH){1'b0}};
            omi_credit_out_reg      <= {(OMI_FIFO_CREDIT_WIDTH){1'b0}};
        end

        else begin
            omi_credit_out_ca_reg   <= (omi_input_valid_num_valid ? (MERGE_WAYS - omi_input_valid_num) : 0);
            omi_credit_out_omid_reg <= (omi_output_rvalid         ? MERGE_WAYS : 0);
            omi_credit_out_reg      <= omi_credit_out_ca_reg + omi_credit_out_omid_reg;
        end
    end

    // rotate
    always@(posedge clk) begin
        if(rst) begin
            omi_barrel_nshift_reg <= {($clog2(MERGE_WAYS)){1'b0}};
        end

        else begin
            omi_barrel_nshift_reg <= omi_barrel_nshift_reg + omi_input_valid_num[$clog2(MERGE_WAYS)-1 : 0];
        end
    end

    always@(posedge clk) begin
        if(rst) begin
            omi_barrel_inshift_reg <= {($clog2(MERGE_WAYS)){1'b0}};
        end

        else begin
            omi_barrel_inshift_reg <= omi_barrel_nshift_reg;
        end
    end

    generate
        for(gen_i = 0; gen_i < MERGE_WAYS; gen_i = gen_i + 1) begin
            always@(posedge clk) begin
                if(rst) begin
                    omi_barrel_idata_reg[gen_i*(IDVAL_WIDTH+1) +:(IDVAL_WIDTH+1)] <= {(IDVAL_WIDTH+1){1'b0}};
                end

                else begin
                    omi_barrel_idata_reg[gen_i*(IDVAL_WIDTH+1) +:(IDVAL_WIDTH+1)] <= {omi_input_id [gen_i * COL_WIDTH    +: COL_WIDTH],
                                                                                      omi_input_val[gen_i * VALUE_WIDTH  +:  VALUE_WIDTH],
                                                                                      omi_input_istail[gen_i],
                                                                                      omi_input_isvalid[gen_i]};
                end
            end
        end
    endgenerate

    Barrel_Shifter #(.DATA_WIDTH(IDVAL_WIDTH + 1),
                     .MERGE_WAYS(MERGE_WAYS))
    barrel_shifter_idval(.clk(clk),
                         .rst(rst),
                         .bs_input_data(omi_barrel_idata_reg),
                         .bs_input_nshift(omi_barrel_inshift_reg),
                         .bs_output_data(omi_barrel_odata_wire));

    // id_val
    generate
        for(gen_i = 0 ; gen_i < MERGE_WAYS; gen_i = gen_i + 1) begin
            SyncFIFOBRAM_2  #(.INIT_FILE(""),
                            .DEPTH(VALUE_INDEX_FIFO_DEPTH),
                            .DATA_WIDTH(IDVAL_WIDTH),
                            .ADDR_WIDTH($clog2(VALUE_INDEX_FIFO_DEPTH)))
            idval_fifo( .clk    (clk),
                        .i_rst  (rst),
                        .i_wen  (omi_barrel_odata_wire[gen_i*(IDVAL_WIDTH+1)]),
                        .i_data (omi_barrel_odata_wire[gen_i*(IDVAL_WIDTH+1)+1 +: IDVAL_WIDTH]),
                        .i_ren  (omi_input_ren),
                        .o_data (idval_fifo_data[gen_i]),
                        .o_empty(omi_output_empty[gen_i]),
                        .o_full (omi_output_full[gen_i]),
                        .o_rvalid(idval_fifo_rvalid[gen_i]));
        end
    endgenerate

    generate
        for(gen_i = 0; gen_i < MERGE_WAYS ; gen_i = gen_i + 1) begin
             assign omi_output_data [gen_i * (IDVAL_WIDTH-1) +: (IDVAL_WIDTH-1)] = idval_fifo_data[gen_i][IDVAL_WIDTH - 1 : 1];
             assign idval_fifo_exist_tail[gen_i]                                 = idval_fifo_data[gen_i][0];
        end
    endgenerate
    
    assign omi_output_exist_tail = idval_fifo_exist_tail[MERGE_WAYS - 1];
    assign omi_output_rvalid     = idval_fifo_rvalid[0];

    // exist tail reg
    always@(posedge clk) begin
        if(rst) begin
            omi_exist_tail_reg <= 1'b0;
        end

        else begin
            omi_exist_tail_reg <= omi_exist_tail_reg | omi_output_exist_tail;
        end
    end

endmodule
 
