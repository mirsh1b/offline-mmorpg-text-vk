#!/usr/bin/env python3
"""Fail-closed release metadata, artifact and public-channel operations.

No external dependencies. Every download starts at an exact public repository
endpoint; API authorization is never forwarded to a public asset host.
"""
from __future__ import annotations

import argparse
import base64
import datetime as dt
import hashlib
import json
import os
from pathlib import Path
import re
import struct
import subprocess
import sys
import time
from dataclasses import dataclass
from urllib.error import HTTPError, URLError
from urllib.parse import urlsplit
from urllib.request import build_opener, HTTPRedirectHandler, Request

REPO = "mirsh1b/offline-mmorpg-text-vk"
API = f"https://api.github.com/repos/{REPO}"
RELEASE_BASE = f"https://github.com/{REPO}/releases"
STABLE_MANIFEST = RELEASE_BASE + "/latest/download/update.json"
BETA_BRANCH = "beta-channel"
BETA_MANIFEST = f"https://raw.githubusercontent.com/{REPO}/refs/heads/{BETA_BRANCH}/update.json"
FILES = {"game": "Rubezh.exe", "launcher": "RubezhLauncher.exe"}
MAX_ASSET = 1 << 30
MAX_MANIFEST = 262144
# Deliberately a conservative production subset of SemVer 2, matching the
# launcher parser. Prerelease numbers are independent per component.
CORE = r"(?:0|[1-9][0-9]{0,8})"
VERSION = rf"{CORE}\.{CORE}\.{CORE}(?:-beta\.[1-9][0-9]{{0,8}})?"
VERSION_RE = re.compile(VERSION)
TAG_RE = re.compile(rf"(?P<channel>release|beta)-v(?P<game>{VERSION})-launcher-v(?P<launcher>{VERSION})")
HEX = re.compile(r"[0-9a-f]{64}")
SHA_RE = re.compile(r"[0-9a-f]{40}")
CDN_HOSTS = {"release-assets.githubusercontent.com", "objects.githubusercontent.com",
             "github-releases.githubusercontent.com"}
BUNDLE_FILES = {"Rubezh.exe", "RubezhLauncher.exe", "update.json", "release-notes.md", "build-info.json"}


class ReleaseError(RuntimeError):
    pass


def require(condition: bool, message: str) -> None:
    if not condition:
        raise ReleaseError(message)


def strict_json(raw: bytes) -> dict:
    require(len(raw) <= MAX_MANIFEST, "JSON document is too large")
    def pairs(items):
        d = {}
        for key, value in items:
            require(key not in d, f"Duplicate JSON key: {key}")
            d[key] = value
        return d
    def invalid_constant(value):
        raise ReleaseError(f"Invalid JSON number: {value}")
    try:
        result = json.loads(raw.decode("utf-8"), object_pairs_hook=pairs, parse_constant=invalid_constant)
    except (UnicodeError, ValueError) as exc:
        raise ReleaseError("Invalid UTF-8/JSON") from exc
    require(isinstance(result, dict), "JSON root must be an object")
    return result


def json_bytes(data: dict) -> bytes:
    return (json.dumps(data, ensure_ascii=False, indent=2, allow_nan=False) + "\n").encode("utf-8")


def sha256_file(path: Path) -> str:
    with path.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()


def version_key(value: str, channel: str | None = None) -> tuple:
    require(isinstance(value, str) and VERSION_RE.fullmatch(value) is not None, f"Invalid release version: {value!r}")
    core, sep, pre = value.partition("-beta.")
    if channel is not None:
        require(bool(sep) == (channel == "beta"), f"Version {value} belongs to the wrong channel")
    return (*map(int, core.split(".")), 0 if sep else 1, int(pre) if sep else 0)


def tag_for(channel: str, versions: dict) -> str:
    require(channel in ("stable", "beta"), "Unknown channel")
    for kind in FILES:
        version_key(versions[kind], channel)
    tag = f"{'release' if channel == 'stable' else 'beta'}-v{versions['game']}-launcher-v{versions['launcher']}"
    require(len(tag) <= 80 and TAG_RE.fullmatch(tag) is not None, "Unsafe release tag")
    return tag


