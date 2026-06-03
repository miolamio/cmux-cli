import test from "node:test";
import assert from "node:assert/strict";
import { createGame, move, winner, legalMoves, isTerminal, X, O } from "../src/game.js";
import { bestMove } from "../src/ai.js";

function playMoves(moves) {
  let state = createGame();
  for (const cellIndex of moves) {
    state = move(state, cellIndex);
  }
  return state;
}

function createLcg(seed) {
  let value = seed >>> 0;
  return () => {
    value = (1664525 * value + 1013904223) >>> 0;
    return value / 0x100000000;
  };
}

function randomLegalMove(state, random) {
  const moves = legalMoves(state);
  return moves[Math.floor(random() * moves.length)];
}

test("bestMove returns a legal cell from an empty board", () => {
  const state = createGame();
  const cellIndex = bestMove(state);

  assert.equal(state.turn, X);
  assert.ok(legalMoves(state).includes(cellIndex));
});

test("bestMove takes an immediate winning move", () => {
  const state = playMoves([0, 3, 1, 4]);

  assert.equal(state.turn, X);
  assert.equal(bestMove(state), 2);
});

test("bestMove blocks an immediate opponent win", () => {
  const state = playMoves([0, 3, 8, 4]);

  assert.equal(state.turn, X);
  assert.equal(bestMove(state), 5);
});

test(
  "AI never loses as the second player against random play",
  { timeout: 5000 },
  () => {
    const random = createLcg(0x5eed1234);

    for (let gameIndex = 0; gameIndex < 200; gameIndex += 1) {
      let state = createGame();

      while (!isTerminal(state)) {
        const cellIndex = state.turn === O ? bestMove(state) : randomLegalMove(state, random);
        state = move(state, cellIndex);
      }

      assert.notEqual(winner(state), X, `AI lost game ${gameIndex}`);
    }
  },
);
