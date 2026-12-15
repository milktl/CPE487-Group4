# Battleship on the Nexys A7

**CPE 487 Final Project · Stevens Institute of Technology**  
Jonathan Biczak, Alexander Bonifacio, and Kunal Antala · Computer Engineering, Class of 2027

Battleship is a single-player FPGA game built in SystemVerilog for the Nexys A7-100T. Place a fleet on an 8 × 8 grid, aim at the computer's hidden fleet, and take turns firing. The FPGA runs the game, draws both boards over VGA, plays sound effects, and displays hit counts. Easy, Medium, and Yett Mode give the opponent three different strategies.

![Rendered Yett Mode gameplay with a player fleet, an enemy grid, hit markers, and the targeting cursor](docs/images/gameplay.png)

*Gameplay preview rendered for the project poster. The left grid shows the player's ships, the right grid shows their shots, and the strips below track hits.*

## How to play

| Screen | Controls and behavior |
| --- | --- |
| Main menu | Tap Up or Down to move. Tap Center to select Easy, Medium, Yett Mode, or Credits. |
| Ship placement | Move with the directional buttons. Hold Center for about half a second to rotate, then tap Center to place. A red preview marks an overlap or a ship that extends past the grid. Each fleet has four ships of lengths 4, 3, 3, and 2, for 12 occupied cells. |
| Your turn | Aim at the right grid and tap Center to fire. Red marks show hits, white dots show misses, and repeated shots are ignored. The computer goes next unless the shot sinks its last ship. |
| Win or loss | The result screen reveals the opponent's fleet. A win plays the victory sequence and shows confetti. Tap Center after the result audio ends to go back to the menu. CPU RESET returns to the menu immediately. |
| Credits | The screen lists each teammate, their class year, and their roles. Tap Center or Left to return. |

| Difficulty | Opponent strategy |
| --- | --- |
| Easy | Picks from untried cells, starting its search at a pseudorandom location. |
| Medium | Hunts for ships and targets neighboring cells around a hit. Two adjacent hits narrow the search to the ship's axis. After four consecutive misses during the hunt, its next hunt shot targets an unhit ship cell. |
| Yett Mode | Opens with a red portrait and a two-part intro. On each turn, Yett lands one hit on every surviving ship and sinks the entire fleet by his fourth turn. |

<details>
<summary>Hidden Nuke controls</summary>

On the main menu, tap **Left, Right, Left, Right, Left, Right**. Select **ARM NUKE**, wait for the cue, and choose any difficulty. After placing your fleet, hold Center on your turn to launch. The blast plays over the enemy grid, then the game marks all enemy ship cells as hit and enters the normal victory screen. The Nuke is available once per match.

</details>

## System design

```mermaid
flowchart TD
    IO["Nexys A7 buttons, CPU RESET, and 100 MHz clock"] --> GAME["Input synchronizer and game FSM"]
    GAME --> DRAW["VGA timing and board renderer"]
    GAME --> AUDIO["Sample ROM and PWM player"]
    GAME --> SCORE["Hit counter and turn logic"]
    DRAW --> VGA["VGA monitor"]
    AUDIO --> J8["J8 audio jack"]
    SCORE --> STATUS["Seven-segment display and LEDs"]
```

- **State machine.** The main path goes from the menu to ship placement, computer fleet setup, and alternating player and computer turns. Yett's intro runs before placement. The Nuke takes a separate path through the explosion state to the win screen. The result states wait for the audio player before accepting a return to the menu.
- **Board logic.** Each 8 × 8 board uses 64-bit masks for ship occupancy and shots. A placement passes if it fits within the grid and `(candidate_mask & occupied_mask) == 0`. A hit count is the number of set bits in `shots & target_ships`. The fleet is sunk when `(shots & target_ships) == target_ships`.
- **Computer fleet.** A continuously running 16-bit linear feedback shift register supplies a starting cell and orientation. The controller scans for a legal placement and rejects a complete layout identical to the previous match's fleet.
- **Controls and video timing.** The buttons are synchronized to the 100 MHz clock and debounced before the game reads them. A pixel enable every four clock cycles drives the 640 × 480 VGA timing. The renderer uses the current coordinates and game registers to draw the boards, text, sprites, and effects.
- **Audio timing.** The audio module streams unsigned 8-bit mono samples at 16 kHz from a synchronous ROM and drives the board's audio pin with PWM at about 390.6 kHz. A separate 9-bit end marker lets the player start the next part of a cue automatically.

