import { test } from "node:test";
import assert from "node:assert/strict";

import {
  X,
  O,
  LINES,
  createGame,
  move,
  winner,
  legalMoves,
  isDraw,
  isTerminal,
} from "../src/game.js";

test("createGame: X to move, empty board, no winner, no draw, moveCount=0", () => {
  const g = createGame();
  assert.deepEqual(g.board, Array(9).fill(null));
  assert.equal(g.turn, X);
  assert.equal(g.winner, null);
  assert.equal(g.isDraw, false);
  assert.equal(g.moveCount, 0);
});

test("move: places X, flips turn, increments moveCount, immutable input", () => {
  const initial = createGame();
  const next = move(initial, 4);

  assert.equal(next.board[4], X);
  assert.equal(next.turn, O);
  assert.equal(next.moveCount, 1);
  assert.equal(next.winner, null);
  assert.equal(next.isDraw, false);

  // Immutability of input
  assert.equal(initial.board[4], null);
  assert.equal(initial.turn, X);
  assert.equal(initial.moveCount, 0);
  assert.notEqual(next.board, initial.board);
});

test("move: alternates X and O", () => {
  let g = createGame();
  g = move(g, 0);
  assert.equal(g.board[0], X);
  assert.equal(g.turn, O);
  g = move(g, 1);
  assert.equal(g.board[1], O);
  assert.equal(g.turn, X);
});

test("move: throws on occupied cell", () => {
  const g = move(createGame(), 4);
  assert.throws(() => move(g, 4), /illegal move at 4/);
});

test("move: throws on out-of-range cells", () => {
  const g = createGame();
  assert.throws(() => move(g, -1), /illegal move at -1/);
  assert.throws(() => move(g, 9), /illegal move at 9/);
  assert.throws(() => move(g, 1.5), /illegal move at 1.5/);
  assert.throws(() => move(g, "0"), /illegal move/);
});

const WIN_LINES = [
  [0, 1, 2],
  [3, 4, 5],
  [6, 7, 8],
  [0, 3, 6],
  [1, 4, 7],
  [2, 5, 8],
  [0, 4, 8],
  [2, 4, 6],
];

for (const line of WIN_LINES) {
  test(`winner detection on line ${line.join(",")}`, () => {
    // Play X on the line, O on two filler cells.
    const fillers = [0, 1, 2, 3, 4, 5, 6, 7, 8].filter(
      (i) => !line.includes(i),
    );
    let g = createGame();
    // X plays line[0], O plays fillers[0]
    g = move(g, line[0]);
    g = move(g, fillers[0]);
    // X plays line[1], O plays fillers[1]
    g = move(g, line[1]);
    g = move(g, fillers[1]);
    // X plays line[2] -> win
    g = move(g, line[2]);

    assert.equal(g.winner, X);
    assert.equal(winner(g), X);
    assert.deepEqual(g.winningLine, line);
    assert.equal(isTerminal(g), true);
    assert.equal(isDraw(g), false);
    assert.deepEqual(legalMoves(g), []);
  });
}

test("LINES exposes the eight winning triples, deeply frozen", () => {
  assert.deepEqual([...LINES], WIN_LINES);
  assert.equal(Object.isFrozen(LINES), true);
  for (const line of LINES) {
    assert.equal(Object.isFrozen(line), true);
  }
});

test("winningLine is null while no line is complete", () => {
  assert.equal(createGame().winningLine, null);
  assert.equal(move(createGame(), 4).winningLine, null);
});

test("draw detection on a full board with no winner", () => {
  // Sequence yielding a full board with no 3-in-a-row:
  //   X | O | X
  //   X | X | O
  //   O | X | O
  const sequence = [0, 1, 2, 5, 4, 6, 3, 8, 7];
  let g = createGame();
  for (const i of sequence) {
    g = move(g, i);
  }
  assert.equal(g.winner, null);
  assert.equal(g.winningLine, null);
  assert.equal(g.isDraw, true);
  assert.equal(isDraw(g), true);
  assert.equal(isTerminal(g), true);
  assert.equal(g.moveCount, 9);
  assert.deepEqual(legalMoves(g), []);
});

test("after a winner, move throws", () => {
  // X wins on top row: X plays 0,1,2; O plays 3,4.
  let g = createGame();
  g = move(g, 0); // X
  g = move(g, 3); // O
  g = move(g, 1); // X
  g = move(g, 4); // O
  g = move(g, 2); // X wins
  assert.equal(g.winner, X);
  assert.throws(() => move(g, 5), /illegal move at 5/);
});

test("legalMoves returns the right cells across a game", () => {
  let g = createGame();
  assert.deepEqual(legalMoves(g), [0, 1, 2, 3, 4, 5, 6, 7, 8]);
  g = move(g, 4);
  assert.deepEqual(legalMoves(g), [0, 1, 2, 3, 5, 6, 7, 8]);
  g = move(g, 0);
  assert.deepEqual(legalMoves(g), [1, 2, 3, 5, 6, 7, 8]);
});

test("isTerminal is false on a fresh game", () => {
  assert.equal(isTerminal(createGame()), false);
});

test("winner returns null on a fresh game", () => {
  assert.equal(winner(createGame()), null);
});
