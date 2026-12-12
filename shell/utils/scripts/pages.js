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
