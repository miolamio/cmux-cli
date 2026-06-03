import test from 'node:test';
import assert from 'node:assert/strict';

import {
  DIRECTIONS,
  createGame,
  setDirection,
  spawnFood,
  step,
} from '../src/game.js';

function assertValidEmptyFood(state) {
  assert.ok(state.food === null || Number.isInteger(state.food.x));
  assert.ok(state.food === null || Number.isInteger(state.food.y));

  if (state.food === null) {
    return;
  }

  assert.ok(state.food.x >= 0 && state.food.x < state.width);
  assert.ok(state.food.y >= 0 && state.food.y < state.height);
  assert.equal(
    state.snake.some((segment) => segment.x === state.food.x && segment.y === state.food.y),
    false,
  );
}

test('initial state', () => {
  const defaultState = createGame({ rng: () => 0 });
  assert.equal(defaultState.width, 20);
  assert.equal(defaultState.height, 20);
  assert.deepEqual(defaultState.snake, [{ x: 10, y: 10 }]);
  assert.equal(defaultState.score, 0);
  assert.equal(defaultState.gameOver, false);
  assert.equal(defaultState.paused, false);
  assert.deepEqual(defaultState.direction, DIRECTIONS.RIGHT);
  assert.equal(defaultState.pendingDirection, null);
  assert.notEqual(defaultState.food, null);
  assertValidEmptyFood(defaultState);

  const state = createGame({ width: 10, height: 10, rng: () => 0 });
  assert.equal(state.width, 10);
  assert.equal(state.height, 10);
  assert.deepEqual(state.snake, [{ x: 5, y: 5 }]);
  assert.equal(state.score, 0);
  assert.equal(state.gameOver, false);
  assert.deepEqual(state.direction, DIRECTIONS.RIGHT);
  assert.notEqual(state.food, null);
  assertValidEmptyFood(state);
});

test('movement', () => {
  const state = createGame({
    width: 10,
    height: 10,
    initialSnake: [{ x: 5, y: 5 }],
    initialDirection: DIRECTIONS.RIGHT,
    initialFood: { x: 0, y: 0 },
  });

  const returned = step(state);

  assert.equal(returned, state);
  assert.deepEqual(state.snake, [{ x: 6, y: 5 }]);
  assert.equal(state.snake.length, 1);
  assert.equal(state.score, 0);
  assert.equal(state.gameOver, false);
});

test('direction change applies on next step', () => {
  const state = createGame({
    width: 10,
    height: 10,
    initialSnake: [{ x: 5, y: 5 }],
    initialDirection: DIRECTIONS.RIGHT,
    initialFood: { x: 0, y: 0 },
  });

  assert.equal(setDirection(state, DIRECTIONS.UP), true);
  assert.deepEqual(state.direction, DIRECTIONS.RIGHT);

  step(state);

  assert.deepEqual(state.direction, DIRECTIONS.UP);
  assert.deepEqual(state.snake[0], { x: 5, y: 4 });
  assert.equal(state.pendingDirection, null);
});

test('setDirection rejects 180° reversal when length > 1', () => {
  const state = createGame({
    width: 10,
    height: 10,
    initialSnake: [
      { x: 5, y: 5 },
      { x: 4, y: 5 },
    ],
    initialDirection: DIRECTIONS.RIGHT,
    initialFood: { x: 0, y: 0 },
  });

  assert.equal(setDirection(state, DIRECTIONS.LEFT), false);
  assert.equal(state.pendingDirection, null);
  assert.deepEqual(state.direction, DIRECTIONS.RIGHT);
});

test('eat food grows snake and increments score', () => {
  const state = createGame({
    width: 10,
    height: 10,
    rng: () => 0,
    initialSnake: [{ x: 5, y: 5 }],
    initialDirection: DIRECTIONS.RIGHT,
    initialFood: { x: 6, y: 5 },
  });

  step(state);

  assert.deepEqual(state.snake[0], { x: 6, y: 5 });
  assert.equal(state.snake.length, 2);
  assert.equal(state.score, 1);
  assert.equal(state.gameOver, false);
  assert.notEqual(state.food, null);
  assert.notDeepEqual(state.food, { x: 6, y: 5 });
  assertValidEmptyFood(state);
});

test('wall collision ends game', () => {
  const state = createGame({
    width: 10,
    height: 10,
    initialSnake: [{ x: 9, y: 5 }],
    initialDirection: DIRECTIONS.RIGHT,
    initialFood: { x: 0, y: 0 },
  });

  step(state);

  assert.equal(state.gameOver, true);
});

test('self collision ends game', () => {
  const state = createGame({
    width: 5,
    height: 5,
    initialSnake: [
      { x: 2, y: 1 },
      { x: 2, y: 0 },
      { x: 1, y: 0 },
      { x: 1, y: 1 },
      { x: 1, y: 2 },
      { x: 2, y: 2 },
      { x: 3, y: 2 },
    ],
    initialDirection: DIRECTIONS.DOWN,
    initialFood: { x: 4, y: 4 },
  });

  step(state);

  assert.equal(state.gameOver, true);
});

test('food never spawns on snake', () => {
  const snake = [
    { x: 0, y: 0 },
    { x: 1, y: 0 },
    { x: 2, y: 0 },
    { x: 0, y: 1 },
    { x: 1, y: 1 },
    { x: 2, y: 1 },
    { x: 0, y: 2 },
    { x: 1, y: 2 },
  ];
  const rngValues = [0, 0.13, 0.27, 0.39, 0.51, 0.68, 0.83, 0.99];
  let rngIndex = 0;
  const state = createGame({
    width: 3,
    height: 3,
    initialSnake: snake,
    initialDirection: DIRECTIONS.RIGHT,
    initialFood: { x: 2, y: 2 },
    rng: () => {
      const value = rngValues[rngIndex % rngValues.length];
      rngIndex += 1;
      return value;
    },
  });

  for (let i = 0; i < 50; i += 1) {
    const food = spawnFood(state);
    assert.deepEqual(food, { x: 2, y: 2 });
    assert.equal(
      state.snake.some((segment) => segment.x === food.x && segment.y === food.y),
      false,
    );
  }
});
