            if (y >= 108 && y < 375 && x >= 84 && x < 556) base_rgb = PANEL;
            if (y < 96) label = label_at("CREDITS", 210, 49, 2, WHITE);
            else if (y < 152) label = label_at(NAME_1, 104, 128, 1, WHITE);
            else if (y < 197) label = label_at(ROLE_1, 104, 153, 0, DIM);
            else if (y < 233) label = label_at(NAME_2, 104, 208, 1, WHITE);
            else if (y < 277) label = label_at(ROLE_2, 104, 233, 0, DIM);
            else if (y < 312) label = label_at(NAME_3, 104, 288, 1, WHITE);
            else if (y < 375) label = label_at(ROLE_3, 104, 313, 0, DIM);
            else label = label_at("CENTER / LEFT BACK", 251, 420, 0, TEAL);
        end else if (state == YETT_INTRO) begin
            base_rgb = (y[4:3] == 0) ? 12'h100 : 12'h200;
            if (x >= 205 && x < 435 && y >= 90 && y < 342) base_rgb = 12'h100;
            label = label_at("YETT MODE", 179, 364, 2, 12'hF00);
        end else begin
            if (y < 48) begin
                base_rgb = PANEL;
                if (difficulty == YETT && x >= 425) label = label_at("YETT MODE", 439, 18, 1, RED);
                else if (state == PLACE_SHIPS) begin
                    case (placement_ship)
                        0: label = label_at("PLACE SHIP 1 / 4", 33, 18, 1, WHITE);
                        1: label = label_at("PLACE SHIP 2 / 4", 33, 18, 1, WHITE);
                        2: label = label_at("PLACE SHIP 3 / 4", 33, 18, 1, WHITE);
                        default: label = label_at("PLACE SHIP 4 / 4", 33, 18, 1, WHITE);
                    endcase
                end else if (state == PLAYER_TURN) label = label_at("YOUR TURN", 33, 18, 1, TEAL);
                else if (state == EXPLOSION) label = label_at("NUKE INCOMING", 33, 18, 1, GOLD);
                else if (state == CPU_SETUP) label = label_at("SETTING UP", 33, 18, 1, WHITE);
                else if (state != WIN && state != LOSE) label = label_at("OPPONENT TURN", 33, 18, 1, GOLD);
            end else if (y < 96) begin
                if (x < 320) label = label_at("YOUR FLEET", 33, 69, 1, DIM);
                else label = label_at("ENEMY WATERS", 353, 69, 1, DIM);
            end else if (in_left || in_right) begin
                base_rgb = WATER;
                if (line_pixel) base_rgb = GRID;
                else if (inside_tile && ship_here &&
                         (shot_here || in_left || state == WIN || state == LOSE))
                    base_rgb = shot_here ? RED : SHIP;
                if (shot_here && !ship_here && ox >= 13 && ox <= 19 && oy >= 13 && oy <= 19)
                    base_rgb = WHITE;
                if (state == PLACE_SHIPS && in_left && preview[tile] && inside_tile)
                    base_rgb = placement_ok ? 12'h1B8 : RED;
                if (state == PLACE_SHIPS && in_left && tile == cursor_cell && tile_border)
                    base_rgb = GOLD;
                if (state == PLAYER_TURN && in_right && tile == cursor_cell && tile_border)
                    base_rgb = GOLD;
            end else if (y >= 368 && y < 378 && pip < 12 && x[3:0] < 12) begin
                base_rgb = {2'b0, (x < 320 ? cpu_hits : player_hits)} > pip ? RED : PANEL;
            end else if (y >= 396) begin
                if (state == PLACE_SHIPS) begin
                    if (y < 423) label = label_at("DPAD MOVE / CENTER PLACE", 228, 404, 0, WHITE);
                    else label = label_at("HOLD CENTER TO ROTATE", 237, 432, 0, DIM);
                end else if (state == PLAYER_TURN) begin
                    if (!nuke_armed) label = label_at("DPAD AIM / CENTER FIRE", 233, 416, 0, DIM);
                    else if (y < 426) label = label_at("DPAD AIM / CENTER FIRE", 233, 408, 0, DIM);
                    else label = label_at("HOLD CENTER TO LAUNCH NUKE", 222, 432, 0, GOLD);
                end
            end

            if (state == EXPLOSION && in_right) begin
                if (ship_here && blast_distance <= wave_radius && inside_tile) base_rgb = RED;
                if (effect_age < 3) base_rgb = 12'hFFE;
                else if (effect_age < 37 && blast_distance <= wave_radius && blast_distance + 24 >= wave_radius)
                    base_rgb = (x[3] ^ y[3]) ? GOLD : 12'hF71;
                else if (effect_age < 72 && blast_distance < wave_radius && x[4:2] == y[6:4] &&
                         y[3:0] == effect_age[3:0]) base_rgb = 12'hF60;
                else if (effect_age >= 36 && effect_age < 225 && blast_distance < 144 &&
                         !ship_here && x[5:3] == (y[6:4] ^ effect_age[5:3]) &&
                         y[3:1] == effect_age[4:2])
                    base_rgb = effect_age < 130 ? 12'h853 : 12'h423;
            end

            if (state == WIN || state == LOSE) begin
                if (x >= 152 && x < 488 && y >= 154 && y < 288) begin
                    base_rgb = PANEL;
                    if (y < 158 || y >= 284) base_rgb = (state == WIN) ? TEAL : RED;
                    if (y < 231)
                        label = (state == WIN) ? label_at("YOU WIN", 212, 194, 2, GOLD)
                                               : label_at("YOU LOSE", 195, 194, 2, RED);
                    else if (!audio_busy)
                        label = label_at("CENTER FOR MENU", 261, 252, 0, WHITE);
                    else label = '0;
                end else if (state == WIN && effect_age < 214 && win_confetti)
                    base_rgb = confetti_color;
            end
        end
        if (sprite_area && sprite_pixel) base_rgb = sprite_rgb;
    end

    // Pipeline the board and text. The top delays VGA sync by the same pixel.
    always_ff @(posedge clk) begin
        if (pix_en) begin
            label_q <= label;
            base_q <= base_rgb;
            x_q <= x;
            y_q <= y;
        end
        base_qq <= base_q;
        ink_q <= label_q.color;
        gx_q <= text_gx[2:0];
        gy_q <= text_gy[2:0];
        text_area_q <= x_q >= label_q.left && y_q >= label_q.top &&
                       text_gx[9:3] < {1'b0, label_q.length} && text_gx[2:0] < 5 && text_gy < 7;
        char_q <= label_q.line[{char_offset, 3'b000} +: 8];
    end
    assign text_dx = x_q - label_q.left;
    assign text_dy = y_q - label_q.top;
    assign text_gx = text_dx >> label_q.scale;
    assign text_gy = text_dy >> label_q.scale;
    assign char_offset = label_q.length[4:0] - 5'd1 - text_gx[7:3];
    assign letter = glyph(char_q);
    assign text_bit = text_area_q && letter[34 - (gy_q * 5 + gx_q)];
    assign rgb = text_bit ? ink_q : base_qq;
endmodule
