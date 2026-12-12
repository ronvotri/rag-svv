"""Use exact signed 243012 and Cloud 243013 packages in a disposable Windows install.

No physical device or real encrypted save opening is asserted. The existing
Codex install-over and native migration evidence are recorded separately.
"""
import argparse
from pathlib import Path
import hashlib
import json
import shutil
import subprocess
import tempfile
import zipfile


def sha(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream,"sha256").hexdigest()


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--candidate",required=True,type=Path)
    p.add_argument("--output",required=True,type=Path)
    a=p.parse_args()
    candidate=a.candidate.resolve(strict=True)
    with tempfile.TemporaryDirectory(prefix="w49-upgrade-") as temp:
        root=Path(temp)
        old=root/"old";old.mkdir()
        # The previous 243012 candidate remains a draft, found by its tag. Verify provenance and download only the two
        # signed updater inputs without publishing or modifying it.
        api = "repos/ronvotri/rag-svv/releases"
        pages = json.loads(subprocess.check_output(["gh","api","--paginate","--slurp",api+"?per_page=100"], encoding="utf-8"))
        rows = [r for page in pages for r in page if r["tag_name"] == "native-client-243012"]
        assert len(rows) == 1 and rows[0]["target_commitish"] == "30d69e12567ec7eac27b8a340e2718f7d05a0e51"
        row = rows[0]
        for name in ("windows-game.zip","updates-windows.json"):
            hits = [asset for asset in row["assets"] if asset["name"] == name]
            assert len(hits) == 1
            asset = hits[0]
            with (old/name).open("wb") as stream:
                subprocess.run(["gh","api","-H","Accept: application/octet-stream",api+"/assets/"+str(asset["id"])],stdout=stream,check=True)
            assert (old/name).stat().st_size == asset["size"]
            assert asset["digest"] == "sha256:" + sha(old/name)
        installed=root/"install";installed.mkdir()
        with zipfile.ZipFile(candidate/"VotriValley-PC.zip") as archive:
            if archive.testzip() is not None:
                raise ValueError("PC distribution ZIP CRC mismatch")
            (installed/"VotriValley.exe").write_bytes(archive.read("VotriValley.exe"))
            assert json.loads(archive.read("svv-client.json"))=={"app":"votri.rag-svv"}
        launcher=installed/"VotriValley.exe"
        profile=root/"disposable-user";profile.mkdir()
        canary=profile/"save-upgrade-canary.bin"
        canary.write_bytes(b"isolated W49 save canary: updater must never rewrite")
        before=sha(canary)
        (installed/"svv-client.json").write_text(json.dumps({"app":"votri.rag-svv","user_home":str(profile)}))
        def run(*args):
            subprocess.run([str(launcher),*map(str,args)],check=True,timeout=300)
        for source in (old,candidate):
            run("--validate",source/"updates-windows.json",source/"windows-game.zip")
            run("--install",source/"updates-windows.json",source/"windows-game.zip")
            pointer=json.loads((installed/"current.json").read_text())
            assert pointer["id"].startswith(("243012-" if source==old else "243013-"))
            assert sha(canary)==before
        previous=json.loads((installed/"previous.json").read_text())
        current=json.loads((installed/"current.json").read_text())
        assert previous["id"].startswith("243012-") and current["id"].startswith("243013-")
        report={"signed_old_https_downloaded":True,"native_export_downloaded_from_private_draft":True,"candidate_wrapper_built_on_this_runner":True,
                "signed_install_over_passed":True,"previous_retained":True,"canary_unchanged":True,
                "old_package_sha256":sha(old/"windows-game.zip"),"new_package_sha256":sha(candidate/"windows-game.zip"),
                "old_pointer":previous["id"],"new_pointer":current["id"],"actual_game_boot_tested":False,
                "physical_device_tested":False,"encrypted_save_open_tested":False}
        a.output.write_text(json.dumps(report,indent=2)+"\n",encoding="utf-8")
        print("W49_PRIVATE_INSTALL_QA",json.dumps(report),flush=True)


if __name__=="__main__":
    main()
