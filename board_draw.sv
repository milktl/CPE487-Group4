module board_draw #(
    // Credits use the uppercase VGA font. Each line can hold up to 30 characters.
    parameter logic [255:0] NAME_1 = "JONATHAN BICZAK", ROLE_1 = "CONCEPT GENERATOR",
    parameter logic [255:0] NAME_2 = "ALEXANDER BONIFACIO", ROLE_2 = "SOFTWARE DEVELOPER",
    parameter logic [255:0] NAME_3 = "KUNAL ANTALA", ROLE_3 = "GRAPHICS DESIGNER",
    parameter logic [255:0] ROLE_1_LINE_2 = "AUDIO ENGINEER",
    parameter logic [255:0] ROLE_1_LINE_3 = "SPECIAL FEATURES ENGINEER",
    parameter logic [255:0] ROLE_2_LINE_2 = "DEBUGGER",
    parameter logic [255:0] ROLE_2_LINE_3 = "TESTING AND PLAYTESTER",
    parameter logic [255:0] ROLE_3_LINE_2 = "PROJECT MANAGER",
    parameter logic [255:0] ROLE_3_LINE_3 = "TEAM MASCOT"
) (
    input  logic clk, pix_en,
    input  logic [9:0] x, y,
    input  battleship_pkg::state_t state,
    input  battleship_pkg::difficulty_t difficulty,
    input  logic [2:0] menu_item,
    input  logic secret_visible, nuke_armed,
    input  logic [63:0] player_ships, cpu_ships, player_shots, cpu_shots,
    input  logic [5:0] cursor_cell,
    input  logic [63:0] preview,
    input  logic placement_ok,
    input  logic [1:0] placement_ship,
    input  logic [3:0] player_hits, cpu_hits,
    input  logic [7:0] effect_age,
    input  logic audio_busy,
    output logic [11:0] rgb
);
    import battleship_pkg::*;

    localparam logic [11:0] BACK  = 12'h013;
    localparam logic [11:0] PANEL = 12'h124;
    localparam logic [11:0] GRID  = 12'h159;
    localparam logic [11:0] WATER = 12'h035;
    localparam logic [11:0] SHIP  = 12'h68A;
    localparam logic [11:0] WHITE = 12'hDFF;
    localparam logic [11:0] TEAL  = 12'h4ED;
    localparam logic [11:0] DIM   = 12'h8AC;
    localparam logic [11:0] GOLD  = 12'hFD6;
    localparam logic [11:0] RED   = 12'hF43;

    function automatic logic [34:0] glyph(input logic [7:0] ch);
        case (ch)
            "A": glyph = 35'b01110_10001_10001_11111_10001_10001_10001;
            "B": glyph = 35'b11110_10001_10001_11110_10001_10001_11110;
            "C": glyph = 35'b01111_10000_10000_10000_10000_10000_01111;
            "D": glyph = 35'b11110_10001_10001_10001_10001_10001_11110;
            "E": glyph = 35'b11111_10000_10000_11110_10000_10000_11111;
            "F": glyph = 35'b11111_10000_10000_11110_10000_10000_10000;
            "G": glyph = 35'b01111_10000_10000_10111_10001_10001_01111;
            "H": glyph = 35'b10001_10001_10001_11111_10001_10001_10001;
            "I": glyph = 35'b11111_00100_00100_00100_00100_00100_11111;
            "J": glyph = 35'b00111_00010_00010_00010_00010_10010_01100;
            "K": glyph = 35'b10001_10010_10100_11000_10100_10010_10001;
            "L": glyph = 35'b10000_10000_10000_10000_10000_10000_11111;
            "M": glyph = 35'b10001_11011_10101_10101_10001_10001_10001;
            "N": glyph = 35'b10001_11001_10101_10011_10001_10001_10001;
            "O": glyph = 35'b01110_10001_10001_10001_10001_10001_01110;
            "P": glyph = 35'b11110_10001_10001_11110_10000_10000_10000;
            "Q": glyph = 35'b01110_10001_10001_10001_10101_10010_01101;
            "R": glyph = 35'b11110_10001_10001_11110_10100_10010_10001;
            "S": glyph = 35'b01111_10000_10000_01110_00001_00001_11110;
            "T": glyph = 35'b11111_00100_00100_00100_00100_00100_00100;
            "U": glyph = 35'b10001_10001_10001_10001_10001_10001_01110;
            "V": glyph = 35'b10001_10001_10001_10001_10001_01010_00100;
            "W": glyph = 35'b10001_10001_10001_10101_10101_10101_01010;
            "X": glyph = 35'b10001_10001_01010_00100_01010_10001_10001;
            "Y": glyph = 35'b10001_10001_01010_00100_00100_00100_00100;
            "Z": glyph = 35'b11111_00001_00010_00100_01000_10000_11111;
            "0": glyph = 35'b01110_10001_10011_10101_11001_10001_01110;
            "1": glyph = 35'b00100_01100_00100_00100_00100_00100_01110;
            "2": glyph = 35'b01110_10001_00001_00010_00100_01000_11111;
            "3": glyph = 35'b11110_00001_00001_01110_00001_00001_11110;
            "4": glyph = 35'b00010_00110_01010_10010_11111_00010_00010;
            "5": glyph = 35'b11111_10000_10000_11110_00001_00001_11110;
            "6": glyph = 35'b01110_10000_10000_11110_10001_10001_01110;
            "7": glyph = 35'b11111_00001_00010_00100_01000_01000_01000;
            "8": glyph = 35'b01110_10001_10001_01110_10001_10001_01110;
            "9": glyph = 35'b01110_10001_10001_01111_00001_00001_01110;
            "/": glyph = 35'b00001_00001_00010_00100_01000_10000_10000;
            "-": glyph = 35'b00000_00000_00000_11111_00000_00000_00000;
            "&": glyph = 35'b01100_10010_10100_01000_10101_10010_01101;
            ".": glyph = 35'b00000_00000_00000_00000_00000_00110_00110;
            default: glyph = '0;
        endcase
    endfunction

    function automatic logic [5:0] length_of(input logic [255:0] line);
        logic [5:0] length;
        begin
            length = 0;
            for (int i = 0; i < 32; i++)
                if (line[i*8 +: 8] != 0) length = 6'(i+1);
            return length;
        end
    endfunction

    typedef struct packed {
        logic [255:0] line;
        logic [5:0] length;
        logic [9:0] left, top;
        logic [1:0] scale;
        logic [11:0] color;
    } text_t;

    function automatic text_t label_at(
        input logic [255:0] line, input logic [9:0] left, top,
        input logic [1:0] scale, input logic [11:0] color
    );
        return {line, length_of(line), left, top, scale, color};
    endfunction

    function automatic text_t credit_label(
        input logic [9:0] row, top,
        input logic [255:0] name, role_first, role_second, role_third
    );
        if (row < top + 10'd27) return label_at(name, 84, top + 10'd8, 1, TEAL);
        if (row < top + 10'd46) return label_at("COMPUTER ENGINEERING 2027", 84, top + 10'd27, 1, DIM);
        if (row < top + 10'd65) return label_at(role_first, 84, top + 10'd46, 1, WHITE);
        if (row < top + 10'd84) return label_at(role_second, 84, top + 10'd65, 1, WHITE);
        return label_at(role_third, 84, top + 10'd84, 1, WHITE);
    endfunction

    text_t label, label_q;
    logic [11:0] base_rgb, base_q, base_qq, ink_q;
    logic [9:0] x_q, y_q, text_dx, text_dy, text_gx, text_gy;
    logic [4:0] char_offset;
    logic [7:0] char_q;
    logic [2:0] gx_q, gy_q;
    logic [34:0] letter;
    logic text_bit, text_area_q;

    logic rows, in_left, in_right, line_pixel, inside_tile, tile_border;
    logic [5:0] tile, pip;
    logic [2:0] tile_col, tile_row;
    logic [4:0] ox, oy;
    logic ship_here, shot_here, win_confetti;
    logic [11:0] confetti_color;
    logic [4:0] sprite_col, sprite_row;
    logic sprite_area, sprite_pixel;
    logic [11:0] sprite_rgb;
    logic [9:0] abs_x, abs_y, menu_y, credit_top;
    logic [10:0] blast_distance, wave_radius;
    logic [2:0] menu_row;
    logic visible_row;

    assign rows = y >= 96 && y < 352;
    assign in_left = rows && x >= 32 && x < 288;
    assign in_right = rows && x >= 352 && x < 608;
    assign tile_row = y[7:5] - 3'd3;
    assign tile_col = x[7:5] - (in_right ? 3'd3 : 3'd1);
    assign tile = {tile_row, tile_col};
    assign ox = x[4:0];
    assign oy = y[4:0];
    assign line_pixel = ox == 0 || oy == 0;
    assign tile_border = ox < 3 || ox > 28 || oy < 3 || oy > 28;
    assign inside_tile = ox >= 4 && oy >= 4 && ox < 29 && oy < 29;
    assign ship_here = in_left ? player_ships[tile] : cpu_ships[tile];
    assign shot_here = in_left ? cpu_shots[tile] : player_shots[tile];
    assign pip = x[9:4] - ((x < 320) ? 6'd2 : 6'd22);
    assign abs_x = (x < 480) ? 10'd480 - x : x - 10'd480;
    assign abs_y = (y < 224) ? 10'd224 - y : y - 10'd224;
    assign blast_distance = {1'b0, abs_x} + {1'b0, abs_y};
    assign wave_radius = {effect_age, 3'b000};

    always_comb begin
        if (y < 182) begin menu_row = 0; menu_y = 134; end
        else if (y < 234) begin menu_row = 1; menu_y = 186; end
        else if (y < 286) begin menu_row = 2; menu_y = 238; end
        else if (y < 338) begin menu_row = 3; menu_y = 290; end
        else begin menu_row = 4; menu_y = 342; end
    end
    assign visible_row = x >= 192 && x < 448 && y >= menu_y &&
                         y < menu_y + 44 && (menu_row < 4 || secret_visible);

    always_comb begin
        sprite_area = 1'b0;
        sprite_col = 0;
        sprite_row = 0;
        if (state == YETT_INTRO) begin
            sprite_area = x >= 216 && x < 424 && y >= 104 && y < 328;
            sprite_col = 5'((x - 10'd216) >> 3);
            sprite_row = 5'((y - 10'd104) >> 3);
        end else if (state == MENU || state == ARMING) begin
            sprite_area = x >= 398 && x < 424 && y >= 246 && y < 274;
            sprite_col = 5'(x - 10'd398);
            sprite_row = 5'(y - 10'd246);
        end else if (difficulty == YETT && state != CREDITS) begin
            sprite_area = x >= 583 && x < 609 && y >= 10 && y < 38;
            sprite_col = 5'(x - 10'd583);
            sprite_row = 5'(y - 10'd10);
        end
    end

    yett_sprite portrait (
        .col(sprite_col), .row(sprite_row), .red_only(state == YETT_INTRO),
        .opaque(sprite_pixel), .rgb(sprite_rgb)
    );

    // Each square has a different starting position and fall speed.
    always_comb begin
        win_confetti = 1'b0;
        confetti_color = GOLD;
        for (int i = 0; i < 18; i++) begin
            logic [9:0] paper_x, paper_y;
            paper_x = 10'(16 + (i * 71) % 600) + {7'b0, effect_age[4:2]};
            paper_y = 10'((i * 97) % 512) + ({2'b0, effect_age} << (1 + i%2));
            if (x >= paper_x && x < paper_x + 6 && y[8:0] >= paper_y[8:0] &&
                {1'b0, y[8:0]} < {1'b0, paper_y[8:0]} + 5) begin
                win_confetti = 1'b1;
                case (i % 4)
                    0: confetti_color = GOLD;
                    1: confetti_color = TEAL;
                    2: confetti_color = 12'hF7B;
                    default: confetti_color = WHITE;
                endcase
            end
        end
    end

    always_comb begin
        base_rgb = BACK;
        label = '0;
        credit_top = '0;
        if (state == MENU || state == ARMING) begin
            if (y >= 114 && y < 116 && x >= 160 && x < 480) base_rgb = GRID;
            if (y < 92) label = label_at("BATTLESHIP", 162, 52, 2, WHITE);
            else if (visible_row) begin
                base_rgb = (menu_item == menu_row) ? 12'h257 : PANEL;
                if (x < 197 && menu_item == menu_row) base_rgb = TEAL;
                case (menu_row)
                    0: label = label_at("EASY", 219, menu_y + 15, 1, WHITE);
                    1: label = label_at("MEDIUM", 219, menu_y + 15, 1, WHITE);
                    2: label = label_at("YETT MODE", 219, menu_y + 15, 1, WHITE);
                    3: label = label_at("CREDITS", 219, menu_y + 15, 1, WHITE);
                    default: label = label_at("ARM NUKE", 219, menu_y + 15, 1, GOLD);
                endcase
            end else if (nuke_armed && y >= 398 && y < 422)
                label = label_at("NUKE ARMED", 241, 404, 1, GOLD);
            else if (y >= 432)
                label = label_at("UP / DOWN SELECT  CENTER CONFIRM", 195, 438, 0, DIM);
        end else if (state == CREDITS) begin
            if (y < 75) label = label_at("CREDITS", 214, 24, 2, WHITE);
            else if (y >= 417) label = label_at("CENTER / LEFT BACK", 179, 436, 1, TEAL);
            else begin
                if (y < 189) begin
                    credit_top = 75;
                    label = credit_label(y, credit_top, NAME_1, ROLE_1, ROLE_1_LINE_2, ROLE_1_LINE_3);
                end else if (y < 303) begin
                    credit_top = 189;
                    label = credit_label(y, credit_top, NAME_2, ROLE_2, ROLE_2_LINE_2, ROLE_2_LINE_3);
                end else begin
                    credit_top = 303;
                    label = credit_label(y, credit_top, NAME_3, ROLE_3, ROLE_3_LINE_2, ROLE_3_LINE_3);
                end
                if (y < credit_top + 10'd106 && x >= 64 && x < 576)
                    base_rgb = (x < 68) ? TEAL : PANEL;
            end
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
