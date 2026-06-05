# 2048

A vanilla HTML/CSS/JS implementation of the 2048 sliding-tile puzzle game. No build step, no dependencies — just open the file in a browser.

## How to Play

**Controls:**
- Arrow keys — move all tiles in that direction
- WASD — alternative: W=up, A=left, S=down, D=right
- Touch devices — swipe on the board

**Rules:**
- Equal tiles that collide merge into a single tile of double value
- Score = sum of all merged values this turn
- Best score persists in localStorage under key `2048-best`
- Win by reaching 2048 — click "Keep going" to continue
- Game over when no legal moves remain

## Running Locally

```bash
cd games/2048
python3 -m http.server 8000
```

Then open http://localhost:8000

> ES module imports require an HTTP origin — file:// won't work.

## Running Tests

```bash
cd games/2048
npm test     # equivalent to `node --test`
```

Node 20+ recommended (built-in test runner).

## Architecture

**`src/game.js`** — Pure ES module with the game engine. No DOM, no timers, no I/O.
- `SIZE` — board dimension (4)
- `createGame(opts)` — create new game state
- `move(state, dir)` — apply move in direction, mutate state
- `canMove(state, dir)` — check if move would change board
- `isGameOver(state)` — true when no moves remain
- `hasWon(state)` — true when any tile >= 2048
- `spawnTile(state)` — place new tile on random empty cell
- `reset(state)` — reset to fresh start
- Deterministic RNG via `opts.rng` for tests

**`src/ui.js`** — DOM rendering, keyboard + touch input, score and overlay handling. Imports from `./game.js`.

**`index.html` + `styles.css`** — Markup and responsive styling.

**`test/game.test.js`** — node:test suite covering all engine functions.

## Debug Helpers

Open the browser console. The engine is re-importable:

```js
import('/src/game.js').then(m => {
  const g = m.createGame();
  m.move(g, 'left');
  console.log(g.board);
});
```

Or add `window.game = game` in ui.js for quick experiments.

## Accessibility

- Arrow keys and WASD input
- Focusable board with visible focus ring
- aria-label on buttons
- aria-live region announces score and game state changes