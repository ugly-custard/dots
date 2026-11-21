.pragma library

// How much of a screen the cheatsheet card may take, and how far a page that
// is too big for it has to shrink.
//
// "The screen" is the part of it the compositor leaves: `hyprctl monitors`
// reports the reserved area the bar and the dock hold as
// [left, top, right, bottom]. The Elements page is a fixed 9 rows of 70px
// tiles, ~800px with its chrome; on a 1080p laptop at 1.25x the logical screen
// is 864 tall with 754 usable, so it has to shrink to fit.
//
// Pure: no QML, no singletons.

function reservedAlong(reserved, startIndex, endIndex) {
    if (!reserved || typeof reserved.length !== "number")
        return 0;
    const start = Number(reserved[startIndex]);
    const end = Number(reserved[endIndex]);
    return (isFinite(start) ? start : 0) + (isFinite(end) ? end : 0);
}

// The height a floating window may take on a screen: minus what the compositor
// has reserved at the top and bottom, minus one gap on each side so it does not
// touch either.
function usableHeight(screenHeight, reserved, gap) {
    return Math.max(0, screenHeight - reservedAlong(reserved, 1, 3) - 2 * gap);
}

function usableWidth(screenWidth, reserved, gap) {
    return Math.max(0, screenWidth - reservedAlong(reserved, 0, 2) - 2 * gap);
}

// The uniform scale that fits a page's natural size inside its budget: 1 while
// it already fits, never larger. A budget of 0 or less means "unbounded" on
// that axis - the window has not been told about its screen yet - and a page
// with no natural size yet is left alone rather than scaled by a NaN.
function fitScale(naturalWidth, naturalHeight, budgetWidth, budgetHeight) {
    let scale = 1;
    if (budgetWidth > 0 && naturalWidth > 0)
        scale = Math.min(scale, budgetWidth / naturalWidth);
    if (budgetHeight > 0 && naturalHeight > 0)
        scale = Math.min(scale, budgetHeight / naturalHeight);
    return scale;
}
