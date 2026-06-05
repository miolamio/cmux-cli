import { createGame, move, reset, SIZE } from './game.js';

const BEST_KEY = '2048-best';
const SWIPE_MIN = 25;
const DIRECTIONS = {
  ArrowUp: 'up',
  ArrowDown: 'down',
  ArrowLeft: 'left',
  ArrowRight: 'right',
  w: 'up',
  W: 'up',
  a: 'left',
  A: 'left',
  s: 'down',
  S: 'down',
  d: 'right',
  D: 'right',
};

document.addEventListener('DOMContentLoaded', () => {
  const boardEl = document.getElementById('board');
  const scoreEl = document.getElementById('score');
  const bestEl = document.getElementById('best');
  const liveRegion = document.getElementById('live-region');
  const winOverlay = document.getElementById('win-overlay');
  const gameOverOverlay = document.getElementById('game-over-overlay');
  const newGameButton = document.getElementById('new-game');
  const overlayNewGameButton = document.getElementById('overlay-new-game');
  const keepGoingButton = document.getElementById('keep-going');

  let state = createGame();
  let best = readBest();
  let winAcknowledged = false;
  let touchStart = null;

  bestEl.textContent = String(best);
  buildBoard(boardEl);
  render('New game started. Score 0.');
  boardEl.focus();

  newGameButton.addEventListener('click', startNewGame);
  overlayNewGameButton.addEventListener('click', startNewGame);
  keepGoingButton.addEventListener('click', () => {
    winAcknowledged = true;
    hide(winOverlay);
    boardEl.focus();
    announce(`Continuing game. Score ${state.score}.`);
  });

  document.addEventListener('keydown', (event) => {
    const dir = DIRECTIONS[event.key];
    if (!dir) return;
    event.preventDefault();
    runMove(dir);
  });

  boardEl.addEventListener('touchstart', (event) => {
    const touch = event.changedTouches[0];
    touchStart = { x: touch.clientX, y: touch.clientY };
  }, { passive: true });

  boardEl.addEventListener('touchend', (event) => {
    if (!touchStart) return;
    const touch = event.changedTouches[0];
    const dx = touch.clientX - touchStart.x;
    const dy = touch.clientY - touchStart.y;
    touchStart = null;

    if (Math.max(Math.abs(dx), Math.abs(dy)) < SWIPE_MIN) return;
    const dir = Math.abs(dx) > Math.abs(dy)
      ? (dx > 0 ? 'right' : 'left')
      : (dy > 0 ? 'down' : 'up');
    runMove(dir);
  }, { passive: true });

  function startNewGame() {
    reset(state);
    winAcknowledged = false;
    hide(winOverlay);
    hide(gameOverOverlay);
    render('New game started. Score 0.');
    boardEl.focus();
  }

  function runMove(dir) {
    if (state.over) return;
    const wasWon = state.won;
    const moved = move(state, dir);
    if (!moved) return;

    updateBest();
    render(`Score ${state.score}.`);

    if (!wasWon && state.won && !winAcknowledged) {
      show(winOverlay);
      announce(`You win! Score ${state.score}.`);
      keepGoingButton.focus();
    } else if (state.over) {
      show(gameOverOverlay);
      announce(`Game over. Final score ${state.score}.`);
      overlayNewGameButton.focus();
    }
  }

  function render(message) {
    const tiles = boardEl.querySelectorAll('.tile');
    state.board.forEach((value, index) => {
      const tile = tiles[index];
      tile.textContent = value === 0 ? '' : String(value);
      tile.dataset.value = String(Math.min(value, 2048));
      tile.classList.toggle('super', value > 2048);
      tile.setAttribute('aria-label', value === 0 ? 'Empty cell' : `Tile ${value}`);
    });

    scoreEl.textContent = String(state.score);
    bestEl.textContent = String(best);
    if (state.over) show(gameOverOverlay);
    announce(message);
  }

  function updateBest() {
    if (state.score <= best) return;
    best = state.score;
    localStorage.setItem(BEST_KEY, String(best));
  }

  function announce(message) {
    liveRegion.textContent = message;
  }
});

function buildBoard(boardEl) {
  boardEl.textContent = '';
  boardEl.setAttribute('aria-rowcount', String(SIZE));
  boardEl.setAttribute('aria-colcount', String(SIZE));

  for (let i = 0; i < SIZE * SIZE; i++) {
    const tile = document.createElement('div');
    tile.className = 'tile';
    tile.setAttribute('role', 'gridcell');
    boardEl.append(tile);
  }
}

function readBest() {
  const stored = Number(localStorage.getItem(BEST_KEY));
  return Number.isFinite(stored) && stored > 0 ? stored : 0;
}

function show(element) {
  element.classList.remove('hidden');
}

function hide(element) {
  element.classList.add('hidden');
}