def check_tag(tag: str, channel: str | None = None) -> re.Match:
    require(isinstance(tag, str) and len(tag) <= 80, "Invalid release tag")
    match = TAG_RE.fullmatch(tag)
    require(match is not None, "Tag is not a versioned Rubezh release")
    actual_channel = "stable" if match["channel"] == "release" else "beta"
    if channel:
        require(channel == actual_channel, "Tag belongs to the wrong channel")
    for kind in FILES:
        version_key(match[kind], actual_channel)
    return match


def versioned_url(tag: str, filename: str) -> str:
    check_tag(tag)
    require(filename in {*FILES.values(), "update.json"}, "Invalid release filename")
    return f"{RELEASE_BASE}/download/{tag}/{filename}"


def validate_asset(spec: dict, kind: str, channel: str) -> None:
    require(isinstance(spec, dict) and set(spec) == {"version", "url", "sha256", "size_bytes"}, "Invalid asset fields")
    version_key(spec["version"], channel)
    require(type(spec["size_bytes"]) is int and 128 <= spec["size_bytes"] <= MAX_ASSET, "Invalid asset size")
    require(isinstance(spec["sha256"], str) and HEX.fullmatch(spec["sha256"]) is not None, "Invalid SHA-256")
    url = spec["url"]
    require(isinstance(url, str) and url.startswith(RELEASE_BASE + "/download/"), "Asset URL must be a versioned repository release")
    tail = url[len(RELEASE_BASE + "/download/") :].split("/")
    require(len(tail) == 2 and tail[1] == FILES[kind], "Asset name/path must be exact")
    match = check_tag(tail[0], channel)
    require(match[kind] == spec["version"], "Asset version does not match its immutable tag")


def validate_changelog(changes: list, *, nonempty: bool = True) -> None:
    require(isinstance(changes, list) and (1 if nonempty else 0) <= len(changes) <= 30, "Invalid changelog length")
    for row in changes:
        require(isinstance(row, dict) and set(row) == {"title", "body", "date"}, "Invalid changelog fields")
        for field, limit in (("title", 160), ("body", 5000), ("date", 10)):
            text = row[field]
            require(isinstance(text, str) and 1 <= len(text) <= limit and text.strip() and "\0" not in text, f"Invalid changelog {field}")
        try:
            require(dt.date.fromisoformat(row["date"]).isoformat() == row["date"], "Invalid changelog date")
        except ValueError as exc:
            raise ReleaseError("Invalid changelog date") from exc


def validate_manifest(data: dict, channel: str) -> dict:
    require(isinstance(data, dict) and set(data) == {"schema", "game", "launcher", "changelog"}, "Invalid manifest fields")
    require(type(data["schema"]) is int and data["schema"] == 1, "Unsupported manifest schema")
    for kind in FILES:
        validate_asset(data[kind], kind, channel)
    validate_changelog(data["changelog"])
    require(len(json_bytes(data)) <= MAX_MANIFEST, "Manifest exceeds launcher limit")
    return data


def changed_components(versions: dict, channel: str, previous: dict | None) -> set[str]:
    tag_for(channel, versions)
    if previous is None:
        return set(FILES)
    validate_manifest(previous, channel)
    changed = set()
    for kind in FILES:
        old = version_key(previous[kind]["version"], channel)
        new = version_key(versions[kind], channel)
        require(new >= old, f"Refusing a {kind} downgrade")
        if new > old:
            changed.add(kind)
    require(bool(changed), "No component version increased; never overwrite a release")
    return changed


