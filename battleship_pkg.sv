package battleship_pkg;
    typedef enum logic [3:0] {
        MENU, ARMING, CREDITS, YETT_INTRO, PLACE_SHIPS, CPU_SETUP,
        PLAYER_TURN, CPU_THINK, CPU_FIRE, YETT_FIRE, EXPLOSION, WIN, LOSE
    } state_t;

    typedef enum logic [1:0] { EASY, MEDIUM, YETT } difficulty_t;

    // Keep the clip values in the same order as wav_to_mem.py.
    typedef enum logic [4:0] {
        SILENT, BEEP, BOOM, SPLASH, YETT_START1, YETT_START2,
        YETT_LOSE1, YETT_LOSE2, VICTORY1, VICTORY2, VICTORY3, VICTORY4,
        NUKE_ARM, NUKE1, NUKE2, NUKE3, YETT_LOSE3, LOSE1, LOSE2
    } clip_t;

    localparam integer AUDIO_SLOT_COUNT = int'(LOSE2) + 1;

    function automatic logic [2:0] ship_length(input logic [1:0] ship);
        case (ship)
            0: ship_length = 4;
            3: ship_length = 2;
            default: ship_length = 3;
        endcase
    endfunction

    // A partly off-grid ship still returns the visible part for the red preview.
    function automatic logic [63:0] ship_mask(
        input logic [5:0] anchor, input logic vertical, input logic [2:0] length
    );
        logic [63:0] mask;
        logic [3:0] row, col;
        begin
            mask = '0;
            for (int i = 0; i < 4; i++) begin
                row = {1'b0, anchor[5:3]} + (vertical ? 4'(i) : 4'd0);
                col = {1'b0, anchor[2:0]} + (vertical ? 4'd0 : 4'(i));
                if (i < length && !row[3] && !col[3])
                    mask[{row[2:0], col[2:0]}] = 1'b1;
            end
            return mask;
        end
    endfunction

    function automatic logic fits(
        input logic [5:0] anchor, input logic vertical, input logic [2:0] length
    );
        logic [2:0] start;
        begin
            start = vertical ? anchor[5:3] : anchor[2:0];
            return ({1'b0, start} + {1'b0, length} <= 4'd8);
        end
    endfunction

    function automatic logic [3:0] hit_count(input logic [63:0] mask);
        logic [1:0] pairs [0:31];
        logic [2:0] fours [0:15];
        logic [3:0] eights [0:7];
        logic [3:0] sixteens [0:3];
        logic [3:0] halves [0:1];
        begin
            for (int i = 0; i < 32; i++)
                pairs[i] = {1'b0, mask[2*i]} + {1'b0, mask[2*i+1]};
            for (int i = 0; i < 16; i++)
                fours[i] = {1'b0, pairs[2*i]} + {1'b0, pairs[2*i+1]};
            for (int i = 0; i < 8; i++)
                eights[i] = {1'b0, fours[2*i]} + {1'b0, fours[2*i+1]};
            for (int i = 0; i < 4; i++)
                sixteens[i] = eights[2*i] + eights[2*i+1];
            for (int i = 0; i < 2; i++)
                halves[i] = sixteens[2*i] + sixteens[2*i+1];
            // A game has at most twelve occupied cells per board.
            return halves[0] + halves[1];
        end
    endfunction
endpackage
