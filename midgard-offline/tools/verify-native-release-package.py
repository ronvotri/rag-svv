"""Fail-closed audit of exact native artifacts before sharing publicly."""
from pathlib import Path
import argparse
import base64
import hashlib
import json
import zipfile
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import padding

ROOT=Path(__file__).resolve().parents[1]


def verify(folder, commit):
    c=json.loads((ROOT/"config/client-updates.json").read_text())
    pin=json.loads((ROOT/"config/android-signing-public.json").read_text())
    public=serialization.load_pem_public_key((ROOT/"config/client-update-public.pem").read_bytes())
    for platform, package, report, profile, entry in [
        ("windows","windows-game.zip","WINDOWS_NATIVE_BUILD.json","profile_offline_test","Game.exe"),
        ("android","VotriValley-Android.apk","NATIVE_BUILD.json","profile_offline",pin["package_id"])]:
        proof=json.loads((folder/report).read_text())
        assert proof["commit"]==commit and proof["target"]==platform
        assert proof["sequence"]==c["sequence"] and proof["version"]==c["version"]
        assert proof["native_profile"]==profile and proof["save_namespace"]==pin["save_namespace"]
        assert all(proof.get(key) is True for key in ("wave46_native_release","legacy_migration_passed","friend_integration_passed","guest_rescue_and_save_passed","friend_probes_removed"))
        assert proof.get("native_fullscreen_startup") is True and proof.get("native_fullscreen_mode") == 3
        assert proof.get("android_immersive_mode") is (platform == "android")
        assert proof.get("windows_fullscreen_toggle") is (platform == "windows")
        env=json.loads((folder/("updates-"+platform+".json")).read_text())
        raw=base64.b64decode(env["payload"],validate=True)
        public.verify(base64.b64decode(env["signature"],validate=True),raw,padding.PKCS1v15(),hashes.SHA256())
        payload=json.loads(raw)
        path=folder/package
        with path.open("rb") as stream:
            digest=hashlib.file_digest(stream,"sha256").hexdigest()
        assert payload=={"schema":1,"app":"votri.rag-svv","channel":"stable","sequence":c["sequence"],"version":c["version"],"platform":platform,
            "url":"https://github.com/ronvotri/rag-svv/releases/download/native-client-"+str(c["sequence"])+"/"+package,
            "size":path.stat().st_size,"sha256":digest,"entry":entry}
        if platform=="android":
            identity=json.loads((folder/"ANDROID_UPDATE_IDENTITY.json").read_text())
            assert identity["package_id"]==pin["package_id"] and identity["signer_certificate_sha256"]==pin["signer_certificate_sha256"]
            assert identity["save_profile"]==pin["save_profile"] and identity["save_namespace"]==pin["save_namespace"]
            assert identity["version_code"]==c["sequence"] and identity["apk_sha256"]==digest
        else:
            with zipfile.ZipFile(folder/"VotriValley-PC.zip") as archive:
                names=archive.namelist()
                assert "VotriValley.exe" in names and "svv-client.json" in names and "current.json" in names
                assert json.loads(archive.read("svv-client.json"))=={"app":"votri.rag-svv"}
                assert any(name.startswith("versions/") and name.endswith("/Game.exe") for name in names)
                assert any(name.startswith("versions/") and name.endswith("/Game.pck") for name in names)
        print("NATIVE_SIGNED_RELEASE_ACCEPTED",platform,c["sequence"],flush=True)


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--folder",type=Path,required=True)
    p.add_argument("--commit",required=True)
    a=p.parse_args()
    verify(a.folder,a.commit)
