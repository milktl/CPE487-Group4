# CPE487-Group4
Battleship on the Nexys A7

> **Project status:** In development. Grid dimensions, display, controls, computer difficulty settings, and board I/O are still being decided. Update this README as those decisions and the implementation are finalized.

## Project Overview

This project is a Battleship game written in SystemVerilog for the CPE 487 final project. The player will compete against a computer opponent. The game is intended to track the ships and guesses for both sides, show the current game state, and declare a winner when the rules for victory are met.

The final grid size, ship lineup, display method, and player input method have not yet been selected. The design and instructions below are therefore a planning outline, not a claim that the game is already implemented or verified on hardware.

## Expected Gameplay

1. The game initializes the player and computer boards and places the ships according to the placement rules selected by the team.
2. The player selects a grid position to attack. The game reports a hit or miss and prevents an already-guessed position from being counted again.
3. The computer selects a position on the player's board and reports its result.
4. After a computer hit, the opponent is intended to target neighboring unguessed positions to locate the rest of that ship. The exact targeting and ship-sinking rules will be finalized with the implementation.
5. A selectable computer difficulty is planned to control how many guesses the computer typically needs before its first successful hit. The specific settings and logic remain to be documented after they are defined and tested.
6. The game ends when a player's fleet is sunk, and displays the outcome.

## Planned System Design

The design is expected to separate the game rules from the display and physical controls. The diagram below is a conceptual starting point; revise module names and connections to match the final SystemVerilog design.

```mermaid
flowchart TD
    Controls["Player controls — TBD"] --> Input["Input handling"]
    Input --> Game["Game control and turn state"]
    Game <--> Boards["Player and computer board state"]
    Game <--> CPU["Computer opponent and difficulty"]
    Game --> Display["Game display — TBD"]
    Display --> Output["Nexys A7 output — TBD"]
    Clock["Clock and reset"] --> Game
```

### Planned logic

- **Board state:** Store ship locations and the result of each attack for both boards. Grid dimensions and storage representation are TBD.
- **Turn control:** Track whose turn it is, accept valid attacks, update the board state, and detect the end of the game.
- **Firing control (Moore FSM):** Use a Moore finite-state machine to control the player's firing action. The fire command is asserted based on the FSM's current state, rather than directly from a raw button press. A dedicated firing state can produce a controlled one-cycle fire event; the exact states, transitions, and input behavior will be documented once the controls are finalized.
- **Computer opponent:** Select untried attack locations. Difficulty is planned to tune the number of attempts before a hit; after a hit, the opponent is intended to search neighboring cells for the rest of the ship.
- **Display and input:** The hardware used to show the boards and collect player actions has not yet been selected. Document the final display, control scheme, and any required attachments here.

## Hardware and Board I/O

The target board and I/O mapping must be confirmed by the team before implementation. Fill this table from the final top-level SystemVerilog ports and the project's `.xdc` constraints file.

| Signal or device | Direction | Purpose | Nexys pin / constraint |
| --- | --- | --- | --- |
| Clock | Input | Drives synchronous game logic | TBD |
| Reset | Input | Returns the game to its initial state | TBD |
| Player controls | Input | Selects an attack and/or game options | TBD |
| Difficulty selection | Input | Selects a computer difficulty, if implemented as a physical control | TBD |
| Game display | Output | Shows boards, guesses, hits, misses, and game status | TBD |
| Status indicators | Output | Optional hit/miss, turn, or win/loss indicators | TBD |

The final design should identify which Nexys A7 switches, buttons, LEDs, seven-segment displays, VGA signals, or other attachments are actually used. Do not leave unused or speculative signals in the final I/O description.

## Repository Contents

Update this list as files are added to the repository.

| Path | Description |
| --- | --- |
| `README.md` | Project description, design notes, setup, and implementation summary |
| `*.sv` | SystemVerilog source files — filenames and module responsibilities TBD |
| `*.xdc` | Nexys A7 pin constraints — filename and mappings TBD |
| `images/` or `media/` | Project screenshots, diagrams, and/or demonstration video — location TBD |

## Vivado Setup and Running on the Nexys A7

Replace this outline with the exact steps used by the team, including the Vivado version, selected board/part, top-level module, and any required attachments.

1. Create or open the Vivado RTL project for the confirmed Nexys A7 board or FPGA part.
2. Add the project's SystemVerilog source files and set the correct top-level module.
3. Add the project's `.xdc` constraints file and confirm that its pin assignments match the selected board I/O.
4. Run synthesis and implementation. Resolve any reported errors and review warnings relevant to the design.
5. Generate the bitstream.
6. Connect the required hardware, open Hardware Manager, connect to the FPGA, and program the device.
7. Start a new game and verify the player controls, board display, hit/miss behavior, computer turns, difficulty behavior, and win/loss condition.

**Required hardware and attachments:** TBD. List the board, display or monitor, cables, adapters, speakers, Pmods, or other devices actually required.

## Implementation and Project Contributions

Complete this section with the work the team actually performed. Explain the project architecture, important state transitions or Boolean logic, how the game state is represented, and how the player and computer actions are processed. A finite-state diagram or module-level diagram can be added here once it reflects the implemented design.

### Original work and modifications

Describe whether the project was created from scratch or adapted from existing code. If any lab, tutorial, repository, or other starter code was used, identify it and credit its creator. Explain the team's own additions and modifications, such as the game logic, board representation, computer targeting behavior, difficulty control, display, or input handling. If created from scratch, summarize the design process here.

### Team responsibilities and timeline

| Team member | Responsibilities and contributions |
| --- | --- |
| TBD | TBD |
| TBD | TBD |

Add a brief timeline of completed milestones. Include difficulties encountered and how the team addressed them.

## Demonstration and Evidence

Add project-specific screenshots, diagrams, or video links with captions as the design becomes functional. The final README should show the actual game running and provide context for the implemented features.

<!-- Example format; replace with real project evidence:
![Caption describing the implemented game state](images/example.png)
**Figure 1.** Describe what the image demonstrates.
-->

**Demonstration video:** TBD
