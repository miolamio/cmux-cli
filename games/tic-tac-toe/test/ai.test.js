import test from "node:test";
import assert from "node:assert/strict";
import { createGame, move, winner, legalMoves, isTerminal, X, O } from "../src/game.js";
import { bestMove, evaluate } from "../src/ai.js";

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

test("bestMove wins now rather than later when both are forced wins", () => {
  // X:0 O:1 X:2 O:4 X:6 leaves O to move on
  //   X | O | X
  //   . | O | .
  //   X | . | .
  // Cell 7 completes O's 1-4-7 column immediately. Cell 3 is also a forced win
  // (it makes a double threat), so a depth-blind search would pick the lower
  // index and stall. Perfect play takes the win that is on the board.
  const state = playMoves([0, 1, 2, 4, 6]);

  assert.equal(state.turn, O);
  assert.equal(bestMove(state), 7);
  assert.equal(move(state, 7).winner, O);
});

test("bestMove throws on a finished game", () => {
  const finished = playMoves([0, 3, 1, 4, 2]); // X takes the top row

  assert.equal(finished.winner, X);
  assert.throws(() => bestMove(finished), /terminal game state/);
});

test("evaluate scores a fresh game as a draw", () => {
  assert.equal(evaluate(createGame()), 0);
});

/** Visit every position reachable by legal play, once each. */
function eachReachablePosition(visit) {
  const seen = new Set();

  const walk = (state) => {
    const key = state.turn + state.board.map((cell) => cell ?? ".").join("");
    if (seen.has(key)) return;
    seen.add(key);
    if (isTerminal(state)) return;
    visit(state);
    for (const cellIndex of legalMoves(state)) {
      walk(move(state, cellIndex));
    }
  };

  walk(createGame());
}

test("bestMove always takes an immediate win, in every reachable position", { timeout: 30000 }, () => {
  let positionsWithAWin = 0;

  eachReachablePosition((state) => {
    const winningMoves = legalMoves(state).filter(
      (cellIndex) => move(state, cellIndex).winner === state.turn,
    );
    if (winningMoves.length === 0) return;

    positionsWithAWin += 1;
    const chosen = bestMove(state);
    assert.ok(
      winningMoves.includes(chosen),
      `${state.turn} could win at [${winningMoves}] on ` +
        `"${state.board.map((cell) => cell ?? ".").join("")}" but played ${chosen}`,
    );
  });

  // Guards against the walk silently covering nothing.
  assert.equal(positionsWithAWin, 2358);
});

/** Play out every opponent line against the AI; the AI must never lose. */
function assertNeverLoses(aiPlayer) {
  const human = aiPlayer === X ? O : X;
  let games = 0;

  const walk = (state) => {
    if (isTerminal(state)) {
      games += 1;
      assert.notEqual(
        winner(state),
        human,
        `AI (${aiPlayer}) lost on "${state.board.map((cell) => cell ?? ".").join("")}"`,
      );
      return;
    }
    if (state.turn === aiPlayer) {
      walk(move(state, bestMove(state)));
      return;
    }
    for (const cellIndex of legalMoves(state)) {
      walk(move(state, cellIndex));
    }
  };

  walk(createGame());
  assert.ok(games > 0, "no games were played");
  return games;
}

test("AI never loses against any possible opponent, moving second", { timeout: 30000 }, () => {
  assert.ok(assertNeverLoses(O) > 0);
});

test("AI never loses against any possible opponent, moving first", { timeout: 30000 }, () => {
  assert.ok(assertNeverLoses(X) > 0);
});