![Red pixel-art portrait from the Yett Mode intro](docs/images/yett.png)

*Sprite preview. The menu and gameplay HUD use the color portrait, and the intro uses the red rendition.*

## Hardware and board I/O

Use a **Nexys A7-100T**, a USB data cable for JTAG programming, and a monitor with a VGA connection. Plug a powered speaker into the board's 3.5 mm **J8** audio jack to hear the game. The directional buttons, center button, LEDs, and seven-segment display are built into the board.

| Direction | Vivado top-level port | Nexys A7 connection and purpose |
| --- | --- | --- |
| Input | `clk_100MHz` | E3, onboard 100 MHz oscillator. The XDC defines a 10 ns clock period. |
| Input | `resetn` | C12, active-low CPU RESET button. |
| Input | `bt_up`, `bt_down`, `bt_left`, `bt_right` | M18, P18, P17, M17. Move through menus and around the grids. |
| Input | `bt_fire` | N17, Center. Selects, places, fires, rotates, or launches based on the current screen. |
| Output | `vga_r[3:0]`, `vga_g[3:0]`, `vga_b[3:0]`, `vga_hs`, `vga_vs` | VGA connector, with 4 bits per color and separate horizontal and vertical sync. |
| Audio output | `AUD_PWM` | A11, PWM to the J8 audio circuit. Declared `inout` so the driver can pull low or release the line. |
| Output | `led[0]`, `led[1]` | H17, K15. Player placement or turn, then computer turn, respectively. |
| Output | `SEG7_anode[7:0]`, `SEG7_seg[6:0]` | Multiplexed seven-segment display. `A` labels player hits and `B` labels computer hits. The counts use hexadecimal, so the maximum 12 appears as `C`. |

The full pin map is in [`rtl/battleship.xdc`](rtl/battleship.xdc). The Center input (`bt_fire`, N17) and PWM audio (`AUD_PWM`, A11) are added ports relative to the Lab 3 VGA top level.

## Build and run in Vivado

These steps assume this README is beside `setup_vivado.tcl`, with `rtl/` and `sim/` in the same folder.

1. **Use matching source revisions.** To get the three-part Yett loss and dedicated Easy/Medium loss cues when starting from the original Vivado package, apply `Battleship_Loss_Audio_Update.zip`. Copy its `rtl/battleship.sv`, `rtl/battleship_pkg.sv`, `rtl/sound_player.sv`, `rtl/battleship_audio.mem`, `sim/battleship_tb.sv`, and `wav_to_mem.py` into the corresponding locations together. Use the latest `rtl/board_draw.sv` for the populated credits. The expanded ROM and updated audio RTL use the same clip numbering and depth.
2. **Open Vivado and source the setup script** in the Tcl Console. Substitute the path to your project folder.

   ```tcl
   source {C:/path/to/battleship_final/setup_vivado.tcl}
   ```

   The script creates or opens `vivado_battleship/battleship_final.xpr` for `xc7a100tcsg324-1`. The design top is `battleship`, and the simulation top is `tb_battleship`.
3. **Run the behavioral simulation.** Under **Run Simulation**, select **Run Behavioral Simulation**, then **Run All**. The expanded testbench checks credits navigation, placement and rotation, randomized computer fleets, all three difficulty modes, the Nuke, and the sound chains for victory and losses. It prints `PASS` after the checks complete or stops at the first failure.
4. **Generate and load the bitstream.** Run **Generate Bitstream**, connect the Nexys by USB, and choose **Open Hardware Manager → Open Target → Auto Connect → Program Device**. Connect VGA and the powered speaker, then press **CPU RESET** to reach the game menu.

For a Vivado project that already exists, check that its Design Sources use the Battleship versions of the `.sv` files and the combined `battleship_audio.mem`, with `battleship.xdc` as the active constraints file. If Vivado copied source files into its project folder, replace those copies or point the project at the current files before rebuilding. The Lab 3 version of `vga_sync.sv` takes a `pixel_clk` port, while the game version uses `clk` and `pix_en`.

## Audio files

Vivado loads the combined [`rtl/battleship_audio.mem`](rtl/battleship_audio.mem). The individual clips below are inputs to the packer. Use the exact stems with either `.wav` or `.mem` extensions.

