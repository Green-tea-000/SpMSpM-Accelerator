interface axis_if #(parameter DATA_WIDTH = 128) ();
    logic                    tvalid;
    logic                    tready;
    logic [DATA_WIDTH-1 : 0] tdata;
    modport MASTER (
                    output tvalid,
                    input  tready,
                    output tdata);

    modport SLAVE (
                   input  tvalid,
                   output tready,
                   input  tdata);
endinterface
