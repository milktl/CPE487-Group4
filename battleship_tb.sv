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
        check(clip_starts[YETT_LOSE1] == 1 && clip_starts[YETT_LOSE2] == 1, "Yett loss audio sequence");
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
        $display("PASS: menu, fleets, controls, Easy, Medium, Yett, Nuke, and audio chains");
        $finish;
    end

    initial begin
        #30_000_000;
        $fatal(1, "Test ran out of time");
    end
endmodule
