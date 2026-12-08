module board_draw #(
    // Uppercase names and roles, up to 28 characters apiece. Blank for now.
    parameter logic [255:0] NAME_1 = "", ROLE_1 = "",
    parameter logic [255:0] NAME_2 = "", ROLE_2 = "",
    parameter logic [255:0] NAME_3 = "", ROLE_3 = ""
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
