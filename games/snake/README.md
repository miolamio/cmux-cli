# Snake

A small browser Snake game with a pure JavaScript engine and canvas UI.

## How to run

Quick: from `games/snake/`, run:

```bash
python3 -m http.server 8000
```

Then open http://localhost:8000.

Alternative: use any static file server. `index.html` must be served over HTTP because ES module imports require a server, not `file://`.

## Controls

- Arrow keys or WASD to move
- Space or P to pause/resume
- R to restart
- Buttons in the UI for pause and restart

## How to test

```bash
cd games/snake && npm test
```

## Architecture

- `src/game.js` — pure ES-module engine, no DOM
- `src/ui.js` — DOM/canvas renderer + input
- `test/game.test.js` — Node built-in test runner
