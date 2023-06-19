module RoundRobinArbiter #(
                           parameter NUM_INPUT = 8)
    (
     input  wire                   clk,
     input  wire                   i_rst,
     input  wire [NUM_INPUT-1 : 0] i_request_v,
     output wire [NUM_INPUT-1 : 0] o_grant_v);

    wire [NUM_INPUT-1 : 0] carry_r;
    wire [NUM_INPUT-2 : 0] carry_f;

    wire [NUM_INPUT-1 : 0] grant_r;
    wire [NUM_INPUT-2 : 0] grant_f;

    reg  [NUM_INPUT-1 : 0] p;

    genvar genvar_i;

    generate
        for (genvar_i = 0; genvar_i < NUM_INPUT-1; genvar_i = genvar_i + 1) begin
            if (genvar_i == 0) begin
                assign carry_f[genvar_i] = 1'b1;
            end else begin
                assign carry_f[genvar_i] = (!i_request_v[genvar_i-1] && carry_f[genvar_i-1]);
            end
        end
    endgenerate

    generate
        for (genvar_i = 0; genvar_i < NUM_INPUT; genvar_i = genvar_i + 1) begin
            if (genvar_i == 0) begin
                assign carry_r[genvar_i] = 1'b0;
            end else begin
                assign carry_r[genvar_i] = (!i_request_v[genvar_i-1] && (carry_r[genvar_i-1] || p[genvar_i-1]));
            end
        end
    endgenerate

    assign grant_r = i_request_v & (carry_r | p);
    assign grant_f = i_request_v[NUM_INPUT-2 : 0] & carry_f;

    assign o_grant_v = (!i_request_v[NUM_INPUT-1] &&
                        (carry_r[NUM_INPUT-1] || p[NUM_INPUT-1]))? {1'b0, grant_f} : grant_r;

    // priority pointer
    always @(posedge clk) begin
        if (i_rst) begin
            p <= 1;
        end else begin
            if (|o_grant_v) begin
                p <= {o_grant_v[NUM_INPUT-2 : 0], o_grant_v[NUM_INPUT-1]};
            end
        end
    end

endmodule
