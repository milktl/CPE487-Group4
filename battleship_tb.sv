`timescale 1ns/1ps
module tb_battleship;
    logic clk = 0, resetn = 0;
    logic bt_up=0, bt_down=0, bt_left=0, bt_right=0, bt_fire=0;
    wire [3:0] vga_r, vga_g, vga_b; wire vga_hs, vga_vs;
    wire [7:0] an; wire [6:0] seg; wire [1:0] led;
    wire aud_pwm;

    battleship #(.TICK_BITS(4), .THINK_TICKS(6'd3)) dut (
        .clk_100MHz(clk), .resetn(resetn),
        .bt_up(bt_up), .bt_down(bt_down), .bt_left(bt_left), .bt_right(bt_right), .bt_fire(bt_fire),
        .vga_r(vga_r), .vga_g(vga_g), .vga_b(vga_b), .vga_hs(vga_hs), .vga_vs(vga_vs),
        .SEG7_anode(an), .SEG7_seg(seg), .led(led), .AUD_PWM(aud_pwm));

    always #5 clk = ~clk;

    // frame capture: output at an enable edge belongs to the previous pixel position
    logic [11:0] frame [0:640*480-1];
    integer px_last = 0, py_last = 0, hs_edges = 0, vs_edges = 0;
    logic hs_q = 1, vs_q = 1;
    always @(posedge clk) begin
        if (dut.pix_en) begin
            if (px_last < 640 && py_last < 480) frame[py_last*640+px_last] = {vga_r,vga_g,vga_b};
            px_last = dut.px; py_last = dut.py;
            if (hs_q && !vga_hs) hs_edges = hs_edges + 1;
            if (vs_q && !vga_vs) vs_edges = vs_edges + 1;
            hs_q = vga_hs; vs_q = vga_vs;
        end
    end

    task dump(input string name);
        integer f, k;
        begin
            // wait for two full frames so the whole picture reflects the state
            repeat (2*800*525*4 + 100) @(posedge clk);
            f = $fopen(name, "w");
            for (k = 0; k < 640*480; k = k + 1) $fwrite(f, "%03x\n", frame[k]);
            $fclose(f);
            $display("dumped %s state=%0d p_hits=%0d c_hits=%0d t=%0t", name, dut.pr_state, dut.player_hits, dut.cpu_hits, $time);
        end
    endtask

    // press a button for 3 game clocks (16 clocks each) and release
    task press(input integer which);
        begin
            case (which) 0: bt_up=1; 1: bt_down=1; 2: bt_left=1; 3: bt_right=1; default: bt_fire=1; endcase
            repeat (50) @(posedge clk);
            bt_up=0; bt_down=0; bt_left=0; bt_right=0; bt_fire=0;
            repeat (50) @(posedge clk);
        end
    endtask

    task wait_player_turn;
        integer n;
        begin
            n = 0;
            while (dut.pr_state != 3'd1 && dut.pr_state != 3'd4 && dut.pr_state != 3'd5 && n < 100000) begin
                @(posedge clk); n = n + 1;
            end
        end
    endtask

    integer r, c, k, total_fires, errors;
    initial begin
        errors = 0;
        repeat (20) @(posedge clk);
        resetn = 1;
        repeat (50) @(posedge clk);
        dump("frame_start.txt");

        press(4);                         // fire -> begin
        if (dut.pr_state != 3'd1) begin $display("FAIL: did not enter PLAYER_TURN"); errors++; end
        $display("layout=%0d", dut.layout);

        // cursor movement + clamp checks
        press(1); press(1); press(3); press(3); press(3);
        if (dut.cur_row !== 3'd2 || dut.cur_col !== 3'd3) begin $display("FAIL cursor %0d,%0d", dut.cur_row, dut.cur_col); errors++; end
        press(0); press(0); press(0); press(2); press(2); press(2); press(2);
        if (dut.cur_row !== 3'd0 || dut.cur_col !== 3'd0) begin $display("FAIL clamp %0d,%0d", dut.cur_row, dut.cur_col); errors++; end

        // fire at (0,0), computer answers
        press(4);
        if (dut.player_shots[0] !== 1'b1) begin $display("FAIL shot not recorded"); errors++; end
        wait_player_turn;
        if (dut.pr_state != 3'd1) begin $display("FAIL not back to PLAYER_TURN"); errors++; end
        if ($countones(dut.cpu_shots) != 1) begin $display("FAIL computer shots = %0d", $countones(dut.cpu_shots)); errors++; end

        // firing the same cell again must be ignored
        press(4);
        if (dut.pr_state != 3'd1 || $countones(dut.player_shots) != 1) begin $display("FAIL repeat shot accepted"); errors++; end

        dump("frame_mid.txt");

        // sweep the whole board, row by row, firing at every cell
        total_fires = 0;
        for (r = 0; r < 8; r = r + 1) begin
            for (c = 0; c < 8; c = c + 1) begin
                if (dut.pr_state == 3'd1) begin
                    // move cursor to (r,c)
                    while (dut.cur_row < r) press(1);
                    while (dut.cur_row > r) press(0);
                    while (dut.cur_col < c) press(3);
                    while (dut.cur_col > c) press(2);
                    if (!dut.player_shots[r*8+c]) begin press(4); total_fires++; wait_player_turn; end
                end
            end
        end
        $display("game ended in state %0d after %0d extra shots; p_hits=%0d c_hits=%0d cpu_shots=%0d",
                 dut.pr_state, total_fires, dut.player_hits, dut.cpu_hits, $countones(dut.cpu_shots));
        if (dut.pr_state != 3'd4 && dut.pr_state != 3'd5) begin $display("FAIL game did not end"); errors++; end
        if (dut.pr_state == 3'd4 && dut.player_hits != 4'd12) begin $display("FAIL win but hits != 12"); errors++; end
        if (dut.pr_state == 3'd5 && dut.cpu_hits != 4'd12) begin $display("FAIL lose but hits != 12"); errors++; end
        if (hs_edges < 100 || vs_edges < 2) begin $display("FAIL sync edges h=%0d v=%0d", hs_edges, vs_edges); errors++; end
        dump("frame_end.txt");

        press(4);                         // play again
        if (dut.pr_state != 3'd0 || dut.player_shots != 0 || dut.cpu_shots != 0) begin $display("FAIL restart"); errors++; end

        $display("hsync edges=%0d vsync edges=%0d", hs_edges, vs_edges);
        if (errors == 0) $display("ALL CHECKS PASSED"); else $display("CHECKS FAILED: %0d", errors);
        $finish;
    end
endmodule