def verify_exe(path: Path) -> None:
    # A Godot standalone Windows x64 export has both PE32+ and its embedded
    # Godot PCK trailer (length + GDPC magic). Reject ZIPs, bare templates,
    # separate .pck exports and other architectures before packaging.
    require(path.is_file() and not path.is_symlink(), f"Missing regular binary: {path.name}")
    size = path.stat().st_size
    require(128 <= size <= MAX_ASSET, f"Invalid binary size: {path.name}")
    with path.open("rb") as f:
        head = f.read(64)
        require(head[:2] == b"MZ" and len(head) == 64, "Not a Windows executable")
        offset = struct.unpack_from("<I", head, 0x3C)[0]
        require(64 <= offset <= size - 26, "Invalid PE header offset")
        f.seek(offset)
        pe = f.read(26)
        require(pe[:4] == b"PE\0\0" and struct.unpack_from("<H", pe, 4)[0] == 0x8664
                and struct.unpack_from("<H", pe, 24)[0] == 0x20B, "Binary is not Windows x64 PE32+")
        f.seek(-12, os.SEEK_END)
        pack_size, magic = struct.unpack("<Q4s", f.read(12))
        require(magic == b"GDPC" and 64 <= pack_size < size - 12 - offset - 26, "Missing or invalid embedded PCK")
        f.seek(size - 12 - pack_size)
        require(f.read(4) == b"GDPC", "Embedded PCK header missing")


def verify_spec(path: Path, spec: dict) -> None:
    verify_exe(path)
    require(path.stat().st_size == spec["size_bytes"], f"Wrong asset size: {path.name}")
    require(sha256_file(path) == spec["sha256"], f"Wrong asset SHA-256: {path.name}")


def build_manifest(channel: str, versions: dict, changes: list, files: Path,
                   previous: dict | None = None) -> dict:
    tag = tag_for(channel, versions)
    changed = changed_components(versions, channel, previous)
    result = {"schema": 1}
    for kind, name in FILES.items():
        path = files / name
        if kind in changed:
            verify_exe(path)
            result[kind] = {"version": versions[kind], "url": versioned_url(tag, name),
                            "sha256": sha256_file(path), "size_bytes": path.stat().st_size}
        else:
            assert previous is not None
            verify_spec(path, previous[kind])
            # Reuse the exact verified URL+hash+size when this component's
            # version is unchanged. The later tag also carries identical bytes.
            result[kind] = previous[kind].copy()
    result["changelog"] = changes
    return validate_manifest(result, channel)


def read_config(root: Path, channel: str) -> tuple[dict, list]:
    require(channel in ("stable", "beta"), "Unknown channel")
    config = strict_json((root / "release" / "channels.json").read_bytes())
    require(set(config) == {"stable", "beta"}, "Invalid release channels")
    row = config[channel]
    require(isinstance(row, dict) and set(row) == {"enabled", "game", "launcher", "changelog"}, "Invalid channel spec")
    require(row["enabled"] is True, f"{channel} publication is disabled in this reviewed source")
    versions = {kind: row[kind] for kind in FILES}
    tag_for(channel, versions)
    validate_changelog(row["changelog"])
    return versions, row["changelog"]


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


OPENER = build_opener(NoRedirect())


def api(path: str, *, token: str | None, method: str = "GET", data: dict | None = None,
        missing_ok: bool = False) -> dict | None:
    require(path.startswith("/") and not path.startswith("//") and ".." not in path, "Invalid API path")
    url = API + path
    headers = {"Accept": "application/vnd.github+json", "User-Agent": "rubezh-release/1", "X-GitHub-Api-Version": "2022-11-28"}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    raw = None if data is None else json_bytes(data)
    if raw is not None:
        headers["Content-Type"] = "application/json"
    try:
        with OPENER.open(Request(url, data=raw, headers=headers, method=method), timeout=30) as reply:
            # API release metadata can exceed manifest size, but bound it.
            response = reply.read(4 * MAX_MANIFEST + 1)
            require(len(response) <= 4 * MAX_MANIFEST, "GitHub API response too large")
            return json.loads(response.decode("utf-8"))
    except HTTPError as exc:
        if exc.code == 404 and missing_ok and method == "GET":
            return None
        # Do not log request headers, signed URLs or secrets.
        raise ReleaseError(f"GitHub API {method} {path}: HTTP {exc.code}") from exc
    except (URLError, ValueError) as exc:
        raise ReleaseError(f"GitHub API {method} {path}: unavailable or invalid response") from exc


