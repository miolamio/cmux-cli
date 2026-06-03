# Test prompt 03 — Pong (HvH + HvAI)

## Invocation

```text
/cmux-orchestrate Build a Pong clone at games/pong/ with two modes: "Two players" (left paddle W/S, right paddle ↑/↓) and "vs Computer" where the player controls the left paddle and the AI controls the right. Layout mirrors games/snake/: pure ES-module physics engine in src/game.js (no DOM), input + canvas renderer in src/ui.js, AI in src/ai.js, node --test suite, single index.html. The engine must be deterministic given a seeded RNG so tests can reproduce ball trajectories. The AI must follow the ball with a configurable reaction-delay (frames before it reacts to ball direction changes) and a configurable max-speed lower than the paddle's nominal max — so it loses sometimes. Default difficulty: reaction-delay 6 frames, max-speed 75% of player. First to 7 points wins. Tests cover: collision with paddles, scoring, reset after a goal, ball bounces off top/bottom walls, AI does not exceed its configured max-speed. Run node --test and confirm green. Produce final-report.md.
```

## Suggested decomposition

1. **explorer** (gemini, read-only) — confirm the games/snake/ layout; sketch a 60-line plan for the physics loop.
2. **engine implementer** (claude) — `src/game.js`. `createGame({ seed })`. `step(state, { leftIntent, rightIntent }, dt)` advances one tick: paddle movement clamped by walls, ball physics with paddle-angle reflection, score update + ball reset on goal. Engine takes intents (`-1 | 0 | +1`) so the AI and the keyboard look the same to it.
3. **AI implementer** (codex) — `src/ai.js`. `chooseIntent(state, side, opts)` returns `-1 | 0 | +1`. Uses a small lookback buffer to honour `reactionDelay`. Caps movement by `maxSpeed`.
4. **UI implementer** (claude) — `src/ui.js` + `index.html` + `styles.css`. Canvas rendering, requestAnimationFrame loop, fixed-timestep accumulator, keyboard input → intents, mode toggle, score display, "First to 7", post-match restart.
5. **tests** (shell verifier) — `test/game.test.js` (paddle collision, goal scoring, top/bottom bounce, ball reset, deterministic replay from a seed), `test/ai.test.js` (intents never exceed `maxSpeed`; reaction-delay actually delays).
6. **reviewer** (gemini, read-only) — confirm no DOM access from engine/AI, no `Math.random()` outside the seeded RNG, no inline event handlers.

## Acceptance criteria

- `cd games/pong && node --test` is green.
- The same seed + same intent sequence produces identical ball positions across two runs (the deterministic-replay test asserts this).
- In HvAI mode the AI is beatable — set difficulty to default and verify by playing one rally that the AI does not perfectly mirror the ball.
- Engine has no DOM access; intents are the only physics input.
- 60 fps loop, no visible jank during a 30-second rally (manual check; document in final-report.md).
