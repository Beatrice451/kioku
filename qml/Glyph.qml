import QtQuick
import QtQuick.Shapes

Item {
    id: g
    property string icon
    property color ink: "#ddd7ea"
    width: 22
    height: width
    readonly property var paths: ({
            columns: "M3 4H21V20H3ZM12 4V20",
            home: "M3 10L12 3L21 10V19Q21 21 19 21H15V14H9V21H5Q3 21 3 19Z",
            browse: "M3 5V20M7 5V20M11 5V20M15 5L20 19L23 18L18 4Z",
            stats: "M4 20V12M10 20V4M16 20V9M22 20V6",
            settings: "M10.5 2H13.5L14.2 4.5L15.75 5.15L18 3.9L20.1 6L18.85 8.25L19.5 9.8L22 10.5V13.5L19.5 14.2L18.85 15.75L20.1 18L18 20.1L15.75 18.85L14.2 19.5L13.5 22H10.5L9.8 19.5L8.25 18.85L6 20.1L3.9 18L5.15 15.75L4.5 14.2L2 13.5V10.5L4.5 9.8L5.15 8.25L3.9 6L6 3.9L8.25 5.15L9.8 4.5Z M15.5 12A3.5 3.5 0 1 1 8.5 12A3.5 3.5 0 1 1 15.5 12Z",
            menu: "M3 6H21M3 12H17M3 18H21",
            plus: "M4 12H20M12 4V20",
            go: "M4 12H20M13 5L20 12L13 19",
            back: "M20 12H4M11 5L4 12L11 19",
            close: "M5 5L19 19M5 19L19 5",
            more: "M11 4H13M11 12H13M11 20H13",
            clock: "M21 12A9 9 0 1 1 3 12A9 9 0 1 1 21 12M12 7V12L16 14",
            calendar: "M3 6Q3 4 5 4H19Q21 4 21 6V19Q21 21 19 21H5Q3 21 3 19ZM3 9H21M8 2V6M16 2V6",
            zen: "M3 9V3H9M15 3H21V9M21 15V21H15M9 21H3V15",
            edit: "M3 21L4 16L17 3L21 7L8 20ZM14 6L18 10",
            undo: "M10 5L4 11L10 17M4 11H15Q21 11 21 19",
            cards: "M2 9L11 5L16 18L7 22ZM13 3L21 5L19 17"
        })
    Shape {
        preferredRendererType: g.icon === "settings" ? Shape.CurveRenderer : Shape.GeometryRenderer
        width: 24
        height: 24
        scale: g.width / 24
        transformOrigin: Item.TopLeft
        ShapePath {
            strokeColor: g.ink
            strokeWidth: 2
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathSvg {
                path: g.paths[g.icon] || ""
            }
        }
    }
}
