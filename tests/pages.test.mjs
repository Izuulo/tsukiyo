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
vm.runInContext(`${src}\nthis.api = { order, emptySlot, remember, step, openIndex };`, ctx);
const { order, emptySlot, remember, step, openIndex } = ctx.api;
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
