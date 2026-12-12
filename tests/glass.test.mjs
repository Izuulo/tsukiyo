import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import vm from "node:vm";

// glass.js is a QML `.pragma library`: drop that line and run it in a plain context
const here = dirname(fileURLToPath(import.meta.url));
const src = readFileSync(join(here, "../shell/utils/scripts/glass.js"), "utf8").replace(/^\.pragma.*$/m, "");
const ctx = vm.createContext({});
vm.runInContext(`${src}\nthis.base = base;`, ctx);
const base = (configured, light, panelLuminance) => ctx.base(configured, light, panelLuminance);
const close = (a, b) => assert.ok(Math.abs(a - b) < 1e-9, `${a} != ${b}`);

test("dark glass over a dark wallpaper stays as configured", () => {
    close(base(0.5, false, 0.19), 0.5);
    close(base(0.5, false, 0.45), 0.5);
});

test("dark glass over white gets opaque enough for light text", () => {
    // a dark panel at 0.5 over white clouds was mid-grey (contrast 1.9); ~0.78 brings it back to ~4.5
    close(base(0.5, false, 1), 0.775);
});

test("dark glass gets more opaque as what's behind the panels gets brighter", () => {
    assert.ok(base(0.5, false, 0.6) < base(0.5, false, 0.8));
    assert.ok(base(0.5, false, 0.6) > 0.5);
});

test("light glass keeps its fixed boost, whatever is behind it", () => {
    close(base(0.5, true, 0.1), 0.7);
    close(base(0.5, true, 1), 0.7);
});

test("never more than opaque or less than clear", () => {
    close(base(0.95, false, 1), 1);
    close(base(0.95, true, 0), 1);
    close(base(0, false, 0), 0);
});

test("an unknown brightness (not measured yet) leaves dark glass as configured", () => {
    close(base(0.5, false, NaN), 0.5);
    close(base(0.5, false, undefined), 0.5);
});
