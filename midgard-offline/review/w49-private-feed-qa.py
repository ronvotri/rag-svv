"""Test the actual Godot updater HTTPRequest and SHA path on private signed bytes.

Local ephemeral TLS certificate is explicitly trusted only by the QA request.
The real release key signs exact package hashes with temporary loopback URLs;
these temporary manifests, keys and URLs are never uploaded. No production
config or Android installer is modified or used.
"""
from pathlib import Path
import argparse
import datetime
import importlib.util
import ipaddress
import json
import os
import shutil
import ssl
import subprocess
import sys
import tempfile
from functools import partial
from http.server import ThreadingHTTPServer, SimpleHTTPRequestHandler
from threading import Thread
from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import rsa
from cryptography.x509.oid import NameOID

ROOT=Path(__file__).resolve().parents[1]


def load(name):
    spec=importlib.util.spec_from_file_location(name,ROOT/"tools"/(name+".py"))
    mod=importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


class Quiet(SimpleHTTPRequestHandler):
    def log_message(self,*args):
        pass


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--folder",type=Path,required=True)
    parser.add_argument("--output",type=Path,required=True)
    args=parser.parse_args()
    folder=args.folder.resolve(strict=True)
    cloud=load("cloud-build-original")
    cfg=json.loads((ROOT/"config/cloud-tools.json").read_text())
    release=load("client-update-release")
    with tempfile.TemporaryDirectory(prefix="w49-private-feed-") as temp:
        work=Path(temp)
        archive=cloud.download(cfg["godot_linux"],work/"godot.zip")
        cloud.extract_safe(archive,work/"godot")
        godot=cloud.executable(work/"godot","godot")
        assert subprocess.check_output([str(godot),"--version"],text=True).strip().startswith(cfg["godot_version"]+".")
        project=work/"project";project.mkdir()
        addons=project/"addons/svv_offline";addons.mkdir(parents=True)
        for name in ("client_updates.gd","client_update_manifest.gd","client_update_android.gd","client_update_delta.gd"):
            shutil.copy2(ROOT/"original-addons"/name,addons/name)
        shutil.copy2(ROOT/"config/client-update-public.pem",addons/"client-update-public.pem")
        shutil.copy2(ROOT/"review/w49-updater-network-fixture.gd",project/"qa_updater.gd")
        shutil.copy2(ROOT/"review/w49-updater-network-probe.gd",project/"probe.gd")
        (project/"project.godot").write_text('[application]\nconfig/name="W49 private feed QA"\n[rendering]\nrenderer/rendering_method="gl_compatibility"\n',encoding="utf-8")
        key=rsa.generate_private_key(public_exponent=65537,key_size=2048)
        name=x509.Name([x509.NameAttribute(NameOID.COMMON_NAME,"W49 isolated QA")])
        now=datetime.datetime.now(datetime.timezone.utc)
        cert=(x509.CertificateBuilder().subject_name(name).issuer_name(name).public_key(key.public_key())
              .serial_number(x509.random_serial_number()).not_valid_before(now-datetime.timedelta(minutes=5))
              .not_valid_after(now+datetime.timedelta(hours=4))
              .add_extension(x509.BasicConstraints(ca=True,path_length=0),critical=True)
              .add_extension(x509.SubjectAlternativeName([x509.IPAddress(ipaddress.ip_address("127.0.0.1"))]),critical=False)
              .sign(key,hashes.SHA256()))
        pem=project/"qa-ca.pem";pem.write_bytes(cert.public_bytes(serialization.Encoding.PEM))
        tlskey=work/"tls.pem";tlskey.write_bytes(key.private_bytes(serialization.Encoding.PEM,serialization.PrivateFormat.PKCS8,serialization.NoEncryption()));tlskey.chmod(0o600)
        signer=work/"signer.pem";signer.write_text(os.environ["SIGN_PEM"]);signer.chmod(0o600)
        serve=work/"feed";serve.mkdir()
        with ThreadingHTTPServer(("127.0.0.1",0),partial(Quiet,directory=str(serve))) as server:
            context=ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
            context.load_cert_chain(str(pem),str(tlskey))
            server.socket=context.wrap_socket(server.socket,server_side=True)
            url=f"https://127.0.0.1:{server.server_port}"
            config={"download_root":str(work/"downloads")}
            for platform,asset in (("windows","windows-game.zip"),("android","VotriValley-Android.apk")):
                (serve/asset).symlink_to(folder/asset)
                manifest=serve/f"updates-{platform}.json"
                release.sign(argparse.Namespace(key=signer,package=folder/asset,output=manifest,platform=platform,
                    sequence=243014,version="0.3.6.1-vv49-beta4",url=url+"/"+asset))
                config[platform]=url+"/"+manifest.name
            signer.unlink()
            (project/"qa-feed.json").write_text(json.dumps(config),encoding="utf-8")
            thread=Thread(target=server.serve_forever,daemon=True);thread.start()
            try:
                env=dict(os.environ);env.pop("SIGN_PEM",None)
                result=subprocess.run([str(godot),"--headless","--path",str(project),"--script","res://probe.gd"],
                                      env=env,capture_output=True,text=True,encoding="utf-8",errors="replace",timeout=3700)
            finally:
                server.shutdown();thread.join()
        markers=[line for line in result.stdout.splitlines() if line.startswith("W49_FEED ")]
        print("\n".join(markers),flush=True)
        passed=(result.returncode==0 and "SCRIPT ERROR:" not in result.stdout+result.stderr
                and "W49_FEED COMPLETE errors=0" in markers
                and all(any(line.startswith("W49_FEED PASS "+p+" ") for line in markers) for p in ("windows","android")))
        args.output.write_text(json.dumps({"passed":passed,"scope":"actual Godot HTTPRequest check, TLS, signed test manifest, exact full package download, hash, partial rejection and reuse; isolated simulated platform directory and world gate","markers":markers,
            "stable_feed_tested":False,"native_installer_tested":False,"physical_device_tested":False},indent=2)+"\n")
        if not passed:
            print(result.stderr[-3000:],flush=True)
            raise ValueError("Private signed updater network acceptance failed")


if __name__=="__main__":
    main()
