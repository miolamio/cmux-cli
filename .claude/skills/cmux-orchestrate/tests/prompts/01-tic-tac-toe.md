# Test prompt 01 — Tic-Tac-Toe (HvH + HvAI)

## Invocation

```text
/cmux-orchestrate Build a small two-player Tic-Tac-Toe game at games/tic-tac-toe/ with two modes selectable on the start screen: "Two players" (same keyboard / same mouse) and "vs Computer". Mirror the layout of games/snake/: a pure ES-module engine in src/game.js with no DOM coupling, a DOM/canvas UI in src/ui.js, a node --test suite in test/, package.json with "type":"module" and "test":"node --test", and a single index.html served over http://. The AI must play perfectly: it never loses to an optimal opponent and always takes a winning move when one exists. Add tests for win detection in all 8 lines, draw detection on a full board, and a property test that the AI never loses across 200 random games where the AI moves second. Run node --test and confirm green. Commit nothing; the orchestrator only stages files. Produce a final-report.md with the file list and the AI strategy in 2–3 lines.
```

## Suggested decomposition

1. **explorer** (gemini, read-only) — open `games/snake/` and write a 60-line note covering: module layout, naming, how tests are wired, how the UI loop hands events to the engine.
2. **engine implementer** (claude) — `src/game.js`. Pure functions: `createGame()`, `move(state, cell)`, `winner(state)`, `legalMoves(state)`, `isDraw(state)`. No DOM, no globals.
3. **AI implementer** (codex) — `src/ai.js`. Minimax with memoization keyed on the canonical board string. Returns the cell index for the current player. No tie-breaking via randomness when a forced win exists; randomise only among equally-optimal moves.
4. **UI implementer** (claude) — `src/ui.js` + `index.html` + `styles.css`. 3×3 grid, click to play, "Two players" / "vs Computer" radio on the start screen, "Restart" button, status line ("X to move", "O wins", "Draw").
5. **tests** (shell verifier) — `test/game.test.js` covers winners + draw; `test/ai.test.js` runs the 200-game property test and verifies AI never loses.
6. **reviewer** (gemini, read-only) — final diff sanity: no `var`, no globals, no inline event handlers in HTML, no `console.log` left over.

## Acceptance criteria

- `cd games/tic-tac-toe && node --test` is green.
- Mode toggle on the start screen actually switches between HvH and HvAI; no console toggling.
- AI never loses across the 200-game property test.
- Engine module has zero DOM references (`grep -E 'document|window' src/game.js` is empty).
- `final-report.md` exists in the run dir.
