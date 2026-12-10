// PE module 16 in total
module pe (input clk, rst, input signed [7:0] a_in, b_in,
           output reg signed [7:0] a_out, b_out, output reg signed [31:0] acc);
  
  always @(posedge clk) begin
    if (rst) begin //if reset, everything goes to zero 
		acc <= 0; 
		a_out <= 0; 
		b_out <= 0; 
	 end
	 
    else begin // keep accumulating in this processing unit
		acc <= acc + a_in * b_in; 
		a_out <= a_in; 
		b_out <= b_in; 
	 end
	 
  end
endmodule

// a 4 by 4 systolic array that has input a and b
// each clock cycle, another "column" or "box" of a and b are pushed through like waves

module systolicArr (
  input          clk,
  input          rst,
  input          start,      
  input  [127:0] a_flat,
  input  [127:0] b_flat,
  output reg     done,    
  output [511:0] c_flat
);
  reg [4:0]   t;              // feed-cycle counter
  reg         running;

  always @(posedge clk) begin
    if (rst) begin
      running <= 1'b0;
      done    <= 1'b0;
      t       <= 5'd0;
    end else if (start) begin
      a_buf   <= a_flat;
      b_buf   <= b_flat;
      running <= 1'b1;
      done    <= 1'b0;
      t       <= 5'd0;
    end else if (running) begin
      if (t == 9) begin  // gone through all waves of PE calculations
        running <= 1'b0;
        done    <= 1'b1;  //done signal gets flipped on
      end
      t <= t + 5'd1;
    end
  end

endmodule