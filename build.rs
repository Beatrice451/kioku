fn main() {
    println!("cargo:rerun-if-changed=packaging/meguri-srs.png");
    if std::env::var("TARGET").unwrap().ends_with("windows-msvc") {
        println!("cargo:rerun-if-changed=packaging/windows/meguri-srs.rc");
        println!("cargo:rerun-if-changed=packaging/windows/meguri-srs.ico");
        let res =
            std::path::PathBuf::from(std::env::var_os("OUT_DIR").unwrap()).join("meguri-srs.res");
        let status = std::process::Command::new("rc.exe")
            .current_dir("packaging/windows")
            .args(["/nologo", "/fo"])
            .arg(&res)
            .arg("meguri-srs.rc")
            .status()
            .expect("Run Cargo in a Visual Studio developer shell with the Windows SDK");
        assert!(status.success(), "Could not compile the Meguri icon");
        println!("cargo:rustc-link-arg-bin=meguri-srs={}", res.display());
    }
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
