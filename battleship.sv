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
    output logic [1:0]  led            // led[0] = your turn, led[1] = computer's turn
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
