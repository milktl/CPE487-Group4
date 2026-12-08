// The approved 26 by 28 portrait, with the short rows centered as in the preview.
module yett_sprite (
    input  logic [4:0] col, row,
    input  logic       red_only,
    output logic       opaque,
    output logic [11:0] rgb
);
    logic [77:0] row_pixels;
    logic [2:0] selection;
    logic [4:0] offset;

    always_comb begin
        case (row)
            5'd0: row_pixels = 78'o00000000000000000000000000;
            5'd1: row_pixels = 78'o00000000001111110000000000;
            5'd2: row_pixels = 78'o00000001112222211100000000;
            5'd3: row_pixels = 78'o00000111222222221111000000;
            5'd4: row_pixels = 78'o00001112222222221111110000;
            5'd5: row_pixels = 78'o00111222222222111111111100;
            5'd6: row_pixels = 78'o00112222222211111111111100;
            5'd7: row_pixels = 78'o00111222222211111111111100;
            5'd8: row_pixels = 78'o00111222221111111111111100;
            5'd9: row_pixels = 78'o00111111111111111111111100;
            5'd10: row_pixels = 78'o00111111111133331111111100;
            5'd11: row_pixels = 78'o00111133333333333333331100;
            5'd12: row_pixels = 78'o00111344444333344444431100;
            5'd13: row_pixels = 78'o00144433333444433333344100;
            5'd14: row_pixels = 78'o00133433333433433333343100;
            5'd15: row_pixels = 78'o00533433333433433333343500;
            5'd16: row_pixels = 78'o00053343334333343333435000;
            5'd17: row_pixels = 78'o00053334443333334444335000;
            5'd18: row_pixels = 78'o00055333333333333333355000;
            5'd19: row_pixels = 78'o00055533333555533333555000;
            5'd20: row_pixels = 78'o00001553355555555335510000;
            5'd21: row_pixels = 78'o00001555553333335555510000;
            5'd22: row_pixels = 78'o00000155555333355555100000;
            5'd23: row_pixels = 78'o00000015555555555551000000;
            5'd24: row_pixels = 78'o00000001155555555110000000;
            5'd25: row_pixels = 78'o00000000011111111000000000;
            5'd26: row_pixels = 78'o00000000000111100000000000;
            5'd27: row_pixels = 78'o00000000000000000000000000;
            default: row_pixels = '0;
        endcase
    end

    assign offset = 5'd25 - col;
    assign selection = (col < 26) ? row_pixels[offset*3 +: 3] : 3'd0;
    assign opaque = selection != 0;

    always_comb begin
        case (selection)
            1: rgb = red_only ? 12'h500 : 12'h422;  // hair
            2: rgb = red_only ? 12'h900 : 12'h643;  // hair highlight
            3: rgb = red_only ? 12'hF00 : 12'hFB9;  // skin
            4: rgb = red_only ? 12'h300 : 12'h222;  // glasses
            5: rgb = red_only ? 12'hB00 : 12'h853;  // beard
            default: rgb = 12'h000;
        endcase
    end
endmodule