def _safe_download_url(url: str, initial: str) -> bool:
    parts = urlsplit(url)
    if parts.scheme != "https" or parts.username or parts.password or parts.port is not None or parts.fragment:
        return False
    if chr(92) in url or any(ord(c) < 33 or ord(c) >= 127 for c in url):
        return False
    if url == initial:
        return True
    if initial == BETA_MANIFEST:
        return False
    if parts.hostname == "github.com" and parts.netloc == "github.com" and not parts.query:
        prefix = RELEASE_BASE + "/download/"
        if url.startswith(prefix):
            tail = url[len(prefix):].split("/")
            try:
                return len(tail) == 2 and bool(check_tag(tail[0])) and tail[1] == initial.rsplit("/", 1)[1]
            except ReleaseError:
                return False
    path_parts = parts.path.strip("/").split("/")
    if parts.netloc in CDN_HOSTS and parts.query and len(path_parts) == 3:
        return (path_parts[0] in ("github-production-release-asset", "github-production-release-asset-2e65be")
                and path_parts[1].isdigit() and re.fullmatch(r"[a-zA-Z0-9-]{1,96}", path_parts[2]) is not None)
    return False


def public_response(initial: str):
    """No credentials. A fixed endpoint can redirect only to GitHub's release CDN."""
    require(initial in (STABLE_MANIFEST, BETA_MANIFEST) or initial.startswith(RELEASE_BASE + "/download/"), "Untrusted public download")
    if initial not in (STABLE_MANIFEST, BETA_MANIFEST):
        tail = initial[len(RELEASE_BASE + "/download/"):].split("/")
        require(len(tail) == 2 and initial == versioned_url(tail[0], tail[1]), "Untrusted versioned download")
    current = initial
    for _ in range(6):
        require(_safe_download_url(current, initial), "Unsafe release redirect")
        request = Request(current, headers={"User-Agent": "rubezh-release/1", "Cache-Control": "no-cache", "Accept-Encoding": "identity"})
        try:
            response = OPENER.open(request, timeout=60)
            require(response.status == 200, "Unexpected public download response")
            return response
        except HTTPError as exc:
            if exc.code in (301, 302, 303, 307, 308):
                require(urlsplit(current).netloc == "github.com", "Unexpected CDN or beta pointer redirect")
                location = exc.headers.get("Location", "")
                if location.startswith("/") and not location.startswith("//") and urlsplit(current).netloc == "github.com":
                    location = "https://github.com" + location
                current = location
                continue
            raise ReleaseError(f"Public release download failed (HTTP {exc.code})") from exc
        except (URLError, ValueError) as exc:
            raise ReleaseError("Public release download unavailable") from exc
    raise ReleaseError("Too many public release redirects")


def public_bytes(url: str, limit: int = MAX_MANIFEST) -> bytes:
    with public_response(url) as data:
        raw = data.read(limit + 1)
    require(0 < len(raw) <= limit, "Public manifest has an invalid size")
    return raw


def download_asset(spec: dict, kind: str, channel: str, destination: Path, *, url_override: str | None = None) -> None:
    validate_asset(spec, kind, channel)
    url = url_override or spec["url"]
    require(not destination.exists(), f"Refusing to overwrite {destination.name}")
    count = 0
    digest = hashlib.sha256()
    with public_response(url) as response, destination.open("xb") as f:
        declared = response.headers.get("Content-Length")
        if declared is not None:
            require(int(declared) == spec["size_bytes"], "Public asset Content-Length differs from manifest")
        while chunk := response.read(1024 * 1024):
            count += len(chunk)
            require(count <= spec["size_bytes"], "Public download exceeded manifest size")
            digest.update(chunk)
            f.write(chunk)
    require(count == spec["size_bytes"] and digest.hexdigest() == spec["sha256"], "Public asset SHA-256/size mismatch")
    verify_exe(destination)


@dataclass
class ChannelState:
    manifest: dict | None
    fingerprint: str | None
    branch_head: str | None = None
    file_sha: str | None = None


