# Test prompt 02 — Connect Four (HvH + HvAI)

## Invocation

```text
/cmux-orchestrate Build Connect Four at games/connect-four/ with two modes: "Two players" on the same keyboard and "vs Computer". Use a 7-column × 6-row board. Pieces fall by gravity into the lowest empty cell of the chosen column. Layout mirrors games/snake/: ES-module engine in src/game.js, AI in src/ai.js, DOM/canvas UI in src/ui.js, node --test suite, single index.html. The AI must use alpha-beta search with a depth cap (default 5) and a position-heatmap evaluator that rewards central columns. Add tests for column-full rejection, vertical/horizontal/diagonal win detection (both diagonals), and a regression test that the AI picks the immediate winning move when one exists at depth 1. Run node --test and confirm green. Produce final-report.md with file list, AI depth/eval description, and any known limitations.
```

## Suggested decomposition

1. **explorer** (gemini, read-only) — confirm the `games/snake/` shape; record any conventions worth copying (event loop, animation frame, restart wiring).
2. **engine implementer** (claude) — `src/game.js`. `createGame()` returns `{ board, currentPlayer, status }`. `drop(state, col)` returns the next state or throws on full column. `winner(state)` walks 4-in-a-row in all directions. `legalColumns(state)` returns indices of non-full columns.
3. **AI implementer** (codex) — `src/ai.js`. `chooseColumn(state, depth = 5)`. Alpha-beta over `legalColumns`. Evaluator: +/-∞ on terminal, otherwise sum over all 4-windows of (own-count² − opp-count²) with a bonus for centre column.
4. **UI implementer** (claude) — `src/ui.js` + `index.html`. Canvas grid, hover preview in the column under the cursor, click to drop. Start screen with the two modes + AI-depth slider (3–7). Status line and Restart button.
5. **tests** (shell verifier) — `test/game.test.js` (legal moves, gravity, 4 win directions, draw on full board), `test/ai.test.js` (immediate-win pick at depth 1, immediate-block pick at depth 2).
6. **reviewer** (gemini, read-only) — verify no global mutable state, no DOM access from engine/AI modules, no hardcoded width/height duplicated between engine and UI.

## Acceptance criteria

- `cd games/connect-four && node --test` is green.
- AI takes a winning move when one exists at depth 1; blocks an opponent's threat at depth 2.
- UI shows a hover preview before drop.
- Engine module has zero DOM references.
- AI depth slider in the UI actually changes behaviour (verifiable by playing one move with slider=3 vs slider=7 against the same position).
