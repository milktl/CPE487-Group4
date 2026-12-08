                            state <= WIN;
                        end else begin
                            audio_request <= cpu_ships[cursor_cell] ? BOOM : SPLASH;
                            wait_ticks <= 16'(THINK_TICKS);
                            state <= CPU_THINK;
                        end
                    end else if (!fire_tap && !fire_hold && {next_row, next_col} != cursor_cell) begin
                        cur_row <= next_row;
                        cur_col <= next_col;
                        audio_request <= BEEP;
                    end
                end
                CPU_THINK: if (tick) begin
                    if (wait_ticks != 0) wait_ticks <= wait_ticks - 1'b1;
                    else begin
                        cpu_cell <= lfsr[5:0];
                        if (difficulty == YETT) begin
                            yett_ship <= 0;
                            cpu_cell <= 0;
                            state <= YETT_FIRE;
                        end else state <= CPU_FIRE;
                    end
                end
                CPU_FIRE: begin
                    if (!hunt_targets[cpu_cell]) cpu_cell <= cpu_cell + 1'b1;
                    else begin
                        cpu_shots <= cpu_shots_next;
                        if (player_ships[cpu_cell]) hunt_misses <= 0;
                        else if (medium_targets == 0 && hunt_misses < 4) hunt_misses <= hunt_misses + 1'b1;
                        if ((cpu_shots_next & player_ships) == player_ships) state <= LOSE;
                        else state <= PLAYER_TURN;
                    end
                end
                YETT_FIRE: begin
                    if (wait_ticks != 0) begin
                        if (tick) wait_ticks <= wait_ticks - 1'b1;
                    end else if (yett_ship == 4) state <= PLAYER_TURN;
                    else if ((player_ship[yett_ship[1:0]] & ~cpu_shots) == 0) begin
                        yett_ship <= yett_ship + 1'b1;
                        cpu_cell <= 0;
                    end else if (!player_ship[yett_ship[1:0]][cpu_cell] || cpu_shots[cpu_cell])
                        cpu_cell <= cpu_cell + 1'b1;
                    else begin
                        cpu_shots <= cpu_shots_next;
                        if ((cpu_shots_next & player_ships) == player_ships) begin
                            audio_request <= YETT_LOSE1;
                            state <= LOSE;
                        end else begin
                            yett_ship <= yett_ship + 1'b1;
                            cpu_cell <= 0;
                            wait_ticks <= 16'(YETT_TICKS);
                        end
                    end
                end
                EXPLOSION: if (tick) begin
                    if (effect_age < 8'd255) effect_age <= effect_age + 1'b1;
                    if (effect_age >= 8'd42 && !audio_busy) begin
                        player_shots <= player_shots | cpu_ships;
                        effect_age <= 0;
                        audio_request <= VICTORY1;
                        state <= WIN;
                    end
                end
                WIN, LOSE: if (tick) begin
                    if (effect_age < 8'd255) effect_age <= effect_age + 1'b1;
                    if (fire_tap && !audio_busy) begin
                        menu_item <= {1'b0, difficulty};
                        secret_step <= 0;
                        secret_visible <= 1'b0;
                        nuke_armed <= 1'b0;
                        player_ships <= 0;
                        cpu_ships <= 0;
                        player_shots <= 0;
                        cpu_shots <= 0;
                        hunt_misses <= 0;
                        state <= MENU;
                    end
                end
                default: state <= MENU;
            endcase
        end
    end

    assign player_hits = hit_count(player_shots & cpu_ships);
    assign cpu_hits = hit_count(cpu_shots & player_ships);

    sound_player #(.SAMPLE_DIV(AUDIO_DIV)) sound (
        .clk(clk_100MHz), .resetn(resetn), .request(audio_request),
        .busy(audio_busy), .AUD_PWM(AUD_PWM)
    );

    vga_sync timing (
        .clk(clk_100MHz), .pix_en(pix_en), .x(px), .y(py),
        .hsync(hs), .vsync(vs), .video_on(video_on)
    );

    board_draw display_game (
        .clk(clk_100MHz), .pix_en(pix_en), .x(px), .y(py), .state(state), .difficulty(difficulty),
        .menu_item(menu_item), .secret_visible(secret_visible), .nuke_armed(nuke_armed),
        .player_ships(player_ships), .cpu_ships(cpu_ships),
        .player_shots(player_shots), .cpu_shots(cpu_shots),
        .cursor_cell(cursor_cell), .preview(preview), .placement_ok(placement_ok),
        .placement_ship(placement_ship), .player_hits(player_hits), .cpu_hits(cpu_hits),
        .effect_age(effect_age), .audio_busy(audio_busy), .rgb(rgb)
    );

    always_ff @(posedge clk_100MHz) begin
        if (pix_en) begin
            hs_q <= hs;
            vs_q <= vs;
            visible_q <= video_on;
            vga_hs <= hs_q;
            vga_vs <= vs_q;
            {vga_r, vga_g, vga_b} <= visible_q ? rgb : 12'h000;
        end
    end

    leddec16 score (
        .dig(game_counter[TICK_BITS-1 -: 3]), .data({4'hA, player_hits, 4'hB, cpu_hits}),
        .anode(SEG7_anode), .seg(SEG7_seg)
    );
endmodule
