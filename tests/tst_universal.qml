import QtQuick
import QtTest
import "../qml/Study.js" as Study

TestCase {
    name: "StudyTools"

    function test_cloze() {
        const f = {key:"front",format:"Cloze",enabled:true}
        const note = {front:"{{c2::A}} + {{c1::B::hint}} + {{c2::C}}"}
        compare(Study.groups([f],note),[-2,-3])
        compare(Study.expected({fields:[f]},note,-3),"A; C")
        compare(Study.rich("Cloze",note.front,-2,false),"A + <b>[hint]</b> + C")
        compare(Study.rich("Cloze",note.front,-3,true),"<b>A</b> + B + <b>C</b>")
    }
    function test_formatting() {
        compare(Study.rich("Markdown","**bold**\n- a"),"<b>bold</b><br>•  a")
        compare(Study.rich("Formula","H_2O + x^{12}"),"H<sub>2</sub>O + x<sup>12</sup>")
        compare(Study.rich("Formula","\\sqrt{9} \\times \\pi"),"√(9) × π")
        for (const format of ["Formula","Markdown","Cloze"])
            verify(!Study.rich(format,"<img src='http://invalid'>").includes("<img"))
    }
    function test_answer() {
        verify(Study.same(" БИЦЕПС  плеча ","бицепс плеча"))
        verify(Study.same("e\u0301","é"))
        verify(!Study.same("вена","артерия"))
        const schema={fields:[{enabled:true,key:"meaning",check:true}]}
        compare(Study.expected(schema,{front:"А",meaning:"B"},1),"А")
    }
    function test_masks() {
        const f={enabled:true,key:"x_pic",format:"Occlusion"}
        const note={custom:{x_pic:JSON.stringify({src:"draft",masks:[{group:2,label:"one"},{group:2,label:"two"},{group:4}]})}}
        compare(Study.groups([f],note),[-10003,-10005])
        compare(Study.expected({fields:[f]},note,-10003),"one; two")
        compare(Study.expected({fields:[f]},note,-10005),"")
    }
}
