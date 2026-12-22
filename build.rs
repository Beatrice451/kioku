fn main() {
    println!("cargo:rerun-if-changed=tests/keyboard.h");
    cxx_qt_build::CxxQtBuilder::new()
        .qt_module("Quick")
        .qt_module("Gui")
        .qt_module("Qml")
        .file("src/bridge.rs")
        .cpp_file("src/app.cpp")
        .qrc("ui.qrc")
        .build();
}
