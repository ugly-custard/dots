.pragma library

// How a group of things arrives in sequence, as arithmetic, ported from ImI.
// A .pragma library has no engine context, so nothing in here may touch Qt,
// Appearance or Config - every input arrives as an argument.

// A cascade's rank ladder is clamped, because `index * step` is unbounded and
// the failure is silent: a twenty-row group whose panel finishes opening in
// 400ms would still be admitting rows most of a second later, and the wave
// stops reading as one gesture.
var STAGGER_MAX_RANK = 5;

// A step expressed as a fraction of a catalogued duration rather than as a
// literal, so it moves with any future retiming of the tiers. 0.2 of the
// 200ms effects tier is 40ms.
var STAGGER_FRACTION = 0.2;

function staggerStep(baseDuration) {
    return Math.round(Number(baseDuration) * STAGGER_FRACTION);
}

function staggerDelay(rank, step, leadIn) {
    var base = Math.max(0, Number(leadIn) || 0);
    if (rank < 0) return base;
    return base + Math.min(rank, STAGGER_MAX_RANK) * Math.max(0, Number(step) || 0);
}

// Rank by VISIBLE position, not by index in the list. A member that is not on
// screen must not spend a slot: it leaves a hole in the middle of the cascade
// that reads as the wave stalling, and it is not compensated for by anything
// downstream because every later member is still counted from its own index.
//
// `included` is a plain array of booleans - the caller decides what
// participation means (this shell's is "the child exposes an `appear` property
// and is visible"), and a .pragma library cannot look at an Item anyway.
// Excluded members get -1 rather than being dropped, so the result is
// index-aligned with the input and a caller can walk one list.
function staggerRanks(included) {
    var ranks = [];
    var rank = 0;
    for (var i = 0; i < included.length; i++) {
        if (included[i]) {
            ranks.push(rank);
            rank++;
        } else {
            ranks.push(-1);
        }
    }
    return ranks;
}
