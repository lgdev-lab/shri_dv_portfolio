// Code your testbench here
// or browse Examples
/*
###################################################################################
################################### TRANSACTION ###################################
###################################################################################
*/
class fifo_txn#(parameter WIDTH=8); 
  rand bit [WIDTH-1:0] wr_data;
  bit wr_en, rd_en;
  bit full, empty;
  bit [WIDTH-1:0] rd_data;
  
  function void print(string label="");
    $display("[%s], Time =%t, wr_data = %h, rd_data = %h, is full? = %b, is empty? = %b, wr_en = %b, rd_en = %b",
             label, $time, 	  wr_data, 		rd_data, 		 full, 			empty, 		 wr_en, 	 rd_en);
  endfunction
endclass
/*
#################################################################################
################################### INTERFACE ###################################
#################################################################################
*/
interface syncff_if #(parameter WIDTH=8, parameter DEPTH=16)(input logic clk);
  logic [WIDTH-1:0] wr_data, rd_data;
  logic full, empty;
  logic reset_n;
  logic wr_en, rd_en;
  localparam PTR_W = $clog2(DEPTH);
  logic [PTR_W:0] wptr, rptr, count;
  
   assign count = wptr - rptr;
  
  // ASSERTIONS
  // 1. EMPTY condition : On reset, FIFO is empty
  property check_empty;
	@(posedge clk)
    !reset_n |-> (wptr === 0) && (rptr === 0) && (empty===1) && (full===0);
  endproperty
  fifo_empty_on_reset: assert property (check_empty)
    else $error("FIFO empty when reset!");
    
    // 2. FULL condition : When reset is high, and FIFO is FULL, full must be high 
  property check_full;
    @(posedge clk) disable iff (!reset_n)
    (count > 16) |-> (full === 1);
  endproperty
    fifo_full: assert property (check_full)
      else $error("FIFO full not high when expected");
      
   // 3. WRITE into an empty FIFO brings EMPTY down
   property check_not_empty;
     @(posedge clk) disable iff (!reset_n)
     (empty == 1) && (wr_en == 1) |=> (empty !== 1);
   endproperty
    fifo_write: assert property (check_not_empty)
      else $error ("FIFO should not rise EMPTY after a write!count=%h, wr_en=%b, empty=%b", count, wr_en, empty);
      
   // 4. FULL and EMPTY never high at the same cycle
   property check_full_n_empty;
     @(posedge clk) disable iff(!reset_n)
     !(full&&empty);
   endproperty
    fifo_full_empty: assert property (check_full_n_empty)
      else $error("FIFO can never assert FULL and EMPTY in the same cycle full=%b, empty=%b", full, empty);

   // 5. A write while full, with no read, leaves full high on the next cycle.
   property check_wr_full;
     @(posedge clk) disable iff(!reset_n)
     (full) && (wr_en) && (!rd_en) |=> (full === 1) ;
   endproperty
    fifo_wr_full: assert property (check_wr_full)
      else $error("FIFO keeps FULL asserted when attempting WR on FULL");
        
   // 6. A read while empty leaves rd_data unchanged on the next cycle.
	property check_rd_data;
      @(posedge clk) disable iff(!reset_n)
      (empty) && (rd_en) |=> $stable(rd_data);
    endproperty
      fifo_rd_data: assert property (check_rd_data)
        else $error("FIFO retains the read data when empty");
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
/*
#################################################################################
################################### GENERATOR ###################################        
#################################################################################
*/        
class generator; 
  mailbox #(fifo_txn) send2drv;
  event drv_done;
  fifo_txn tr;
  int num=17;
  
  function new();
    send2drv=new();
  endfunction

  task run();
// WRITES
    for(int i=1; i<=num ; i++) begin
    tr=new();
    tr.wr_en = 1'b1;
      //tr.wr_data = i; // Assign sequential values to check FULL condition
      if(tr.randomize()) begin
        tr.print("Generator transaction randomized successfully");
      end
      else begin
        $display("Generator: Randomization FAIL!");
      end
    send2drv.put(tr);
    @drv_done;        
    end
// READS    
    for(int i=1; i<num ; i++) begin
    tr=new();
    tr.wr_en = 1'b0;
    tr.rd_en = 1'b1;
      tr.print("Generator READ");
    send2drv.put(tr);
    @drv_done;  
    end
// IDLE
    tr=new();
    tr.wr_en = 1'b0;
    tr.rd_en = 1'b0;
    tr.print("Generator last item");
    send2drv.put(tr);
    @drv_done;  
    $display("Generator done!");
  endtask
endclass
/*
##############################################################################
################################### DRIVER ###################################
##############################################################################
*/        
class driver;
  mailbox #(fifo_txn) rcvGen;
  event drv_done;
  virtual syncff_if drv_DUT_if;
  fifo_txn tr_drv;
  
  task run();
    $display("Driver starting at %0t", $time);

    forever begin
      // Get WRITES
    @(negedge drv_DUT_if.clk);
    $display("Driver gets item");
    rcvGen.get(tr_drv);
    tr_drv.print("Driver");
    drv_DUT_if.wr_en	<=	tr_drv.wr_en;
    drv_DUT_if.rd_en	<=	tr_drv.rd_en;
    drv_DUT_if.wr_data 	<=	tr_drv.wr_data;
	->drv_done;	
    end
  endtask
  
endclass
/*
###################################################################################
################################### MONITOR #######################################
###################################################################################
*/        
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
/*
##################################################################################        
################################### SCOREBOARD ###################################
##################################################################################        
*/        
class scoreboard#(parameter DEPTH=16, parameter WIDTH=8);
  mailbox #(fifo_txn) getMon;
  fifo_txn tr;
  logic [WIDTH-1:0] exp_q[$], temp_data;

  task run();
    forever begin
      // Get the mailbox transaction with values from the DUT
      getMon.get(tr);
      tr.print("Scoreboard: ");
      if(!tr.full && tr.wr_en) begin
      exp_q.push_back(tr.wr_data);
      end
      if(tr.rd_en && !tr.empty)begin
        temp_data=exp_q.pop_front();
        if(temp_data === tr.rd_data) begin
        $display("PASS! rd_data = %h", tr.rd_data);
      	end
     	else begin
        $display("FAIL! rd_data = %h", tr.rd_data);
      	end
      end
    end 
  endtask
endclass
/*
##############################################################################        
################################### TOP TB ###################################
##############################################################################
*/        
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
  scoreboard s0;
  
  initial begin
    $dumpfile("dump.vcd"); $dumpvars(0, top_tb);
  d0=new();
  g0=new();
  m0=new();
  s0=new();

  d0.rcvGen=g0.send2drv;
  d0.drv_done=g0.drv_done;
  d0.drv_DUT_if = _if;
  m0.dut_if = _if;
    s0.getMon = m0.send2sb;
   _if.reset_n <= 1'b0;
   #6 _if.reset_n <= 1'b1;
  fork
    g0.run();
    d0.run();
    m0.run();
    s0.run();
  join_any
  #30;
$finish;    
  end
  
  always@(posedge _if.clk) begin
    _if.wptr = DUT.wptr;
	_if.rptr = DUT.rptr;
    $display("Top_tb: Time=%t,wr_data=%0h, wr_en=%b, rd_data=%h", $time, _if.wr_data,_if.wr_en,_if.rd_data);
  end
endmodule
