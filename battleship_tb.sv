`timescale 1ns/1ps
module tb_battleship;
    import battleship_pkg::*;

    localparam integer TICK_BITS = 4;
    localparam integer PERIOD = 1 << TICK_BITS;
    logic clk = 0, resetn = 0;
    logic [4:0] button = '0;
    wire [3:0] vga_r, vga_g, vga_b;
    wire vga_hs, vga_vs;
    wire [7:0] an;
    wire [6:0] seg;
    wire [1:0] led;
    wire aud_pwm;
    clip_t last_clip = SILENT;
    int clip_starts [0:15];
    logic [63:0] first_layout, cpu_before, expected_targets;
    int turns;

    battleship #(
        .TICK_BITS(TICK_BITS), .THINK_TICKS(3), .HOLD_TICKS(6),
        .INTRO_TICKS(20), .YETT_TICKS(2), .AUDIO_DIV(3)
    ) dut (
        .clk_100MHz(clk), .resetn(resetn),
        .bt_up(button[0]), .bt_down(button[1]), .bt_left(button[2]),
        .bt_right(button[3]), .bt_fire(button[4]),
        .vga_r(vga_r), .vga_g(vga_g), .vga_b(vga_b), .vga_hs(vga_hs), .vga_vs(vga_vs),
        .SEG7_anode(an), .SEG7_seg(seg), .led(led), .AUD_PWM(aud_pwm)
    );
    always #5 clk = ~clk;

    always @(negedge clk) begin
        if (resetn && dut.sound.clip != last_clip) begin
            clip_starts[dut.sound.clip]++;
            last_clip = dut.sound.clip;
        end
    end

    task automatic check(input logic condition, input string message);
        if (condition !== 1'b1) $fatal(1, "%s", message);
    endtask

    task automatic press(input int id, input int ticks = 3);
        @(negedge clk);
        button[id] = 1'b1;
        repeat (ticks * PERIOD) @(negedge clk);
        button[id] = 1'b0;
        repeat (3 * PERIOD) @(negedge clk);
    endtask

    task automatic go_to(input int row, input int col);
        repeat (8) begin
            if (int'(dut.cur_row) > row) press(0);
            else if (int'(dut.cur_row) < row) press(1);
        end
        repeat (8) begin
            if (int'(dut.cur_col) > col) press(2);
            else if (int'(dut.cur_col) < col) press(3);
        end
        check(int'(dut.cur_row) == row && int'(dut.cur_col) == col, "Incorrect cursor position");
    endtask

    task automatic place_fleet(input bit rejected_moves);
        check(dut.state == PLACE_SHIPS, "Placement screen not active");
        press(4, 10);
        check(dut.vertical && dut.placement_ship == 0, "Hold did not rotate, or also placed");
        press(4);
        check(dut.player_ship[0] == 64'h0000000001010101, "Incorrect vertical ship");
        if (rejected_moves) begin
            press(4);
            check(dut.placement_ship == 1 && !dut.placement_ok, "Overlap was accepted");
            go_to(0, 7);
            press(4);
            check(dut.placement_ship == 1 && !dut.placement_ok, "Off-grid ship was accepted");
        end
        go_to(0, 1);
        press(4);
        go_to(1, 1);
        press(4);
        go_to(2, 1);
        press(4);
        wait (dut.state == PLAYER_TURN);
        @(negedge clk);
        check($countones(dut.player_ships) == 12, "Player fleet has the wrong size");
        check($countones(dut.cpu_ships) == 12, "CPU fleet has the wrong size");
    endtask

    task automatic wait_until_quiet;
        // Allow the one-cycle sound request to reach the audio player.
        repeat (6) @(negedge clk);
        wait (!dut.audio_busy);
        repeat (3) @(negedge clk);
    endtask

    initial begin
        for (int i = 0; i < 16; i++) clip_starts[i] = 0;
