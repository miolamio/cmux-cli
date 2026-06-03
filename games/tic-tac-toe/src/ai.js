import { createGame, move, winner, legalMoves, isDraw, isTerminal, X, O } from "./game.js";

const scores = new Map();

function cacheKey(state) {
  return state.board.join("") + state.turn;
}

function samePosition(left, right) {
  return left.turn === right.turn && left.board.every((cell, index) => cell === right.board[index]);
}

function cachedScore(state, key) {
  const entries = scores.get(key);
  return entries?.find((entry) => samePosition(entry.state, state))?.score;
}

function setCachedScore(state, key, score) {
  const entries = scores.get(key) ?? [];
  entries.push({
    state: {
      board: [...state.board],
      turn: state.turn,
    },
    score,
  });
  scores.set(key, entries);
}

function opponentOf(player) {
  return player === X ? O : X;
}

function minimax(state) {
  const key = cacheKey(state);
  const cached = cachedScore(state, key);
  if (cached !== undefined) {
    return cached;
  }

  const stateWinner = winner(state);
  let score;

  if (stateWinner === state.turn) {
    score = 1;
  } else if (stateWinner === opponentOf(state.turn)) {
    score = -1;
  } else if (isDraw(state)) {
    score = 0;
  } else {
    score = -Infinity;
    for (const cellIndex of legalMoves(state)) {
      const childScore = -minimax(move(state, cellIndex));
      if (childScore > score) {
        score = childScore;
      }
    }
  }

  setCachedScore(state, key, score);
  return score;
}

export function evaluate(state) {
  return minimax(state);
}

export function bestMove(state) {
  if (isTerminal(state)) {
    throw new Error("Cannot choose a move for a terminal game state.");
  }

  let selectedMove = null;
  let selectedScore = -Infinity;

  for (const cellIndex of [...legalMoves(state)].sort((a, b) => a - b)) {
    const score = -minimax(move(state, cellIndex));
    if (score > selectedScore) {
      selectedMove = cellIndex;
      selectedScore = score;
    }
  }

  return selectedMove;
}

void createGame;
