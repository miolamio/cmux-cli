import { createGame, moveTile, moveDirection, shuffle, SIZE } from './game.js';

const boardElement = document.getElementById('board');
const movesElement = document.getElementById('moves');
const timerElement = document.getElementById('timer');
const shuffleButton = document.getElementById('shuffle');
const solvedBanner = document.getElementById('solved-banner');

let state = createGame();
let elapsedSeconds = 0;
let timerId = null;
let timerStarted = false;

function formatTime(seconds) {
    const minutes = Math.floor(seconds / 60);
    const remaining = seconds % 60;
    return `${minutes}:${String(remaining).padStart(2, '0')}`;
}

function updateTimerDisplay() {
    timerElement.textContent = formatTime(elapsedSeconds);
}

function startTimer() {
    if (timerStarted || state.solved) {
        return;
    }

    timerStarted = true;
    timerId = window.setInterval(() => {
        elapsedSeconds += 1;
        updateTimerDisplay();
    }, 1000);
}

function stopTimer() {
    if (timerId !== null) {
        window.clearInterval(timerId);
        timerId = null;
    }
}

function resetTimer() {
    stopTimer();
    timerStarted = false;
    elapsedSeconds = 0;
    updateTimerDisplay();
}

function handleSolved() {
    if (!state.solved) {
        solvedBanner.hidden = true;
        solvedBanner.textContent = '';
        return;
    }

    stopTimer();
    solvedBanner.textContent = `Solved in ${state.moves} moves and ${formatTime(elapsedSeconds)}!`;
    solvedBanner.hidden = false;
}

function render() {
    boardElement.replaceChildren();
    movesElement.textContent = state.moves;

    state.board.forEach((tile, index) => {
        const button = document.createElement('button');
        button.type = 'button';
        button.className = tile === 0 ? 'tile empty' : 'tile';
        button.dataset.index = String(index);
        button.disabled = tile === 0 || state.solved;
        button.setAttribute('aria-label', tile === 0 ? 'Empty cell' : `Tile ${tile}`);

        if (tile !== 0) {
            button.textContent = String(tile);
        }

        boardElement.appendChild(button);
    });

    handleSolved();
}

function attemptMove(index) {
    if (state.solved) {
        return;
    }

    const moved = moveTile(state, index);
    if (moved) {
        startTimer();
        render();
    }
}

function attemptDirection(direction) {
    if (state.solved) {
        return;
    }

    const moved = moveDirection(state, direction);
    if (moved) {
        startTimer();
        render();
    }
}

function newGame() {
    shuffle(state);
    resetTimer();
    render();
}

boardElement.setAttribute('aria-label', `${SIZE} by ${SIZE} 15 Puzzle board`);

boardElement.addEventListener('click', (event) => {
    const tile = event.target.closest('.tile');
    if (!tile || !boardElement.contains(tile)) {
        return;
    }

    attemptMove(Number(tile.dataset.index));
});

document.addEventListener('keydown', (event) => {
    const directions = {
        ArrowUp: 'up',
        ArrowDown: 'down',
        ArrowLeft: 'left',
        ArrowRight: 'right'
    };
    const direction = directions[event.key];

    if (!direction) {
        return;
    }

    event.preventDefault();
    attemptDirection(direction);
});

shuffleButton.addEventListener('click', newGame);

newGame();
