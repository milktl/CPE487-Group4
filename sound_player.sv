// Plays short, unsigned 8-bit PCM clips through the Nexys A7 PWM audio output.
// The three .mem files contain one 9-bit hex word per line. Values 000-0FF
// are audio samples; 100 marks the end of a clip.
module sound_player #(
    parameter integer CLK_HZ      = 100_000_000,
    parameter integer SAMPLE_RATE = 16_000,
    parameter integer MAX_SAMPLES = 16_384
) (
    input  logic clk,
    input  logic resetn,
    input  logic play_boom,
    input  logic play_winboom,
    input  logic play_splash,
    inout  wire  AUD_PWM
);

    localparam integer SAMPLE_DIV = CLK_HZ / SAMPLE_RATE;
    localparam logic [8:0] END_MARKER = 9'h100;

    localparam logic [1:0] CLIP_NONE    = 2'd0;
    localparam logic [1:0] CLIP_BOOM    = 2'd1;
    localparam logic [1:0] CLIP_WINBOOM = 2'd2;
    localparam logic [1:0] CLIP_SPLASH  = 2'd3;

    logic [8:0] boom_mem    [0:MAX_SAMPLES-1];
    logic [8:0] winboom_mem [0:MAX_SAMPLES-1];
    logic [8:0] splash_mem  [0:MAX_SAMPLES-1];

    initial begin
        $readmemh("boom.mem",    boom_mem);
        $readmemh("winboom.mem", winboom_mem);
        $readmemh("splash.mem",  splash_mem);
    end

    logic [1:0] clip;
    logic       playing;
    logic [$clog2(MAX_SAMPLES)-1:0] sample_addr;
    logic [$clog2(SAMPLE_DIV)-1:0] sample_divider;
    logic [7:0] sample_value;
    logic [7:0] pwm_counter;

    // 8-bit PWM counter gives a 100 MHz / 256 = 390.625 kHz carrier.
    always_ff @(posedge clk) begin
        if (!resetn) pwm_counter <= 8'd0;
        else         pwm_counter <= pwm_counter + 8'd1;
    end

    // The Nexys A7 audio input is open-drain style: drive low for 0 and
    // release the pin for 1. Its onboard filter reconstructs the audio.
    assign AUD_PWM = (pwm_counter < sample_value) ? 1'bz : 1'b0;

    always_ff @(posedge clk) begin
        if (!resetn) begin
            clip           <= CLIP_NONE;
            playing        <= 1'b0;
            sample_addr    <= '0;
            sample_divider <= '0;
            sample_value   <= 8'd128;  // unsigned PCM midpoint = silence
        end
        else if (play_winboom || play_boom || play_splash) begin
            // A new event restarts playback. Win has priority if events overlap.
            if (play_winboom)      clip <= CLIP_WINBOOM;
            else if (play_boom)    clip <= CLIP_BOOM;
            else                   clip <= CLIP_SPLASH;

            playing        <= 1'b1;
            sample_addr    <= '0;
            sample_divider <= '0;
            sample_value   <= 8'd128;
        end
        else if (playing) begin
            if (sample_divider == SAMPLE_DIV - 1) begin
                sample_divider <= '0;

                case (clip)
                    CLIP_BOOM: begin
                        if (boom_mem[sample_addr] == END_MARKER || sample_addr == MAX_SAMPLES - 1) begin
                            playing <= 1'b0;
                            clip <= CLIP_NONE;
                            sample_value <= 8'd128;
                        end
                        else begin
                            sample_value <= boom_mem[sample_addr][7:0];
                            sample_addr <= sample_addr + 1'b1;
                        end
                    end
                    CLIP_WINBOOM: begin
                        if (winboom_mem[sample_addr] == END_MARKER || sample_addr == MAX_SAMPLES - 1) begin
                            playing <= 1'b0;
                            clip <= CLIP_NONE;
                            sample_value <= 8'd128;
                        end
                        else begin
                            sample_value <= winboom_mem[sample_addr][7:0];
                            sample_addr <= sample_addr + 1'b1;
                        end
                    end
                    CLIP_SPLASH: begin
                        if (splash_mem[sample_addr] == END_MARKER || sample_addr == MAX_SAMPLES - 1) begin
                            playing <= 1'b0;
                            clip <= CLIP_NONE;
                            sample_value <= 8'd128;
                        end
                        else begin
                            sample_value <= splash_mem[sample_addr][7:0];
                            sample_addr <= sample_addr + 1'b1;
                        end
                    end
                    default: begin
                        playing <= 1'b0;
                        clip <= CLIP_NONE;
                        sample_value <= 8'd128;
                    end
                endcase
            end
            else begin
                sample_divider <= sample_divider + 1'b1;
            end
        end
        else begin
            sample_value <= 8'd128;
        end
    end

endmodule
