.pragma library

// From ImI's frame_geometry.js. Whether a window is in the dock's way on
// `edge`: a window on the monitor's active workspace, unless it FLOATS clear
// of the dock's strip, `depth` deep along that edge. Touching counts.
// `windows` and `monitor` are hyprctl's JSON: a client's `at`/`size` are
// logical, a monitor's `width`/`height` physical under its `scale`, swapped
// by an odd `transform`.
function edgeOccupied(windows, monitor, edge, depth) {
    if (!monitor) return false;
    var scale = Number(monitor.scale) || 1;
    var rotated = (Number(monitor.transform) || 0) % 2 === 1;
    var lw = (Number(rotated ? monitor.height : monitor.width) || 0) / scale;
    var lh = (Number(rotated ? monitor.width : monitor.height) || 0) / scale;
    var d = Math.max(0, Number(depth) || 0);
    var mx = Number(monitor.x) || 0, my = Number(monitor.y) || 0;
    var strip = edge === "bottom" ? { x: mx, y: my + lh - d, w: lw, h: d }
        : edge === "top" ? { x: mx, y: my, w: lw, h: d }
        : edge === "left" ? { x: mx, y: my, w: d, h: lh }
        : { x: mx + lw - d, y: my, w: d, h: lh };
    var ws = monitor.activeWorkspace ? monitor.activeWorkspace.id : undefined;
    // A special workspace's windows, while it is shown: never the whole
    // screen (they sit in the middle, scaled), so they count by their rect
    // like a floating window does - one over the dock hides it (screenshot).
    var special = monitor.specialWorkspace && monitor.specialWorkspace.name ? monitor.specialWorkspace.id : undefined;
    var list = windows || [];
    for (var i = 0; i < list.length; i++) {
        var w = list[i];
        if (!w || w.monitor !== monitor.id || !w.workspace) continue;
        var onActive = w.workspace.id === ws, onSpecial = special !== undefined && w.workspace.id === special;
        if (!onActive && !onSpecial) continue;
        if (onActive && !w.floating) return true;
        var at = w.at || [0, 0], size = w.size || [0, 0];
        if (at[0] <= strip.x + strip.w && at[0] + size[0] >= strip.x
            && at[1] <= strip.y + strip.h && at[1] + size[1] >= strip.y) return true;
    }
    return false;
}
