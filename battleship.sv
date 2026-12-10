module battleship #(
    parameter integer TICK_BITS   = 20,
    parameter integer THINK_TICKS = 63,
    parameter integer CLK_HZ      = 100_000_000,
    parameter integer HOLD_TICKS  = 48,
    parameter integer INTRO_TICKS = (2*CLK_HZ + (1 << TICK_BITS)-1) / (1 << TICK_BITS),
    parameter integer YETT_TICKS  = (CLK_HZ/8 + (1 << TICK_BITS)-1) / (1 << TICK_BITS),
    parameter integer AUDIO_DIV   = CLK_HZ / 16_000
) (
    input  logic       clk_100MHz,
    input  logic       resetn,
    input  logic       bt_up, bt_down, bt_left, bt_right, bt_fire,
    output logic [3:0] vga_r, vga_g, vga_b,
    output logic       vga_hs, vga_vs,
    output logic [7:0] SEG7_anode,
    output logic [6:0] SEG7_seg,
    output logic [1:0] led,
    inout  wire        AUD_PWM
);
    import battleship_pkg::*;

    localparam integer HOLD_BITS = (HOLD_TICKS < 2) ? 1 : $clog2(HOLD_TICKS + 1);
    localparam logic [63:0] LEFT_EDGE  = 64'h0101010101010101;
    localparam logic [63:0] RIGHT_EDGE = 64'h8080808080808080;

    state_t state;
    difficulty_t difficulty;
    clip_t audio_request;
    logic audio_busy;

    logic [TICK_BITS-1:0] game_counter;
    logic [1:0] pixel_counter;
    logic [15:0] lfsr = 16'hACE1;
    logic tick, pix_en;

    (* ASYNC_REG = "TRUE" *) logic [4:0] button_meta, button_sync;
    logic [4:0] button_sample, button_stable, button_rise;
    logic up_press, down_press, left_press, right_press, fire_tap, fire_hold;
    logic [HOLD_BITS-1:0] hold_count;
    logic [2:0] menu_item, secret_step;
    logic secret_visible, nuke_armed;
    logic [15:0] wait_ticks;
    logic [7:0] effect_age;

    logic [2:0] cur_row, cur_col, next_row, next_col;
    logic [5:0] cursor_cell, cpu_cell;
    logic [1:0] placement_ship;
    logic vertical;
    logic [63:0] preview, cpu_candidate, previous_fleet;
    logic placement_ok, cpu_candidate_ok;
    logic [6:0] cpu_position, tried_positions;
    logic [63:0] player_ships, cpu_ships, player_shots, cpu_shots;
    logic [63:0] player_ship [0:3];
    logic [63:0] cpu_shots_next, player_shots_next;
    logic [63:0] facing_hits, medium_targets, hunt_targets;
    logic [2:0] hunt_misses, yett_ship;
    logic [3:0] player_hits, cpu_hits;

    logic [9:0] px, py;
    logic hs, vs, video_on;
    logic hs_q, vs_q, visible_q;
    logic [11:0] rgb;

    assign tick = game_counter == '0;
    assign pix_en = pixel_counter == 0;
    assign cursor_cell = {cur_row, cur_col};
    assign led = {(state == CPU_THINK || state == CPU_FIRE || state == YETT_FIRE),
                  (state == PLAYER_TURN || state == PLACE_SHIPS)};

    // The LFSR runs through reset and through the menu. Button timing seeds a new layout.
    always_ff @(posedge clk_100MHz) begin
        lfsr <= {lfsr[14:0], lfsr[15] ^ lfsr[13] ^ lfsr[12] ^ lfsr[10]};
        if (!resetn) begin
            game_counter <= '0;
            pixel_counter <= '0;
            button_meta <= '0;
            button_sync <= '0;
        end else begin
            game_counter <= game_counter + 1'b1;
            pixel_counter <= pixel_counter + 1'b1;
            button_meta <= {bt_fire, bt_right, bt_left, bt_down, bt_up};
            button_sync <= button_meta;
        end
    end

    // Change a button's stable state only after the same value is sampled twice.
    // A held Center press is consumed before release, so it cannot also fire/place.
    assign button_rise = button_sync & button_sample & ~button_stable;
    assign {right_press, left_press, down_press, up_press} = button_rise[3:0];
    assign fire_tap = button_stable[4] && !button_sample[4] && !button_sync[4] &&
                      hold_count < HOLD_BITS'(HOLD_TICKS);
    assign fire_hold = button_stable[4] && button_sync[4] &&
                       hold_count == HOLD_BITS'(HOLD_TICKS - 1);

    always_ff @(posedge clk_100MHz) begin
        if (!resetn) begin
            button_sample <= '0;
            button_stable <= '0;
            hold_count <= '0;
        end else if (tick) begin
            button_sample <= button_sync;
            for (int i = 0; i < 5; i++)
                if (button_sync[i] == button_sample[i])
                    button_stable[i] <= button_sync[i];

            if (!button_stable[4] || (!button_sync[4] && !button_sample[4]))
                hold_count <= '0;
            else if (hold_count < HOLD_BITS'(HOLD_TICKS) &&
                     (button_sync[4] || hold_count < HOLD_BITS'(HOLD_TICKS - 1)))
                hold_count <= hold_count + 1'b1;
        end
    end

    always_comb begin
        next_row = cur_row;
        next_col = cur_col;
        if (up_press && cur_row != 0) next_row = cur_row - 1'b1;
        else if (down_press && cur_row != 7) next_row = cur_row + 1'b1;
        else if (left_press && cur_col != 0) next_col = cur_col - 1'b1;
        else if (right_press && cur_col != 7) next_col = cur_col + 1'b1;
    end

    assign preview = ship_mask(cursor_cell, vertical, ship_length(placement_ship));
    assign placement_ok = fits(cursor_cell, vertical, ship_length(placement_ship)) &&
                          ((preview & player_ships) == 0);
    assign cpu_candidate = ship_mask(cpu_position[5:0], cpu_position[6], ship_length(placement_ship));
    assign cpu_candidate_ok = fits(cpu_position[5:0], cpu_position[6], ship_length(placement_ship)) &&
                              ((cpu_candidate & cpu_ships) == 0);
    assign player_shots_next = player_shots | (64'b1 << cursor_cell);
    assign cpu_shots_next = cpu_shots | (64'b1 << cpu_cell);

    // Medium searches around a damaged ship. Two neighboring hits establish its axis.
    // During the hunt, the fifth attempt after four misses is a guaranteed hit.
    always_comb begin
        facing_hits = '0;
        for (int i = 3; i >= 0; i--)
            if ((player_ship[i] & cpu_shots) != 0 && (player_ship[i] & ~cpu_shots) != 0)
                facing_hits = player_ship[i] & cpu_shots;

        medium_targets = '0;
        if (!(|(facing_hits & (facing_hits << 8))))
            medium_targets = ((facing_hits & ~RIGHT_EDGE) << 1) |
                             ((facing_hits & ~LEFT_EDGE) >> 1);
        if (!(|(facing_hits & ((facing_hits & ~RIGHT_EDGE) << 1))))
            medium_targets = medium_targets | (facing_hits << 8) | (facing_hits >> 8);
        medium_targets = medium_targets & ~cpu_shots;
        hunt_targets = ~cpu_shots;
        if (difficulty == MEDIUM) begin
            if (medium_targets != 0) hunt_targets = medium_targets;
            else if (hunt_misses >= 4) hunt_targets = player_ships & ~cpu_shots;
        end
    end

    // CPU searches run at the system clock. All button and animation timing uses tick.
    always_ff @(posedge clk_100MHz) begin
        if (!resetn) begin
            state <= MENU;
            difficulty <= EASY;
            menu_item <= '0;
            secret_step <= '0;
            secret_visible <= 1'b0;
            nuke_armed <= 1'b0;
            cur_row <= '0;
            cur_col <= '0;
            placement_ship <= '0;
            vertical <= 1'b0;
            player_ships <= '0;
            cpu_ships <= '0;
            player_shots <= '0;
            cpu_shots <= '0;
            previous_fleet <= '0;
            for (int i = 0; i < 4; i++) player_ship[i] <= '0;
            cpu_position <= '0;
            tried_positions <= '0;
            cpu_cell <= '0;
            wait_ticks <= '0;
            effect_age <= '0;
            hunt_misses <= '0;
            yett_ship <= '0;
            audio_request <= SILENT;
        end else begin
            audio_request <= SILENT;
            case (state)
                MENU: if (tick) begin
                    if (!secret_visible && (left_press || right_press)) begin
                        if ((secret_step[0] && right_press) || (!secret_step[0] && left_press)) begin
                            if (secret_step == 5) begin
                                secret_visible <= 1'b1;
                                secret_step <= 0;
                                menu_item <= 4;
                            end else secret_step <= secret_step + 1'b1;
                        end else secret_step <= left_press ? 3'd1 : 3'd0;
                    end else if (up_press || down_press) begin
                        secret_step <= 0;
                        if (up_press && menu_item != 0) menu_item <= menu_item - 1'b1;
                        else if (down_press && menu_item < (secret_visible ? 3'd4 : 3'd3))
                            menu_item <= menu_item + 1'b1;
                    end else if (fire_tap) begin
                        secret_step <= 0;
                        case (menu_item)
                            3: state <= CREDITS;
                            4: begin
                                nuke_armed <= 1'b1;
                                secret_visible <= 1'b0;
                                menu_item <= {1'b0, difficulty};
                                audio_request <= NUKE_ARM;
                                state <= ARMING;
                            end
                            default: begin
                                difficulty <= difficulty_t'(menu_item[1:0]);
                                cur_row <= 0;
                                cur_col <= 0;
                                vertical <= 1'b0;
                                placement_ship <= 0;
                                if (menu_item == 2) begin
                                    audio_request <= YETT_START1;
                                    wait_ticks <= 16'(INTRO_TICKS);
                                    state <= YETT_INTRO;
                                end else state <= PLACE_SHIPS;
                            end
                        endcase
                    end
                end
                ARMING: if (tick && !audio_busy) state <= MENU;
                CREDITS: if (tick && (fire_tap || left_press)) state <= MENU;
                YETT_INTRO: if (tick) begin
                    if (wait_ticks > 1) wait_ticks <= wait_ticks - 1'b1;
                    else if (!audio_busy) state <= PLACE_SHIPS;
                end
                PLACE_SHIPS: if (tick) begin
                    if (fire_hold) vertical <= !vertical;
                    else if (fire_tap && placement_ok) begin
                        player_ship[placement_ship] <= preview;
                        player_ships <= player_ships | preview;
                        cur_row <= 0;
                        cur_col <= 0;
                        vertical <= 1'b0;
                        if (placement_ship == 3) begin
                            placement_ship <= 0;
                            cpu_position <= lfsr[6:0];
                            tried_positions <= 0;
                            state <= CPU_SETUP;
                        end else placement_ship <= placement_ship + 1'b1;
                    end else if (!fire_tap && {next_row, next_col} != cursor_cell) begin
                        cur_row <= next_row;
                        cur_col <= next_col;
                        audio_request <= BEEP;
                    end
                end
                CPU_SETUP: begin
                    if (cpu_candidate_ok) begin
                        if (placement_ship == 3 && (cpu_ships | cpu_candidate) == previous_fleet) begin
                            cpu_ships <= 0;
                            placement_ship <= 0;
                            cpu_position <= lfsr[6:0];
                        end else begin
                            cpu_ships <= cpu_ships | cpu_candidate;
                            if (placement_ship == 3) begin
                                previous_fleet <= cpu_ships | cpu_candidate;
                                state <= PLAYER_TURN;
                            end else begin
                                placement_ship <= placement_ship + 1'b1;
                                cpu_position <= lfsr[6:0];
                            end
                        end
                        tried_positions <= 0;
                    end else if (&tried_positions) begin
                        cpu_ships <= 0;
                        placement_ship <= 0;
                        cpu_position <= lfsr[6:0];
                        tried_positions <= 0;
                    end else begin
                        // Scan from the randomized starting position until a legal slot is found.
                        cpu_position <= cpu_position + 1'b1;
                        tried_positions <= tried_positions + 1'b1;
                    end
                end
                PLAYER_TURN: if (tick) begin
                    if (fire_hold && nuke_armed) begin
                        nuke_armed <= 1'b0;
                        effect_age <= 0;
                        audio_request <= NUKE1;
                        state <= EXPLOSION;
                    end else if ((fire_tap || fire_hold) && !player_shots[cursor_cell]) begin
                        player_shots <= player_shots_next;
                        if ((player_shots_next & cpu_ships) == cpu_ships) begin
                            effect_age <= 0;
                            audio_request <= VICTORY1;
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
                        if ((cpu_shots_next & player_ships) == player_ships) begin
                            audio_request <= LOSE1;
                            state <= LOSE;
                        end else state <= PLAYER_TURN;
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
