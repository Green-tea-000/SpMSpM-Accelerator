module DataSerializer #(
                        // DOUT_WIDTH must be a factor of DIN_WIDTH
                        // if SER_FACTOR = 1 then line 154 must be revised
                        parameter DIN_WIDTH          = 512,
                        parameter DOUT_WIDTH         = 64,
                        parameter SER_FACTOR         = DIN_WIDTH / DOUT_WIDTH,
                        parameter SER_IDX_WIDTH      = $clog2(SER_FACTOR),
                        parameter N_IO_STREAMS       = 8,
                        parameter CREDIT_COUNTER_MAX = 32)
    (
     input  wire                                    clk,
     input  wire                                    i_rst,
     input  wire [N_IO_STREAMS*DIN_WIDTH-1 : 0]     i_din,
     input  wire [N_IO_STREAMS*SER_IDX_WIDTH-1 : 0] i_din_sidx,
     input  wire [N_IO_STREAMS*SER_IDX_WIDTH-1 : 0] i_din_eidx,
     input  wire [N_IO_STREAMS-1 : 0]               i_din_valid,
     input  wire [N_IO_STREAMS-1 : 0]               i_din_fbit,
     output wire [N_IO_STREAMS-1 : 0]               o_din_ren,
     output wire [DOUT_WIDTH-1 : 0]                 o_dout,
     output wire                                    o_dout_fbit,
     output wire [N_IO_STREAMS-1 : 0]               o_dout_valid,
     input  wire [N_IO_STREAMS-1 : 0]               i_dout_credit);


    localparam POINTER_WIDTH        = (N_IO_STREAMS == 1)? 1 : $clog2(N_IO_STREAMS);
    localparam CREDIT_COUNTER_WIDTH = $clog2(CREDIT_COUNTER_MAX + 1);


    wire [DIN_WIDTH-1 : 0]            din[N_IO_STREAMS-1 : 0];
    wire [SER_IDX_WIDTH-1 : 0]        din_sidx[N_IO_STREAMS-1 : 0];
    wire [SER_IDX_WIDTH-1 : 0]        din_eidx[N_IO_STREAMS-1 : 0];

    reg  [DIN_WIDTH-1 : 0]            din_sel;
    reg  [SER_IDX_WIDTH-1 : 0]        din_sidx_sel;
    reg  [SER_IDX_WIDTH-1 : 0]        din_eidx_sel;
    reg                               din_fbit_sel;

    reg  [DIN_WIDTH-1 : 0]            din_reg;
    reg  [SER_IDX_WIDTH-1 : 0]        din_sidx_reg;
    reg  [SER_IDX_WIDTH-1 : 0]        din_eidx_reg;
    reg                               din_fbit_reg;
    reg  [N_IO_STREAMS-1 : 0]         din_valid_reg;

    reg  [POINTER_WIDTH-1 : 0]        pointer;
    reg  [SER_IDX_WIDTH-1 : 0]        ser_counter;
    wire [SER_IDX_WIDTH-1 : 0]        ser_curr_idx;

    wire [N_IO_STREAMS-1 : 0]         din_request;
    wire [N_IO_STREAMS-1 : 0]         din_ren;

    reg  [CREDIT_COUNTER_WIDTH-1 : 0] credit_counter[N_IO_STREAMS-1 : 0];
    wire [N_IO_STREAMS-1 : 0]         credit_return;
    wire                              credit_return_condition;

    integer i;

    genvar genvar_i;


    assign o_din_ren = din_ren;
    assign o_dout = din_reg[DOUT_WIDTH-1 : 0];
    assign o_dout_fbit = din_fbit_reg && (ser_curr_idx == din_eidx_reg);
    assign o_dout_valid = (ser_curr_idx >= din_sidx_reg && ser_curr_idx <= din_eidx_reg)? din_valid_reg : 0;

    assign ser_curr_idx = (SER_FACTOR - 1) - ser_counter;


    generate
        for (genvar_i = 0; genvar_i < N_IO_STREAMS; genvar_i = genvar_i + 1) begin
            assign din[genvar_i] = i_din[genvar_i*DIN_WIDTH +: DIN_WIDTH];
            assign din_sidx[genvar_i] = i_din_sidx[genvar_i*SER_IDX_WIDTH +: SER_IDX_WIDTH];
            assign din_eidx[genvar_i] = i_din_eidx[genvar_i*SER_IDX_WIDTH +: SER_IDX_WIDTH];
        end
    endgenerate

    generate
        for (genvar_i = 0; genvar_i < N_IO_STREAMS; genvar_i = genvar_i + 1) begin
            assign din_request[genvar_i] = (pointer == genvar_i) &&
                                           (ser_counter == 0) &&
                                           (credit_counter[genvar_i] >= SER_FACTOR);
            assign din_ren[genvar_i] = din_request[genvar_i] && i_din_valid[genvar_i];
        end
    endgenerate


    always @(posedge clk) begin
        if (i_rst) begin
            pointer <= 0;
        end else begin
            if (ser_counter == 0) begin
                pointer <= (pointer == N_IO_STREAMS-1)? 0 : pointer + 1;
            end
        end
    end

    always @(*) begin
        din_sel = 0;
        din_sidx_sel = 0;
        din_eidx_sel = 0;
        din_fbit_sel = 0;
        for (i = 0; i < N_IO_STREAMS; i = i + 1) begin
            if (din_ren[i]) begin
                din_sel = din[i];
                din_sidx_sel = din_sidx[i];
                din_eidx_sel = din_eidx[i];
                din_fbit_sel = i_din_fbit[i];
            end
        end
    end

    always @(posedge clk) begin
        if (i_rst) begin
            din_reg <= 0;
            din_sidx_reg <= 0;
            din_eidx_reg <= 0;
            din_fbit_reg <= 0;
            din_valid_reg <= 0;
            ser_counter <= 0;
        end else begin
            if (|din_ren) begin
                din_reg <= din_sel;
                din_sidx_reg <= din_sidx_sel;
                din_eidx_reg <= din_eidx_sel;
                din_fbit_reg <= din_fbit_sel;
                din_valid_reg <= din_ren;
                ser_counter <= SER_FACTOR-1;
            end else if (ser_counter == 0) begin
                din_valid_reg <= 0;
            end else begin
                din_reg <= din_reg >> DOUT_WIDTH;
                ser_counter <= ser_counter - 1;
            end
        end
    end


    ////// credit counters
    assign credit_return_condition = (ser_curr_idx < din_sidx_reg || ser_curr_idx > din_eidx_reg);

    generate
        for (genvar_i = 0; genvar_i < N_IO_STREAMS; genvar_i = genvar_i + 1) begin
            assign credit_return[genvar_i] = credit_return_condition && din_valid_reg[genvar_i];
        end
    endgenerate

    generate
        for (genvar_i = 0; genvar_i < N_IO_STREAMS; genvar_i = genvar_i + 1) begin
            always @(posedge clk) begin
                if (i_rst) begin
                    credit_counter[genvar_i] <= CREDIT_COUNTER_MAX;
                end else begin
                    if (din_ren[genvar_i]) begin
                        if (i_dout_credit[genvar_i] && credit_return[genvar_i]) begin
                            credit_counter[genvar_i] <= credit_counter[genvar_i] - (SER_FACTOR - 2);
                        end else if (i_dout_credit[genvar_i] || credit_return[genvar_i]) begin
                            credit_counter[genvar_i] <= credit_counter[genvar_i] - (SER_FACTOR - 1);
                        end else begin
                            credit_counter[genvar_i] <= credit_counter[genvar_i] - SER_FACTOR;
                        end
                    end else begin
                        if (i_dout_credit[genvar_i] && credit_return[genvar_i]) begin
                            credit_counter[genvar_i] <= credit_counter[genvar_i] + 2;
                        end else if (i_dout_credit[genvar_i] || credit_return[genvar_i]) begin
                            credit_counter[genvar_i] <= credit_counter[genvar_i] + 1;
                        end
                    end
                end
            end
        end
    endgenerate

endmodule
