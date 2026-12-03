# CPE487-Group4
Battleship on the Nexys A7

A single-player Battleship game written in SystemVerilog for the CPE 487 final project. You play against the computer on a Nexys A7-100T. The boards are shown on a VGA monitor, you aim and fire with the board's push buttons, and the seven-segment display shows each side's hit count.

## Project Overview

The screen shows two 8 x 8 boards. The **left board is your fleet** (gray ships) with the computer's shots marked on it. The **right board is the enemy's waters**, where your shots are marked and the computer's ships stay hidden until the game is over. A red cell is a hit, a white dot is a miss. Under each board a row of 12 squares fills in red as hits are scored.

Each side has the same fleet size: four ships of length 4, 3, 3 and 2, for 12 ship cells. Your fleet is fixed. The computer's fleet is one of four preset layouts, chosen at random when the game starts. The game ends when all 12 cells of one fleet have been hit.

## Gameplay and Controls

| Control | Action |
| --- | --- |
| Center button (BTNC) | Start the game, fire at the cell under the cursor, or play again after a win/loss |
| Up / Down / Left / Right buttons | Move the aiming cursor (yellow box) on the enemy board |
| CPU RESET button | Reset the game at any time |

The bar along the top of the screen shows the game state (there is no text on screen):

| Bar color | Meaning |
| --- | --- |
| Yellow | Waiting to start, press the center button |
| Green | Your turn |
| Orange | Computer's turn |
| Cyan | You win |
| Red | You lose |

Other outputs: LED0 is on during your turn, LED1 is on during the computer's turn, and the seven-segment display shows `A<your hits> b<computer hits>` in hex (for example `A3b5`).

Firing at a cell you have already shot at is ignored, so you cannot waste a turn. The computer picks a random cell it has not fired at yet, after a short pause (about 0.7 s) so you can see the result of your own shot.

## System Design

```mermaid
flowchart TD
    Buttons["Buttons (synchronize + edge detect)"] --> FSM["battleship.sv: game FSM"]
    Clock["100 MHz clock"] --> Timing["Game clock, pixel clock, LFSR"]
    Timing --> FSM
    FSM --> Boards["Shot registers, cursor, fleet select"]
    Boards --> Draw["board_draw.sv: pixel colors"]
    Sync["vga_sync.sv: 640x480 timing"] --> Draw
    Draw --> VGA["VGA output"]
    Sync --> VGA
    Boards --> Seg["leddec16.sv: 7-seg driver"]
```

### State machine (Moore)

The game is a Moore finite-state machine with six states. Outputs (bar color, LEDs, cursor display) depend only on the present state; the button inputs only decide the next state.

| State | What happens | Next state |
| --- | --- | --- |
| `START` | Waiting for fire. On fire, a random computer fleet is selected from a free-running LFSR. | `PLAYER_TURN` |
| `PLAYER_TURN` | Arrow buttons move the cursor. Fire records the shot (ignored if already shot). | `WIN` if all 12 enemy cells are hit, otherwise `CPU_THINK` |
| `CPU_THINK` | Counts down a short delay. | `CPU_FIRE` |
| `CPU_FIRE` | Uses the LFSR as a target cell. If it was already shot, retries on the next game clock. | `LOSE` if all 12 of your cells are hit, otherwise `PLAYER_TURN` |
| `WIN` / `LOSE` | Shows the result and reveals the enemy fleet. Fire clears the boards. | `START` |

The code follows the same structure used in the Lab 4 `hexcalc`: a clocked process updates the present state and registers, and a combinational process computes the next state and next register values with default assignments at the top.

### Board representation

Each fleet and each set of shots is a 64-bit mask, where bit number = `row*8 + col`. A shot is a hit if the same bit is set in the other side's fleet mask. A side has won when `(shots & ships) == ships`. Hit counts are the number of bits set in `shots & ships`.

### Timing

- The state machine and button sampling run on a game clock of about 95 Hz (100 MHz divided by 2^20), implemented as a clock enable rather than a derived clock. Sampling buttons this slowly also removes switch bounce.
- Button inputs go through a two-stage synchronizer, then a press is detected as a rising edge between two game clock samples.
- The VGA pixel clock (25 MHz) is a one-in-four clock enable on the 100 MHz clock, so no Vivado clock IP is needed.
- A 16-bit LFSR runs on every clock. It is sampled at the moment you press fire to choose the computer's layout, and by the computer to choose its target cell.