| Event | Clip stems in playback order |
| --- | --- |
| Grid movement, hit, miss | `beep`, `boom`, `splash`, respectively |
| Yett intro | `YettStart1` → `YettStart2` |
| Easy or Medium loss | `Lose1` → `Lose2` |
| Yett loss | `YettLose1` → `YettLose2` → `YettLose3` |
| Victory | `victory1` → `victory2` → `victory3` → `victory4` |
| Nuke armed | `Nuke` |
| Nuke blast | `Nuke1` → `Nuke2` → `Nuke3` |

Put replacements in `audio_inputs/` beside [`wav_to_mem.py`](wav_to_mem.py). Run `py wav_to_mem.py` on Windows or `python3 wav_to_mem.py` on macOS or Linux. Use uncompressed PCM WAVs and keep each segment around one second. The packer converts WAVs to 16 kHz mono and allows up to 16,383 samples per clip. When both formats exist for a stem, remove the older `.mem` if you want to reconvert its WAV. Add `--demo` to fill missing clips with generated tones. Regenerate the FPGA bitstream after updating the ROM.

## Project files

| Path | Responsibility |
| --- | --- |
| [`rtl/battleship.sv`](rtl/battleship.sv) | Top level, button handling, game FSM, opponent logic, and scoring. |
| [`rtl/battleship_pkg.sv`](rtl/battleship_pkg.sv) | State and clip identifiers, ship placement helpers, and hit counting. |
| [`rtl/board_draw.sv`](rtl/board_draw.sv), [`rtl/yett_sprite.sv`](rtl/yett_sprite.sv) | Menus, board graphics, effects, credits, and Yett portrait. |
| [`rtl/vga_sync.sv`](rtl/vga_sync.sv), [`rtl/leddec16.sv`](rtl/leddec16.sv) | VGA raster timing and seven-segment multiplexing. |
| [`rtl/sound_player.sv`](rtl/sound_player.sv), [`rtl/battleship_audio.mem`](rtl/battleship_audio.mem) | ROM playback, clip sequencing, and PWM output. |
| [`rtl/battleship.xdc`](rtl/battleship.xdc) | Board pins and clock constraint. |
| [`sim/battleship_tb.sv`](sim/battleship_tb.sv) | Self-checking game and audio simulation. |
| [`setup_vivado.tcl`](setup_vivado.tcl), [`wav_to_mem.py`](wav_to_mem.py) | Project setup and audio conversion. |

## Modifications and development

The project builds on the **CPE 487 Lab 3** VGA example and uses the seven-segment decoder and constraint mappings from **CPE 487 Lab 4**. We revised the VGA timing from 800 × 600 to 640 × 480 and replaced the ball demo with two interactive grids, a text renderer, and a turn-based game controller. The team added ship placement, randomized computer fleets, the three opponent modes, the Yett portrait, animations, score and turn indicators, the hidden Nuke, and sound playback through the board's audio jack.

| Milestone | What changed |
| --- | --- |
| Early December · Playable prototype | Got the two boards and turn logic working with fixed ship layouts, then added aimed shots and hit and miss feedback. |
| December 7–8 · Feature integration | Added pregame placement and rotation, randomized fleets, difficulty selection, the secret menu, animations, and the combined audio ROM. |
| December 10 · Loss audio | Expanded the ROM and testbench to support separate Easy/Medium and Yett loss sequences. |
| December 14 · Credits | Added all three teammates and their roles to the game and checked the 640 × 480 layout. |

We used one combined ROM to keep the clip IDs and slot layout in sync between the Python packer and RTL. Audio longer than a single slot was split into segments and chained in hardware. For board setup, the updated XDC uses the top-level names `clk_100MHz` and `AUD_PWM` so Vivado can match the clock and audio ports.

## Team contributions

| Team member | Roles |
| --- | --- |
| Jonathan Biczak | Concept Generator, Audio Engineer, Special Features Engineer |
| Alexander Bonifacio | Software Developer, Debugger, Testing and Playtester |
| Kunal Antala | Graphics Designer, Project Manager, Team Mascot |

![Rendered in-game credits screen with the names and roles of all three teammates](docs/images/credits.png)

*Credits layout preview rendered from the VGA font and the updated text settings.*

## Generative AI use

OpenAI ChatGPT assisted with drafting and revising this README, SystemVerilog and testbench changes, the audio-conversion workflow, and documentation previews.
