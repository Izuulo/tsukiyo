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

// ---- Super+Tab as macOS Mission Control ----

// The sticky strip's pages: ordered by id like macOS spaces (stable, so dragging them into a new order means
// something). ids = this monitor's workspaces with windows, plus the current one.
function spaces(ids, current) {
    const set = new Set(ids.filter(id => id > 0));
    if (current > 0)
        set.add(current);
    return Array.from(set).sort((a, b) => a - b);
}

// Where a removed page's windows go: the page to its left, else the one to its right, -1 if it's the only one.
function neighbour(order, id) {
    const i = order.indexOf(id);
    if (i < 0 || order.length < 2)
        return -1;
    return i > 0 ? order[i - 1] : order[i + 1];
}

// list with the entry at from moved to index to
function moveItem(list, from, to) {
    const out = list.slice();
    const [x] = out.splice(from, 1);
    out.splice(to, 0, x);
    return out;
}

// Pages dragged into a new order keep the same set of ids, handed out in ascending order: returns the
// [oldId, newId] renames needed (only the ones that change).
function renumber(order) {
    const ids = order.slice().sort((a, b) => a - b);
    const out = [];
    order.forEach((id, i) => {
        if (id !== ids[i])
            out.push([id, ids[i]]);
    });
    return out;
}

// The index a card dragged from index `from` lands on with the pointer at x: how many of the other cards'
// centres lie left of it. centers = every card's centre x, in strip order.
function insertIndex(centers, from, x) {
    let n = 0;
    centers.forEach((c, i) => {
        if (i !== from && c < x)
            n++;
    });
    return n;
}

// Arrow-key move in the spread: the closest slot whose centre lies that way (dir: left/right/up/down), favouring
// ones in line with the current one. Nothing selected yet: the first slot. Nothing that way: stay.
function nearest(slots, sel, dir) {
    if (slots.length === 0)
        return -1;
    if (sel < 0 || sel >= slots.length)
        return 0;
    const c = s => ({ x: s.x + s.w / 2, y: s.y + s.h / 2 });
    const from = c(slots[sel]);
    let best = sel;
    let bestScore = Infinity;
    slots.forEach((s, i) => {
        if (i === sel)
            return;
        const p = c(s);
        const dx = p.x - from.x;
        const dy = p.y - from.y;
        const along = dir === "left" ? -dx : dir === "right" ? dx : dir === "up" ? -dy : dy;
        const across = dir === "left" || dir === "right" ? Math.abs(dy) : Math.abs(dx);
        if (along <= 1)
            return;
        const score = along + across * 2;
        if (score < bestScore) {
            bestScore = score;
            best = i;
        }
    });
    return best;
}

// Super+Tab's pages for a monitor, by id, empty ones included: its own workspaces (`home`, from Hyprland's
// workspace rules: linked monitors) when it has any, else the group of `shown` ids around the current page like
// the bar shows them (1-5, 6-10, ...) minus pages living on another monitor (`elsewhere`); plus this monitor's
// other pages (`here`).
function slots(current, shown, here, elsewhere, home) {
    if (home && home.length > 0) {
        const set = new Set(home.concat(here.filter(id => id > 0)));
        if (current > 0)
            set.add(current);
        return Array.from(set).sort((a, b) => a - b);
    }
    const n = Math.max(1, shown);
    const start = Math.floor((Math.max(1, current) - 1) / n) * n + 1;
    const set = new Set(here.filter(id => id > 0));
    for (let id = start; id < start + n; id++)
        if (!elsewhere.includes(id))
            set.add(id);
    if (current > 0)
        set.add(current);
    return Array.from(set).sort((a, b) => a - b);
}
