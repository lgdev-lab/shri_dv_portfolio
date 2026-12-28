// Code your testbench here
// or browse Examples
class fifo_txn#(parameter WIDTH=8); 
  bit [WIDTH-1:0] wr_data;
  bit wr_en, rd_en, full, empty;
  bit [WIDTH-1:0] rd_data;
  
  function void print(string label="");
    $display("[%s], Time =%t, wr_data = %h, rd_data = %h, is full? = %b, is empty? = %b, wr_en = %b, rd_en = %b",
             label, $time, 	  wr_data, 		rd_data, 		 full, 			empty, 		 wr_en, 	 rd_en);
  endfunction
endclass

interface syncff_if #(parameter WIDTH=8)(input logic clk);
  logic [WIDTH-1:0] wr_data, rd_data;
  logic full, empty;
  logic reset_n;
  logic wr_en, rd_en;
 /* 
  // A clocking block is TB perspective. DUT has a clock and drives on posedge of clk. 
  // So we match the TB modport, logically speaking.
  clocking drv_cb @(posedge clk);
    default input #1step output #2ns;
    input full, empty, rd_data;
    output wr_data, wr_en, rd_en, reset_n;
  endclocking
  
  clocking mon_cb @(posedge clk);
    default input #1step output #2ns;
    input full, empty, rd_data;
    input wr_data, wr_en, rd_en;
  endclocking 
  
  modport DUT(input wr_en, rd_en, wr_data, reset_n, output full, empty, rd_data);
  modport DRV(clocking drv_cb);
  modport MON(clocking mon_cb, input reset_n);
   */ 
endinterface

class generator; 
  mailbox #(fifo_txn) send2drv;
  event drv_done;
  fifo_txn tr;

  function new();
    send2drv=new();
  endfunction

  task run();
    tr=new();
    	tr.wr_en = 1'b1;
  		tr.wr_data = 8'h FF;     
    tr.print("Generator");
    send2drv.put(tr);
    tr=new();
    // although wr_data is not explicitly assigned or updated in the generator stimulus,
    // tr is a new object. wr_data is bits. So defaults to '0
    	tr.wr_en = 1'b0;
    	tr.rd_en = 1'b1;
    tr.print("Generator");
    send2drv.put(tr);
    tr=new();
    	tr.rd_en = 1'b0;
    tr.print("Generator");
    send2drv.put(tr);
    @drv_done;  
    $display("Generator done!");
  endtask
endclass

class driver;
  mailbox #(fifo_txn) rcvGen;
  event drv_done;
  virtual syncff_if drv_DUT_if;
  fifo_txn tr_drv;
  
  task run();
    $display("Driver starting at %0t", $time);

    @(negedge drv_DUT_if.clk);
    $display("Driver gets item");
    
    rcvGen.get(tr_drv);
    tr_drv.print("Driver");

    drv_DUT_if.wr_en	<=	tr_drv.wr_en;
    drv_DUT_if.rd_en	<=	tr_drv.rd_en;
    drv_DUT_if.wr_data 	<=	tr_drv.wr_data;
  
    @(negedge drv_DUT_if.clk);
    rcvGen.get(tr_drv);
    tr_drv.print("Driver");
    drv_DUT_if.wr_en	<=	tr_drv.wr_en;
    drv_DUT_if.rd_en	<=	tr_drv.rd_en;

    @(negedge drv_DUT_if.clk);
    rcvGen.get(tr_drv);
    tr_drv.print("Driver");
    drv_DUT_if.wr_en	<=	tr_drv.wr_en;
    drv_DUT_if.rd_en	<=	tr_drv.rd_en;
    
	->drv_done;	
  endtask
  
endclass

class monitor;
  virtual syncff_if dut_if;
  fifo_txn dut_tr;
  mailbox #(fifo_txn) send2sb;
  bit rst_tmp;
  
  function new();
    send2sb=new();
  endfunction

  task run();
    $display("Monitor starting at %0t", $time);

    forever begin
    @(posedge dut_if.clk);
    $display("Monitor is reading the DUT interface signals . . .");
    rst_tmp			= dut_if.reset_n;
    if(dut_if.reset_n) begin
    dut_tr			= new();
    dut_tr.wr_en	= dut_if.wr_en;
    dut_tr.rd_en	= dut_if.rd_en;
    dut_tr.wr_data	= dut_if.wr_data;
    dut_tr.full		= dut_if.full;
    dut_tr.empty	= dut_if.empty;
   end
      dut_tr.print("Monitor 1 ...");   
   @(negedge dut_if.clk); 
   if(rst_tmp) begin
     if(dut_tr.rd_en && !dut_tr.empty) begin
        dut_tr.rd_data	= dut_if.rd_data;
    end
     dut_tr.print("Monitor 2 ...");   
     send2sb.put(dut_tr);
    end
   end
       
  endtask
endclass
   
module top_tb;
  reg clk=1'b0;
  
  always #5 clk = ~clk;
  syncff_if _if(clk);
  sync_fifo #(16,8) DUT(.clk(_if.clk),
                .reset_n(_if.reset_n),
                .wr_en(_if.wr_en),
                .rd_en(_if.rd_en),
                .wr_data(_if.wr_data),
                .rd_data(_if.rd_data),
                .full(_if.full),
                .empty(_if.empty));
  
  driver d0;
  generator g0;
  monitor m0;
  
  initial begin
    $dumpfile("dump.vcd"); $dumpvars(0, top_tb);
  d0=new();
  g0=new();
    m0=new();

  d0.rcvGen=g0.send2drv;
  d0.drv_done=g0.drv_done;
  d0.drv_DUT_if = _if;
  m0.dut_if = _if;
   _if.reset_n <= 1'b0;
   #6 _if.reset_n <= 1'b1;
  fork
    g0.run();
    d0.run();
    m0.run();
  join_any
  #30;
$finish;    
  end
  
  always@(posedge _if.clk) begin
    $display("Top_tb: Time=%t,wr_data=%0h, wr_en=%b, rd_data=%h", $time, _if.wr_data,_if.wr_en,_if.rd_data);
  end
endmodule
