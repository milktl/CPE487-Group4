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
