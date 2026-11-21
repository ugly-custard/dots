.pragma library

// Turning the parsed keybind tree into cheatsheet sections.
//
// The renderer used to draw only a group's `children`, so any group holding
// keybinds at its OWN level drew nothing at all - on this machine that
// silently dropped 48 keybinds (Utilities, Screen, Media, plus the tree root's
// own). `sections()` flattens the tree into every node that actually has
// keybinds, so a group is rendered for what it holds rather than for where it
// sits, and drops comment prefixes that repeat the section's name. `chord()`
// is what a row's keys cell draws.

// A comment's leading "Category: " - keybinds.lua writes every description as
// "Utilities: Clipboard history" so the launcher's keybind search reads on its
// own - split off, or null when there is none.
function splitCategory(comment) {
    const match = /^([A-Z][\w ]{0,23}):\s+(\S.*)$/.exec(comment || "");
    return match ? { category: match[1], text: match[2] } : null;
}

// "App" names the "Apps" section as well as "Apps" does.
function sameCategory(category, name) {
    const a = category.toLowerCase();
    const b = name.toLowerCase();
    return a === b || a + "s" === b || a === b + "s";
}

// An unnamed group whose binds mostly share one category takes it as its
// heading (the tree root's binds are nearly all "Shell: ...").
function inferredName(keybinds) {
    const counts = {};
    for (const kb of keybinds) {
        const split = splitCategory(kb.comment);
        if (split)
            counts[split.category] = (counts[split.category] || 0) + 1;
    }
    for (const category in counts) {
        if (counts[category] * 2 > keybinds.length)
            return category;
    }
    return "";
}

// The section's binds with the category prefix dropped where it repeats the
// heading. Copies: the tree is shared with the launcher's keybind search,
// which wants the full comment.
function withoutCategory(keybinds, name) {
    if (!name)
        return keybinds;
    return keybinds.map(kb => {
        const split = splitCategory(kb.comment);
        if (!split || !sameCategory(split.category, name))
            return kb;
        return Object.assign({}, kb, { comment: split.text });
    });
}

// Every node carrying keybinds, depth-first, with its display name.
//
// A node with keybinds AND children yields its own section first, then its
// children - that is the order they were authored in. Unnamed nodes (the tree
// root, and the anonymous groups keybinds.lua uses purely for grouping) keep
// their keybinds and take a heading only when most of their binds share a
// comment category.
function sections(node) {
    const out = [];
    if (!node) return out;

    const keybinds = node.keybinds || [];
    if (keybinds.length > 0) {
        const name = node.name || inferredName(keybinds);
        out.push({
            name: name,
            keybinds: withoutCategory(keybinds, name),
        });
    }
    for (const child of (node.children || [])) {
        for (const section of sections(child)) out.push(section);
    }
    return out;
}

// What a keybind row draws in its keys cell: the mod keycaps, an optional "+",
// and the key keycap. With `split` off, one keycap carries the whole chord.
function chord(binding, substitutions, blacklist, split) {
    const keyShown = !blacklist.includes(binding.key);
    const keyText = substitutions[binding.key] || binding.key || "";
    const mods = (binding.mods || []).map(mod => substitutions[mod] || mod);
    if (split)
        return { mods: mods, plus: keyShown && mods.length > 0, key: keyShown ? keyText : "" };
    let text = mods.join(" ");
    if (keyShown)
        text += (text.length ? " " : "") + keyText;
    return { mods: [text], plus: false, key: "" };
}
