"""Wrap an exported native PC client in the save-independent signed launcher."""
from pathlib import Path
import argparse
import importlib.util
import json
import subprocess
import zipfile

ROOT = Path(__file__).resolve().parents[1]


def load(name):
    spec = importlib.util.spec_from_file_location(name.replace("-", "_"), ROOT / "tools" / (name + ".py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--game-dir", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--key", type=Path, required=True)
    parser.add_argument("--user-home", type=Path)
    args = parser.parse_args()
    game, output = args.game_dir.resolve(strict=True), args.output.resolve()
    if output.exists() or output.is_relative_to(game) or (game / "project.godot").exists():
        raise ValueError("Use a new output directory and exported game files, not recovered source")
    for name in ("Game.exe", "Game.pck"):
        if not (game / name).is_file():
            raise ValueError("Native export missing " + name)
    config = json.loads((ROOT / "config/client-updates.json").read_text())
    output.mkdir(parents=True)
    launcher = output / "VotriValley.exe"
    load("build-client-launcher").build(launcher)
    marker = {"app": "votri.rag-svv"}
    if args.user_home:
        marker["user_home"] = str(args.user_home.resolve())
    (output / "svv-client.json").write_text(json.dumps(marker), encoding="utf-8")
    archive = output.parent / (output.name + "-game.zip")
    manifest = output.parent / (output.name + "-updates-windows.json")
    if archive.exists() or manifest.exists():
        raise ValueError("Package output already exists")
    # STORED so installed clients can rebuild it from files they already have.
    with zipfile.ZipFile(archive, "w", zipfile.ZIP_STORED) as zip:
        for file in sorted(game.rglob("*")):
            if file.is_symlink():
                raise ValueError("Export contains a link")
            if file.is_file() and file.suffix not in (".log", ".tmp"):
                zip.write(file, file.relative_to(game).as_posix())
    release = load("client-update-release")
    release.sign(argparse.Namespace(key=args.key, package=archive, output=manifest,
        platform="windows", sequence=config["sequence"], version=config["version"],
        url="https://github.com/ronvotri/rag-svv/releases/download/native-client-" + str(config["sequence"]) + "/windows-game.zip"))
    delta = output.parent / (output.name + "-delta-windows.json")
    delta.write_text(json.dumps(load("delta_index").build(archive, "windows", config["sequence"]),
        separators=(",", ":")), encoding="ascii")
    subprocess.run([str(launcher), "--install", str(manifest), str(archive)], check=True, timeout=180)
    (output / "HUONG_DAN.txt").write_text(
        "Mở VotriValley.exe để chơi. Trong Tùy chọn → Trò chơi → Cập nhật game, "
        "bạn có thể tải và cài bản mới đã phát hành. Không mở trực tiếp Game.exe trong thư mục versions.\n"
        "Chưa có bản mới được phát hành: game vẫn chơi offline bình thường. "
        "Save ở thư mục riêng, không nằm trong gói cập nhật.\n", encoding="utf-8")
    print(json.dumps({"launcher": str(launcher), "sequence": config["sequence"], "published": False}, ensure_ascii=True))


if __name__ == "__main__":
    main()
