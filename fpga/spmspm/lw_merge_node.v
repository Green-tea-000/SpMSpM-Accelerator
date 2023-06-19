module LwMergeNode #(
                     parameter KEY_WIDTH = 32,
                     parameter VAL_WIDTH = 32)
    (
     input  wire [KEY_WIDTH-1 : 0] i_key_a,
     input  wire [KEY_WIDTH-1 : 0] i_key_b,
     output wire [KEY_WIDTH-1 : 0] o_key,
     input  wire [VAL_WIDTH-1 : 0] i_val_a,
     input  wire [VAL_WIDTH-1 : 0] i_val_b,
     output wire [VAL_WIDTH-1 : 0] o_val,
     input  wire                   i_selected,
     output wire                   o_selected_a,
     output wire                   o_selected_b);

    wire [KEY_WIDTH-1 : 0] mux_key_in1;
    wire [KEY_WIDTH-1 : 0] mux_key_in2;
    wire                   mux_key_sel;
    wire [KEY_WIDTH-1 : 0] mux_key_out;

    wire [VAL_WIDTH-1 : 0] mux_val_in1;
    wire [VAL_WIDTH-1 : 0] mux_val_in2;
    wire                   mux_val_sel;
    wire [VAL_WIDTH-1 : 0] mux_val_out;


    assign o_key = mux_key_out;
    assign o_val = mux_val_out;
    assign o_selected_a = i_selected && !mux_key_sel;
    assign o_selected_b = i_selected && mux_key_sel;


    assign mux_key_in1 = i_key_a;
    assign mux_key_in2 = i_key_b;
    assign mux_key_sel = (i_key_a <= i_key_b)? 0 : 1;

    Mux2to1 #(
              .DATA_WIDTH(KEY_WIDTH))
    mux_key (
             .i_in1(mux_key_in1),
             .i_in2(mux_key_in2),
             .i_sel(mux_key_sel),
             .o_out(mux_key_out));


    assign mux_val_in1 = i_val_a;
    assign mux_val_in2 = i_val_b;
    assign mux_val_sel = mux_key_sel;

    Mux2to1 #(
              .DATA_WIDTH(VAL_WIDTH))
    mux_val (
             .i_in1(mux_val_in1),
             .i_in2(mux_val_in2),
             .i_sel(mux_val_sel),
             .o_out(mux_val_out));

endmodule