## Repository Contents

| Path | Description |
| --- | --- |
| `battleship.sv` | Top-level module: game FSM, fleets, shot registers, button handling, timing, and wiring of all other modules |
| `vga_sync.sv` | 640 x 480 @ 60 Hz VGA timing generator (pixel position, hsync, vsync, visible area) |
| `board_draw.sv` | Combinational pixel color logic: draws the status bar, both boards, ships, hits, misses, cursor, and hit counters |
| `leddec16.sv` | Seven-segment display driver, reused from Lab 4 (includes the leading zero suppression we added in that lab) |
| `battleship.xdc` | Nexys A7 pin constraints for the clock, buttons, VGA, LEDs, and seven-segment display |
| `battleship_tb.sv` | Simulation testbench (module `tb_battleship`). Add to Simulation Sources only |
| `images/simulated_screens.png` | VGA frames captured from simulation: start screen, mid-game, and win |

## Hardware and Board I/O

| Signal or device | Direction | Purpose | Nexys pin / constraint |
| --- | --- | --- | --- |
| `clk_100MHz` | Input | Drives all synchronous logic | E3 (100 MHz) |
| `resetn` | Input | Returns the game to START (active low) | C12 (CPU RESET) |
| `bt_fire` | Input | Start / fire / play again | N17 (BTNC) |
| `bt_up`, `bt_down`, `bt_left`, `bt_right` | Input | Move the aiming cursor | M18, P18, P17, M17 |
| `vga_r[3:0]`, `vga_g[3:0]`, `vga_b[3:0]`, `vga_hs`, `vga_vs` | Output | VGA picture | VGA connector |
| `SEG7_anode[7:0]`, `SEG7_seg[6:0]` | Output | Hit counts shown as `A<you> b<cpu>` | Seven-segment display |
| `led[1:0]` | Output | LED0 = your turn, LED1 = computer's turn | H17, K15 |

Required hardware: Nexys A7-100T board, a VGA monitor and VGA cable, and a USB cable for programming.

## Vivado Setup and Running on the Nexys A7

1. Create a Vivado RTL project for the Nexys A7-100T (part `xc7a100tcsg324-1`).
2. Add `battleship.sv`, `vga_sync.sv`, `board_draw.sv` and `leddec16.sv` as **Design Sources**, and set **`battleship`** as the top module.
3. Add `battleship.xdc` as a constraints file. Port names in the file must match the module ports exactly.
4. (Optional) Add `battleship_tb.sv` under **Simulation Sources** only. If it is added as a design source Vivado may pick it as the top module and synthesis will produce an empty design.
5. Run synthesis, implementation, and generate the bitstream.
6. Connect a VGA monitor, open Hardware Manager, connect to the board, and program the device.
7. Press the center button to start, aim with the arrow buttons, and fire with the center button.

## Implementation and Project Contributions

### Original work and modifications

The game logic, VGA timing, board drawing, and constraints were written by our team for this project, following the SystemVerilog style used in the course labs (`typedef enum` state machines, `always_ff` and `always_comb` blocks, and `pr_state`/`nx_state` next-state logic). `leddec16.sv` is our Lab 4 seven-segment driver reused unchanged, and the seven-segment pin lines in the constraints file come from our Lab 4 `hexcalc.xdc`.

### Not implemented

The computer opponent fires at random untried cells. Neighbor-targeting after a hit and selectable difficulty were considered but are not implemented. Ship placement is also preset rather than chosen by the player.

### Verification

`battleship_tb.sv` plays a complete game in simulation and checks that the cursor stops at the board edges, repeat shots are ignored, the computer answers every shot, a full sweep ends in a win with 12 hits, VGA sync pulses are generated, and firing after the game restarts it. The design has also been programmed onto the Nexys A7 and plays correctly on hardware.

### Team responsibilities and timeline

| Team member | Responsibilities and contributions |
| --- | --- |
| TBD | TBD |
| TBD | TBD |

Add a brief timeline of completed milestones. Difficulty we ran into: the first Vivado build failed because the testbench had been added as a design source and was picked as the top module; moving it to Simulation Sources and setting `battleship` as top fixed it.

## Demonstration and Evidence

![Simulated VGA frames](images/simulated_screens.png)

**Figure 1.** VGA frames captured from simulation: start screen (yellow bar), mid-game (green bar, cursor on the enemy board), and a win (cyan bar, enemy fleet revealed).

**Demonstration video:** TBD