def channel_state(channel: str, token: str | None = None) -> ChannelState:
    if channel == "stable":
        release = api("/releases/latest", token=token, missing_ok=True)
        if release is None:
            return ChannelState(None, None)
        require(release.get("draft") is False and release.get("prerelease") is False, "Latest release is not stable")
        tag = release["tag_name"]
        check_tag(tag, channel)
        raw = public_bytes(versioned_url(tag, "update.json"))
        return ChannelState(validate_manifest(strict_json(raw), channel), hashlib.sha256(raw).hexdigest())
    require(channel == "beta", "Unknown channel")
    branch = api(f"/git/ref/heads/{BETA_BRANCH}", token=token, missing_ok=True)
    if branch is None:
        return ChannelState(None, None)
    require(branch.get("object", {}).get("type") == "commit", "Invalid beta pointer ref")
    return beta_state_at(branch["object"]["sha"], token)


def beta_state_at(head: str, token: str | None) -> ChannelState:
    require(isinstance(head, str) and SHA_RE.fullmatch(head) is not None, "Invalid beta pointer branch head")
    pointer = api(f"/contents/update.json?ref={head}", token=token)
    require(pointer is not None and pointer.get("type") == "file" and pointer.get("encoding") == "base64", "Beta channel pointer missing")
    raw = base64.b64decode(pointer["content"].replace("\n", ""), validate=True)
    file_sha = pointer["sha"]
    require(SHA_RE.fullmatch(file_sha) is not None, "Invalid beta pointer blob SHA")
    return ChannelState(validate_manifest(strict_json(raw), "beta"), hashlib.sha256(raw).hexdigest(), head, file_sha)


def state_identity(state: ChannelState) -> dict:
    return {"manifest_sha256": state.fingerprint, "branch_head": state.branch_head}


def release_notes(channel: str, changes: list) -> bytes:
    lines = ["# Рубеж — технический beta-канал" if channel == "beta" else "# Рубеж — стабильный выпуск", ""]
    if channel == "beta":
        lines += ["**Предварительный технический выпуск, не готовая игровая бета.** Незавершённые графика и интерфейс; сохранения и установка беты отдельны от стабильного канала.", ""]
    for row in changes:
        lines += [f"## {row['title']} ({row['date']})", "", row["body"], ""]
    return ("\n".join(lines) + "\n").encode("utf-8")


def write_bundle(root: Path, channel: str, files: Path, commit: str, state: ChannelState) -> None:
    require(SHA_RE.fullmatch(commit) is not None, "Invalid source commit")
    require(set(p.name for p in files.iterdir()) == set(FILES.values()), "Bundle must begin with exactly two executables")
    versions, changes = read_config(root, channel)
    manifest = build_manifest(channel, versions, changes, files, state.manifest)
    info = {"source_commit": commit, "channel": channel, "tag": tag_for(channel, versions), "previous": state_identity(state)}
    (files / "update.json").write_bytes(json_bytes(manifest))
    (files / "release-notes.md").write_bytes(release_notes(channel, changes))
    (files / "build-info.json").write_bytes(json_bytes(info))


def verify_bundle(root: Path, channel: str, files: Path, commit: str, state: ChannelState) -> tuple[dict, dict]:
    require(set(p.name for p in files.iterdir()) == BUNDLE_FILES, "Unexpected bundle files")
    require(all(p.is_file() and not p.is_symlink() for p in files.iterdir()), "Invalid bundle file")
    versions, changes = read_config(root, channel)
    info = strict_json((files / "build-info.json").read_bytes())
    expected_info = {"source_commit": commit, "channel": channel, "tag": tag_for(channel, versions), "previous": state_identity(state)}
    require(info == expected_info, "Source, tag or previous-channel state changed; rebuild before publishing")
    manifest = validate_manifest(strict_json((files / "update.json").read_bytes()), channel)
    require(manifest == build_manifest(channel, versions, changes, files, state.manifest), "Manifest or binary differs from reviewed source")
    require((files / "release-notes.md").read_bytes() == release_notes(channel, changes), "Release notes differ from reviewed source")
    return info, manifest


def run_gh(*args: str) -> None:
    subprocess.run(["gh", *args, "--repo", REPO], check=True)


