# Test prompt 04 — Battleship (HvH + HvAI)

## Invocation

```text
/cmux-orchestrate Build Battleship at games/battleship/ with two modes: "Two players" on the same screen (alternating turns with a "pass the device" screen that hides the previous player's fleet) and "vs Computer". Layout mirrors games/snake/: ES-module engine in src/game.js, AI in src/ai.js, DOM/canvas UI in src/ui.js, node --test suite, single index.html. Use a 10×10 board and the classic fleet: 1×Carrier(5), 1×Battleship(4), 1×Cruiser(3), 1×Submarine(3), 1×Destroyer(2). Each player places ships first (drag-to-place or click-to-rotate; one method, your choice). Turns alternate, hit/miss/sunk feedback after each shot. First to sink all enemy ships wins. AI strategy: "hunt and target" — random parity-aware sampling until a hit, then probe orthogonal neighbours until the ship is sunk, then return to hunt. Tests cover: legal ship placement (no overlap, no off-board), hit/miss/sunk classification, win detection, AI never fires on a cell it already fired on, AI in target mode always probes a neighbour of the last hit when one is available. Run node --test and confirm green. Produce final-report.md.
```

## Suggested decomposition

1. **explorer** (gemini, read-only) — short note on the games/snake/ shape + a sketch of how to hide the inactive player's fleet on a single screen (DOM-only, no networking).
2. **engine implementer** (claude) — `src/game.js`. `createGame()`, `placeShip(state, player, ship, coords, orientation)`, `fire(state, target)` returns `{ result: 'miss'|'hit'|'sunk', state }`. `winner(state)`. Validate placement (in-bounds, no overlap). Keep two boards + two shot-maps inside `state`.
3. **AI implementer** (codex) — `src/ai.js`. `placeFleet(rng)` returns a valid placement. `chooseShot(state, ownIndex)` implements hunt-and-target with parity. Never repeats a shot. State held in `state.ai` (no module-level globals).
4. **UI implementer** (claude) — `src/ui.js` + `index.html` + `styles.css`. Placement phase, "pass the device" interstitial in HvH, shot phase with hit/miss/sunk feedback, end-of-game screen. Hide ship cells of the inactive player in HvH. In HvAI, AI plays instantly with a 600 ms artificial delay so the player can read the result.
5. **tests** (shell verifier) — `test/game.test.js` (placement validation, hit/miss/sunk, win), `test/ai.test.js` (placement validity, no double-shot across 100 games, target-mode neighbour probe).
6. **reviewer** (gemini, read-only) — verify the inactive player's fleet is truly hidden in HvH (no DOM presence of the ship cells, not just `display: none`), no DOM access from engine/AI.

## Acceptance criteria

- `cd games/battleship && node --test` is green.
- In HvH the "pass the device" screen visibly hides the previous player's board before the next player acts.
- AI never repeats a shot across the 100-game test.
- AI in target mode actually probes neighbours (verifiable in tests by replaying a fixed hit and checking the next shot is adjacent).
- Engine + AI modules have no DOM references.
