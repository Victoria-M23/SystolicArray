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
  localparam N = 4;           // array dimension (4x4)

  reg [127:0] a_buf, b_buf;   // A and B latched on start, so the testbench can change a_flat/b_flat afterwards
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


	// since the data comes in on a wave/current motion with skew
	// each clock cycle feeds in the next column/row of A and B
  reg signed [7:0] a_edge [0:N-1];
  reg signed [7:0] b_edge [0:N-1];
  integer r;

  always @* begin
    for (r = 0; r < N; r = r + 1) begin
      if (running && t >= r && t < r + N)
        a_edge[r] = a_buf[(r*N + (t - r))*8 +: 8];   // A[r][t-r]
      else
        a_edge[r] = 8'sd0;

      if (running && t >= r && t < r + N)
        b_edge[r] = b_buf[((t - r)*N + r)*8 +: 8];   // B[t-r][r]
      else
        b_edge[r] = 8'sd0;
    end
  end

  wire signed [7:0]  a_h   [0:N-1][0:N];
  wire signed [7:0]  b_v   [0:N][0:N-1];
  wire signed [31:0] acc_w [0:N-1][0:N-1];

  wire pe_clear = rst | start;   // fresh accumulators for every new multiply

  genvar i, j; // for embedded loop, traversing each processing unit
  generate
    for (i = 0; i < N; i = i + 1) begin : edges
      assign a_h[i][0] = a_edge[i];   // left edge, row i
      assign b_v[0][i] = b_edge[i];   // top edge, col i
    end

    for (i = 0; i < N; i = i + 1) begin : row
      for (j = 0; j < N; j = j + 1) begin : col
        pe u_pe (
          .clk  (clk),
          .rst  (pe_clear),
          .a_in (a_h[i][j]),
          .b_in (b_v[i][j]),
			.a_out(a_h[i][j+1]),    // A flows rightwards
			.b_out(b_v[i+1][j]),    // B flows down
          .acc  (acc_w[i][j])
        );
        assign c_flat[(i*N + j)*32 +: 32] = acc_w[i][j];
      end
    end
  endgenerate
	

endmodule
