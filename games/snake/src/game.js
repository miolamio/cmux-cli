export const DIRECTIONS = Object.freeze({
  UP: Object.freeze({ x: 0, y: -1 }),
  DOWN: Object.freeze({ x: 0, y: 1 }),
  LEFT: Object.freeze({ x: -1, y: 0 }),
  RIGHT: Object.freeze({ x: 1, y: 0 }),
});

function sameCell(a, b) {
  return a !== null && b !== null && a.x === b.x && a.y === b.y;
}

function cloneCell(cell) {
  return { x: cell.x, y: cell.y };
}

function cloneDirection(dir) {
  return { x: dir.x, y: dir.y };
}

function isReverse(a, b) {
  return a.x + b.x === 0 && a.y + b.y === 0;
}

export function createGame(options = {}) {
  const {
    width = 20,
    height = 20,
    rng = Math.random,
    initialSnake,
    initialDirection,
    initialFood,
  } = options;
  const snake = initialSnake
    ? initialSnake.map(cloneCell)
    : [{ x: Math.floor(width / 2), y: Math.floor(height / 2) }];
  const state = {
    width,
    height,
    snake,
    direction: cloneDirection(initialDirection || DIRECTIONS.RIGHT),
    pendingDirection: null,
    food: null,
    score: 0,
    ticks: 0,
    gameOver: false,
    paused: false,
    rng,
  };

  if (Object.prototype.hasOwnProperty.call(options, "initialFood")) {
    state.food = initialFood === null ? null : cloneCell(initialFood);
  } else {
    spawnFood(state);
  }

  return state;
}

export function step(state) {
  if (state.gameOver || state.paused) {
    return state;
  }

  if (state.pendingDirection !== null) {
    if (!isReverse(state.direction, state.pendingDirection)) {
      state.direction = cloneDirection(state.pendingDirection);
    }
    state.pendingDirection = null;
  }

  const head = state.snake[0];
  const newHead = {
    x: head.x + state.direction.x,
    y: head.y + state.direction.y,
  };

  if (
    newHead.x < 0 ||
    newHead.x >= state.width ||
    newHead.y < 0 ||
    newHead.y >= state.height
  ) {
    state.gameOver = true;
    return state;
  }

  const willGrow = sameCell(newHead, state.food);
  const checkedLength = willGrow ? state.snake.length : state.snake.length - 1;
  for (let i = 0; i < checkedLength; i += 1) {
    if (sameCell(newHead, state.snake[i])) {
      state.gameOver = true;
      return state;
    }
  }

  state.snake.unshift(newHead);
  if (willGrow) {
    state.score += 1;
    spawnFood(state);
  } else {
    state.snake.pop();
  }
  state.ticks += 1;

  return state;
}

export function setDirection(state, dir) {
  if (state.snake.length > 1 && isReverse(state.direction, dir)) {
    return false;
  }

  state.pendingDirection = cloneDirection(dir);
  return true;
}

export function spawnFood(state) {
  const occupied = new Set(
    state.snake.map((segment) => `${segment.x},${segment.y}`),
  );
  const emptyCells = [];

  for (let y = 0; y < state.height; y += 1) {
    for (let x = 0; x < state.width; x += 1) {
      if (!occupied.has(`${x},${y}`)) {
        emptyCells.push({ x, y });
      }
    }
  }

  if (emptyCells.length === 0) {
    state.food = null;
    return null;
  }

  const index = Math.min(
    emptyCells.length - 1,
    Math.floor(state.rng() * emptyCells.length),
  );
  state.food = emptyCells[index];
  return state.food;
}

export function togglePause(state) {
  if (!state.gameOver) {
    state.paused = !state.paused;
  }
  return state.paused;
}

export function isGameOver(state) {
  return state.gameOver;
}

export function reset(state, opts = {}) {
  return createGame({
    width: state.width,
    height: state.height,
    rng: state.rng,
    ...opts,
  });
}
