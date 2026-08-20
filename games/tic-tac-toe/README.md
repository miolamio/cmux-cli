# Tic-Tac-Toe

A small browser Tic-Tac-Toe game with a pure JavaScript engine and a DOM UI. Two modes: two players on one device, or against a perfect computer opponent.

## How to run

Quick: from `games/tic-tac-toe/`, run:

```bash
python3 -m http.server 8000
```

Then open http://localhost:8000.

Alternative: use any static file server. `index.html` must be served over HTTP because ES module imports require a server, not `file://`.

## Controls

- Pick **Two players** or **vs Computer** on the start screen, then press Start
- Click (or Tab + Enter) a cell to place your mark
- In **vs Computer** you play X and move first; the computer plays O
- **Restart** starts a new game in the same mode, **Menu** returns to mode selection

## How to test

```bash
cd games/tic-tac-toe && npm test
```

## The computer opponent

`bestMove()` runs negamax over the whole game tree, memoised by position. Scores are distance-aware — a win is worth more the sooner it arrives, a loss less the later it arrives — so the computer always takes an immediate win when one exists and drags out a lost position. It plays perfectly and cannot be beaten; the best you can do is draw.

## Architecture

- `src/game.js` — pure ES-module engine, no DOM. Immutable: `move()` returns a new state
- `src/ai.js` — perfect-play opponent (`bestMove`, `evaluate`)
- `src/ui.js` — DOM renderer + input
- `test/game.test.js`, `test/ai.test.js` — Node built-in test runner
