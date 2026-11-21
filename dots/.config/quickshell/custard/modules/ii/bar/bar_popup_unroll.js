.pragma library

// The bar popup card's height, as arithmetic (from ImI).
//
// The card runs on ONE scalar, `openProgress`, 0 while idle and 1 while open.
// The fade rides it and so does the height, which is why the height is a plain
// binding rather than a second animation: a Behavior whose target moves every
// frame restarts every frame and never ticks, and two animations of one
// quantity are two timings that have to agree.

// The card opens at the height of the content's FIRST drawn section and unfurls
// from there, so the top edge never moves and the primary content is legible
// on frame one.
//
// A section is measured at its DRAWN height: a Layout child states its size
// through `Layout.preferredHeight` and carries no implicit height of its own.
// Zero-height and undrawn children are skipped, or a spacer would make the hero
// the height of nothing.
function heroSectionHeight(sections, padding) {
    if (!sections)
        return 0;
    for (let index = 0; index < sections.length; index++) {
        const section = sections[index];
        if (!section || section.visible !== true)
            continue;
        const height = section.height;
        if (!(height > 0))
            continue;
        return height + padding * 2;
    }
    return 0;
}

// Where the card sits at progress 0, and therefore what it unrolls FROM: the
// hero row while opening, the small square parked on the widget while leaving
// or when there is no section to open at. A one-section popup has rest ===
// open, so it simply has no unroll.
function restHeight(openHeight, heroHeight, parkedSize, exiting) {
    if (!(openHeight > 0))
        return 0;
    const rest = (exiting || !(heroHeight > 0)) ? parkedSize : heroHeight;
    return Math.max(0, Math.min(rest, openHeight));
}

// An idle card must be exactly 0 tall: an `opacity: 0` card still publishes a
// full-size input region, and on a screen-sized Overlay surface that eats every
// click in its rectangle. A zero open height is 0 at every progress, including
// one the exit's curve has undershot below zero. The top end is deliberately
// not clamped: the spatial tier's overshoot is the card's own expressiveness.
function cardHeight(openHeight, heroHeight, parkedSize, exiting, progress) {
    if (!(openHeight > 0))
        return 0;
    const rest = restHeight(openHeight, heroHeight, parkedSize, exiting);
    const travelled = progress > 0 ? progress : 0;
    return rest + (openHeight - rest) * travelled;
}
