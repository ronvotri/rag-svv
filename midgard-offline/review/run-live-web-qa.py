#!/usr/bin/env python3
"""Read-only verification of published Pages bytes and isolated Chromium startup.

No game rebuild, deployment, secrets, user profile import or persistent browser
profile. Only metadata is written to the QA report. Never delete user storage.
"""
from __future__ import annotations

import argparse
from contextlib import contextmanager
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from threading import Thread
import hashlib
import json
from pathlib import Path
import re
import time
from urllib.error import HTTPError
from urllib.parse import urlsplit
from urllib.request import HTTPRedirectHandler, Request, build_opener
import uuid

ORIGIN = "https://rag-svv-web.pages.dev"
MAX_FILE = 25 * 1024 * 1024
HEX = re.compile(r"[a-f0-9]{64}")
COMMIT = re.compile(r"[a-f0-9]{40}")
SAFE_NAME = re.compile(r"[A-Za-z0-9_.-]+")
REQUIRED = {"index.html", "game.html", "index.js", "game-entry-guard.js",
            "fullscreen-toggle.js", "ragnarok-loading.jpg"}
BINARIES = {"index.pck", "index.wasm"}
# Candidate #17 had a real 850 MB temporary Chromium origin quota. The
# production worker correctly preserved its 64 MiB reserve, leaving 3 parts
# uncached. Control this variable in isolated loopback acceptance or in the
# explicitly opted-in, read-only live QA profile; never in a player browser.
CANDIDATE_QA_QUOTA = 2 * 1024 * 1024 * 1024


def require(condition, message):
    if not condition:
        raise ValueError(message)


