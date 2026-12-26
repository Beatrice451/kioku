import QtQuick
import QtTest
import "../qml/Blocks.js" as Blocks

TestCase {
    name: "Layout"
    readonly property var note: ({front:"日本",reading:"に|ほん",meaning:"Japan",custom:{x_note:"N"}})
    readonly property var schema: ({base:"Basic",id:"Basic",fields:[
        {key:"front",enabled:true},{key:"meaning",enabled:true},{key:"reading",enabled:true},
        {key:"ru",enabled:false},{key:"x_note",enabled:true}
    ]})
    function test_automation() {
        const input = {text:"manual",automatic:false}
        verify(!Blocks.canFill({key:"meaning"},input))
        input.automatic = true
        verify(Blocks.canFill({key:"meaning"},input))
        verify(!Blocks.canFill({key:"meaning",policy:"empty"},input))
        input.text = ""
        verify(Blocks.canFill({key:"meaning",policy:"empty"},input))
        verify(!Blocks.canFill({key:"meaning",policy:"suggest"},input))
        verify(!Blocks.canFill({key:"x_note"},input))
        verify(Blocks.example({key:"x_note",source:"extra",enabled:true}))
        verify(!Blocks.example({key:"extra",policy:"manual",enabled:true}))
    }
    function test_defaultSides() {
        compare(Blocks.layout(schema,"front",{}),[{key:"front"}])
        compare(Blocks.layout(schema,"reverseFront",{}),[{key:"meaning"}])
        compare(Blocks.side(true,true),"reverseBack")
        const answer = Blocks.layout(schema,"back",{})
        verify(answer.some(item => item.key === "x_note" && item.label))
        compare(Blocks.value(note,"reading",{}),"にほん")
    }
    function test_pairWhenEmpty() {
        const blocks = [{key:"front"},{key:"ru"},{key:"meaning",pair:true}]
        const without = Blocks.rows(Blocks.render(blocks,note,{},"meaning"))
        compare(without.length,2)
        compare(without[1].length,1)
        const withBoth = Blocks.rows(Blocks.render(blocks,Object.assign({ru:"Япония"},note),{},"meaning"))
        compare(withBoth.length,2)
        compare(withBoth[1].length,2)
        const hidden = Blocks.layout(Object.assign({layout:{back:blocks}},schema),"back",{})
        compare(Blocks.rows(hidden).length,2)
    }
    function test_hintAndFallback() {
        const hint = Blocks.render([{key:"x_note",mode:"hint"}],note,{},"meaning")
        compare(hint[0].value,"N")
        compare(hint[0].mode,"hint")
        const fallback = Blocks.render([{key:"audio"}],note,{},"front")
        compare(fallback,[{key:"front",value:"日本"}])
        compare(Blocks.render([{key:"audio",mode:"always"}],note,{},"front")[0].value,"")
    }
}
