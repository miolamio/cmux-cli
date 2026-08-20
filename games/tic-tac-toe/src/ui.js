import { createGame, move, isTerminal, X, O } from "./game.js";
import { bestMove } from "./ai.js";

const AI_DELAY_MS = 250;

const startScreen = document.getElementById("start-screen");
const gameScreen = document.getElementById("game-screen");
const modeForm = document.getElementById("mode-form");
const btnStart = document.getElementById("btn-start");
const btnRestart = document.getElementById("btn-restart");
const btnMenu = document.getElementById("btn-menu");
const boardEl = document.getElementById("board");
const statusEl = document.getElementById("status");
const cellEls = Array.from(boardEl.querySelectorAll(".cell"));

let state = createGame();
let mode = "pvp";
/** Pending AI move. Cancelled whenever the game is reset, so a stale timer
 *  can never drop a move onto a fresh board. */
let aiTimer = null;

function cancelAIMove() {
    if (aiTimer !== null) {
        clearTimeout(aiTimer);
        aiTimer = null;
    }
}

function setScreen(name) {
    if (name === "start") {
        startScreen.classList.remove("hidden");
        gameScreen.classList.add("hidden");
    } else {
        startScreen.classList.add("hidden");
        gameScreen.classList.remove("hidden");
    }
}

function renderBoard() {
    const terminal = isTerminal(state);
    const aiTurn = mode === "cpu" && state.turn === O;
    const winningLine = state.winningLine ?? [];

    for (let i = 0; i < 9; i++) {
        const cell = cellEls[i];
        const value = state.board[i];
        cell.textContent = value ?? "";
        cell.classList.toggle("x", value === X);
        cell.classList.toggle("o", value === O);
        cell.classList.toggle("win", winningLine.includes(i));
        cell.disabled = value !== null || terminal || aiTimer !== null || aiTurn;
        cell.setAttribute(
            "aria-label",
            value === null ? `Cell ${i + 1}, empty` : `Cell ${i + 1}, ${value}`,
        );
    }
}

function renderStatus() {
    if (state.winner) {
        statusEl.textContent = `${state.winner} wins!`;
    } else if (state.isDraw) {
        statusEl.textContent = "Draw";
    } else if (mode === "cpu" && state.turn === O) {
        statusEl.textContent = "Computer is thinking…";
    } else {
        statusEl.textContent = `${state.turn} to move`;
    }
}

function render() {
    renderBoard();
    renderStatus();
}

function applyMove(cellIndex) {
    state = move(state, cellIndex);
    render();
}

function maybeAIMove() {
    if (mode !== "cpu") return;
    if (isTerminal(state)) return;
    if (state.turn !== O) return;

    aiTimer = setTimeout(() => {
        aiTimer = null;
        if (isTerminal(state)) {
            render();
            return;
        }
        applyMove(bestMove(state));
    }, AI_DELAY_MS);

    // Locks the board and shows "Computer is thinking…" while the timer runs.
    render();
}

function onCellClick(event) {
    const cellIndex = Number(event.currentTarget.dataset.index);
    if (!Number.isInteger(cellIndex)) return;
    if (aiTimer !== null) return;
    if (isTerminal(state)) return;
    if (state.board[cellIndex] !== null) return;
    if (mode === "cpu" && state.turn !== X) return;

    applyMove(cellIndex);
    maybeAIMove();
}

function startGame(selectedMode) {
    cancelAIMove();
    mode = selectedMode;
    state = createGame();
    setScreen("game");
    render();
    maybeAIMove();
}

function onStart() {
    const selected = modeForm.querySelector('input[name="mode"]:checked');
    startGame(selected ? selected.value : "pvp");
}

function onRestart() {
    startGame(mode);
}

function onMenu() {
    cancelAIMove();
    state = createGame();
    setScreen("start");
    render();
}

for (const cell of cellEls) {
    cell.addEventListener("click", onCellClick);
}
btnStart.addEventListener("click", onStart);
btnRestart.addEventListener("click", onRestart);
btnMenu.addEventListener("click", onMenu);

setScreen("start");
render();