class SameOriginRedirect(HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        target = urlsplit(newurl)
        require(target.scheme == urlsplit(ORIGIN).scheme and target.netloc == urlsplit(ORIGIN).netloc,
                "unexpected redirect outside Pages origin")
        return super().redirect_request(req, fp, code, msg, headers, newurl)


def read_public(relative, limit, *, metadata=False):
    request = Request(ORIGIN + "/" + relative, headers={
        "Accept-Encoding": "identity", "Cache-Control": "no-cache",
        "User-Agent": "Ragnarok-SVV-readonly-QA/1",
    })
    with build_opener(SameOriginRedirect()).open(request, timeout=45) as response:
        require(response.status == 200, "unexpected HTTP response")
        target = urlsplit(response.geturl())
        require(target.scheme == urlsplit(ORIGIN).scheme and target.netloc == urlsplit(ORIGIN).netloc,
                "unexpected response origin")
        data = response.read(limit + 1)
        require(len(data) <= limit, "response exceeds QA byte limit: " + relative)
        info = {"final_path": target.path, "content_type": response.headers.get("Content-Type", ""),
                "content_encoding": response.headers.get("Content-Encoding", ""),
                "content_length": response.headers.get("Content-Length", "")}
    return (data, info) if metadata else data


def validate_map(manifest, expected):
    require(isinstance(manifest, dict) and manifest.get("schema") == 1,
            "invalid asset map schema")
    require(COMMIT.fullmatch(expected) is not None, "expected full release SHA")
    require(manifest.get("version") == expected, "live asset map differs from release SHA")
    assets = manifest.get("large_assets")
    require(isinstance(assets, dict) and BINARIES <= assets.keys() and len(assets) <= 32,
            "missing streamed Godot assets")
    static = manifest.get("static_assets")
    require(isinstance(static, list) and len(static) <= 512, "missing static asset map")
    names = set()
    for row in static:
        name = row.get("name", "")
        size = row.get("size")
        require(isinstance(name, str) and SAFE_NAME.fullmatch(name) and
                not name.startswith(".") and ".." not in name and name not in names,
                "unsafe or duplicate static asset")
        require(type(size) is int and 0 <= size <= MAX_FILE and
                isinstance(row.get("sha256"), str) and HEX.fullmatch(row["sha256"]),
                "invalid static asset size or hash")
        names.add(name)
    require(REQUIRED <= names, "incomplete static game shell")
    for name, asset in assets.items():
        require(SAFE_NAME.fullmatch(name) and not name.startswith(".") and ".." not in name,
                "unsafe binary name")
        parts = asset.get("parts")
        require(isinstance(parts, list) and 0 < len(parts) <= 4096 and
                isinstance(asset.get("sha256"), str) and HEX.fullmatch(asset["sha256"]),
                "invalid binary part map")
        total = 0
        # Fixed-size parts use their ordinal. Beta5's content-defined PCK
        # parts use ordinal zero so unchanged content keeps the same URL even
        # when its position moves. Require one consistent scheme per asset.
        indexed_paths = True
        content_paths = name == "index.pck"
        for index, row in enumerate(parts):
            digest, size = row.get("sha256"), row.get("size")
            require(isinstance(digest, str) and HEX.fullmatch(digest) and
                    type(size) is int and 0 < size <= MAX_FILE, "invalid chunk metadata")
            path = row.get("path")
            indexed_paths = indexed_paths and path == f"parts/{digest}/{name}/{index:04d}.bin"
            content_paths = content_paths and path == f"parts/{digest}/{name}/0000.bin"
            require(indexed_paths or content_paths,
                    f"invalid or mixed content-addressed chunk path: {name} part {index}")
            total += size
        require(type(asset.get("size")) is int and total == asset["size"],
                "binary size differs from chunk total")
    return manifest


def verify_http(expected, report):
    raw = read_public("asset-map.json", 2 * 1024 * 1024)
    manifest = json.loads(raw)
    report["observed_version"] = manifest.get("version") if isinstance(manifest, dict) else None
    validate_map(manifest, expected)
    report["manifest_version_verified"] = True
    verified, mismatches = [], []
    for row in manifest["static_assets"]:
        try:
            # Bound reads by Pages' file cap, not the expected file length.
            # Collect the actual length/hash and canonical path on mismatch.
            payload, info = read_public(row["name"], MAX_FILE, metadata=True)
            actual_hash = hashlib.sha256(payload).hexdigest()
            if len(payload) != row["size"] or actual_hash != row["sha256"]:
                mismatches.append({"name": row["name"], "expected_size": row["size"],
                                   "observed_size": len(payload), "expected_sha256": row["sha256"],
                                   "observed_sha256": actual_hash, **info})
            else:
                verified.append(row["name"])
        except (OSError, ValueError, HTTPError) as error:
            mismatches.append({"name": row["name"], "error": str(error)[:180]})
    worker = read_public("godot-split-sw.js", 2 * 1024 * 1024)
    worker_matches = worker.startswith(("// Ragnarok Pages build: " + expected + "\n").encode())
    report.update(http_passed=not mismatches and worker_matches,
                  static_files_verified=len(verified),
                  static_file_mismatches=mismatches,
                  worker_version_verified=worker_matches,
                  split_assets={name: {"size": row["size"], "parts": len(row["parts"])}
                                for name, row in manifest["large_assets"].items()})
    return manifest


class CandidatePagesHandler(SimpleHTTPRequestHandler):
    """Local, loopback-only approximation of Pages canonical HTML redirects."""
    def do_GET(self):
        requested = urlsplit(self.path)
        if requested.path in ("/game.html", "/index.html"):
            self.send_response(308)
            self.send_header("Location", "/game" if requested.path == "/game.html" else "/")
            self.send_header("Content-Length", "0")
            self.end_headers()
            return
        if requested.path == "/game":
            self.path = "/game.html"
        super().do_GET()

    def log_message(self, *args):
        pass


@contextmanager
def candidate_origin(public):
    global ORIGIN
    public = public.resolve(strict=True)
    if not public.is_dir() or not (public / "asset-map.json").is_file():
        raise ValueError("Expected staged candidate public directory")
    old_origin = ORIGIN
    with ThreadingHTTPServer(("127.0.0.1", 0),
                             partial(CandidatePagesHandler, directory=str(public))) as server:
        ORIGIN = "http://127.0.0.1:" + str(server.server_port)
        thread = Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            yield
        finally:
            server.shutdown()
            thread.join()
            ORIGIN = old_origin


BOOT_READY = """() => {
    const canvas = document.querySelector('canvas');
    const visible = element => element && element.getClientRects().length > 0 &&
        getComputedStyle(element).visibility !== 'hidden' &&
        getComputedStyle(element).display !== 'none';
    return ['/game.html', '/game'].includes(location.pathname) &&
        !!navigator.serviceWorker.controller && !!canvas &&
        canvas.width > 0 && canvas.height > 0 && visible(canvas) &&
        !visible(document.querySelector('#status')) &&
        !visible(document.querySelector('#status-notice')) &&
        ['class_select', 'town'].includes(document.documentElement.dataset.svvEngineMenu);
}"""


def offline_marker(page):
    return page.evaluate("""async () => {
        const response = await caches.match(new URL('./__svv_offline_ready__', location.href),
            {cacheName:'svv-game-offline-metadata-v2'});
        return response ? (await response.json()).version : null;
    }""")


def cache_diagnostics(page, expected):
    # Read-only counts from the isolated test browser; never inspect saves.
    return page.evaluate("""async expected => {
        const out = {expected_version: expected};
        try {
            const response = await fetch('./asset-map.json', {cache:'no-store'});
            const manifest = await response.json();
            out.manifest_version = manifest.version;
            if (manifest.version !== expected) return out;
            const names = await caches.keys();
            out.metadata_cache_exists = names.includes('svv-game-offline-metadata-v2');
            const marker = await caches.match(new URL('./__svv_offline_ready__', location.href),
                {cacheName:'svv-game-offline-metadata-v2'});
            out.ready_version = marker ? (await marker.json()).version : null;
            const shellName = 'svv-game-shell-v2-' + expected;
            const required = (manifest.static_assets || []).filter(entry =>
                /^(?:index|game)\\.html$/.test(entry.name) ||
                /^(?:game-entry-guard|fullscreen-toggle)\\.js$/.test(entry.name) ||
                entry.name === 'ragnarok-loading.jpg' ||
                /^index(?:\\.[A-Za-z0-9_-]+)*\\.(?:js|png|ico|svg|webmanifest)$/.test(entry.name));
            out.shell = {expected: required.length, present: 0, missing: []};
            for (const entry of required) {
                const hit = names.includes(shellName) && await caches.match(
                    new URL('./' + entry.name, location.href), {cacheName:shellName});
                if (hit && hit.ok) out.shell.present++;
                else out.shell.missing.push(entry.name);
            }
            out.parts = {};
            for (const [name, asset] of Object.entries(manifest.large_assets)) {
                const row = {expected:asset.parts.length, present:0, missing:[]};
                for (let i = 0; i < asset.parts.length; i++) {
                    const part = asset.parts[i];
                    const hit = names.includes('svv-game-chunks-v1') && await caches.match(
                        new URL('./' + part.path, location.href), {cacheName:'svv-game-chunks-v1'});
                    const length = hit && hit.headers.get('content-length');
                    if (hit && hit.ok && (!length || Number(length) === part.size)) row.present++;
                    else row.missing.push(i);
                }
                out.parts[name] = row;
            }
        } catch (error) { out.cache_error_type = error.name; }
        try {
            const estimate = await navigator.storage.estimate();
            out.storage = {quota:estimate.quota, usage:estimate.usage};
        } catch (error) { out.storage_error_type = error.name; }
        return out;
    }""", expected)


def wait_offline_marker(page, expected, timeout=60):
    # Resolve each async JS read explicitly; never mistake a Promise object
    # returned by an async wait predicate for the marker itself.
    deadline = time.monotonic() + timeout
    while True:
        actual = offline_marker(page)
        if actual == expected:
            return actual
        if time.monotonic() >= deadline:
            raise ValueError("complete offline cache marker missing or wrong version")
        page.wait_for_timeout(250)


def browser_boot(context, entry, expected, phase):
    page = context.new_page()
    finished = set()
    failures = []
    errors = []
    responses = {}
    def basename(url):
        target = urlsplit(url)
        return target.path.rsplit("/", 1)[-1] if target.netloc == urlsplit(ORIGIN).netloc else ""
    def record_response(response):
        name = basename(response.url)
        if name in BINARIES:
            responses[name] = {"status": response.status, "service_worker": response.from_service_worker}
    def record_failure(request):
        name = basename(request.url)
        if name in BINARIES or name in REQUIRED or name == "game":
            failures.append({"asset": name, "reason": str(request.failure)[:180]})
    def record_finished(request):
        name = basename(request.url)
        if name in BINARIES:
            finished.add(name)
    page.on("response", record_response)
    page.on("requestfinished", record_finished)
    page.on("requestfailed", record_failure)
    page.on("pageerror", lambda error: errors.append(str(error)[:240]))
    started = time.monotonic()
    try:
        try:
            page.goto(ORIGIN + entry, wait_until="commit", timeout=60_000)
        except Exception as exc:
            # Direct-link guard can replace a document during navigation.
            # Only this expected abort is allowed; ERR_FAILED is NOT ignored.
            if "ERR_ABORTED" not in str(exc):
                raise
        page.wait_for_function(BOOT_READY, timeout=420_000)
        phase["engine_menu"] = page.evaluate("document.documentElement.dataset.svvEngineMenu")
        deadline = time.monotonic() + 20
        while not BINARIES <= finished and time.monotonic() < deadline:
            page.wait_for_timeout(100)
        require(all(responses.get(name, {}).get("status") == 200 and
                    responses[name]["service_worker"] for name in BINARIES),
                "Godot binaries were not streamed by active worker")
        # Chromium may emit ERR_ABORTED for a response after consuming the
        # advertised length. Never call that success based on a visible canvas.
        # Require a real in-engine menu and an exact complete-cache marker,
        # as well as the 200/SW response evidence and no other failed request.
        missing_finished = BINARIES - finished
        if missing_finished:
            aborted = {x["asset"] for x in failures if x["reason"] == "net::ERR_ABORTED"}
            require(missing_finished <= aborted,
                    "Godot binary requests neither finished nor reported an abort")
            phase["verified_offline_marker"] = wait_offline_marker(page, expected)
            phase["engine_and_complete_cache_verified_after_abort"] = True
        phase["binary_requestfinished_verified"] = not missing_finished
        version = page.evaluate("""async () => {
            const response = await fetch('./asset-map.json', {cache:'no-store'});
            return response.ok ? (await response.json()).version : null;
        }""")
        phase["browser_version"] = version
        require(version == expected, "active browser asset map version mismatch")
        require(not errors, "uncaught page error")
        # A deliberate entry-guard navigation may abort old HTML/JS requests.
        # Record them separately; a binary failure or ERR_FAILED is fatal.
        require(not any((x["asset"] in BINARIES and not (
                            x["reason"] == "net::ERR_ABORTED" and
                            phase.get("engine_and_complete_cache_verified_after_abort"))) or
                        "ERR_FAILED" in x["reason"] for x in failures),
                "browser asset request failed")
        phase["boot_passed"] = True
        return page
    except Exception as exc:
        phase["error"] = str(exc)[:400]
        try:
            phase["cache_diagnostics"] = cache_diagnostics(page, expected)
        except Exception as diagnostic_error:
            phase["cache_diagnostics_error"] = type(diagnostic_error).__name__
        try:
            phase["status"] = page.evaluate("""() => ({
                path:location.pathname,
                status:document.querySelector('#status')?.innerText?.slice(0,300) || '',
                notice:document.querySelector('#status-notice')?.innerText?.slice(0,300) || '',
                engineMenu:document.documentElement.dataset.svvEngineMenu || ''
            })""")
        except Exception:
            pass
        page.close()
        raise
    finally:
        phase.update(seconds=round(time.monotonic() - started, 1),
                     binary_responses=responses, binary_finished=sorted(finished),
                     request_failures=failures[:20], page_errors=errors[:10])


def candidate_quota_session(context, report, label):
    """Hold a CDP override on a dedicated blank page for this test context."""
    target = urlsplit(ORIGIN)
    local = (target.scheme == "http" and target.hostname == "127.0.0.1" and
             report["scope"] == "loopback_candidate_isolated_browser")
    opted_in_live = (ORIGIN == "https://rag-svv-web.pages.dev" and
                     report["scope"] == "published_origin_readonly_isolated_browser" and
                     report.get("live_quota_override_requested") is True)
    require(local or opted_in_live,
            "quota override requires an isolated candidate or explicitly opted-in live QA")
    anchor = context.new_page()
    session = context.new_cdp_session(anchor)
    before = session.send("Storage.getUsageAndQuota", {"origin": ORIGIN})
    session.send("Storage.overrideQuotaForOrigin",
                 {"origin": ORIGIN, "quotaSize": CANDIDATE_QA_QUOTA})
    after = session.send("Storage.getUsageAndQuota", {"origin": ORIGIN})
    profile_key = "candidate_qa_quota_profiles" if local else "live_qa_quota_profiles"
    report.setdefault(profile_key, {})[label] = {
        "original_quota": before["quota"], "original_usage": before["usage"],
        "requested_quota": CANDIDATE_QA_QUOTA, "effective_quota": after["quota"],
        "override_active": after["overrideActive"],
    }
    require(after["overrideActive"] and after["quota"] == CANDIDATE_QA_QUOTA,
            "Chromium did not apply the isolated test quota")
    # Keep both alive until context.close(); closing the CDP target earlier
    # could remove the override before a cold/warm/offline phase completes.
    return anchor, session


def verify_browser(expected, report):
    from playwright.sync_api import sync_playwright
    report["browser_phases"] = {}
    with sync_playwright() as playwright:
        browser = playwright.chromium.launch(headless=True, args=[
            "--use-angle=swiftshader", "--enable-unsafe-swiftshader",
        ])
        # Non-persistent context has no user's browser profile or save data.
        context = browser.new_context(viewport={"width": 1280, "height": 720},
                                      service_workers="allow")
        try:
            local_candidate = report["scope"] == "loopback_candidate_isolated_browser"
            controlled_quota = local_candidate or report.get("live_quota_override_requested") is True
            quota_session = candidate_quota_session(context, report, "first") if controlled_quota else None
            phases = report["browser_phases"]
            cold = phases["cold_root"] = {}
            page = browser_boot(context, "/", expected, cold)
            # The offline marker is written only after every shell/chunk is cached.
            marker = wait_offline_marker(page, expected)
            report["offline_ready_version"] = marker
            page.close()

            warm = phases["warm_direct_entry"] = {}
            page = browser_boot(context, "/game.html", expected, warm)
            marker = wait_offline_marker(page, expected)
            report["offline_ready_version"] = marker
            require(marker == expected, "complete offline cache was not observed")
            context.set_offline(True)
            # A unique nested URL bypasses the worker's single-file handler.
            # Verify actual offline network failure rather than relying on UI.
            disconnected = page.evaluate("""async path => {
                try { await fetch(path, {cache:'no-store'}); return false; }
                catch (_) { return true; }
            }""", "/__svv_qa_uncached__/" + uuid.uuid4().hex)
            report["network_disconnected_verified"] = disconnected
            require(disconnected, "browser network isolation was not established")
            page.close()
            offline = phases["offline_restart"] = {}
            page = browser_boot(context, "/", expected, offline)
            page.close()
            # A second clean profile for local candidates, not the public site.
            # A single successful download did not rule out the #13 cache race.
            # Both runs must pass; this is not a retry that masks a failure.
            if local_candidate:
                context.close()
                context = browser.new_context(viewport={"width": 1280, "height": 720},
                                              service_workers="allow")
                quota_session = candidate_quota_session(context, report, "independent")
                repeat = phases["independent_cold_root"] = {}
                page = browser_boot(context, "/", expected, repeat)
                repeat["verified_offline_marker"] = wait_offline_marker(page, expected)
                repeat["cache_diagnostics"] = cache_diagnostics(page, expected)
                require(repeat["cache_diagnostics"].get("ready_version") == expected and
                        all(row["present"] == row["expected"] and not row["missing"]
                            for row in [repeat["cache_diagnostics"].get("shell", {"present": -1, "expected": 0, "missing": []}),
                                        *repeat["cache_diagnostics"].get("parts", {}).values()]) and
                        set(repeat["cache_diagnostics"].get("parts", {})) == BINARIES,
                        "independent cold profile has missing cache entries")
                page.close()
                report["independent_cold_passed"] = True
            report["browser_startup_passed"] = True
            report["browser_offline_restart_passed"] = True
        finally:
            context.close()
            browser.close()


def self_test():
    from copy import deepcopy
    version = "a" * 40
    digest = "b" * 64
    manifest = {
        "schema": 1, "version": version,
        "static_assets": [{"name": name, "size": 1, "sha256": digest}
                          for name in sorted(REQUIRED)],
        "large_assets": {name: {"size": 6, "sha256": digest,
            "parts": [{"path": f"parts/{part_digest}/{name}/{index:04d}.bin", "size": 2,
                       "sha256": part_digest}
                      for index, part_digest in enumerate((digest, "d" * 64, "e" * 64))]}
                         for name in BINARIES},
    }
    validate_map(manifest, version)
    content_defined = deepcopy(manifest)
    for part in content_defined["large_assets"]["index.pck"]["parts"]:
        part["path"] = f"parts/{part['sha256']}/index.pck/0000.bin"
    validate_map(content_defined, version)
    mutations = [
        lambda x: x.update(version="c" * 40),
        lambda x: x["static_assets"].pop(),
        lambda x: x["static_assets"].append(x["static_assets"][0]),
        lambda x: x["large_assets"]["index.pck"].update(size=3),
        lambda x: x["large_assets"]["index.pck"]["parts"][0].update(path="../bad"),
        lambda x: x["large_assets"]["index.wasm"]["parts"][0].update(sha256="bad"),
        # The new PCK convention must not admit mixed ordinals, traversal,
        # a different hash or an all-zero WASM ordinal scheme.
        lambda x: x["large_assets"]["index.pck"]["parts"][1].update(
            path=f"parts/{'d' * 64}/index.pck/0000.bin"),
        lambda x: x["large_assets"]["index.pck"]["parts"][1].update(
            path=f"parts/{'b' * 64}/index.pck/0001.bin"),
        lambda x: x["large_assets"]["index.wasm"]["parts"][1].update(
            path=f"parts/{'d' * 64}/index.wasm/0000.bin"),
        lambda x: x["large_assets"]["index.pck"]["parts"][2].update(
            path=f"parts/{'e' * 64}/index.pck/9999.bin"),
    ]
    for mutate in mutations:
        invalid = deepcopy(manifest)
        mutate(invalid)
        try:
            validate_map(invalid, version)
        except ValueError:
            continue
        raise AssertionError("invalid asset map was accepted")
    print("LIVE_WEB_MANIFEST_SELFTEST PASS")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--expected")
    parser.add_argument("--output", type=Path,
                        default=Path("midgard-offline/work/live-web-qa.json"))
    parser.add_argument("--browser", action="store_true")
    parser.add_argument("--local-package", type=Path,
                        help="Serve a staged candidate public directory on isolated loopback only")
    parser.add_argument("--live-test-quota", action="store_true",
                        help="Explicitly apply a 2 GiB quota only to a fresh live QA Chromium context")
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args()
    if args.live_test_quota and (not args.browser or args.local_package is not None or args.self_test):
        parser.error("--live-test-quota requires --browser on the published origin only")
    if args.self_test:
        self_test()
        return
    report = {"scope": "published_origin_readonly_isolated_browser",
              "expected_version": args.expected, "http_passed": False,
              "live_quota_override_requested": args.live_test_quota,
              "browser_startup_passed": False, "browser_offline_restart_passed": False,
              "player_save_tested": False, "physical_device_tested": False,
              "gameplay_tested": False, "deployed": False, "stage": "http"}
    try:
        require(isinstance(args.expected, str) and COMMIT.fullmatch(args.expected),
                "provide the full release commit SHA")
        def verify():
            verify_http(args.expected, report)
            if args.browser:
                # Continue independent runtime diagnosis after a static mismatch,
                # but only when the expected manifest AND SW build are verified.
                require(report["worker_version_verified"], "service worker version mismatch")
                report["stage"] = "browser"
                verify_browser(args.expected, report)
            report["stage"] = "http_acceptance"
            require(report["http_passed"], "static file mismatch; see per-file diagnostics")
        if args.local_package is not None:
            report["scope"] = "loopback_candidate_isolated_browser"
            with candidate_origin(args.local_package):
                verify()
        else:
            verify()
        report["stage"] = "complete"
    except Exception as error:
        report["error_type"] = type(error).__name__
        report["error"] = str(error)[:400]
    finally:
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n",
                               encoding="utf-8")
        print(json.dumps(report, ensure_ascii=False), flush=True)
    if report["stage"] != "complete":
        raise SystemExit(1)


if __name__ == "__main__":
    main()