def find_release(tag: str, token: str) -> dict | None:
    release = api(f"/releases/tags/{tag}", token=token, missing_ok=True)
    if release is not None:
        return release
    # Some GitHub views omit drafts from get-by-tag until publication.
    # Check the newest accessible drafts too; never create a second release
    # when a failed previous run left an incomplete one.
    rows = api("/releases?per_page=30", token=token)
    require(isinstance(rows, list), "Unexpected GitHub release list")
    matches = [row for row in rows if row.get("tag_name") == tag]
    require(len(matches) <= 1, "Duplicate release tag drafts")
    return matches[0] if matches else None


def verify_release_assets(release: dict, tag: str, files: Path, *, draft: bool, channel: str) -> None:
    require(release is not None and release.get("tag_name") == tag and release.get("draft") is draft
            and release.get("prerelease") is (channel == "beta"), "Unexpected release visibility, tag or channel")
    expected = {*FILES.values(), "update.json"}
    assets = release.get("assets", [])
    require(isinstance(assets, list) and all(isinstance(item, dict) for item in assets)
            and {item.get("name") for item in assets} == expected and len(assets) == len(expected), "Release asset list mismatch")
    for item in assets:
        path = files / item["name"]
        require(item.get("state") == "uploaded" and item.get("size") == path.stat().st_size, "Release asset upload incomplete")
        # GitHub records the digest of the bytes it actually received.
        require(item.get("digest") == "sha256:" + sha256_file(path), "GitHub release asset digest missing or different")


def remote_assets(tag: str, files: Path, token: str) -> None:
    release = find_release(tag, token)
    verify_release_assets(release, tag, files, draft=True, channel="beta" if tag.startswith("beta-") else "stable")


def write_beta_pointer(raw: bytes, previous: ChannelState, commit: str, token: str) -> None:
    # Construct one exact direct-child commit without touching any immutable
    # asset; a non-force ref update rejects a concurrently created sibling.
    current = channel_state("beta", token)
    require(state_identity(current) == state_identity(previous) and current.file_sha == previous.file_sha,
            "Beta channel moved concurrently; refusing pointer replacement")
    parent = previous.branch_head or commit
    parent_object = api(f"/git/commits/{parent}", token=token)
    base_tree = parent_object.get("tree", {}).get("sha", "")
    require(SHA_RE.fullmatch(base_tree) is not None, "Invalid prior pointer tree")
    tree = api("/git/trees", token=token, method="POST",
               data={"base_tree": base_tree, "tree": [{"path":"update.json","mode":"100644","type":"blob","content":raw.decode("utf-8")}]})
    require(SHA_RE.fullmatch(tree.get("sha", "")) is not None, "Invalid verified pointer tree")
    ready = api("/git/commits", token=token, method="POST",
                data={"message":"Advance verified Rubezh beta manifest","tree":tree["sha"],"parents":[parent]})
    head = ready.get("sha", "")
    require(SHA_RE.fullmatch(head) is not None, "Invalid verified pointer commit")
    before = channel_state("beta", token)
    require(state_identity(before) == state_identity(previous) and before.file_sha == previous.file_sha,
            "Beta channel moved concurrently; refusing pointer replacement")
    if previous.branch_head is None:
        api("/git/refs", token=token, method="POST", data={"ref":f"refs/heads/{BETA_BRANCH}","sha":head})
    else:
        api(f"/git/refs/heads/{BETA_BRANCH}", token=token, method="PATCH", data={"sha":head,"force":False})
    after = channel_state("beta", token)
    require(after.branch_head == head and after.fingerprint == hashlib.sha256(raw).hexdigest(),
            "Beta channel does not match the verified pointer commit")


def verify_public_pointer(url: str, expected: bytes) -> None:
    # GitHub's raw branch pointer can be cached for up to five minutes.
    for attempt in range(12):
        try:
            if public_bytes(url) == expected:
                return
        except ReleaseError:
            pass
        if attempt != 11:
            time.sleep(30)
    raise ReleaseError("Published update endpoint is not yet serving the verified manifest")


