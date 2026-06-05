# Test prompt 05 — Rock-Paper-Scissors, best of N (HvH + HvAI)

## Invocation

```text
/cmux-orchestrate Build Rock-Paper-Scissors at games/rps/ played as best-of-N (default N=5, configurable on the start screen: 3/5/7) with two modes: "Two players" using hidden simultaneous picks (player 1 holds Q/W/E, player 2 holds I/O/P, both keys recorded before reveal) and "vs Computer". Layout mirrors games/snake/: pure ES-module engine in src/game.js, AI in src/ai.js, DOM UI in src/ui.js (canvas optional, DOM is enough), node --test suite, single index.html. The AI must use a first-order Markov model over the human's last move: count transitions (last_human_move -> next_human_move) across the match and pick the move that beats the most likely next human move. For the very first round (no history) it picks uniformly at random from a seeded RNG. Tests cover: outcome of all 9 (P1, P2) combinations, best-of-N early termination once a player is mathematically guaranteed to win, AI prefers the beat-counter when one transition dominates, AI falls back to random when history is empty. Run node --test and confirm green. Produce final-report.md with a one-paragraph description of the Markov strategy.
```

## Suggested decomposition

1. **explorer** (gemini, read-only) — confirm the games/snake/ shape; sketch the hidden-simultaneous-input flow for HvH (both players must commit before reveal).
2. **engine implementer** (claude) — `src/game.js`. `createMatch({ bestOf })`. `submitRound(state, p1Move, p2Move)` returns `{ winner, state }`. `winner(state)` returns the match winner or null. Implements early termination (match ends as soon as one player is mathematically guaranteed to win).
3. **AI implementer** (codex) — `src/ai.js`. `chooseMove(history, rng)`. History is an array of human moves. Build a transition map `last -> { rock, paper, scissors }`. Pick the move that beats the argmax of next-move probability; tie-break by counter-of-most-recent move; fall back to seeded random when history is shorter than 2.
4. **UI implementer** (claude) — `src/ui.js` + `index.html` + `styles.css`. Start screen: mode + best-of selector. In HvH, capture two key presses (Q/W/E and I/O/P) without echoing each player's pick until both are submitted; show both with a small reveal animation. In HvAI, the human presses Q/W/E (R/P/S) and the AI's pick is shown at the same time. Score badge, round counter, restart.
5. **tests** (shell verifier) — `test/game.test.js` (all 9 outcome combinations, early termination after `ceil(N/2)` wins, draws don't advance the score), `test/ai.test.js` (Markov beat-counter when one transition dominates, uniform-random fallback with seed).
6. **reviewer** (gemini, read-only) — verify no DOM access in engine/AI, no `Math.random()` outside the seeded RNG, hidden-simultaneous inputs really hide each pick on screen until reveal.

## Acceptance criteria

- `cd games/rps && node --test` is green.
- HvH does not leak each player's choice on screen before both have submitted.
- AI beat-counter test passes with a fixed history (e.g. 10 consecutive "rock after paper" transitions → AI picks scissors).
- AI's empty-history move is deterministic given a seed.
- Best-of-N terminates early when mathematically decided (e.g. 3–0 in a best-of-5 ends the match without a 6th round).
