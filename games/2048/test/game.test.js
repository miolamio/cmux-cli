import { strict as assert } from 'node:assert';
import { test } from 'node:test';
import { SIZE, createGame, move, canMove, isGameOver, hasWon, spawnTile, reset }
  from '../src/game.js';

function seeded(seed) {
  let s = (seed >>> 0) || 1;
  return () => {
    s = (Math.imul(s, 1664525) + 1013904223) >>> 0;
    return s / 0x100000000;
  };
}

test('createGame() with no opts yields a valid initial state', () => {
  const state = createGame();
  assert.equal(state.score, 0);
  assert.equal(state.won, false);
  assert.equal(state.over, false);
  const nonZero = state.board.filter(x => x !== 0);
  assert.equal(nonZero.length, 2);
  nonZero.forEach(val => assert.ok(val === 2 || val === 4));
});

test('move(state, "left") merges correctly', () => {
  const board = [
    2, 2, 0, 0,
    0, 0, 0, 0,
    0, 0, 0, 0,
    0, 0, 0, 0
  ];
  const state = createGame({ board, rng: seeded(1) });
  const moved = move(state, 'left');
  assert.equal(moved, true);
  assert.equal(state.board[0], 4);
  assert.equal(state.score, 4);
});

test('tiles cannot merge twice in one move', () => {
  const board = [
    2, 2, 2, 2,
    0, 0, 0, 0,
    0, 0, 0, 0,
    0, 0, 0, 0
  ];
  const state = createGame({ board, rng: seeded(1) });
  move(state, 'left');
  assert.deepEqual(state.board.slice(0, 4), [4, 4, 0, 0]);
  assert.equal(state.score, 8);
});

test('move() returns false when no tiles can move', () => {
  const board = [
    2, 0, 0, 0,
    0, 0, 0, 0,
    0, 0, 0, 0,
    0, 0, 0, 0
  ];
  const state = createGame({ board, rng: seeded(1) });
  const moved = move(state, 'left');
  assert.equal(moved, false);
  assert.equal(state.score, 0);
  assert.deepEqual(state.board, board);
});

test('one new tile appears after a legal move', () => {
  const board = [
    2, 2, 0, 0,
    0, 0, 0, 0,
    0, 0, 0, 0,
    0, 0, 0, 0
  ];
  const state = createGame({ board, rng: seeded(1) });
  move(state, 'left');
  const afterCount = state.board.filter(x => x !== 0).length;
  // [2,2,0,0] -> [4,0,0,0] (1 tile) + 1 spawn = 2 tiles.
  assert.equal(afterCount, 2);
});

test('hasWon returns true when a 2048 tile exists', () => {
  const board = new Array(16).fill(0);
  board[0] = 2048;
  const state = createGame({ board });
  assert.equal(hasWon(state.board), true);
  assert.equal(state.won, true);

  // Gameplay still works after winning
  assert.equal(canMove(state, 'down'), true);
});

test('isGameOver correctly identifies end of game', () => {
  const overBoard = [
    2, 4, 2, 4,
    4, 2, 4, 2,
    2, 4, 2, 4,
    4, 2, 4, 2
  ];
  assert.equal(isGameOver(overBoard), true);

  const notOverBoard = [
    2, 2, 4, 2,
    4, 2, 4, 2,
    2, 4, 2, 4,
    4, 2, 4, 2
  ];
  assert.equal(isGameOver(notOverBoard), false);
});

test('score tracking across sequence', () => {
  const board = [
    2, 2, 0, 0,
    2, 2, 0, 0,
    0, 0, 0, 0,
    0, 0, 0, 0
  ];
  const state = createGame({ board, rng: seeded(123) });
  move(state, 'left'); // Merges: row0(4), row1(4) -> score 8
  assert.equal(state.score, 8);

  // Force another merge
  state.board[0] = 4;
  state.board[1] = 4;
  move(state, 'left'); // Merge: row0(8) -> score 8 + 8 = 16
  assert.equal(state.score, 16);
});

test('determinism with seeded rng', () => {
  const s1 = createGame({ rng: seeded(42) });
  const s2 = createGame({ rng: seeded(42) });
  assert.deepEqual(s1.board, s2.board);

  move(s1, 'left');
  move(s2, 'left');
  assert.deepEqual(s1.board, s2.board);
  assert.equal(s1.score, s2.score);
});
