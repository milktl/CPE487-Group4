module board_draw (
    input  logic [9:0]  x,             // pixel column being drawn
    input  logic [9:0]  y,             // pixel row being drawn

    input  logic [63:0] player_ships,  // your fleet            (bit = row*8 + col)
    input  logic [63:0] cpu_ships,     // computer's fleet
    input  logic [63:0] player_shots,  // cells you have fired at
    input  logic [63:0] cpu_shots,     // cells the computer has fired at

    input  logic [2:0]  cur_row,       // your aiming cursor
    input  logic [2:0]  cur_col,
    input  logic        show_cursor,   // draw the cursor (your turn only)
    input  logic        reveal,        // show the computer's fleet (game over)

    input  logic [3:0]  player_hits,   // hits you have scored
    input  logic [3:0]  cpu_hits,      // hits the computer has scored
    input  logic [11:0] banner_rgb,    // colour of the status bar at the top

    output logic [11:0] rgb            // {red[3:0], green[3:0], blue[3:0]}
);

    //------------------------------------------------------------------
    // Screen layout (640 x 480)
    //   status bar : y   0 to  47
    //   boards     : y  96 to 351, 8 x 8 cells of 32 x 32 pixels
    //   left board : x  32 to 287   (YOUR fleet, computer shots shown)
    //   right board: x 352 to 607   (ENEMY waters, your shots shown)
    //   hit pips   : y 368 to 379, one 12 x 12 square per hit (max 12)
    //------------------------------------------------------------------

    localparam [11:0] BLACK  = 12'h000;
    localparam [11:0] WATER  = 12'h036;
    localparam [11:0] LINE   = 12'h08B;
    localparam [11:0] SHIP   = 12'h999;
    localparam [11:0] HIT    = 12'hF20;
    localparam [11:0] MISS   = 12'hFFF;
    localparam [11:0] CURSOR = 12'hFF0;
    localparam [11:0] PIP_ON = 12'hF20;
    localparam [11:0] PIP_OFF= 12'h333;

    logic [4:0] cx;                    // which 32-pixel column the pixel is in
    logic [4:0] cy;                    // which 32-pixel row the pixel is in
    logic [4:0] ox, oy;                // pixel offset inside its cell

    logic       in_left, in_right;     // pixel is inside a board
    logic       in_rows;
    logic [2:0] col, row;              // cell coordinates inside a board
    logic [5:0] idx;                   // cell number = row*8 + col

    logic       is_ship, is_shot;      // properties of the cell being drawn
    logic       on_line, on_dot, on_border;

    logic [5:0] pip_x;                 // pip number from the x position
    logic       in_pip_row;
    logic       pip_left, pip_right;

    assign cx = x[9:5];
    assign cy = y[9:5];
    assign ox = x[4:0];
    assign oy = y[4:0];

    assign in_rows  = (cy >= 5'd3) && (cy <= 5'd10);          // y 96 to 351
    assign in_left  = in_rows && (cx >= 5'd1)  && (cx <= 5'd8);     // x  32 to 287
    assign in_right = in_rows && (cx >= 5'd11) && (cx <= 5'd18);    // x 352 to 607

    assign row = cy[2:0] - 3'd3;                               // 3 to 10 -> 0 to 7
    assign col = in_right ? (cx[2:0] - 3'd3)                   // 11 to 18 -> 0 to 7
                          : (cx[2:0] - 3'd1);                  //  1 to  8 -> 0 to 7
    assign idx = {row, col};

    assign on_line   = (ox == 5'd0) || (oy == 5'd0);
    assign on_dot    = (ox >= 5'd10) && (ox <= 5'd21) && (oy >= 5'd10) && (oy <= 5'd21);
    assign on_border = (ox < 5'd3) || (ox > 5'd28) || (oy < 5'd3) || (oy > 5'd28);

    //------------------------------------------------------------------
    // Hit counters (pips) under each board
    //------------------------------------------------------------------

    assign in_pip_row = (y >= 10'd368) && (y <= 10'd379);
    assign pip_left   = in_pip_row && (x[9:4] >= 6'd2)  && (x[9:4] <= 6'd13) && (x[3:0] < 4'd12);
    assign pip_right  = in_pip_row && (x[9:4] >= 6'd22) && (x[9:4] <= 6'd33) && (x[3:0] < 4'd12);
    assign pip_x      = pip_left ? (x[9:4] - 6'd2) : (x[9:4] - 6'd22);

    //------------------------------------------------------------------
    // Pick the colour of this pixel
    //------------------------------------------------------------------

    always_comb begin
        rgb      = BLACK;
        is_ship  = 1'b0;
        is_shot  = 1'b0;

        if (y < 10'd48) begin
            rgb = banner_rgb;                                  // status bar
        end
        else if (in_left) begin
            // ---------------- your board ----------------
            is_ship = player_ships[idx];
            is_shot = cpu_shots[idx];

            if (on_line)                       rgb = LINE;
            else if (is_shot && is_ship)       rgb = HIT;      // computer hit your ship
            else if (is_shot && on_dot)        rgb = MISS;     // computer missed
            else if (is_ship)                  rgb = SHIP;
            else                               rgb = WATER;
        end
        else if (in_right) begin
            // ---------------- enemy board ----------------
            is_ship = cpu_ships[idx];
            is_shot = player_shots[idx];

            if (show_cursor && (idx == {cur_row, cur_col}) && on_border)
                                               rgb = CURSOR;   // aiming box
            else if (on_line)                  rgb = LINE;
            else if (is_shot && is_ship)       rgb = HIT;      // you hit a ship
            else if (is_shot && on_dot)        rgb = MISS;     // you missed
            else if (reveal && is_ship)        rgb = SHIP;     // show fleet at game over
            else                               rgb = WATER;
        end
        else if (pip_left) begin
            if (cpu_hits > pip_x[3:0])         rgb = PIP_ON;
            else                               rgb = PIP_OFF;
        end
        else if (pip_right) begin
            if (player_hits > pip_x[3:0])      rgb = PIP_ON;
            else                               rgb = PIP_OFF;
        end
    end

endmodule
