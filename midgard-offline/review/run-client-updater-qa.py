"""Small updater-only native fixture: signed install, update, rollback, Save canary.

No gameplay loop or real player profiles. The fake game confirms launcher boot.
"""
from pathlib import Path
import base64
import hashlib
import importlib.util
import json
import os
import shutil
import subprocess
import tempfile
import uuid
import zipfile
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import padding, rsa

ROOT = Path(__file__).resolve().parents[1]


def main():
    work = ROOT / "work/client-updates" / ("qa-" + uuid.uuid4().hex[:10])
    work.mkdir(parents=True)
    key = rsa.generate_private_key(public_exponent=65537, key_size=3072)
    numbers = key.public_key().public_numbers()
    b64 = lambda n: base64.b64encode(n.to_bytes((n.bit_length() + 7) // 8, "big")).decode()
    xml = work / "public.xml"
    xml.write_text('<RSAKeyValue><Modulus>' + b64(numbers.n) + '</Modulus><Exponent>' + b64(numbers.e) + '</Exponent></RSAKeyValue>')
    pem = work / "public.pem"
    pem.write_bytes(key.public_key().public_bytes(serialization.Encoding.PEM, serialization.PublicFormat.SubjectPublicKeyInfo))
    spec = importlib.util.spec_from_file_location("launcher_build", ROOT / "tools/build-client-launcher.py")
    builder = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(builder)
    launcher = work / "VotriValley.exe"
    builder.build(launcher, xml)
    canary = work / "user-data/profile_offline_test.canary"
    canary.parent.mkdir()
    canary.write_bytes(b"existing encrypted-save canary; updater must not touch this")
    (work / "svv-client.json").write_text(json.dumps({"app": "votri.rag-svv", "user_home": str(canary.parent)}))
    with tempfile.TemporaryDirectory(prefix="svv-updater-fixture-") as folder:
        stage = Path(folder)
        (stage / "Game.cs").write_text('''using System; using System.IO; using System.Threading;
class Fixture { static void Main() { var token=Environment.GetEnvironmentVariable("SVV_UPDATE_BOOT_TOKEN");
if (!String.IsNullOrEmpty(token)) File.WriteAllText(Path.Combine(AppDomain.CurrentDomain.BaseDirectory,"boot-"+token+".ok"),"ready");
Thread.Sleep(String.IsNullOrEmpty(token)?1500:200); } }''')
        compiler = Path(os.environ.get("WINDIR", "C:/Windows")) / "Microsoft.NET/Framework64/v4.0.30319/csc.exe"
        subprocess.run([str(compiler), "/nologo", "/out:Game.exe", "Game.cs"], cwd=stage, check=True)
        game = (stage / "Game.exe").read_bytes()
    def package(sequence, bad_path=None):
        archive = work / (str(sequence) + ("bad" if bad_path else "") + ".zip")
        with zipfile.ZipFile(archive, "w", zipfile.ZIP_DEFLATED) as out:
            out.writestr("Game.exe", game)
            out.writestr("Game.pck", b"fake fixture pack")
            if bad_path:
                out.writestr(bad_path, b"must be rejected")
        data = {"schema": 1, "app": "votri.rag-svv", "channel": "stable", "platform": "windows",
                "sequence": sequence, "version": "fixture." + str(sequence), "url": "https://example.com/game.zip",
                "entry": "Game.exe", "size": archive.stat().st_size,
                "sha256": hashlib.sha256(archive.read_bytes()).hexdigest()}
        raw = json.dumps(data, sort_keys=True, separators=(",", ":")).encode()
        manifest = archive.with_suffix(".json")
        manifest.write_text(json.dumps({"payload": base64.b64encode(raw).decode(),
            "signature": base64.b64encode(key.sign(raw, padding.PKCS1v15(), hashes.SHA256())).decode()}))
        return manifest, archive
    results = {}
    def run(*args):
        return subprocess.run([str(launcher), *map(str,args)], timeout=30).returncode
    first, zip1 = package(1)
    second, zip2 = package(2)
    results["first_signed_install"] = run("--install", first, zip1) == 0
    pointer1 = (work / "current.json").read_bytes()
    old = work / "versions" / json.loads(pointer1)["id"] / "Game.exe"
    process = subprocess.Popen([str(old)])
    results["update_waits_and_restarts"] = run("--apply", second, zip2, process.pid) == 0
    pointer2 = (work / "current.json").read_bytes()
    results["new_pointer_selected"] = pointer2 != pointer1
    results["automatic_downgrade_rejected"] = run("--install", first, zip1) != 0 and (work / "current.json").read_bytes() == pointer2
    new = work / "versions" / json.loads(pointer2)["id"] / "Game.exe"
    process = subprocess.Popen([str(new)])
    results["rollback_restarts_previous"] = run("--rollback", process.pid) == 0 and (work / "current.json").read_bytes() == pointer1
    results["update_after_rollback"] = run("--install", second, zip2) == 0 and (work / "current.json").read_bytes() == pointer2
    tampered = work / "tampered.json"
    env = json.loads(second.read_text()); env["payload"] = env["payload"][:-4] + "AAAA"
    tampered.write_text(json.dumps(env))
    results["bad_signature_rejected"] = run("--validate", tampered, zip2) != 0
    short = work / "truncated.zip"; short.write_bytes(zip2.read_bytes()[:-10])
    results["partial_download_rejected"] = run("--validate", second, short) != 0
    for index, name in enumerate(("../outside.txt", "user-data/profile.dat", "dir/../../escape", "Game.exe:stream")):
        manifest, archive = package(10 + index, name)
        results["reject_path_" + str(index)] = run("--install", manifest, archive) != 0
    results["rejected_updates_keep_pointer"] = (work / "current.json").read_bytes() == pointer2
    results["save_canary_unchanged"] = canary.read_bytes() == b"existing encrypted-save canary; updater must not touch this"
    (work / "report.json").write_text(json.dumps(results, indent=2))
    print(json.dumps({"passed": all(results.values()), "checks": results, "report": str(work / "report.json")}, ensure_ascii=True))
    return 0 if all(results.values()) else 1


if __name__ == "__main__":
    raise SystemExit(main())
