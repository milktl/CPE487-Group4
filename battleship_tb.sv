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
    int clip_starts [0:AUDIO_SLOT_COUNT-1];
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
            case (dut.sound.clip)
                YETT_LOSE2: check(last_clip == YETT_LOSE1, "Yett loss part 2 out of order");
                YETT_LOSE3: check(last_clip == YETT_LOSE2, "Yett loss part 3 out of order");
                LOSE2:      check(last_clip == LOSE1, "Standard loss part 2 out of order");
                default: ;
            endcase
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

    task automatic expect_standard_loss(input int sequence_count);
        // Accept one repeated player shot per turn until the CPU wins.
        force dut.player_shots = 64'd0;
        for (int turn = 0; turn < 64 && dut.state != LOSE; turn++) begin
            press(4);
            wait (dut.state == PLAYER_TURN || dut.state == LOSE);
            @(negedge clk);
        end
        release dut.player_shots;
        check(dut.state == LOSE && dut.cpu_hits == 12, "CPU did not finish the fleet");
        wait_until_quiet();
        check(clip_starts[LOSE1] == sequence_count && clip_starts[LOSE2] == sequence_count,
              "Standard loss audio sequence");
        check(clip_starts[YETT_LOSE1] == 1 && clip_starts[YETT_LOSE3] == 1,
              "Standard loss triggered Yett loss audio");
    endtask

    initial begin
        for (int i = 0; i < AUDIO_SLOT_COUNT; i++) clip_starts[i] = 0;
        repeat (12) @(negedge clk);
        resetn = 1;
        repeat (3 * PERIOD) @(negedge clk);
        check(dut.state == MENU && !dut.secret_visible, "Menu reset failed");

        repeat (3) press(1);
        press(4);
        check(dut.state == CREDITS, "Credits did not open");
        press(2);
        check(dut.state == MENU, "Credits did not return to menu");
        press(0);
        press(4);
        check(dut.state == YETT_INTRO, "Missing Yett intro");
        wait (dut.state == PLACE_SHIPS);
        @(negedge clk);
        check(clip_starts[YETT_START1] == 1 && clip_starts[YETT_START2] == 1, "Yett intro audio sequence");
        place_fleet(1'b1);
        first_layout = dut.cpu_ships;

        for (int shot = 0; shot < 4; shot++) begin
            go_to(0, shot);
            press(4);
            wait (dut.state == PLAYER_TURN || dut.state == LOSE);
            @(negedge clk);
            case (shot)
                0: check($countones(dut.cpu_shots) == 4, "Yett did not hit 4 ships on turn 1");
                1: check($countones(dut.cpu_shots) == 8, "Yett did not hit 4 ships on turn 2");
                2: check($countones(dut.cpu_shots) == 11, "Yett did not hit 3 ships on turn 3");
                3: check(dut.state == LOSE && dut.cpu_hits == 12, "Yett did not finish the fleet");
            endcase
            check((dut.cpu_shots & ~dut.player_ships) == 0, "Yett missed");
        end
        wait_until_quiet();
        check(clip_starts[YETT_LOSE1] == 1 && clip_starts[YETT_LOSE2] == 1 &&
              clip_starts[YETT_LOSE3] == 1, "Yett loss audio sequence");
        check(clip_starts[LOSE1] == 0 && clip_starts[LOSE2] == 0, "Yett loss triggered standard loss audio");
        press(4);
        check(!dut.secret_visible && !dut.nuke_armed, "Nuke appeared without code");
        repeat (3) begin press(2); press(3); end
        check(dut.secret_visible && dut.menu_item == 4, "Secret code did not reveal Nuke");
        press(4);
        wait_until_quiet();
        wait (dut.state == MENU);
        @(negedge clk);
        check(dut.nuke_armed && clip_starts[NUKE_ARM] == 1, "Nuke arm sound/state");
        press(4);
        wait (dut.state == PLACE_SHIPS);
        place_fleet(1'b0);
        check(dut.cpu_ships != first_layout, "Opponent reused their previous fleet");
        press(4, 10);
        check(dut.state == EXPLOSION && dut.cpu_shots == 0, "Nuke did not preempt Yett's turn");
        wait (dut.state == WIN);
        wait_until_quiet();
        check(dut.player_hits == 12 && !dut.nuke_armed, "Nuke failed to win");
        check(clip_starts[NUKE1] == 1 && clip_starts[NUKE2] == 1 && clip_starts[NUKE3] == 1, "Nuke audio sequence");
        check(clip_starts[VICTORY1] == 1 && clip_starts[VICTORY2] == 1 &&
              clip_starts[VICTORY3] == 1 && clip_starts[VICTORY4] == 1, "Victory audio sequence");

        press(4);
        press(0);
        press(4);
        place_fleet(1'b0);
        check(dut.difficulty == MEDIUM, "Medium selection failed");
        turns = 0;
        for (int square = 0; square < 64 && dut.cpu_hits == 0; square++) begin
            if (!dut.cpu_ships[square]) begin
                go_to(square / 8, square % 8);
                press(4);
                wait (dut.state == PLAYER_TURN);
                @(negedge clk);
                turns++;
            end
        end
        check(turns <= 5 && dut.cpu_hits == 1, "Medium hunt failed");
        cpu_before = dut.cpu_shots;
        expected_targets = dut.medium_targets;
        check(expected_targets != 0, "Medium did not find adjacent targets");
        for (int square = 0; square < 64; square++) begin
            if (!dut.player_shots[square]) begin
                go_to(square / 8, square % 8);
                press(4);
                wait (dut.state == PLAYER_TURN);
                @(negedge clk);
                break;
            end
        end
        check($countones(dut.cpu_shots ^ cpu_before) == 1 &&
              |((dut.cpu_shots ^ cpu_before) & expected_targets), "Medium ignored the adjacent targets");
        expect_standard_loss(1);

        // Restart and hit the enemy ship cells to exercise an ordinary victory.
        resetn = 0;
        repeat (12) @(negedge clk);
        resetn = 1;
        repeat (3 * PERIOD) @(negedge clk);
        press(4);
        place_fleet(1'b0);
        check(dut.difficulty == EASY, "Easy selection failed");
        for (int square = 0; square < 64; square++) begin
            if (dut.cpu_ships[square]) begin
                go_to(square / 8, square % 8);
                press(4);
                wait (dut.state == PLAYER_TURN || dut.state == WIN || dut.state == LOSE);
                @(negedge clk);
                check(dut.state != LOSE, "Unexpected Easy loss while targeting all ship cells");
            end
        end
        check(dut.state == WIN && dut.player_hits == 12, "Ordinary victory failed");
        wait_until_quiet();
        check(clip_starts[VICTORY4] == 2, "Ordinary victory audio did not complete");

        press(4);
        press(4);
        place_fleet(1'b0);
        check(dut.difficulty == EASY, "Easy replay selection failed");
        expect_standard_loss(2);
        $display("PASS: menu, fleets, controls, Easy, Medium, Yett, Nuke, and audio chains");
        $finish;
    end

    initial begin
        #30_000_000;
        $fatal(1, "Test ran out of time");
    end
endmodule
