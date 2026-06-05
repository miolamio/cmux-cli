import { createGame, move, X, O } from "./game.js";
import { bestMove } from "./ai.js";

const AI_DELAY_MS = 250;

const startScreen = document.getElementById("start-screen");
const gameScreen = document.getElementById("game-screen");
const modeForm = document.getElementById("mode-form");
const btnStart = document.getElementById("btn-start");
const btnRestart = document.getElementById("btn-restart");
const boardEl = document.getElementById("board");
const statusEl = document.getElementById("status");
const cellEls = Array.from(boardEl.querySelectorAll(".cell"));

let state = createGame();
let mode = "pvp";
let aiPending = false;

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
    for (let i = 0; i < 9; i++) {
        const cell = cellEls[i];
        const value = state.board[i];
        cell.textContent = value ?? "";
        cell.classList.remove("x", "o");
        if (value === X) cell.classList.add("x");
        else if (value === O) cell.classList.add("o");
        const terminal = state.winner !== null || state.isDraw;
        const aiTurn = mode === "cpu" && state.turn === O;
        cell.disabled = value !== null || terminal || aiPending || aiTurn;
    }
}

function renderStatus() {
    if (state.winner) {
        statusEl.textContent = `${state.winner} wins!`;
    } else if (state.isDraw) {
        statusEl.textContent = "Draw";
    } else {
        statusEl.textContent = `${state.turn} to move`;
    }
}

function render() {
    renderBoard();
    renderStatus();
}

function applyMove(index) {
    const next = move(state, index);
    if (next === state) return false;
    state = next;
    render();
    return true;
}

function maybeAIMove() {
    if (mode !== "cpu") return;
    if (state.winner !== null || state.isDraw) return;
    if (state.turn !== O) return;
    aiPending = true;
    renderBoard();
    setTimeout(() => {
        aiPending = false;
        const idx = bestMove(state);
        if (typeof idx === "number" && idx >= 0) {
            applyMove(idx);
        } else {
            render();
        }
    }, AI_DELAY_MS);
}

function onCellClick(event) {
    const target = event.currentTarget;
    if (!(target instanceof HTMLElement)) return;
    const idx = Number(target.dataset.index);
    if (Number.isNaN(idx)) return;
    if (aiPending) return;
    if (state.winner !== null || state.isDraw) return;
    if (mode === "cpu" && state.turn !== X) return;
    if (!applyMove(idx)) return;
    maybeAIMove();
}

function onStart() {
    const selected = modeForm.querySelector('input[name="mode"]:checked');
    mode = selected ? selected.value : "pvp";
    state = createGame();
    aiPending = false;
    setScreen("game");
    render();
}

function onRestart() {
    aiPending = false;
    state = createGame();
    setScreen("start");
    render();
}

for (const cell of cellEls) {
    cell.addEventListener("click", onCellClick);
}
btnStart.addEventListener("click", onStart);
btnRestart.addEventListener("click", onRestart);

setScreen("start");
render();
