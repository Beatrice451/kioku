"""Build, test and package Meguri from an x64 MSVC developer shell."""
import argparse
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import tomllib
import urllib.request
import zipfile

ROOT = Path(__file__).resolve().parents[2]
VERSION = tomllib.loads((ROOT / "Cargo.toml").read_text("utf-8"))["package"]["version"]
NAME = f"Meguri-{VERSION}-windows-x64"
PYTHON = "https://www.python.org/ftp/python/3.14.6/python-3.14.6-embed-amd64.zip"
SHA256 = "df901e84a896ff1ee720ad03377e0c8d8c2244fda79808aeeaff6316df1cb75c"


def run(*cmd, **kwargs):
    subprocess.run(cmd, check=True, cwd=ROOT, **kwargs)


def require(path):
    if not path.is_file():
        raise FileNotFoundError(path)
    return path


def embed(stage, archive):
    if not archive:
        archive = stage.parent / "python.zip"
        with urllib.request.urlopen(PYTHON, timeout=90) as response:
            archive.write_bytes(response.read())
    if hashlib.sha256(archive.read_bytes()).hexdigest() != SHA256:
        raise ValueError("Unexpected Python archive checksum")
    with zipfile.ZipFile(archive) as package:
        package.extractall(stage / "python")


def deploy(stage, qt, archive):
    exe = stage / "meguri-srs.exe"
    shutil.copy2(ROOT / "target/release/meguri-srs.exe", exe)
    run(qt / "bin/windeployqt.exe", "--release", "--qmldir", ROOT / "qml",
        "--no-compiler-runtime", exe)
    (stage / "qt.conf").write_text("[Paths]\nPrefix=.\nPlugins=.\nQmlImports=qml\n")
    for plugin in ["platforms/qwindows.dll", "platforms/qoffscreen.dll",
                   "multimedia/ffmpegmediaplugin.dll", "imageformats/qjpeg.dll",
                   "imageformats/qwebp.dll"]:
        dest = stage / plugin
        if not dest.exists():
            dest.parent.mkdir(exist_ok=True)
            shutil.copy2(require(qt / "plugins" / plugin), dest)
    for pattern in ["avcodec", "avformat", "avutil", "swresample", "swscale"]:
        for dll in (qt / "bin").glob(pattern + "-*.dll"):
            shutil.copy2(dll, stage)
    crt = Path(os.environ["VCToolsRedistDir"]) / "x64"
    for dll in crt.glob("Microsoft.VC*.CRT/*.dll"):
        shutil.copy2(dll, stage)
    for name in ["msvcp140.dll", "vcruntime140.dll", "Qt6Multimedia.dll",
                 "qml/QtQuick/Controls/Basic/qmldir", "qml/QtQuick/Dialogs/qmldir"]:
        require(stage / name)
    shutil.copy2(ROOT / "fonts/OFL.txt", stage / "Manrope-OFL.txt")
    embed(stage, archive)
    return exe


def smoke(exe, work, source, export):
    # No Qt SDK, developer Python, personal preferences or display access.
    env = {k: v for k, v in os.environ.items()
           if not k.startswith(("MEGURI_", "KIOKU_", "QT_", "QML", "PYTHON", "XDG_"))}
    system = Path(env["SYSTEMROOT"])
    env.update(PATH=os.pathsep.join(map(str, [exe.parent, system / "System32", system])),
               APPDATA=str(work / "Roaming"), LOCALAPPDATA=str(work / "Local"),
               QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software",
               QT_FORCE_STDERR_LOGGING="1")
    require(system / "System32/curl.exe")
    run(exe.parent / "python/python.exe", "-I", "-c",
        "import compression.zstd, ctypes, sqlite3, xml.etree.ElementTree, zipfile", env=env)
    for page in ["home", "review", "editor"]:
        shot = work / (page + ".png")
        run(exe, "--demo", env=dict(env, MEGURI_SCREENSHOT=str(shot), MEGURI_PAGE=page),
            timeout=30)
        if require(shot).stat().st_size < 1024:
            raise RuntimeError("Empty screenshot")
    transfer = [sys.executable, ROOT / "tests/transfer.py", exe]
    run(*transfer, env=env)
    if source:
        run(*transfer, "--source", source, "--export", export, env=env)
    # Check installed and portable defaults separately, outside the payload.
    run(exe, "stats", env=env, stdout=subprocess.PIPE)
    require(work / "Local/meguri-srs/collection.db")
    marker = exe.parent / "portable.flag"
    marker.touch()
    run(exe, "stats", env=env, stdout=subprocess.PIPE)
    require(exe.parent / "profile/data/meguri-srs/collection.db")
    marker.unlink()
    shutil.rmtree(exe.parent / "profile")


def portable(stage, dest):
    if (stage / "profile").exists() or (stage / "portable.flag").exists():
        raise ValueError("Unexpected profile in deployment directory")
    with zipfile.ZipFile(dest, "x", zipfile.ZIP_DEFLATED) as out:
        for path in sorted(stage.rglob("*")):
            if path.is_file():
                out.write(path, Path("meguri-srs") / path.relative_to(stage))
        out.writestr("meguri-srs/portable.flag", "")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--qt", type=Path, default=os.getenv("QT_ROOT_DIR"))
    parser.add_argument("--installer", action="store_true")
    parser.add_argument("--python-zip", type=Path)
    parser.add_argument("--source", type=Path, help="Linux test fixture directory")
    args = parser.parse_args()
    if sys.platform != "win32" or not args.qt or not shutil.which("cl"):
        parser.error("Use an x64 MSVC developer shell and specify --qt <Qt kit>")
    if "host: x86_64-pc-windows-msvc" not in subprocess.check_output(["rustc", "-vV"], text=True):
        parser.error("Select Rust stable-x86_64-pc-windows-msvc")
    qt = args.qt.resolve()
    os.environ.update(QMAKE=str(require(qt / "bin/qmake.exe")), QT_VERSION_MAJOR="6",
                      PATH=str(qt / "bin") + os.pathsep + os.environ["PATH"],
                      CL=os.getenv("CL", "") + " /utf-8", CARGO_TARGET_DIR=str(ROOT / "target"))
    run("cargo", "build", "--release", "--locked")
    dist = ROOT / "target/windows"
    dist.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(dir=dist) as temp:
        work = Path(temp)
        env = dict(os.environ, XDG_DATA_HOME=str(work / "data"), XDG_CONFIG_HOME=str(work / "config"),
                   XDG_STATE_HOME=str(work / "state"), MEGURI_NO_DAEMON="1", QT_QPA_PLATFORM="offscreen")
        run("cargo", "test", "--release", "--locked", env=env)
        stage = work / "meguri-srs"
        stage.mkdir()
        exe = deploy(stage, qt, args.python_zip)
        source = args.source.resolve() if args.source else ROOT / "tests/linux-fixture"
        result = work / "return"
        smoke(exe, work, source if args.source or source.is_dir() else None, result)
        portable(stage, work / (NAME + ".zip"))
        if args.installer:
            compiler = shutil.which("ISCC") or require(
                Path(os.environ["ProgramFiles(x86)"]) / "Inno Setup 6/ISCC.exe")
            run(compiler, f"/DPayload={stage}", f"/DVersion={VERSION}", f"/O{work}",
                f"/F{NAME}-setup", ROOT / "packaging/windows/meguri-srs.iss")
        for artifact in work.glob(NAME + "*"):
            artifact.replace(dist / artifact.name)
            print(dist / artifact.name)
        if result.exists():
            shutil.copytree(result, dist / "return", dirs_exist_ok=True)


if __name__ == "__main__":
    main()