def retained_previous(channel: str, files: Path, current: ChannelState, token: str) -> ChannelState:
    info = strict_json((files / "build-info.json").read_bytes())
    recorded = info.get("previous")
    require(isinstance(recorded, dict) and set(recorded) == {"branch_head", "manifest_sha256"}, "Invalid retained previous channel identity")
    if recorded == state_identity(current):
        return current
    # A previous invocation may already have published the pointer but failed
    # while waiting for the public cache. Rebuild the bundle against the exact
    # prior immutable commit, never against a newer or arbitrary channel.
    require(channel == "beta" and current.fingerprint == sha256_file(files / "update.json"),
            "Previous channel state changed; do not resume")
    old_head = recorded["branch_head"]
    previous = ChannelState(None, None) if old_head is None else beta_state_at(old_head, token)
    require(recorded == state_identity(previous), "Retained previous pointer differs from original build")
    return previous


def reviewed_ref(channel: str, commit: str, token: str | None) -> None:
    require(os.environ.get("GITHUB_ACTIONS") == "true" and os.environ.get("GITHUB_REPOSITORY") == REPO,
            "Release gate is restricted to this repository's GitHub Actions")
    require(SHA_RE.fullmatch(commit) is not None and os.environ.get("GITHUB_SHA") == commit
            and os.environ.get("REVIEWED_SHA") == commit, "Exact reviewed source SHA required")
    event = os.environ.get("GITHUB_EVENT_NAME")
    ref = os.environ.get("GITHUB_REF")
    if event == "workflow_dispatch":
        require(ref == "refs/heads/main", "Manual releases must run from reviewed main")
    elif event == "create":
        branch = f"release-request/beta-{commit}"
        require(channel == "beta" and ref == f"refs/heads/{branch}",
                "Only an explicit beta request branch at the reviewed SHA may publish")
        payload_path = os.environ.get("GITHUB_EVENT_PATH", "")
        require(bool(payload_path), "Missing trusted create-event payload")
        payload = strict_json(Path(payload_path).read_bytes())
        require(payload.get("ref_type") == "branch" and payload.get("ref") == branch
                and payload.get("repository", {}).get("full_name") == REPO, "Unexpected create-event reference")
        request_ref = api(f"/git/ref/heads/{branch}", token=token)
        require(request_ref is not None and request_ref.get("object", {}).get("type") == "commit"
                and request_ref["object"]["sha"] == commit, "Approved beta request ref moved or disappeared")
    else:
        raise ReleaseError("Untrusted release trigger")
    main_ref = api("/git/ref/heads/main", token=token)
    require(main_ref is not None and main_ref.get("object", {}).get("type") == "commit"
            and main_ref["object"]["sha"] == commit, "Reviewed source is no longer exact remote main")


