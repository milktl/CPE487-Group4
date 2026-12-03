module vga_sync (
    input  logic        clk,           // system clock (100 MHz)
    input  logic        pix_en,        // one-clock-wide enable at 25 MHz (pixel rate)

    output logic [9:0]  x,             // current pixel column (0 to 799)
    output logic [9:0]  y,             // current pixel row    (0 to 524)
    output logic        hsync,         // horizontal sync (active low)
    output logic        vsync,         // vertical sync   (active low)
    output logic        video_on       // high inside the 640 x 480 visible area
);

    //------------------------------------------------------------------
    // 640 x 480 @ 60 Hz timing (25 MHz pixel rate)
    //   horizontal: 640 visible + 16 front porch + 96 sync + 48 back porch = 800
    //   vertical  : 480 visible + 10 front porch +  2 sync + 33 back porch = 525
    //------------------------------------------------------------------

    localparam H_VISIBLE = 640;
    localparam H_FRONT   = 16;
    localparam H_SYNC    = 96;
    localparam H_TOTAL   = 800;

    localparam V_VISIBLE = 480;
    localparam V_FRONT   = 10;
    localparam V_SYNC    = 2;
    localparam V_TOTAL   = 525;

    logic [9:0] nx_x, nx_y;

    //------------------------------------------------------------------
    // Next value of the pixel counters
    //------------------------------------------------------------------

    always_comb begin
        nx_x = x;
        nx_y = y;

        if (x == H_TOTAL - 1) begin
            nx_x = 10'd0;                  // end of line, back to column 0
            if (y == V_TOTAL - 1) nx_y = 10'd0;   // end of frame
            else                  nx_y = y + 10'd1;
        end
        else nx_x = x + 10'd1;
    end

    //------------------------------------------------------------------
    // Counters only move on the 25 MHz pixel enable
    //------------------------------------------------------------------

    always_ff @(posedge clk) begin
        if (pix_en) begin
            x <= nx_x;
            y <= nx_y;
        end
    end

    initial begin
        x = 10'd0;
        y = 10'd0;
    end

    //------------------------------------------------------------------
    // Sync pulses and visible-area flag
    //------------------------------------------------------------------

    assign hsync    = ~((x >= H_VISIBLE + H_FRONT) && (x < H_VISIBLE + H_FRONT + H_SYNC));
    assign vsync    = ~((y >= V_VISIBLE + V_FRONT) && (y < V_VISIBLE + V_FRONT + V_SYNC));
    assign video_on = (x < H_VISIBLE) && (y < V_VISIBLE);

endmodule
