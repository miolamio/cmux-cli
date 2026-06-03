# Fifteen Puzzle

A classic 15-puzzle game where you slide tiles into an empty space to order them from 1 to 15.

## How to play

The goal is to arrange the tiles in ascending order from 1 to 15, starting from the top-left and ending with the empty space at the bottom-right. You can only move tiles that are adjacent to the empty space.

## Controls

- **Mouse/Touch**: Click or tap a tile adjacent to the empty space to move it.
- **Keyboard**: Use the arrow keys to move tiles into the empty space.
  - **Arrow Up**: Moves the tile below the empty space up.
  - **Arrow Down**: Moves the tile above the empty space down.
  - **Arrow Left**: Moves the tile to the right of the empty space left.
  - **Arrow Right**: Moves the tile to the left of the empty space right.

## How to run

From the `games/fifteen-puzzle/` directory, run:

```bash
python3 -m http.server 8000
```

Then open http://localhost:8000 in your browser.

## How to test

```bash
cd games/fifteen-puzzle && npm test
```

## Project layout

- `src/game.js`: Pure JavaScript game engine (logic and state).
- `src/ui.js`: DOM-based UI and event handling.
- `test/game.test.js`: Unit tests using Node.js built-in test runner.
- `index.html`: Main entry point and game layout.
- `styles.css`: Game styling and responsive grid.

## Implementation notes

The game ensures that every shuffled board is solvable by checking the inversion parity. For a 4×4 board with the empty cell in the bottom-right at the goal, a position is solvable if `(inversions + rowOfEmptyFromTop_1indexed)` is even — equivalently, `(inversions + rowOfEmptyFromBottom_1indexed)` is odd. Fisher–Yates shuffles that fall on the wrong parity are repaired by swapping two non-zero tiles, which flips the inversion parity by one and lands the board in the reachable half of permutations.
