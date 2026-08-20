import { move, winner, legalMoves, isDraw, isTerminal } from "./game.js";

/**
 * Score magnitude of a decided game. Every extra ply shrinks the magnitude by
 * one, so the AI prefers the fastest win and the slowest loss. A game lasts at
 * most 9 plies, so the magnitude never decays to 0 and a forced win or loss is
 * never confused with a draw (which scores exactly 0).
 */
const WIN_SCORE = 100;

/**
 * Memoised scores, keyed by position. Scores are relative to the position
 * itself ("how far from the end"), not to the depth it was reached at, so a
 * cached entry is valid no matter how the search arrived there.
 * @type {Map<string, number>}
 */
const scores = new Map();

function cacheKey(state) {
  // Empty cells must be encoded explicitly: board.join("") turns null into ""
  // and collapses distinct positions onto the same key.
  let key = state.turn;
  for (const cell of state.board) {
    key += cell ?? ".";
  }
  return key;
}

/** Same outcome seen one ply earlier: one step further from the end. */
function decay(score) {
  if (score > 0) return score - 1;
  if (score < 0) return score + 1;
  return 0;
}

/**
 * Negamax over the full game tree.
 * @param {import("./game.js").GameState} state
 * @returns {number} Score for the player to move: > 0 forced win, 0 draw,
 *   < 0 forced loss. A larger magnitude means the outcome arrives sooner.
 */
function minimax(state) {
  // A completed line was made by the player who just moved, so whoever is to
  // move now has lost.
  if (winner(state) !== null) return -WIN_SCORE;
  if (isDraw(state)) return 0;

  const key = cacheKey(state);
  const cached = scores.get(key);
  if (cached !== undefined) return cached;

  let best = -Infinity;
  for (const cellIndex of legalMoves(state)) {
    const score = decay(-minimax(move(state, cellIndex)));
    if (score > best) {
      best = score;
    }
  }

  scores.set(key, best);
  return best;
}

/**
 * Score a position for the player to move.
 * @param {import("./game.js").GameState} state
 * @returns {number}
 */
export function evaluate(state) {
  return minimax(state);
}

/**
 * Best move for the player to move — perfect play: it always takes the fastest
 * available win and can never be beaten.
 * @param {import("./game.js").GameState} state
 * @returns {number} Cell index 0..8.
 */
export function bestMove(state) {
  if (isTerminal(state)) {
    throw new Error("Cannot choose a move for a terminal game state.");
  }

  let selectedMove = null;
  let selectedScore = -Infinity;

  // Raw child scores at the root (no decay): the ordering is the same, and it
  // keeps a win-on-the-last-ply (+1) strictly above a loss-on-the-last-ply (-1).
  // legalMoves() is already ascending, so ties keep the lowest cell index.
  for (const cellIndex of legalMoves(state)) {
    const score = -minimax(move(state, cellIndex));
    if (score > selectedScore) {
      selectedMove = cellIndex;
      selectedScore = score;
    }
  }

  return selectedMove;
}
