.pragma library

// Shared drag-reorder arithmetic (settings LayoutSection, dock DragApps,
// bar DocktoPanel, Android quick toggles). The semantic is move, not swap:
// a swap flings the displaced item to the far end on a multi-slot drag
// instead of shifting intermediates one slot. Callers own their list and
// commit path.

// Index of the slot whose centre is nearest `point`; `axis` ("x"/"y")
// compares along one axis in a column. Null centres are skipped; ties go
// to the lower index.
function indexAt(centres, point, axis) {
    if (!centres || !point) return -1;
    var best = -1;
    var bestDistance = Infinity;
    for (var i = 0; i < centres.length; i++) {
        var centre = centres[i];
        if (!centre) continue;
        var distance;
        if (axis === "x" || axis === "y") {
            distance = Math.abs(point[axis] - centre[axis]);
        } else {
            var dx = point.x - centre.x;
            var dy = point.y - centre.y;
            distance = dx * dx + dy * dy;
        }
        if (distance < bestDistance) {
            bestDistance = distance;
            best = i;
        }
    }
    return best;
}

function isIndex(list, index) {
    return typeof index === "number" && index >= 0 && index < list.length;
}

// Take the item out and put it back at `to`. Out-of-range indices return the
// list unchanged (Repeater indices can go stale mid-gesture).
function moveInPlace(list, from, to) {
    if (!list || from === to || !isIndex(list, from) || !isIndex(list, to)) return list;
    list.splice(to, 0, list.splice(from, 1)[0]);
    return list;
}

function move(list, from, to) {
    return list ? moveInPlace(list.slice(), from, to) : list;
}

function remove(list, at) {
    if (!list) return list;
    var copy = list.slice();
    if (isIndex(copy, at)) copy.splice(at, 1);
    return copy;
}

// In-place `remove` for callers mutating a live store array (Android toggles).
function removeInPlace(list, at) {
    if (list && isIndex(list, at)) list.splice(at, 1);
    return list;
}
