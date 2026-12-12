.pragma library

// Page order for the Alt+Tab page switcher (modules/pages, services/PageSwitcher.qml).
// Pure functions, so tests/pages.test.mjs runs them under node.

// The pages in strip order: the current page first, then by how recently each was focused (history, newest
// first), then the rest by id. ids = workspaces on this monitor that have windows; special workspaces
// (id <= 0) never show.
function order(ids, history, current) {
    const set = new Set(ids.filter(id => id > 0));
    if (current > 0)
        set.add(current);
    const rank = id => {
        if (id === current)
            return -1;
        const i = history.indexOf(id);
        return i < 0 ? Infinity : i;
    };
    return Array.from(set).sort((a, b) => (rank(a) - rank(b)) || (a - b));
}

// The empty card's workspace: the lowest positive id not in use.
function emptySlot(used) {
    const set = new Set(used);
    let n = 1;
    while (set.has(n))
        n++;
    return n;
}

// history with id moved to the front, at most max long.
function remember(history, id, max = 50) {
    return [id].concat(history.filter(h => h !== id)).slice(0, max);
}

// index moved by dir, wrapping within count.
function step(index, count, dir) {
    if (count <= 0)
        return 0;
    return (((index + dir) % count) + count) % count;
}

// Selection when the strip opens: Alt+Tab picks the previous page, Shift+Alt+Tab the least recent one.
// realCount = pages without the empty card.
function openIndex(realCount, dir) {
    if (realCount <= 1)
        return 0;
    return dir > 0 ? 1 : realCount - 1;
}

// Mission Control spread (Super+Tab): slots for windows of the given sizes ([{w, h}]) inside area {x, y, w, h}.
// Tries every row count and keeps the one where the windows end up biggest; rows are centred, windows keep their
// shape and never grow past maxScale of their real size (so they always visibly shrink). label = room under each
// window (its title). Returns [{x, y, w, h}] in order.
function spread(sizes, area, gap, label, maxScale = 1) {
    const n = sizes.length;
    if (n === 0)
        return [];
    let best = null;
    for (let rows = 1; rows <= n; rows++) {
        const cols = Math.ceil(n / rows);
        const cw = (area.w - gap * (cols - 1)) / cols;
        const ch = (area.h - gap * (rows - 1) - label * rows) / rows;
        if (cw <= 0 || ch <= 0)
            continue;
        let total = 0;
        const fit = sizes.map(s => {
            const k = Math.min(maxScale, cw / Math.max(1, s.w), ch / Math.max(1, s.h));
            total += s.w * k * s.h * k;
            return { w: s.w * k, h: s.h * k };
        });
        if (!best || total > best.total)
            best = { rows, cols, ch, fit, total };
    }
    if (!best)
        return sizes.map(() => ({ x: area.x, y: area.y, w: 0, h: 0 }));
    const out = [];
    const rowH = best.ch + label;
    const top = area.y + (area.h - (best.rows * rowH + gap * (best.rows - 1))) / 2;
    for (let r = 0; r < best.rows; r++) {
        const items = best.fit.slice(r * best.cols, (r + 1) * best.cols);
        const rowW = items.reduce((a, s) => a + s.w, 0) + gap * (items.length - 1);
        let x = area.x + (area.w - rowW) / 2;
        for (const s of items) {
            out.push({ x: x, y: top + r * (rowH + gap) + (best.ch - s.h) / 2, w: s.w, h: s.h });
            x += s.w + gap;
        }
    }
    return out;
}
