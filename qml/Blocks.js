.pragma library

function layout(card,revealed,templates) {
    if (!revealed) return card.reverse ? ["meaning","ru"] : ["expression"]
    if (!templates || templates.version!==1) return ["expression","divider","meaning"]
    const key=card.reverse?"Reverse":card.kind
    const blocks=templates.layouts[key]
    return Array.isArray(blocks)?blocks:templates.layouts.Basic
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
