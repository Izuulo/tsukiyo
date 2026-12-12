import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import vm from "node:vm";

// pages.js is a QML `.pragma library`: drop that line and run it in a plain context
const here = dirname(fileURLToPath(import.meta.url));
const src = readFileSync(join(here, "../shell/utils/scripts/pages.js"), "utf8").replace(/^\.pragma.*$/m, "");
const ctx = vm.createContext({});
vm.runInContext(`${src}\nthis.api = { order, emptySlot, remember, step, openIndex, spread };`, ctx);
const { order, emptySlot, remember, step, openIndex, spread } = ctx.api;
// arrays made inside the vm have another Array prototype: compare as JSON
const same = (a, b) => assert.deepEqual(JSON.parse(JSON.stringify(a)), b);

test("current page first, then most recent, then the rest by id", () => {
    same(order([3, 1, 5], [1, 3], 5), [5, 1, 3]);
    same(order([9, 4, 7], [7], 7), [7, 4, 9]);
    // recency beats id order; pages in the history come before ones that aren't
    same(order([1, 3, 5], [3, 1], 5), [5, 3, 1]);
    same(order([1, 2, 3, 4], [3, 1], 2), [2, 3, 1, 4]);
});

test("the current page shows even when it has no windows", () => {
    same(order([2], [2], 4), [4, 2]);
});

test("special workspaces never show", () => {
    same(order([-98, 2], [], 2), [2]);
});

test("empty slot is the lowest free positive id", () => {
    assert.equal(emptySlot([1, 2, 4]), 3);
    assert.equal(emptySlot([]), 1);
    assert.equal(emptySlot([2, 3]), 1);
    assert.equal(emptySlot([1, 2, 3]), 4);
    assert.equal(emptySlot([-98, 1]), 2);
});

test("remember moves the id to the front and caps the length", () => {
    same(remember([1, 2, 3], 2), [2, 1, 3]);
    same(remember([], 5), [5]);
    const long = remember(Array.from({ length: 50 }, (_, i) => i + 1), 99);
    assert.equal(long.length, 50);
    assert.equal(long[0], 99);
});

test("step wraps both ways", () => {
    assert.equal(step(0, 3, 1), 1);
    assert.equal(step(2, 3, 1), 0);
    assert.equal(step(0, 3, -1), 2);
    assert.equal(step(0, 0, 1), 0);
});

test("opening selects the previous page (Shift: the least recent)", () => {
    assert.equal(openIndex(3, 1), 1);
    assert.equal(openIndex(1, 1), 0);
    assert.equal(openIndex(0, 1), 0);
    assert.equal(openIndex(3, -1), 2);
    assert.equal(openIndex(1, -1), 0);
});

const area = { x: 0, y: 0, w: 1000, h: 600 };

test("spread: nothing to lay out", () => {
    same(spread([], area, 20, 0), []);
});

test("spread: one window is centred and never upscaled", () => {
    same(spread([{ w: 400, h: 300 }], area, 20, 0), [{ x: 300, y: 150, w: 400, h: 300 }]);
});

test("spread: maxScale shrinks even a window that would fit", () => {
    same(spread([{ w: 400, h: 300 }], area, 20, 0, 0.5), [{ x: 400, y: 225, w: 200, h: 150 }]);
});

test("spread: a big window shrinks to fit, keeping its shape", () => {
    const [s] = spread([{ w: 2000, h: 1000 }], area, 20, 0);
    assert.equal(s.w, 1000);
    assert.equal(s.h, 500);
    assert.equal(s.x, 0);
    assert.equal(s.y, 50);
});

test("spread: slots stay inside the area and never overlap", () => {
    const sizes = Array.from({ length: 7 }, (_, i) => ({ w: 1920 - i * 100, h: 1080 - i * 50 }));
    const out = spread(sizes, { x: 50, y: 100, w: 1600, h: 800 }, 30, 24);
    assert.equal(out.length, 7);
    for (const s of out) {
        assert.ok(s.x >= 50 - 1e-6 && s.x + s.w <= 1650 + 1e-6, "inside horizontally");
        assert.ok(s.y >= 100 - 1e-6 && s.y + s.h <= 900 + 1e-6, "inside vertically");
    }
    for (let i = 0; i < out.length; i++)
        for (let j = i + 1; j < out.length; j++) {
            const a = out[i], b = out[j];
            const apart = a.x + a.w <= b.x + 1e-6 || b.x + b.w <= a.x + 1e-6 || a.y + a.h <= b.y + 1e-6 || b.y + b.h <= a.y + 1e-6;
            assert.ok(apart, `slots ${i} and ${j} overlap`);
        }
});

test("spread: two wide windows on a wide area sit side by side", () => {
    const out = spread([{ w: 1600, h: 900 }, { w: 1600, h: 900 }], { x: 0, y: 0, w: 2000, h: 600 }, 20, 0);
    assert.equal(out[0].y, out[1].y);
    assert.ok(out[0].x < out[1].x);
});
