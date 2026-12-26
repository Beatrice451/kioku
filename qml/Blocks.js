.pragma library

function side(reverse, back) {
    return reverse ? (back ? "reverseBack" : "reverseFront") : (back ? "back" : "front")
}

function enabled(type, key) {
    return !type || type.fields.some(f => f.key === key && f.enabled)
}

function label(type, key) {
    return type?.fields.find(f => f.key === key)?.label ||
        ({divider:"Divider", spacer:"Space", title:"Heading", kanji:"Kanji details", strokes:"Stroke order"})[key] || key
}

function layout(type, name, templates) {
    const saved = type?.layout?.[name]
    if (saved) return filterBlocks(saved, b => !type.fields.some(f => f.key === b.key && !f.enabled))
    if (name === "front") return [{key:"front"}]
    if (name === "reverseFront") return ["meaning","ru"].filter(k => enabled(type,k)).map(key => ({key}))
    const base = name === "reverseBack" ? "Reverse" : type?.base || "Basic"
    const keys = (templates?.layouts?.[base] || ["expression","divider","meaning"]).slice()
    if (type && type.id !== type.base) {
        for (const f of type.fields)
            if (["pitch","onyomi","kunyomi"].includes(f.key) && !keys.includes(f.key))
                keys.push(f.key)
    }
    const result = keys.filter(k => ["expression","divider"].includes(k) || enabled(type,k))
        .map(k => k === "expression" ? {key:"front", ruby:true} : {key:k})
    for (const f of type?.fields || [])
        if (f.enabled && f.key.startsWith("x_")) result.push({key:f.key,label:true})
    if (type?.base === "Kanji") result.push({key:"kanji"})
    if (enabled(type,"audio")) result.push({key:"audio"})
    return result
}

function value(note, key, details) {
    if (key === "reading") return note.reading ? kanaFor(note.front || "", note.reading) : ""
    if (key === "kanji") return details.word || ""
    if (key === "strokes") return details.paths?.length ? details.word : ""
    return (key.startsWith("x_") ? note.custom?.[key] : note[key]) || ""
}

function pairable(b) {
    return b && !["divider","spacer","title"].includes(b.key)
}

function filterBlocks(blocks, predicate) {
    const kept = []
    let previous = false
    for (let i=0; i<blocks.length; i++) {
        const b = blocks[i]
        const keep = predicate(b,i)
        if (keep) kept.push(b.pair && !previous ? Object.assign({},b,{pair:false}) : b)
        previous = keep
    }
    return kept
}

function rows(blocks) {
    const result = []
    for (const b of blocks) {
        const last = result[result.length - 1]
        if (b.pair && last?.length === 1 && pairable(last[0]) && pairable(b))
            last.push(b)
        else result.push([b])
    }
    return result
}

function render(blocks, note, details, fallback) {
    const items = []
    let content = false
    let previous = false
    for (const block of blocks) {
        const key = block.key
        const data = value(note, key, details)
        if (!["divider","spacer","title"].includes(key)) {
            if (!data && block.mode !== "always") { previous = false; continue }
            if (data) content = true
        }
        items.push(Object.assign({},block,{value:data,pair:previous && !!block.pair}))
        previous = true
    }
    if (!content && fallback && note[fallback])
        items.push({key:fallback,value:note[fallback]})
    return items
}

function groupRuby(base,reading){
    const chars=Array.from(base)
    const runs=[]
    let offset=0
    for(const part of reading.split("|")){
        const explicit=/^(\d+):(.*)$/.exec(part)
        const size=explicit?Number(explicit[1]):1
        if(size<1 || offset+size>chars.length)return []
        runs.push({base:chars.slice(offset,offset+size).join(""),reading:explicit?explicit[2]:part})
        offset+=size
    }
    return offset===chars.length?runs:[]
}

function kanaFor(word, reading) {
    if (!reading) return /^[ぁ-ゖァ-ヺー]+$/.test(word) ? word : ""
    if (!reading.includes("|") && !/^\d+:/.test(reading)) return reading.trim()
    return groupRuby(word, reading).map(g => g.reading || g.base).join("")
}

function pitchPattern(kana, value) {
    if (!/^\d+$/.test(value) || !/^[ぁ-ゖァ-ヺー]+$/.test(kana)) return []
    const units = []
    for (const c of Array.from(kana)) {
        if (units.length && "ゃゅょぁぃぅぇぉゎャュョァィゥェォヮ".includes(c))
            units[units.length - 1] += c
        else
            units.push(c)
    }
    const drop = Number(value)
    if (drop > units.length || units.length > 16) return []
    // A following particle distinguishes a final drop from a flat word.
    return units.concat(["が"]).map((text, i) => ({
        text: text,
        high: i === 0 ? drop === 1 : drop === 0 || i < drop
    }))
}

function sources(key) {
    const labels = {word:"Expression", kana:"Kana", meaning:"Meaning", ru:"Russian",
        onyomi:"On reading", kunyomi:"Kun reading", extra:"Example", translation:"Example translation",
        reading:"Reading with ruby", pitch:"Pitch accent", audio:"Recording"}
    const keys = ["reading","pitch","audio"].includes(key) ? [key] :
        ["word","kana","meaning","ru","onyomi","kunyomi","extra","translation"]
    return keys.map(k => ({key:k,name:labels[k]}))
}

function source(f) {
    return f.source || (f.key === "tags" || f.key?.startsWith("x_") ? "word" : f.key)
}

function policy(f) {
    if (f.key === "front") return "manual"
    return f.policy || (!f.source && (f.key === "tags" || f.key?.startsWith("x_")) ? "manual" : "auto")
}

function canFill(f, input) {
    const rule = policy(f)
    return (rule === "auto" && input.automatic) ||
        ((rule === "auto" || rule === "empty") && !input.text.trim())
}

function example(f) {
    return f.enabled && policy(f) !== "manual" && ["extra","translation"].includes(source(f))
}

function cardType(type,variant) {
    return variant ? Object.assign({},type,{layout:variant.layout}) : type
}

function preset(index) {
    const item = [
        ["Recall","",["meaning","ru"],["front","pitch","audio"]],
        ["Reading","reading",["front"],["reading","meaning","audio"]],
        ["Listening","audio",["audio"],["front","meaning","ru"]],
        ["Writing","reading",["reading","meaning"],["front","strokes"]],
        ["Custom","",["front"],["meaning"]]
    ][index]
    return {name:item[0],enabled:true,requires:item[1],layout:{
        front:item[2].map(key => ({key})),back:item[3].map(key => ({key,ruby:key==="front"}))}}
}

function collection(bases) {
    const vocabulary = bases.find(t => t.base === "Vocabulary")
    if (!vocabulary) return []
    return [
        ["Japanese · Four skills",[0,1,2,3]],
        ["Japanese · Listening",[2]],
        ["Japanese · Read and write",[1,3]],
        ["Vocabulary · Two ways",[0]]
    ].map(([name,ids]) => Object.assign({},vocabulary,{id:"",name,layout:{},variants:ids.map(preset)}))
      .concat(bases.map(t => Object.assign({},t,{name:t.name+" · Original",layout:{},variants:[]})))
}
