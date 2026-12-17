// Self-checking testbench for systolicArr (4x4, signed 8-bit in, signed 32-bit out)
//
// For each test it loads A and B, pulses start for one cycle, waits for done,
// and compares every element of c_flat against a reference A x B computed here.
// Prints PASS/FAIL per test and a summary at the end.
//
// Packing (row-major, element 0 in the low bits):
//   A[r][c] = a_flat[(r*4 + c)*8 +: 8]
//   B[r][c] = b_flat[(r*4 + c)*8 +: 8]
//   C[r][c] = c_flat[(r*4 + c)*32 +: 32]
//
// ModelSim:  vlog systolicArr.v tb_systolicArr.v ; vsim -c tb_systolicArr -do "run -all"
// Icarus:    iverilog -o sim systolicArr.v tb_systolicArr.v && vvp sim

`timescale 1ns/1ps

module tb_systolicArr;

  localparam N       = 4;
  localparam TIMEOUT = 50;   // cycles to wait for done before failing

  reg          clk;
  reg          rst;
  reg          start;
  reg  [127:0] a_flat;
  reg  [127:0] b_flat;
  wire         done;
  wire [511:0] c_flat;

  systolicArr dut (
    .clk    (clk),
    .rst    (rst),
    .start  (start),
    .a_flat (a_flat),
    .b_flat (b_flat),
    .done   (done),
    .c_flat (c_flat)
  );

  initial clk = 1'b0;
  always #5 clk = ~clk;   // 100 MHz

  // Working matrices
  reg signed [7:0]  A   [0:N-1][0:N-1];
  reg signed [7:0]  B   [0:N-1][0:N-1];
  reg signed [31:0] REF [0:N-1][0:N-1];

  integer tests_run, tests_failed, total_errors;
  integer i, j, k, seed;

  // ---------------------------------------------------------------- helpers

  task pack_inputs;
    begin
      for (i = 0; i < N; i = i + 1)
        for (j = 0; j < N; j = j + 1) begin
          a_flat[(i*N + j)*8 +: 8] = A[i][j];
          b_flat[(i*N + j)*8 +: 8] = B[i][j];
        end
    end
  endtask

  task compute_ref;
    reg signed [31:0] sum;
    begin
      for (i = 0; i < N; i = i + 1)
        for (j = 0; j < N; j = j + 1) begin
          sum = 0;
          for (k = 0; k < N; k = k + 1)
            sum = sum + A[i][k] * B[k][j];
          REF[i][j] = sum;
        end
    end
  endtask

  task print_matrix8(input [8*8-1:0] name, input integer which);
    begin
      $display("  %0s =", name);
      for (i = 0; i < N; i = i + 1)
        if (which == 0)
          $display("    [%5d %5d %5d %5d]", A[i][0], A[i][1], A[i][2], A[i][3]);
        else
          $display("    [%5d %5d %5d %5d]", B[i][0], B[i][1], B[i][2], B[i][3]);
    end
  endtask

  // Run one multiply through the DUT and check the result.
  task run_test(input [8*32-1:0] name);
    integer cycles, errs;
    reg signed [31:0] got;
    begin
      tests_run = tests_run + 1;
      pack_inputs;
      compute_ref;

      // pulse start for exactly one clock
      @(negedge clk);
      start = 1'b1;
      @(negedge clk);
      start = 1'b0;

      // done must drop when a new multiply starts
      if (done !== 1'b0)
        $display("  WARNING: done still high one cycle after start");

      // wait for done
      cycles = 0;
      while (done !== 1'b1 && cycles < TIMEOUT) begin
        @(negedge clk);
        cycles = cycles + 1;
      end

      errs = 0;
      if (done !== 1'b1) begin
        $display("FAIL  %0s: done never asserted within %0d cycles", name, TIMEOUT);
        errs = 1;
      end else begin
        for (i = 0; i < N; i = i + 1)
          for (j = 0; j < N; j = j + 1) begin
            got = c_flat[(i*N + j)*32 +: 32];
            if (got !== REF[i][j]) begin
              if (errs == 0) $display("FAIL  %0s:", name);
              $display("    C[%0d][%0d] = %0d, expected %0d", i, j, got, REF[i][j]);
              errs = errs + 1;
            end
          end
      end

      if (errs == 0) begin
        $display("PASS  %0s (done after %0d cycles)", name, cycles + 1);
      end else begin
        print_matrix8("A", 0);
        print_matrix8("B", 1);
        tests_failed = tests_failed + 1;
        total_errors = total_errors + errs;
      end

      // result must hold while idle (done stays high, C stable)
      if (errs == 0) begin
        repeat (3) @(negedge clk);
        if (done !== 1'b1)
          $display("  WARNING: %0s: done dropped while idle", name);
        for (i = 0; i < N; i = i + 1)
          for (j = 0; j < N; j = j + 1)
            if ($signed(c_flat[(i*N + j)*32 +: 32]) !== REF[i][j]) begin
              $display("FAIL  %0s: C[%0d][%0d] changed while idle", name, i, j);
              errs = errs + 1;
            end
        if (errs != 0) begin
          tests_failed = tests_failed + 1;
          total_errors = total_errors + errs;
        end
      end
    end
  endtask

  task fill_const(input signed [7:0] av, input signed [7:0] bv);
    begin
      for (i = 0; i < N; i = i + 1)
        for (j = 0; j < N; j = j + 1) begin
          A[i][j] = av;
          B[i][j] = bv;
        end
    end
  endtask

  task fill_random;
    begin
      for (i = 0; i < N; i = i + 1)
        for (j = 0; j < N; j = j + 1) begin
          A[i][j] = $random(seed);
          B[i][j] = $random(seed);
        end
    end
  endtask

  // ---------------------------------------------------------------- tests

  integer t;

  initial begin
    tests_run    = 0;
    tests_failed = 0;
    total_errors = 0;
    seed         = 32'h5EED_1234;

    rst    = 1'b1;
    start  = 1'b0;
    a_flat = 128'd0;
    b_flat = 128'd0;
    repeat (3) @(negedge clk);
    rst = 1'b0;
    @(negedge clk);

    if (done !== 1'b0)
      $display("WARNING: done is not low after reset");

    // 1. identity x identity
    fill_const(0, 0);
    for (i = 0; i < N; i = i + 1) begin A[i][i] = 1; B[i][i] = 1; end
    run_test("identity x identity");

    // 2. sequential values x identity  (C should equal A)
    for (i = 0; i < N; i = i + 1)
      for (j = 0; j < N; j = j + 1) begin
        A[i][j] = i*N + j + 1;
        B[i][j] = (i == j) ? 1 : 0;
      end
    run_test("A x identity");

    // 3. identity x sequential  (C should equal B)
    for (i = 0; i < N; i = i + 1)
      for (j = 0; j < N; j = j + 1) begin
        A[i][j] = (i == j) ? 1 : 0;
        B[i][j] = i*N + j + 1;
      end
    run_test("identity x B");

    // 4. small positive, non-symmetric (catches transposed A or B)
    for (i = 0; i < N; i = i + 1)
      for (j = 0; j < N; j = j + 1) begin
        A[i][j] = i*N + j + 1;     //  1..16
        B[i][j] = j*N + i + 1;     //  transpose of 1..16
      end
    run_test("1..16 x transpose");

    // 5. all zeros
    fill_const(0, 0);
    run_test("zeros");

    // 6. negative x positive
    fill_const(-1, 1);
    run_test("all -1 x all 1");

    // 7. negative x negative
    fill_const(-3, -7);
    run_test("all -3 x all -7");

    // 8. signed edge: max positive
    fill_const(127, 127);
    run_test("127 x 127");

    // 9. signed edge: most negative x most negative (largest product)
    fill_const(-128, -128);
    run_test("-128 x -128");

    // 10. signed edge: most negative x max positive
    fill_const(-128, 127);
    run_test("-128 x 127");

    // 11. checkerboard of +127 / -128 against alternating signs
    for (i = 0; i < N; i = i + 1)
      for (j = 0; j < N; j = j + 1) begin
        A[i][j] = ((i + j) % 2) ? -128 : 127;
        B[i][j] = (j % 2) ? -1 : 1;
      end
    run_test("checkerboard 127/-128");

    // 12. mixed signs, hand-picked
    A[0][0]=  5; A[0][1]= -2; A[0][2]=  0; A[0][3]=  9;
    A[1][0]=-11; A[1][1]=  4; A[1][2]=  7; A[1][3]= -1;
    A[2][0]=  3; A[2][1]=-128;A[2][2]=  8; A[2][3]=  2;
    A[3][0]=127; A[3][1]=  0; A[3][2]= -6; A[3][3]=-50;
    B[0][0]= -3; B[0][1]=  6; B[0][2]= 10; B[0][3]= -9;
    B[1][0]=  1; B[1][1]=127; B[1][2]= -4; B[1][3]=  0;
    B[2][0]= 12; B[2][1]= -5; B[2][2]=-128;B[2][3]=  7;
    B[3][0]= -2; B[3][1]=  0; B[3][2]=  3; B[3][3]= 44;
    run_test("mixed signs");

    // 13. back-to-back starts with no reset in between (accumulators must clear)
    for (t = 0; t < 10; t = t + 1) begin
      fill_random;
      run_test("random");
    end

    // 14. reset mid-session, then a fresh multiply
    rst = 1'b1;
    @(negedge clk);
    rst = 1'b0;
    @(negedge clk);
    fill_random;
    run_test("random after re-reset");

    // ------------------------------------------------------------ summary
    $display("");
    $display("==================================================");
    if (tests_failed == 0)
      $display("ALL %0d TESTS PASSED", tests_run);
    else
      $display("%0d of %0d TESTS FAILED (%0d mismatches)",
               tests_failed, tests_run, total_errors);
    $display("==================================================");
    $finish;
  end

  // global watchdog
  initial begin
    #100000;
    $display("FAIL  global timeout");
    $finish;
  end

endmodule
