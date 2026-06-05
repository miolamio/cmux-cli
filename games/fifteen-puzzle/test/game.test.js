import test from 'node:test';
import assert from 'node:assert/strict';

import {
  SIZE,
  SOLVED_BOARD,
  createGame,
  isSolved,
  canMove,
  moveTile,
  moveDirection,
  shuffle,
  countInversions,
  isSolvable,
  reset
} from '../src/game.js';

// Seeded RNG: Mulberry32
function createSeededRng(a) {
  return function() {
    let t = a += 0x6D2B79F5;
    t = Math.imul(t ^ t >>> 15, t | 1);
    t ^= t + Math.imul(t ^ t >>> 7, t | 61);
    return ((t ^ t >>> 14) >>> 0) / 4294967296;
  };
}

test('createGame() returns SOLVED_BOARD, emptyIndex=15, moves=0, solved=true', () => {
  const state = createGame();
  assert.strictEqual(state.size, 4);
  assert.deepEqual(state.board, SOLVED_BOARD);
  assert.strictEqual(state.emptyIndex, 15);
  assert.strictEqual(state.moves, 0);
  assert.strictEqual(state.solved, true);
});

test('canMove returns true for tiles 4-connected to empty, false for others', () => {
  // Use solved board (empty at 15)
  const state = createGame();
  // Adjacent to 15: 11 (above), 14 (left)
  assert.strictEqual(canMove(state, 11), true, 'Index 11 is above 15');
  assert.strictEqual(canMove(state, 14), true, 'Index 14 is left of 15');
  assert.strictEqual(canMove(state, 15), false, 'Empty index itself cannot move');
  assert.strictEqual(canMove(state, 10), false, 'Index 10 is not adjacent');
  assert.strictEqual(canMove(state, 0), false, 'Index 0 is not adjacent');

  // Board with empty in the middle (index 5)
  // 0  1  2  3
  // 4  (5) 6  7
  // 8  9  10 11
  // 12 13 14 15
  const middleBoard = [1, 2, 3, 4, 5, 0, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15];
  const state2 = createGame({ board: middleBoard });
  assert.strictEqual(state2.emptyIndex, 5);
  assert.strictEqual(canMove(state2, 1), true, 'Above');
  assert.strictEqual(canMove(state2, 9), true, 'Below');
  assert.strictEqual(canMove(state2, 4), true, 'Left');
  assert.strictEqual(canMove(state2, 6), true, 'Right');
  assert.strictEqual(canMove(state2, 0), false, 'Diagonal');
  assert.strictEqual(canMove(state2, 10), false, 'Diagonal');
});

test('moveTile on a non-adjacent tile returns false and does not mutate board/moves', () => {
  const state = createGame();
  const boardCopy = [...state.board];
  const result = moveTile(state, 0);
  assert.strictEqual(result, false);
  assert.strictEqual(state.moves, 0);
  assert.deepEqual(state.board, boardCopy);
});

test('moveTile on an adjacent tile returns true, swaps values, updates state', () => {
  const state = createGame();
  const result = moveTile(state, 14);
  assert.strictEqual(result, true);
  assert.strictEqual(state.moves, 1);
  assert.strictEqual(state.emptyIndex, 14);
  assert.strictEqual(state.board[14], 0);
  assert.strictEqual(state.board[15], 15);
  assert.strictEqual(state.solved, false);
});

test('solved-state detection', () => {
  const state = createGame();
  // Move 14 -> 15
  moveTile(state, 14);
  assert.strictEqual(state.solved, false);
  // Move 14 <- 15 (move index 15 back to where 0 is now, which is index 14)
  moveTile(state, 15);
  assert.strictEqual(state.solved, true);
});

test('countInversions and isSolvable on hand-picked boards', () => {
  // For 4x4 with goal blank in the bottom-right (SOLVED_BOARD):
  // solvable iff (inversions + rowOfEmptyFromTop_1indexed) is even.

  // SOLVED_BOARD itself is, trivially, solvable; inversions=0.
  assert.strictEqual(countInversions(SOLVED_BOARD), 0);
  assert.strictEqual(isSolvable(SOLVED_BOARD), true);

  // Swap tiles 14 and 15 in SOLVED_BOARD → a single transposition.
  // The 15-puzzle reachable group contains only even permutations,
  // so this board is provably UNSOLVABLE.
  const swap14_15 = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 15, 14, 0];
  assert.strictEqual(countInversions(swap14_15), 1);
  assert.strictEqual(isSolvable(swap14_15), false);
});

test('shuffle produce solvable AND not solved boards (200 runs)', () => {
  const rng = createSeededRng(12345);
  const state = createGame({ rng });

  for (let i = 0; i < 200; i++) {
    shuffle(state);
    assert.strictEqual(isSolvable(state.board), true, `Run ${i}: Board should be solvable`);
    assert.strictEqual(state.solved, false, `Run ${i}: Board should not be solved`);
    assert.strictEqual(state.moves, 0, `Run ${i}: Moves should be reset`);
    // emptyIndex check
    assert.strictEqual(state.board[state.emptyIndex], 0);
  }
});

test('move counter increments only on legal moves', () => {
  const state = createGame(); // moves = 0

  moveTile(state, 0);  // Illegal
  moveTile(state, 1);  // Illegal
  moveTile(state, 14); // Legal (1)
  moveTile(state, 10); // Legal (2)
  moveTile(state, 0);  // Illegal
  moveTile(state, 6);  // Legal (3)
  moveTile(state, 7);  // Legal (4)
  moveTile(state, 7);  // Illegal (already empty)

  assert.strictEqual(state.moves, 4);
});
