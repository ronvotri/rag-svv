#!/usr/bin/env python3
"""Create signed client-update envelopes locally. Never uploads or deploys."""
from pathlib import Path
import argparse
import base64
import hashlib
import json
import re
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import padding, rsa

ROOT = Path(__file__).resolve().parents[1]
APP = "votri.rag-svv"


def keygen(private, public):
    private, public = Path(private), Path(public)
    if private.exists() or public.exists():
        raise ValueError("Existing signing identity must never be replaced")
    if not private.resolve().is_relative_to((ROOT / "work").resolve()):
        raise ValueError("Private key must stay in ignored work/; never Git")
    private.parent.mkdir(parents=True, exist_ok=True)
    public.parent.mkdir(parents=True, exist_ok=True)
    key = rsa.generate_private_key(public_exponent=65537, key_size=3072)
    private.write_bytes(key.private_bytes(serialization.Encoding.PEM, serialization.PrivateFormat.PKCS8, serialization.NoEncryption()))
    public.write_bytes(key.public_key().public_bytes(serialization.Encoding.PEM, serialization.PublicFormat.SubjectPublicKeyInfo))
    numbers = key.public_key().public_numbers()
    b64 = lambda n: base64.b64encode(n.to_bytes((n.bit_length() + 7) // 8, "big")).decode()
    public.with_suffix(".xml").write_text("<RSAKeyValue><Modulus>" + b64(numbers.n) + "</Modulus><Exponent>" + b64(numbers.e) + "</Exponent></RSAKeyValue>", encoding="ascii")
    print("Created update signing identity; private key remains local")


def sign(args):
    if args.sequence < 1 or not re.fullmatch(r"[A-Za-z0-9_.-]{1,64}", args.version):
        raise ValueError("Invalid release version/sequence")
    package = args.package.resolve(strict=True)
    if package.suffix.lower() != (".zip" if args.platform == "windows" else ".apk"):
        raise ValueError("Wrong package type")
    if not args.url.startswith("https://"):
        raise ValueError("Release packages require HTTPS")
    with package.open("rb") as file:
        digest = hashlib.file_digest(file, "sha256").hexdigest()
    payload = {"schema": 1, "app": APP, "channel": "stable", "sequence": args.sequence,
               "version": args.version, "platform": args.platform, "url": args.url,
               "size": package.stat().st_size, "sha256": digest,
               "entry": "Game.exe" if args.platform == "windows" else "com.votrivalley.midgardsvvoffline"}
    if not 0 < payload["size"] <= 2 * 1024**3:
        raise ValueError("Package outside client limits")
    raw = json.dumps(payload, separators=(",", ":"), sort_keys=True).encode()
    key = serialization.load_pem_private_key(args.key.read_bytes(), password=None)
    trusted = serialization.load_pem_public_key((ROOT / "config/client-update-public.pem").read_bytes())
    if not isinstance(key, rsa.RSAPrivateKey) or key.key_size != 3072 or key.public_key().public_numbers() != trusted.public_numbers():
        raise ValueError("Signing key differs from the identity pinned in installed clients")
    signature = key.sign(raw, padding.PKCS1v15(), hashes.SHA256())
    envelope = {"payload": base64.b64encode(raw).decode(), "signature": base64.b64encode(signature).decode()}
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(envelope, separators=(",", ":")), encoding="utf-8")
    print(json.dumps({"version": args.version, "sequence": args.sequence, "sha256": digest, "published": False}))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)
    init = sub.add_parser("keygen")
    init.add_argument("--private", type=Path, required=True)
    init.add_argument("--public", type=Path, required=True)
    release = sub.add_parser("sign")
    for name in ("key", "package", "output"):
        release.add_argument("--" + name, type=Path, required=True)
    release.add_argument("--platform", choices=("windows", "android"), required=True)
    release.add_argument("--sequence", type=int, required=True)
    release.add_argument("--version", required=True)
    release.add_argument("--url", required=True)
    args = parser.parse_args()
    keygen(args.private, args.public) if args.command == "keygen" else sign(args)
