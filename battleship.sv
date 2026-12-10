module sound_player #(
    parameter integer SAMPLE_DIV = 6250,
    parameter         ROM_FILE   = "battleship_audio.mem"
) (
    input  logic clk,
    input  logic resetn,
    input  battleship_pkg::clip_t request,
    output logic busy,
    inout  wire AUD_PWM
);
    import battleship_pkg::*;

    localparam integer DIV_BITS = (SAMPLE_DIV < 4) ? 2 : $clog2(SAMPLE_DIV);
    localparam integer SAMPLE_INDEX_BITS = 14;
    localparam integer ROM_DEPTH = AUDIO_SLOT_COUNT * (1 << SAMPLE_INDEX_BITS);
    localparam logic [8:0] END_MARKER = 9'h100;
    typedef enum logic [1:0] { IDLE, FETCH, READ_WORD, WAIT_SAMPLE } audio_state_t;

    // The ROM address combines a clip number and a sample index.
    (* rom_style = "block" *) logic [8:0] samples [0:ROM_DEPTH-1];
    logic [8:0] sample_word;
    logic [SAMPLE_INDEX_BITS-1:0] sample_index;
    clip_t clip;
    audio_state_t state;
    logic [DIV_BITS-1:0] divider;
    logic [7:0] pcm, pwm_counter;

    initial $readmemh(ROM_FILE, samples, 0, ROM_DEPTH-1);
    always_ff @(posedge clk) sample_word <= samples[{clip, sample_index}];

    assign busy = state != IDLE;
    assign AUD_PWM = (pwm_counter < pcm) ? 1'bz : 1'b0;

    function automatic clip_t following_clip(input clip_t current);
        case (current)
            YETT_START1: following_clip = YETT_START2;
            YETT_LOSE1:  following_clip = YETT_LOSE2;
            YETT_LOSE2:  following_clip = YETT_LOSE3;
            LOSE1:       following_clip = LOSE2;
            VICTORY1:    following_clip = VICTORY2;
            VICTORY2:    following_clip = VICTORY3;
            VICTORY3:    following_clip = VICTORY4;
            NUKE1:       following_clip = NUKE2;
            NUKE2:       following_clip = NUKE3;
            default:     following_clip = SILENT;
        endcase
    endfunction

    always_ff @(posedge clk) begin
        if (!resetn) begin
            pwm_counter <= 0;
            pcm <= 8'h80;
            clip <= SILENT;
            state <= IDLE;
            sample_index <= 0;
            divider <= 0;
        end else begin
            pwm_counter <= pwm_counter + 1'b1;
            if (request != SILENT && (request != BEEP || !busy || clip <= SPLASH)) begin
                clip <= request;
                sample_index <= 0;
                state <= FETCH;
            end else begin
                case (state)
                    IDLE: pcm <= 8'h80;
                    FETCH: state <= READ_WORD;
                    READ_WORD: begin
                        if (sample_word == END_MARKER || &sample_index) begin
                            clip <= following_clip(clip);
                            sample_index <= 0;
                            if (following_clip(clip) == SILENT) begin
                                pcm <= 8'h80;
                                state <= IDLE;
                            end else state <= FETCH;  // keep the last sample through the ROM read
                        end else begin
                            pcm <= sample_word[7:0];
                            sample_index <= sample_index + 1'b1;
                            divider <= DIV_BITS'(SAMPLE_DIV - 3);
                            state <= WAIT_SAMPLE;
                        end
                    end
                    WAIT_SAMPLE: begin
                        if (divider == 0) state <= FETCH;
                        else divider <= divider - 1'b1;
                    end
                    default: state <= IDLE;
                endcase
            end
        end
    end
endmodule
