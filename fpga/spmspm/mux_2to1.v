module Mux2to1 #(
                 parameter DATA_WIDTH = 32)
    (
     input  wire [DATA_WIDTH-1 : 0] i_in1,
     input  wire [DATA_WIDTH-1 : 0] i_in2,
     input  wire                    i_sel,
     output wire [DATA_WIDTH-1 : 0] o_out);

    assign o_out = (i_sel == 0)? i_in1 : i_in2;

endmodule
