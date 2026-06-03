// Pure 2048 engine — no DOM, no timers, no I/O.

export const SIZE = 4;

function emptyBoard() {
  return new Array(SIZE * SIZE).fill(0);
}

function emptyIndices(board) {
  const out = [];
  for (let i = 0; i < board.length; i++) if (board[i] === 0) out.push(i);
  return out;
}

export function hasWon(board) {
  for (let i = 0; i < board.length; i++) if (board[i] >= 2048) return true;
  return false;
}

export function isGameOver(board) {
  for (let i = 0; i < board.length; i++) if (board[i] === 0) return false;
  for (let r = 0; r < SIZE; r++) {
    for (let c = 0; c < SIZE; c++) {
      const v = board[r * SIZE + c];
      if (c + 1 < SIZE && board[r * SIZE + c + 1] === v) return false;
      if (r + 1 < SIZE && board[(r + 1) * SIZE + c] === v) return false;
    }
  }
  return true;
}

function slideLine(line) {
  const compact = line.filter((v) => v !== 0);
  const out = [];
  const merged = [];
  let gained = 0;
  let i = 0;
  while (i < compact.length) {
    if (i + 1 < compact.length && compact[i] === compact[i + 1]) {
      const v = compact[i] * 2;
      out.push(v);
      merged.push(true);
      gained += v;
      i += 2;
    } else {
      out.push(compact[i]);
      merged.push(false);
      i += 1;
    }
  }
  while (out.length < SIZE) {
    out.push(0);
    merged.push(false);
  }
  return { line: out, gained };
}

function getLineIndices(dir, k) {
  const idx = new Array(SIZE);
  for (let j = 0; j < SIZE; j++) {
    if (dir === 'left') idx[j] = k * SIZE + j;
    else if (dir === 'right') idx[j] = k * SIZE + (SIZE - 1 - j);
    else if (dir === 'up') idx[j] = j * SIZE + k;
    else idx[j] = (SIZE - 1 - j) * SIZE + k;
  }
  return idx;
}

function applyMove(board, dir) {
  const next = board.slice();
  let moved = false;
  let gained = 0;
  for (let k = 0; k < SIZE; k++) {
    const idx = getLineIndices(dir, k);
    const line = idx.map((i) => board[i]);
    const { line: slid, gained: g } = slideLine(line);
    gained += g;
    for (let j = 0; j < SIZE; j++) {
      if (next[idx[j]] !== slid[j]) moved = true;
      next[idx[j]] = slid[j];
    }
  }
  return { board: next, moved, gained };
}

export function spawnTile(state) {
  const empties = emptyIndices(state.board);
  if (empties.length === 0) return -1;
  const pick = Math.floor(state.rng() * empties.length);
  const idx = empties[Math.min(pick, empties.length - 1)];
  state.board[idx] = state.rng() < 0.9 ? 2 : 4;
  return idx;
}

export function canMove(state, dir) {
  const { moved } = applyMove(state.board, dir);
  return moved;
}

export function move(state, dir) {
  const { board: nextBoard, moved, gained } = applyMove(state.board, dir);
  if (!moved) return false;
  state.board = nextBoard;
  state.score += gained;
  spawnTile(state);
  if (!state.won && hasWon(state.board)) state.won = true;
  state.over = isGameOver(state.board);
  return true;
}

export function createGame(opts = {}) {
  const rng = opts.rng || Math.random;
  if (opts.board) {
    const board = opts.board.slice();
    return {
      size: SIZE,
      board,
      score: 0,
      won: hasWon(board),
      over: isGameOver(board),
      rng,
    };
  }
  const state = {
    size: SIZE,
    board: emptyBoard(),
    score: 0,
    won: false,
    over: false,
    rng,
  };
  spawnTile(state);
  spawnTile(state);
  return state;
}

export function reset(state) {
  state.board = emptyBoard();
  state.score = 0;
  state.won = false;
  state.over = false;
  spawnTile(state);
  spawnTile(state);
  return state;
}