def publish(root: Path, channel: str, files: Path, commit: str, scratch: Path) -> None:
    token = os.environ.get("GH_TOKEN", "")
    require(bool(token), "GitHub release token missing")
    reviewed_ref(channel, commit, token)
    require(os.environ.get("WINDOWS_REVIEWED") == "true" and os.environ.get("PUBLISH_REQUESTED") == "true",
            "Windows review and explicit publication approval are required")
    require(set(p.name for p in files.iterdir()) == BUNDLE_FILES and all(p.is_file() and not p.is_symlink() for p in files.iterdir()), "Invalid retained bundle files")
    current = channel_state(channel, token)
    previous = retained_previous(channel, files, current, token)
    info, manifest = verify_bundle(root, channel, files, commit, previous)
    tag = info["tag"]
    raw = (files / "update.json").read_bytes()
    pointer_already_exact = channel == "beta" and current.fingerprint == hashlib.sha256(raw).hexdigest()
    tag_ref = api(f"/git/ref/tags/{tag}", token=token, missing_ok=True)
    existing = find_release(tag, token)
    if tag_ref is None and existing is None:
        require(not pointer_already_exact, "Exact beta pointer exists without its immutable public release")
        paths = [str(files / name) for name in (*FILES.values(), "update.json")]
        args = ["release", "create", tag, *paths, "--target", commit, "--draft", "--latest=false",
                "--title", f"Рубеж {'ТЕХНИЧЕСКАЯ БЕТА' if channel == 'beta' else 'релиз'} · {manifest['game']['version']} / Launcher {manifest['launcher']['version']}",
                "--notes-file", str(files / "release-notes.md")]
        if channel == "beta":
            args += ["--prerelease"]
        run_gh(*args)
        remote_assets(tag, files, token)
        require(state_identity(channel_state(channel, token)) == state_identity(previous), "Channel moved during publication; draft retained")
        reviewed_ref(channel, commit, token)
        run_gh("release", "edit", tag, "--draft=false", "--latest=false" if channel == "beta" else "--latest",
               "--prerelease=true" if channel == "beta" else "--prerelease=false")
    else:
        # Resume ONLY a fully public, exact beta. Drafts, orphan tags, changed
        # assets or incomplete releases cannot be edited or replaced here.
        require(channel == "beta" and tag_ref is not None and existing is not None
                and existing.get("draft") is False, "Existing release is not a complete public beta; no edits permitted")
    # Scoped repository token verifies metadata/tag identity even if the
    # anonymous GitHub API rate limit is exhausted. The public bytes below
    # are still fetched anonymously and must match the complete local bundle.
    release = api(f"/releases/tags/{tag}", token=token)
    verify_release_assets(release, tag, files, draft=False, channel=channel)
    ref = api(f"/git/ref/tags/{tag}", token=token)
    require(ref is not None and isinstance(ref.get("object"), dict), "Public release tag missing")
    obj = ref["object"]
    if obj.get("type") == "tag":
        tag_sha = obj.get("sha", "")
        require(SHA_RE.fullmatch(tag_sha) is not None, "Invalid annotated tag")
        annotated = api(f"/git/tags/{tag_sha}", token=token)
        require(annotated is not None, "Annotated release tag unavailable")
        obj = annotated.get("object", {})
    require(obj.get("type") == "commit" and obj.get("sha") == commit,
            "Public release tag does not reference the reviewed source commit")
    require(public_bytes(versioned_url(tag, "update.json")) == raw, "Versioned public manifest differs from build")
    scratch.mkdir(parents=True, exist_ok=False)
    for kind, name in FILES.items():
        # Verify the actual newly published asset, including an unchanged
        # component uploaded with its same bytes for convenient downloads.
        download_asset(manifest[kind], kind, channel, scratch / name, url_override=versioned_url(tag, name))
    if channel == "beta":
        reviewed_ref(channel, commit, token)
        actual = channel_state(channel, token)
        if actual.fingerprint != hashlib.sha256(raw).hexdigest():
            require(state_identity(actual) == state_identity(previous) and actual.file_sha == previous.file_sha,
                    "Beta channel moved during public verification; refusing pointer replacement")
            write_beta_pointer(raw, previous, commit, token)
        verify_public_pointer(BETA_MANIFEST, raw)
    else:
        verify_public_pointer(STABLE_MANIFEST, raw)
    print(f"Verified public {channel} release: {RELEASE_BASE}/tag/{tag}")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)
    exe = sub.add_parser("verify-exe")
    exe.add_argument("path", type=Path)
    gate = sub.add_parser("gate")
    gate.add_argument("--channel", choices=("stable", "beta"), required=True)
    gate.add_argument("--commit", required=True)
    pub = sub.add_parser("publish")
    pub.add_argument("--root", type=Path, required=True)
    pub.add_argument("--channel", choices=("stable", "beta"), required=True)
    pub.add_argument("--bundle", type=Path, required=True)
    pub.add_argument("--commit", required=True)
    pub.add_argument("--scratch", type=Path, required=True)
    args = parser.parse_args()
    if args.command == "verify-exe":
        verify_exe(args.path)
        print(f"PE32+ x64 / embedded PCK: {args.path.name}, {args.path.stat().st_size} bytes, sha256={sha256_file(args.path)}")
    elif args.command == "gate":
        reviewed_ref(args.channel, args.commit, os.environ.get("GH_TOKEN"))
        print("Exact reviewed main release gate passed")
    elif args.command == "publish":
        publish(args.root.resolve(), args.channel, args.bundle.resolve(), args.commit, args.scratch.resolve())


if __name__ == "__main__":
    try:
        main()
    except (ReleaseError, OSError, subprocess.CalledProcessError, ValueError, KeyError) as exc:
        print(f"Release blocked: {exc}", file=sys.stderr)
        sys.exit(1)
