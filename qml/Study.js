.pragma library

const formats = ["Text", "Multiline", "Markdown", "Code", "Formula", "Cloze"]
function visual(format) { return format === "Image" || format === "Occlusion" }
function value(note,key) { return (key.startsWith("x_") ? note.custom?.[key] : note[key]) || "" }
function image(raw) {
    try {
        const data = JSON.parse(raw)
        if (typeof data.src === "string" && Array.isArray(data.masks))
            return data
    } catch (_) {}
    return {src:"",masks:[]}
}
function number(slot) { return -slot - (slot < -10001 ? 10001 : 1) }
function cloze(text,fn) {
    return text.replace(/\{\{c([1-9]\d{0,3})::([\s\S]*?)\}\}/g, (_,n,body) => {
        const pieces = body.split("::")
        return fn(Number(n),pieces.shift(),pieces.join("::"))
    })
}
function groups(fields,note) {
    const ids = []
    for (const f of fields || []) {
        if (!f.enabled) continue
        const data = value(note,f.key)
        if (f.format === "Cloze") cloze(data,n => {ids.push(-1-n); return ""})
        if (f.format === "Occlusion")
            for (const m of image(data).masks) ids.push(-10001-m.group)
    }
    return Array.from(new Set(ids)).sort((a,b) => b-a)
}
function targets(field,raw,slot) {
    if (slot >= -1 || !field) return []
    const answers = []
    if (slot < -10001 && field.format === "Occlusion") {
        for (const m of image(raw).masks)
            if (m.group === number(slot)) answers.push(m.label || "")
    } else if (slot > -10002 && field.format === "Cloze") {
        cloze(raw,(n,a) => {if (n === number(slot)) answers.push(a); return ""})
    }
    return answers
}
function parts(schema,note,slot,blocks) {
    if (!(slot < -1)) return blocks
    const keys = schema?.fields.filter(f => f.enabled && targets(f,value(note,f.key),slot).length).map(f => f.key) || []
    const extra = keys.filter(k => !blocks.some(b => b.key === k)).map(k => ({key:k}))
    return extra.concat(blocks.map(b => keys.includes(b.key) ? Object.assign({},b,{mode:"filled"}) : b))
}
function expected(schema,note,slot) {
    if (!schema?.fields) return ""
    const answers = []
    for (const f of schema.fields) {
        if (!f.enabled) continue
        const data = value(note,f.key)
        if (slot < -1) answers.push(...targets(f,data,slot))
        else if (f.check && !visual(f.format))
            answers.push(slot === 1 && f.key === "meaning" ? note.front : data)
    }
    return answers.filter(a => a && a.trim()).join("; ")
}
function same(a,b) {
    const norm = s => s.normalize("NFC").trim().replace(/\s+/g," ").toLowerCase()
    return norm(a) === norm(b)
}
function escape(text) {
    return text.replace(/&/g,"&amp;").replace(/</g,"&lt;").replace(/>/g,"&gt;")
}
// Only generated tags reach RichText. Never render HTML supplied by a deck.
function rich(format,text,slot,back) {
    const s = escape(text)
    if (format === "Cloze")
        return cloze(s,(n,a,h) => slot < -1 && slot >= -10000 && number(slot) === n
            ? "<b>"+(back ? a : "["+(h || "…")+"]")+"</b>" : a).replace(/\n/g,"<br>")
    if (format === "Markdown")
        return s.replace(/^[-*] /gm,"•  ").replace(/^#{1,3} (.+)$/gm,"<big><b>$1</b></big>")
            .replace(/\*\*(.+?)\*\*/g,"<b>$1</b>").replace(/\*([^*\n]+)\*/g,"<i>$1</i>")
            .replace(/\x60([^\x60\n]+)\x60/g,"<tt>$1</tt>").replace(/\n/g,"<br>")
    if (format === "Formula") {
        const symbols = {pi:"π",alpha:"α",beta:"β",gamma:"γ",delta:"δ",Delta:"Δ",theta:"θ",lambda:"λ",mu:"μ",sigma:"σ",omega:"ω",
            to:"→",times:"×",cdot:"·",div:"÷",pm:"±",infty:"∞",le:"≤",ge:"≥",ne:"≠",approx:"≈",sum:"∑",int:"∫",partial:"∂",sqrt:"√"}
        return s.replace(/\\frac\{([^{}]*)\}\{([^{}]*)\}/g,"<sup>$1</sup>⁄<sub>$2</sub>")
            .replace(/\\sqrt\{([^{}]+)\}/g,"√($1)").replace(/\\([a-zA-Z]+)/g,(all,k) => Object.prototype.hasOwnProperty.call(symbols,k) ? symbols[k] : all)
            .replace(/([_^])(?:\{([^{}]*)\}|([^\s<]))/g,(_,op,full,one) => { const tag=op==="^"?"sup":"sub";return "<"+tag+">"+(full || one || "")+"</"+tag+">" })
            .replace(/\n/g,"<br>")
    }
    return s
}

function library(blank,ru) {
    if (!blank) return []
    const title = (en,russian) => ru ? russian : en
    function make(en,ruName,front,meaning,fields,check) {
        const specs = JSON.parse(JSON.stringify(blank))
        const layout = {front:[{key:"front"}],back:[{key:"front"},{key:"divider"},{key:"meaning"}]}
        for (const f of specs) {
            if (f.key === "front") f.format = front
            if (f.key === "meaning") {f.format = meaning; f.check = !!check}
        }
        for (const [key,label,format,onFront] of fields) {
            specs.push({key:"x_"+key,label:label,format:format,enabled:true,mandatory:!!onFront,hint:"",initial:"",policy:"manual"})
            if (onFront) layout.front.push({key:"x_"+key})
            layout.back.push({key:"x_"+key,label:!visual(format)})
        }
        return {id:"",name:title(en,ruName),base:"Basic",fields:specs,layout:layout,variants:[]}
    }
    const pic = ["diagram",title("Diagram","Схема"),"Occlusion",true]
    const anatomy = make("Anatomy","Анатомия","Text","Text",
        [["anatomy",title("Illustration","Иллюстрация"),"Image",false],
         ["function",title("Function","Функция"),"Markdown"],["supply",title("Innervation","Иннервация"),"Text"]])
    anatomy.fields.find(f => f.key==="front").label=title("Structure","Структура")
    anatomy.fields.find(f => f.key==="meaning").label=title("Latin name","Латынь")
    anatomy.variants = ["function","supply"].map(k => {
        const key = "x_"+k
        const name = anatomy.fields.find(f=>f.key===key).label
        return {name:name,enabled:true,requires:key,layout:{front:[{key:"title",text:name},{key:"front"}],back:[{key:"front"},{key:key,label:true}]}}
    })
    return [anatomy,make("Image occlusion","Маски на схеме","Text","Markdown",[pic]),
        make("Cloze deletion","Пропуски","Cloze","Markdown",[]),
        make("Type the answer","Ввод ответа","Text","Text",[],true),
        make("Mathematics","Математика","Formula","Formula",[["steps",title("Steps","Решение"),"Markdown"]]),
        make("Programming","Программирование","Markdown","Code",[]),
        make("Illustrated notes","Иллюстрации","Markdown","Markdown",[["image",title("Image","Изображение"),"Image",true]])]
}
