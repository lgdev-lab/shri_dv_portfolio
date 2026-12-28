// Code your design here
module sync_fifo # (parameter DEPTH=16, parameter WIDTH = 8) 
  // DEPTH must be a power of 2
  (output reg [WIDTH-1:0] rd_data, 
   input wire [WIDTH-1:0] wr_data, 
   input wire wr_en, rd_en, 
   output wire full, empty, 
   input wire reset_n, clk);
  
  localparam PTR_W=$clog2(DEPTH);
  reg [WIDTH-1:0] fifo_mem [0:DEPTH-1];
  reg [PTR_W:0] wptr, rptr;
  
  assign empty = (wptr == rptr) ? 1 : 0;
  assign full = (wptr[PTR_W]!=rptr[PTR_W]) && wptr[PTR_W-1:0]==rptr[PTR_W-1:0];

  
  always@(posedge clk) begin
    if(!reset_n) begin
      rptr <= 0;
      wptr <= 0;
      rd_data <= 0;
    end
    else begin
      // WRITE
      if (wr_en && !full) begin
        fifo_mem[wptr[PTR_W-1:0]] <= wr_data;
        wptr <= wptr + 1;
      end
      //READ
      if (rd_en && !empty) begin
        rd_data <= fifo_mem[rptr[PTR_W-1:0]];
        rptr <= rptr + 1;
      end
    end
  end
  
endmodule
