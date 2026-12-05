module battleship #(
    parameter TICK_BITS   = 20,        // game clock = 100 MHz / 2^TICK_BITS (about 95 Hz)
    parameter THINK_TICKS = 6'd63      // computer "thinking" delay in game clocks (about 0.7 s)
) (
    input  logic        clk_100MHz,    // system clock (100 MHz)
    input  logic        resetn,        // CPU RESET button (active low)

    input  logic        bt_up,         // move cursor up
    input  logic        bt_down,       // move cursor down
    input  logic        bt_left,       // move cursor left
    input  logic        bt_right,      // move cursor right
    input  logic        bt_fire,       // fire / start / play again

    output logic [3:0]  vga_r,         // VGA colour channels
    output logic [3:0]  vga_g,
    output logic [3:0]  vga_b,
    output logic        vga_hs,        // VGA horizontal sync
    output logic        vga_vs,        // VGA vertical sync

    output logic [7:0]  SEG7_anode,    // anodes of eight 7-seg displays
    output logic [6:0]  SEG7_seg,      // common segments of 7-seg displays
    output logic [1:0]  led,           // led[0] = your turn, led[1] = computer's turn
    inout  wire         AUD_PWM        // Nexys A7 mono audio output (J8)
);

    //------------------------------------------------------------------
    // Fleets. Each fleet is a 64-bit mask, bit number = row*8 + col.
    // Ships: one of length 4, two of length 3, one of length 2 (12 cells).
    //------------------------------------------------------------------

    localparam [63:0] PLAYER_FLEET = 64'h300007404040001E;   // your fixed fleet

    localparam [63:0] CPU_FLEET_0  = 64'h0064040400404F40;   // computer layouts, one
    localparam [63:0] CPU_FLEET_1  = 64'h0F40400002E20200;   // of them is picked at
    localparam [63:0] CPU_FLEET_2  = 64'h6004040424202007;   // random when the game
    localparam [63:0] CPU_FLEET_3  = 64'h0000388181010078;   // starts

    //------------------------------------------------------------------
    // Signals
    //------------------------------------------------------------------

    logic [TICK_BITS-1:0] tick_cnt;    // counter to generate timing signals
    logic        tick;                 // game clock enable (state machine runs on this)
    logic [1:0]  pix_cnt;              // divide by 4 for the 25 MHz pixel rate
    logic        pix_en;
    logic [2:0]  led_mpx;              // 7-seg multiplexing clock

    logic [15:0] lfsr = 16'hACE1;      // free-running random number generator

    logic [4:0]  bt_s1, bt_s2;         // two-stage synchronizer for the buttons
    logic [4:0]  bt_prev;              // buttons at the previous game clock
    logic        up_press, down_press, left_press, right_press, fire_press;

    typedef enum logic [2:0] {
        START,                         // waiting for fire to begin
        PLAYER_TURN,                   // you aim and fire
        CPU_THINK,                     // short pause so you can see your shot
        CPU_FIRE,                      // computer picks a cell and fires
        WIN,                           // all computer ships hit
        LOSE                           // all your ships hit
    } state_t;                         // state machine states

    state_t pr_state, nx_state;        // present and next states

    logic [63:0] player_shots, nx_player_shots;   // cells you have fired at
    logic [63:0] cpu_shots,    nx_cpu_shots;      // cells the computer has fired at
    logic [2:0]  cur_row, nx_cur_row;             // aiming cursor
    logic [2:0]  cur_col, nx_cur_col;
    logic [1:0]  layout,  nx_layout;              // which computer fleet is in use
    logic [5:0]  think_cnt, nx_think_cnt;         // computer delay counter

    logic [63:0] player_ships;         // your fleet
    logic [63:0] cpu_ships;            // computer's fleet (selected by layout)
    logic [5:0]  sel_idx;              // cell under the cursor
    logic [3:0]  player_hits, cpu_hits;
    logic        shot_event;
    logic        hit_event, miss_event, win_event;

    logic [11:0] banner_rgb;           // status bar colour
    logic [11:0] rgb_next;             // colour of the pixel being drawn
    logic [9:0]  px, py;               // pixel position
    logic        hs_next, vs_next, video_on;

    integer      i;

    //------------------------------------------------------------------
    // Counter / timing generation
    //------------------------------------------------------------------

    always_ff @(posedge clk_100MHz) begin
        // on rising edge of clock
        tick_cnt <= tick_cnt + 1'b1;           // increment counter
        pix_cnt  <= pix_cnt + 2'd1;
        lfsr     <= {lfsr[14:0], lfsr[15] ^ lfsr[13] ^ lfsr[12] ^ lfsr[10]};
    end

    initial begin
        tick_cnt = '0;
        pix_cnt  = 2'd0;
        bt_s1    = 5'd0;
        bt_s2    = 5'd0;
        bt_prev  = 5'd0;
        vga_hs   = 1'b1;
        vga_vs   = 1'b1;
        {vga_r, vga_g, vga_b} = 12'h000;
    end

    assign tick    = (tick_cnt == '0);         // one clock wide, about 95 times a second
    assign pix_en  = (pix_cnt == 2'd0);        // one clock wide, 25 million times a second
    assign led_mpx = tick_cnt[TICK_BITS-1:TICK_BITS-3];   // 7-seg multiplexing clock

    //------------------------------------------------------------------
    // Button inputs: synchronize, then find the moment a button is pressed.
    // Sampling only once per game clock also removes switch bounce.
    //------------------------------------------------------------------

    always_ff @(posedge clk_100MHz) begin
        bt_s1 <= {bt_fire, bt_right, bt_left, bt_down, bt_up};
        bt_s2 <= bt_s1;
        if (tick) bt_prev <= bt_s2;
    end

    assign up_press    = bt_s2[0] & ~bt_prev[0];
    assign down_press  = bt_s2[1] & ~bt_prev[1];
    assign left_press  = bt_s2[2] & ~bt_prev[2];
    assign right_press = bt_s2[3] & ~bt_prev[3];
    assign fire_press  = bt_s2[4] & ~bt_prev[4];

    //------------------------------------------------------------------
    // Fleets and hit counts
    //------------------------------------------------------------------

    assign player_ships = PLAYER_FLEET;
    assign sel_idx      = {cur_row, cur_col};

    always_comb begin
        case (layout)
            2'd0:    cpu_ships = CPU_FLEET_0;
            2'd1:    cpu_ships = CPU_FLEET_1;
            2'd2:    cpu_ships = CPU_FLEET_2;
            default: cpu_ships = CPU_FLEET_3;
        endcase
    end

    always_comb begin
        player_hits = 4'd0;
        cpu_hits    = 4'd0;
        for (i = 0; i < 64; i = i + 1) begin
            if (player_shots[i] && cpu_ships[i])    player_hits = player_hits + 4'd1;
            if (cpu_shots[i]    && player_ships[i]) cpu_hits    = cpu_hits + 4'd1;
        end
    end

    //------------------------------------------------------------------
    // State machine clock process
    //------------------------------------------------------------------

    always_ff @(posedge clk_100MHz) begin
        if (!resetn) begin
            // reset to known state
            pr_state     <= START;
            player_shots <= 64'd0;
            cpu_shots    <= 64'd0;
            cur_row      <= 3'd0;
            cur_col      <= 3'd0;
            layout       <= 2'd0;
            think_cnt    <= 6'd0;
        end
        else if (tick) begin
            // on each game clock
            pr_state     <= nx_state;          // update present state
            player_shots <= nx_player_shots;   // update your shots
            cpu_shots    <= nx_cpu_shots;      // update computer shots
            cur_row      <= nx_cur_row;        // update cursor
            cur_col      <= nx_cur_col;
            layout       <= nx_layout;         // update computer fleet
            think_cnt    <= nx_think_cnt;      // update computer delay
        end
    end

    //------------------------------------------------------------------
    // State machine combinatorial process
    // determines next state and next values of the game registers
    //------------------------------------------------------------------

    always_comb begin

        nx_player_shots = player_shots;        // default values of everything
        nx_cpu_shots    = cpu_shots;
        nx_cur_row      = cur_row;
        nx_cur_col      = cur_col;
        nx_layout       = layout;
        nx_think_cnt    = think_cnt;
        nx_state        = pr_state;

        case (pr_state)                        // depending on present state...

            START: begin
                // waiting for fire, then pick a random computer fleet
                if (fire_press) begin
                    nx_layout = lfsr[1:0];
                    nx_cur_row = 3'd0;
                    nx_cur_col = 3'd0;
                    nx_state  = PLAYER_TURN;
                end
                else nx_state = START;
            end

            PLAYER_TURN: begin
                // aim with the arrows, fire with the center button
                if (fire_press) begin
                    if (!player_shots[sel_idx]) begin
                        nx_player_shots[sel_idx] = 1'b1;
                        if ((nx_player_shots & cpu_ships) == cpu_ships) nx_state = WIN;
                        else begin
                            nx_think_cnt = THINK_TICKS;
                            nx_state     = CPU_THINK;
                        end
                    end
                    else nx_state = PLAYER_TURN;       // already fired here, try again
                end
                else if (up_press) begin
                    if (cur_row != 3'd0) nx_cur_row = cur_row - 3'd1;
                end
                else if (down_press) begin
                    if (cur_row != 3'd7) nx_cur_row = cur_row + 3'd1;
                end
                else if (left_press) begin
                    if (cur_col != 3'd0) nx_cur_col = cur_col - 3'd1;
                end
                else if (right_press) begin
                    if (cur_col != 3'd7) nx_cur_col = cur_col + 3'd1;
                end
                else nx_state = PLAYER_TURN;
            end

            CPU_THINK: begin
                // short pause before the computer fires
                if (think_cnt == 6'd0) nx_state = CPU_FIRE;
                else begin
                    nx_think_cnt = think_cnt - 6'd1;
                    nx_state     = CPU_THINK;
                end
            end

            CPU_FIRE: begin
                // computer takes the random number as its target cell,
                // if it has already fired there it tries again next game clock
                if (cpu_shots[lfsr[5:0]]) nx_state = CPU_FIRE;
                else begin
                    nx_cpu_shots[lfsr[5:0]] = 1'b1;
                    if ((nx_cpu_shots & player_ships) == player_ships) nx_state = LOSE;
                    else nx_state = PLAYER_TURN;
                end
            end

            WIN: begin
                // fire to play again
                if (fire_press) begin
                    nx_player_shots = 64'd0;
                    nx_cpu_shots    = 64'd0;
                    nx_state        = START;
                end
                else nx_state = WIN;
            end

            LOSE: begin
                // fire to play again
                if (fire_press) begin
                    nx_player_shots = 64'd0;
                    nx_cpu_shots    = 64'd0;
                    nx_state        = START;
                end
                else nx_state = LOSE;
            end

            default: begin
                nx_state = START;
            end

        endcase
    end

    //------------------------------------------------------------------
    // Sound effects
    // fire_press can stay high until the next game tick. Gate it with tick
    // so each accepted player shot creates exactly one short event pulse.
    //------------------------------------------------------------------

    assign shot_event = tick && (pr_state == PLAYER_TURN) && fire_press &&
                        !player_shots[sel_idx];
    assign win_event  = shot_event && (nx_state == WIN);
    assign hit_event  = shot_event && cpu_ships[sel_idx] && !win_event;
    assign miss_event = shot_event && !cpu_ships[sel_idx];

    sound_player audio1 (
        .clk          (clk_100MHz),
        .resetn       (resetn),
        .play_boom    (hit_event),
        .play_winboom (win_event),
        .play_splash  (miss_event),
        .AUD_PWM      (AUD_PWM)
    );

    //------------------------------------------------------------------
    // Status bar colour and LEDs
    //------------------------------------------------------------------

    always_comb begin
        case (pr_state)
            START:       banner_rgb = 12'hFF0;     // yellow  : press fire to begin
            PLAYER_TURN: banner_rgb = 12'h0C0;     // green   : your turn
            CPU_THINK:   banner_rgb = 12'hF80;     // orange  : computer's turn
            CPU_FIRE:    banner_rgb = 12'hF80;
            WIN:         banner_rgb = 12'h0FF;     // cyan    : you win
            LOSE:        banner_rgb = 12'hF00;     // red     : you lose
            default:     banner_rgb = 12'h000;
        endcase
    end

    assign led[0] = (pr_state == PLAYER_TURN);
    assign led[1] = (pr_state == CPU_THINK) || (pr_state == CPU_FIRE);

    //------------------------------------------------------------------
    // VGA timing and picture
    //------------------------------------------------------------------

    vga_sync vs1 (
        .clk      (clk_100MHz),
        .pix_en   (pix_en),
        .x        (px),
        .y        (py),
        .hsync    (hs_next),
        .vsync    (vs_next),
        .video_on (video_on)
    );

    board_draw bd1 (
        .x            (px),
        .y            (py),
        .player_ships (player_ships),
        .cpu_ships    (cpu_ships),
        .player_shots (player_shots),
        .cpu_shots    (cpu_shots),
        .cur_row      (cur_row),
        .cur_col      (cur_col),
        .show_cursor  (pr_state == PLAYER_TURN),
        .reveal       ((pr_state == WIN) || (pr_state == LOSE)),
        .player_hits  (player_hits),
        .cpu_hits     (cpu_hits),
        .banner_rgb   (banner_rgb),
        .rgb          (rgb_next)
    );

    // register the VGA outputs so colour and sync change together
    always_ff @(posedge clk_100MHz) begin
        if (pix_en) begin
            vga_hs <= hs_next;
            vga_vs <= vs_next;
            if (video_on) {vga_r, vga_g, vga_b} <= rgb_next;
            else          {vga_r, vga_g, vga_b} <= 12'h000;
        end
    end

    //------------------------------------------------------------------
    // 7-segment display driver (leddec16 from Lab 4)
    // shows  A <your hits>  b <computer hits>  in hex, e.g. A3b5
    //------------------------------------------------------------------

    leddec16 led1 (
        .dig   (led_mpx),
        .data  ({4'hA, player_hits, 4'hB, cpu_hits}),
        .anode (SEG7_anode),
        .seg   (SEG7_seg)
    );

endmodule
