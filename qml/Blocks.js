.pragma library

// Local templates only. Every field is displayed as plain text.
var templates = {
    Vocabulary: ["expression", "divider", "meaning", "pitch", "extra"],
    Kanji: ["expression", "divider", "meaning", "extra", "pitch"],
    Grammar: ["expression", "divider", "extra", "meaning"],
    Basic: ["expression", "divider", "meaning", "extra", "pitch"]
}
function layout(card, revealed) {
    if (!revealed) return [card.reverse ? "meaning" : "expression"]
    if (card.reverse) return ["meaning","divider","expression","pitch","extra"]
    return templates[card.kind] || templates.Basic
}
