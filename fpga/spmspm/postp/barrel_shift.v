module Barrel_Shifter #(
    parameter DATA_WIDTH = 32,
    parameter MERGE_WAYS = 8
)
(
    input  clk,
    input  rst,

    input  [MERGE_WAYS*DATA_WIDTH-1 : 0]  bs_input_data,
    input  [$clog2(MERGE_WAYS)-1 : 0]     bs_input_nshift,
    
    output [MERGE_WAYS*DATA_WIDTH-1 : 0]  bs_output_data
);

    localparam N_SATAGES = $clog2(MERGE_WAYS);

    genvar gen_i;
    genvar gen_j;

    wire [DATA_WIDTH-1 : 0] bs_inter_wire [N_SATAGES-1 : 0][MERGE_WAYS-1 : 0];

    generate
        for(gen_i = 0; gen_i < N_SATAGES; gen_i = gen_i + 1) begin
            //assign (1 << gen_i)[gen_i] = (1 << gen_i);
            for(gen_j = 0; gen_j < MERGE_WAYS; gen_j = gen_j + 1) begin
                localparam [N_SATAGES-1 : 0] PREV = gen_j - (1 << gen_i);
                if(gen_i == 0) begin                    
                    assign bs_inter_wire[0][gen_j]     =  (bs_input_nshift[0] ? 
                                                            bs_input_data[PREV  *DATA_WIDTH +: DATA_WIDTH]:
                                                            bs_input_data[gen_j *DATA_WIDTH +: DATA_WIDTH]);    
                end

                else begin                          
                    assign bs_inter_wire[gen_i][gen_j] =   (bs_input_nshift[gen_i] ? 
                                                            bs_inter_wire[gen_i-1][PREV]:
                                                            bs_inter_wire[gen_i-1][gen_j]);
                end
            end    
        end
    endgenerate

    generate
        for(gen_i = 0; gen_i < MERGE_WAYS; gen_i = gen_i + 1) begin
            assign bs_output_data[gen_i*DATA_WIDTH +: DATA_WIDTH] = bs_inter_wire[N_SATAGES-1][gen_i];
        end
    endgenerate

endmodule
