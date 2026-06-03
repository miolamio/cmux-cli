export const SIZE = 4;
export const SOLVED_BOARD = Object.freeze([
  1, 2, 3, 4,
  5, 6, 7, 8,
  9, 10, 11, 12,
  13, 14, 15, 0,
]);

const BOARD_LEN = SIZE * SIZE;

function arraysEqual(a, b) {
  if (a.length !== b.length) return false;
  for (let i = 0; i < a.length; i += 1) {
    if (a[i] !== b[i]) return false;
  }
  return true;
}

function findEmpty(board) {
  return board.indexOf(0);
}

function rowCol(index) {
  return { row: Math.floor(index / SIZE), col: index % SIZE };
}

function isAdjacent(a, b) {
  const ra = rowCol(a);
  const rb = rowCol(b);
  const dr = Math.abs(ra.row - rb.row);
  const dc = Math.abs(ra.col - rb.col);
  return dr + dc === 1;
}

function validateBoard(board) {
  if (!Array.isArray(board) || board.length !== BOARD_LEN) {
    throw new Error(`board must be an array of length ${BOARD_LEN}`);
  }
  const seen = new Set();
  for (const v of board) {
    if (!Number.isInteger(v) || v < 0 || v >= BOARD_LEN) {
      throw new Error(`board values must be integers in 0..${BOARD_LEN - 1}`);
    }
    if (seen.has(v)) {
      throw new Error(`board must be a permutation of 0..${BOARD_LEN - 1}`);
    }
    seen.add(v);
  }
  if (seen.size !== BOARD_LEN) {
    throw new Error(`board must be a permutation of 0..${BOARD_LEN - 1}`);
  }
}

function recomputeSolved(state) {
  state.solved = arraysEqual(state.board, SOLVED_BOARD);
}

export function createGame(opts = {}) {
  const rng = typeof opts.rng === "function" ? opts.rng : Math.random;
  let board;
  if (opts.board !== undefined) {
    validateBoard(opts.board);
    board = opts.board.slice();
  } else {
    board = SOLVED_BOARD.slice();
  }
  const state = {
    size: SIZE,
    board,
    emptyIndex: findEmpty(board),
    moves: 0,
    solved: false,
    rng,
  };
  recomputeSolved(state);
  return state;
}

export function isSolved(state) {
  return arraysEqual(state.board, SOLVED_BOARD);
}

export function canMove(state, tileIndex) {
  if (!Number.isInteger(tileIndex) || tileIndex < 0 || tileIndex >= BOARD_LEN) {
    return false;
  }
  if (tileIndex === state.emptyIndex) return false;
  return isAdjacent(tileIndex, state.emptyIndex);
}

export function moveTile(state, tileIndex) {
  if (!canMove(state, tileIndex)) return false;
  const e = state.emptyIndex;
  state.board[e] = state.board[tileIndex];
  state.board[tileIndex] = 0;
  state.emptyIndex = tileIndex;
  state.moves += 1;
  recomputeSolved(state);
  return true;
}

export function moveDirection(state, dir) {
  const e = state.emptyIndex;
  const { row, col } = rowCol(e);
  let tileIndex = -1;
  if (dir === "up") {
    if (row >= SIZE - 1) return false;
    tileIndex = e + SIZE;
  } else if (dir === "down") {
    if (row <= 0) return false;
    tileIndex = e - SIZE;
  } else if (dir === "left") {
    if (col >= SIZE - 1) return false;
    tileIndex = e + 1;
  } else if (dir === "right") {
    if (col <= 0) return false;
    tileIndex = e - 1;
  } else {
    return false;
  }
  return moveTile(state, tileIndex);
}

export function countInversions(board) {
  let inv = 0;
  for (let i = 0; i < board.length; i += 1) {
    if (board[i] === 0) continue;
    for (let j = i + 1; j < board.length; j += 1) {
      if (board[j] === 0) continue;
      if (board[i] > board[j]) inv += 1;
    }
  }
  return inv;
}

export function isSolvable(board) {
  // 4x4 with goal blank at bottom-right (SOLVED_BOARD):
  // solvable iff (inversions + rowOfEmptyFromTop_1indexed) is even,
  // equivalently (inversions + rowFromBottom_1indexed) is odd.
  // Hand-trace: SOLVED has inv=0, rowFromTop_1idx=4 → 0+4=4 even → solvable.
  const emptyIdx = board.indexOf(0);
  const emptyRowFromTopOneIdx = Math.floor(emptyIdx / SIZE) + 1;
  const inv = countInversions(board);
  return (inv + emptyRowFromTopOneIdx) % 2 === 0;
}

function fisherYates(arr, rng) {
  for (let i = arr.length - 1; i > 0; i -= 1) {
    const j = Math.floor(rng() * (i + 1));
    const k = j > i ? i : j;
    const tmp = arr[i];
    arr[i] = arr[k];
    arr[k] = tmp;
  }
  return arr;
}

function swapTwoNonZero(board) {
  let a = -1;
  let b = -1;
  for (let i = 0; i < board.length; i += 1) {
    if (board[i] !== 0) {
      if (a === -1) a = i;
      else { b = i; break; }
    }
  }
  const tmp = board[a];
  board[a] = board[b];
  board[b] = tmp;
}

export function shuffle(state) {
  const rng = state.rng;
  let board;
  // Loop guards against the (vanishingly rare) case where parity-fix lands on solved.
  // Fisher-Yates → fix parity → reject if solved.
  /* eslint-disable no-constant-condition */
  while (true) {
    board = SOLVED_BOARD.slice();
    fisherYates(board, rng);
    if (!isSolvable(board)) {
      swapTwoNonZero(board);
    }
    if (!arraysEqual(board, SOLVED_BOARD)) break;
  }
  state.board = board;
  state.emptyIndex = findEmpty(board);
  state.moves = 0;
  recomputeSolved(state);
  return state;
}

export function reset(state) {
  state.board = SOLVED_BOARD.slice();
  state.emptyIndex = findEmpty(state.board);
  state.moves = 0;
  state.solved = true;
  return state;
}
