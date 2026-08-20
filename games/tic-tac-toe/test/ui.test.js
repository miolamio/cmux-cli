import test from "node:test";
import assert from "node:assert/strict";

/**
 * Minimal DOM stub. The UI only touches a handful of DOM features, so a tiny
 * stand-in keeps this package dependency-free while still exercising the real
 * src/ui.js wiring. Disabled elements ignore clicks, like real buttons do.
 */
class ClassList {
    constructor(initial = "") {
        this.names = new Set(initial.split(" ").filter(Boolean));
    }

    add(...names) {
        for (const name of names) this.names.add(name);
    }

    remove(...names) {
        for (const name of names) this.names.delete(name);
    }

    contains(name) {
        return this.names.has(name);
    }

    toggle(name, force) {
        const on = force === undefined ? !this.names.has(name) : Boolean(force);
        if (on) this.names.add(name);
        else this.names.delete(name);
        return on;
    }
}

class Element {
    constructor(id, className = "") {
        this.id = id;
        this.classList = new ClassList(className);
        this.dataset = {};
        this.attributes = {};
        this.textContent = "";
        this.disabled = false;
        this.children = [];
        this.listeners = new Map();
    }

    addEventListener(type, handler) {
        if (!this.listeners.has(type)) this.listeners.set(type, []);
        this.listeners.get(type).push(handler);
    }

    setAttribute(name, value) {
        this.attributes[name] = String(value);
    }

    getAttribute(name) {
        return this.attributes[name] ?? null;
    }

    click() {
        if (this.disabled) return;
        for (const handler of this.listeners.get("click") ?? []) {
            handler({ currentTarget: this });
        }
    }

    querySelectorAll(selector) {
        assert.equal(selector, ".cell", `unexpected selector ${selector}`);
        return this.children.filter((child) => child.classList.contains("cell"));
    }

    querySelector(selector) {
        assert.equal(
            selector,
            'input[name="mode"]:checked',
            `unexpected selector ${selector}`,
        );
        return this.children.find((child) => child.checked) ?? null;
    }
}

const board = new Element("board", "board");
const cells = [];
for (let i = 0; i < 9; i++) {
    const cell = new Element(`cell-${i}`, "cell");
    cell.dataset.index = String(i);
    board.children.push(cell);
    cells.push(cell);
}

const modeForm = new Element("mode-form", "mode-options");
const radios = ["pvp", "cpu"].map((value) => {
    const radio = new Element(`mode-${value}`);
    radio.value = value;
    radio.checked = value === "pvp";
    modeForm.children.push(radio);
    return radio;
});

const elements = new Map(
    [
        new Element("start-screen", "screen"),
        new Element("game-screen", "screen hidden"),
        modeForm,
        new Element("btn-start"),
        new Element("btn-restart"),
        new Element("btn-menu"),
        board,
        new Element("status", "status"),
    ].map((element) => [element.id, element]),
);

globalThis.document = {
    getElementById: (id) => elements.get(id) ?? null,
};
globalThis.HTMLElement = Element;

const startScreen = elements.get("start-screen");
const gameScreen = elements.get("game-screen");
const status = elements.get("status");
const btnStart = elements.get("btn-start");
const btnRestart = elements.get("btn-restart");
const btnMenu = elements.get("btn-menu");

// Imported after the DOM stub exists: src/ui.js wires everything up on load.
await import("../src/ui.js");

function selectMode(mode) {
    for (const radio of radios) radio.checked = radio.value === mode;
}

function startGame(mode) {
    btnMenu.click();
    selectMode(mode);
    btnStart.click();
}

function boardText() {
    return cells.map((cell) => cell.textContent || ".").join("");
}

test("loads on the start screen", () => {
    assert.equal(startScreen.classList.contains("hidden"), false);
    assert.equal(gameScreen.classList.contains("hidden"), true);
});

test("two players: clicks alternate X and O", () => {
    startGame("pvp");
    assert.equal(gameScreen.classList.contains("hidden"), false);
    assert.equal(status.textContent, "X to move");

    cells[0].click();
    assert.equal(cells[0].textContent, "X");
    assert.equal(status.textContent, "O to move");

    cells[4].click();
    assert.equal(cells[4].textContent, "O");
    assert.equal(boardText(), "X...O....");

    // A taken cell is inert.
    cells[0].click();
    assert.equal(boardText(), "X...O....");
});

test("a win highlights the winning line and freezes the board", () => {
    startGame("pvp");
    for (const index of [0, 3, 1, 4, 2]) cells[index].click();

    assert.equal(status.textContent, "X wins!");
    for (const index of [0, 1, 2]) {
        assert.equal(cells[index].classList.contains("win"), true, `cell ${index}`);
    }
    for (const index of [3, 4, 5, 6, 7, 8]) {
        assert.equal(cells[index].classList.contains("win"), false, `cell ${index}`);
    }

    cells[8].click();
    assert.equal(cells[8].textContent, "");
});

test("a draw is reported and no cell is highlighted", () => {
    startGame("pvp");
    for (const index of [0, 1, 2, 5, 4, 6, 3, 8, 7]) cells[index].click();

    assert.equal(status.textContent, "Draw");
    assert.equal(cells.some((cell) => cell.classList.contains("win")), false);
});

test("vs computer: the AI replies after its delay", (t) => {
    t.mock.timers.enable({ apis: ["setTimeout"] });
    startGame("cpu");

    cells[4].click();
    assert.equal(cells[4].textContent, "X");
    assert.equal(status.textContent, "Computer is thinking…");
    assert.equal(cells.every((cell) => cell.disabled), true, "board locked while thinking");

    t.mock.timers.tick(250);
    assert.equal(cells.filter((cell) => cell.textContent === "O").length, 1);
    assert.equal(status.textContent, "X to move");
});

test("restarting cancels a pending AI move instead of dropping it on the new board", (t) => {
    t.mock.timers.enable({ apis: ["setTimeout"] });
    startGame("cpu");

    cells[0].click(); // schedules the AI reply
    btnRestart.click(); // ...but the game is reset first
    t.mock.timers.tick(5000);

    assert.equal(boardText(), ".........", "a stale AI timer moved on the fresh board");
    assert.equal(status.textContent, "X to move");
});

test("the menu button returns to mode selection and cancels the AI", (t) => {
    t.mock.timers.enable({ apis: ["setTimeout"] });
    startGame("cpu");

    cells[0].click();
    btnMenu.click();
    t.mock.timers.tick(5000);

    assert.equal(startScreen.classList.contains("hidden"), false);
    assert.equal(gameScreen.classList.contains("hidden"), true);
    assert.equal(boardText(), ".........");
});

test("cells expose their state to assistive tech", () => {
    startGame("pvp");
    assert.equal(cells[0].getAttribute("aria-label"), "Cell 1, empty");

    cells[0].click();
    assert.equal(cells[0].getAttribute("aria-label"), "Cell 1, X");
});
