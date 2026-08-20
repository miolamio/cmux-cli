/**
 * Tic-Tac-Toe engine. Pure ESM, no DOM coupling.
 *
 * @typedef {"X" | "O"} Player
 * @typedef {Player | null} Cell
 *
 * @typedef {Object} GameState
 * @property {Cell[]} board       Length-9 array, row-major (0=top-left, 8=bottom-right).
 * @property {Player} turn        Whose move is next.
 * @property {Player | null} winner
 * @property {number[] | null} winningLine  The three winning indices, else null.
 * @property {boolean} isDraw
 * @property {number} moveCount
 */

export const X = "X";
export const O = "O";

/** The eight winning triples, row-major. */
export const LINES = Object.freeze(
  [
    [0, 1, 2],
    [3, 4, 5],
    [6, 7, 8],
    [0, 3, 6],
    [1, 4, 7],
    [2, 5, 8],
    [0, 4, 8],
    [2, 4, 6],
  ].map((line) => Object.freeze(line)),
);

/**
 * First completed line on the board, if any.
 * @param {Cell[]} board
 * @returns {{ player: Player, line: number[] } | null}
 */
function findWin(board) {
  for (const line of LINES) {
    const [a, b, c] = line;
    if (board[a] && board[a] === board[b] && board[a] === board[c]) {
      return { player: board[a], line };
    }
  }
  return null;
}

/** @returns {GameState} */
export function createGame() {
  return {
    board: Array(9).fill(null),
    turn: X,
    winner: null,
    winningLine: null,
    isDraw: false,
    moveCount: 0,
  };
}

/**
 * Inspect the board for a winning line.
 * @param {GameState | { board: Cell[] }} state
 * @returns {Player | null}
 */
export function winner(state) {
  return findWin(state.board)?.player ?? null;
}

/**
 * @param {GameState} state
 * @returns {number[]}
 */
export function legalMoves(state) {
  if (state.winner || state.isDraw) return [];
  const out = [];
  for (let i = 0; i < 9; i++) {
    if (state.board[i] === null) out.push(i);
  }
  return out;
}

/**
 * @param {GameState} state
 * @returns {boolean}
 */
export function isDraw(state) {
  if (state.winner) return false;
  for (let i = 0; i < 9; i++) {
    if (state.board[i] === null) return false;
  }
  return true;
}

/**
 * @param {GameState} state
 * @returns {boolean}
 */
export function isTerminal(state) {
  return state.winner !== null || state.isDraw;
}

/**
 * Apply a move. Returns a new state; never mutates input.
 * @param {GameState} state
 * @param {number} cellIndex
 * @returns {GameState}
 */
export function move(state, cellIndex) {
  if (!Number.isInteger(cellIndex) || cellIndex < 0 || cellIndex > 8) {
    throw new Error(`illegal move at ${cellIndex}`);
  }
  if (state.winner || state.isDraw) {
    throw new Error(`illegal move at ${cellIndex}`);
  }
  if (state.board[cellIndex] !== null) {
    throw new Error(`illegal move at ${cellIndex}`);
  }

  const nextBoard = state.board.slice();
  nextBoard[cellIndex] = state.turn;

  const nextState = {
    board: nextBoard,
    turn: state.turn === X ? O : X,
    winner: null,
    winningLine: null,
    isDraw: false,
    moveCount: state.moveCount + 1,
  };

  const win = findWin(nextBoard);
  if (win) {
    nextState.winner = win.player;
    nextState.winningLine = win.line;
  } else if (isDraw(nextState)) {
    nextState.isDraw = true;
  }
  return nextState;
}
