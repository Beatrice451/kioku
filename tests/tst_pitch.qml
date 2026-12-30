import QtQuick
import QtTest
import "../qml/Blocks.js" as Blocks
import "../qml" as Meguri

TestCase {
    name: "Pitch"
    Meguri.Pitch {
        id: graph
        width: 320
        ink: "white"
        accent: "blue"
        kana: "はし"
        pitch: "2"
    }
    function levels(kana, drop) {
        return Blocks.pitchPattern(kana, drop).map(m => m.high ? "H" : "L").join("")
    }
    function test_particle() {
        compare(graph.count, 3)
        compare(levels("はし", "0"), "LHH")
        compare(levels("はし", "1"), "HLL")
        compare(levels("はし", "2"), "LHL")
        compare(levels("あ", "1"), "HL")
        compare(levels("あ", "0"), "LH")
    }
    function test_morae() {
        compare(levels("きょう", "1"), "HLL")
        compare(levels("がっこう", "0"), "LHHHH")
        compare(levels("コーヒー", "3"), "LHHLL")
        compare(levels("にほん", "2"), "LHLL")
        compare(levels("はし", "3"), "")
        compare(levels("はし", "unknown"), "")
    }
    function test_furigana() {
        compare(Blocks.kanaFor("日本", "に|ほん"), "にほん")
        compare(Blocks.kanaFor("今日", "2:きょう"), "きょう")
        compare(Blocks.kanaFor("食べる", "た||"), "たべる")
        compare(Blocks.kanaFor("猫", ""), "")
    }
}
