import QtQuick
import QtTest
import "../qml/Russian.js" as Russian

TestCase {
    name: "Russian"

    function test_numbers() {
        for (const n of [1, 21, 101])
            compare(Russian.quantity(n, "card", true), n + " карточка")
        for (const n of [2, 4, 22, 104])
            compare(Russian.quantity(n, "card", true), n + " карточки")
        for (const n of [0, 5, 11, 12, 14, 111, 114])
            compare(Russian.quantity(n, "card", true), n + " карточек")
        compare(Russian.quantity(1, "note", false), "1 note")
        compare(Russian.quantity(21, "note", false), "21 notes")
    }

    function test_fields() {
        compare(Russian.fieldText({key:"reading",label:"Reading"}, "label"), "Чтение")
        compare(Russian.fieldText({key:"x_1",label:"Reading"}, "label"), "Reading")
        compare(Russian.fieldText({key:"reading",label:"Home"}, "label"), "Home")
        compare(Russian.fieldText({key:"meaning",hint:"Hello"}, "hint"), "Hello")
    }

    function test_messages() {
        compare(Russian.translate("Ctrl+N is a global shortcut"), "Ctrl+N используется во всём приложении")
        compare(Russian.translate("Import from Anki"), "Импорт из Anki")
        compare(Russian.translate("Grammar"), "Грамматика")
        compare(Russian.translate("Unknown error"), "Unknown error")
    }
}
