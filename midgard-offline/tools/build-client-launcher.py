"""Build the small Windows launcher with the OS .NET Framework compiler."""
from pathlib import Path
import argparse
import os
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def build(output: Path, public_xml: Path | None = None):
    compiler = Path(os.environ.get("WINDIR", "C:/Windows")) / "Microsoft.NET/Framework64/v4.0.30319/csc.exe"
    if not compiler.is_file():
        raise FileNotFoundError("Windows .NET Framework compiler unavailable")
    output.parent.mkdir(parents=True, exist_ok=True)
    # Legacy csc's response handling is unreliable in some Unicode cwd names.
    with tempfile.TemporaryDirectory(prefix="svv-launcher-") as folder:
        stage = Path(folder)
        shutil.copyfile(ROOT / "client-updater/Launcher.cs", stage / "Launcher.cs")
        shutil.copyfile(public_xml or ROOT / "config/client-update-public.xml", stage / "UpdatePublic.xml")
        subprocess.run([str(compiler), "/nologo", "/target:winexe", "/out:VotriValley.exe",
            "/resource:UpdatePublic.xml,UpdatePublic", "/reference:System.Web.Extensions.dll",
            "/reference:System.IO.Compression.dll", "/reference:System.IO.Compression.FileSystem.dll",
            "/reference:System.Windows.Forms.dll", "Launcher.cs"], cwd=stage, check=True)
        shutil.copyfile(stage / "VotriValley.exe", output)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, required=True)
    build(parser.parse_args().output.resolve())
    print("Windows launcher compiled; not published")
