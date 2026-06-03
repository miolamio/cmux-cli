import {
    createGame,
    step,
    setDirection,
    togglePause,
    reset,
    DIRECTIONS
} from './game.js';

// DOM Elements
const canvas = document.getElementById('game');
const ctx = canvas.getContext('2d');
const scoreElement = document.getElementById('score');
const overlay = document.getElementById('overlay');
const btnPause = document.getElementById('btn-pause');
const btnRestart = document.getElementById('btn-restart');

// Game Configuration
const GRID_SIZE = 20;
const TICK_INTERVAL = 120; // ms

// Initial State
let state = createGame({ width: GRID_SIZE, height: GRID_SIZE });
let lastTickTime = 0;
let cellSize = canvas.width / state.width;

function render() {
    // Clear canvas
    ctx.fillStyle = '#000';
    ctx.fillRect(0, 0, canvas.width, canvas.height);

    // Draw food
    if (state.food) {
        ctx.fillStyle = '#f44336'; // Red
        ctx.fillRect(
            state.food.x * cellSize + 1,
            state.food.y * cellSize + 1,
            cellSize - 2,
            cellSize - 2
        );
    }

    // Draw snake
    state.snake.forEach((segment, index) => {
        if (index === 0) {
            ctx.fillStyle = '#8BC34A'; // Lighter green for head
        } else {
            ctx.fillStyle = '#4CAF50'; // Green for body
        }
        ctx.fillRect(
            segment.x * cellSize + 1,
            segment.y * cellSize + 1,
            cellSize - 2,
            cellSize - 2
        );
    });

    // Update UI
    scoreElement.textContent = state.score;

    if (state.gameOver) {
        overlay.classList.remove('hidden');
    } else {
        overlay.classList.add('hidden');
    }

    btnPause.textContent = state.paused ? 'Resume' : 'Pause';
}

function gameLoop(currentTime) {
    if (!lastTickTime) lastTickTime = currentTime;
    const deltaTime = currentTime - lastTickTime;

    if (deltaTime >= TICK_INTERVAL) {
        step(state);
        lastTickTime = currentTime;
    }

    render();
    requestAnimationFrame(gameLoop);
}

// Input Handling
document.addEventListener('keydown', (e) => {
    const key = e.key.toLowerCase();

    // Movement
    if (key === 'arrowup' || key === 'w') {
        setDirection(state, DIRECTIONS.UP);
    } else if (key === 'arrowdown' || key === 's') {
        setDirection(state, DIRECTIONS.DOWN);
    } else if (key === 'arrowleft' || key === 'a') {
        setDirection(state, DIRECTIONS.LEFT);
    } else if (key === 'arrowright' || key === 'd') {
        setDirection(state, DIRECTIONS.RIGHT);
    }

    // Actions
    if (e.code === 'Space' || key === 'p') {
        togglePause(state);
        render(); // Immediate feedback
    } else if (key === 'r') {
        state = reset(state);
        render(); // Immediate feedback
    }

    // Prevent scrolling for arrow keys and space
    if (['ArrowUp', 'ArrowDown', 'ArrowLeft', 'ArrowRight', ' '].includes(e.key)) {
        e.preventDefault();
    }
});

btnPause.addEventListener('click', () => {
    togglePause(state);
    render();
});

btnRestart.addEventListener('click', () => {
    state = reset(state);
    render();
});

// Start the game
requestAnimationFrame(gameLoop);
