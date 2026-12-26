#!/usr/bin/env python3
"""Private synthetic QA chunk custody. Never reads or edits Game save contents."""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import shutil
import sys
import tarfile

ORIGINAL_SHA = "53028577301ebf1b4a58394934abc9cd1799ff4da291ca41c834647b9589a784"
BASELINE = "2818d86f30c80dff24ff360db5aeb5658d89504f"
CHUNK = 360
REQUIRED = {
    "continuation.save", "policy-state.bin", "continuation.log.jsonl",
    "continuation.actors.jsonl", "run-start.txt", "run-exit.txt",
    "run-resources.txt", "run-console.log", "final-save-hashes.txt",
}
OPTIONAL = {"engine-pid.txt"}


def digest(file):
    h = hashlib.sha256()
    while True:
        data = file.read(1024 * 1024)
        if not data:
            return h.hexdigest()
        h.update(data)


def sha(path: Path) -> str:
    with path.open("rb") as file:
        return digest(file)


def require(ok: bool, message: str):
    if not ok:
        raise ValueError(message)


def prepare(args):
    require(args.start > 0 and args.start % CHUNK == 0, "Invalid resume index")
    require(sha(args.archive) == args.sha, "Prior Library archive bytes do not match durable receipt SHA")
    require(args.library_id.startswith("libfile"), "Actual prior Library receipt ID required")
    with tarfile.open(args.archive, "r:gz") as archive:
        members = archive.getmembers()
        names = {m.name for m in members}
        require(len(names) == len(members) and all(m.isfile() for m in members), "Only unique ordinary flat checkpoint files allowed")
        require(names == REQUIRED | {"manifest.json"} or names == REQUIRED | OPTIONAL | {"manifest.json"}, "Missing/unexpected prior checkpoint entries")
        with archive.extractfile("manifest.json") as file:
            manifest = json.load(file)
        require(manifest.get("format") == 2 and manifest.get("status") == "complete", "Incomplete/unrecognized checkpoint, cannot resume")
        require(manifest.get("source") == args.source and manifest.get("baseline") == BASELINE, "Checkpoint source mismatch")
        require(manifest.get("original_sha") == ORIGINAL_SHA and manifest.get("total_minutes") == args.total, "Wrong original checkpoint or chosen total")
        require(manifest.get("chunk_start") == args.start - CHUNK and manifest.get("chunk_end") == args.start, "Non-contiguous checkpoint")
        require(set(manifest.get("files", {})) == names - {"manifest.json"}, "Checkpoint manifest files mismatch")
        for name, info in manifest["files"].items():
            member = archive.getmember(name)
            with archive.extractfile(member) as file:
                require(member.size == info.get("bytes") and digest(file) == info.get("sha256"), f"Prior raw bytes changed: {name}")
        require(manifest["files"]["continuation.save"]["sha256"] == manifest.get("output_save_sha"), "Save hash is not bound to prior checkpoint")
        require(manifest["files"]["policy-state.bin"]["sha256"] == manifest.get("output_policy_sha"), "Policy hash is not bound to prior checkpoint")
        # Never use extractall or trust archive paths. These are the only
        # selected exact immutable inputs; raw prior evidence remains archived.
        for name in ("continuation.save", "policy-state.bin"):
            with archive.extractfile(name) as source, (args.destination / name).open("xb") as target:
                shutil.copyfileobj(source, target)
        require(sha(args.destination / "continuation.save") == manifest["output_save_sha"], "Resume input copy mismatch")
        require(sha(args.destination / "policy-state.bin") == manifest["output_policy_sha"], "Resume policy copy mismatch")
    print(manifest["output_save_sha"], manifest["output_policy_sha"])
    return 0


def pack(args):
    data = args.run / "data/godot/app_userdata/Рубеж"
    paths = {
        "continuation.save": data / "qa-a5-continuation.save",
        "policy-state.bin": data / "qa-a5-policy-state.bin",
        "continuation.log.jsonl": data / "qa-a5-continuation.log.jsonl",
        "continuation.actors.jsonl": data / "qa-a5-continuation.actors.jsonl",
        **{name: args.run / name for name in REQUIRED | OPTIONAL if not name.startswith("continuation.") and name != "policy-state.bin"},
    }
    paths = {name: p for name, p in paths.items() if p.is_file()}
    files = {name: {"bytes": p.stat().st_size, "sha256": sha(p)} for name, p in paths.items()}
    final = {}
    reason = "engine did not deliver exact successful chunk final"
    try:
        with paths["continuation.log.jsonl"].open(encoding="utf-8") as file:
            for line in file:
                row = json.loads(line)
                if row.get("type") == "final":
                    final = row["data"]
        expected = {
            "source": args.source, "baseline": BASELINE,
            "original_sha": ORIGINAL_SHA, "input_save_sha": args.input_sha,
            "prior_archive_sha": args.prior_archive_sha,
            "chunk_start": args.start, "chunk_minutes": CHUNK,
            "actual_added_minutes": args.start + CHUNK,
            "required_added_minutes": args.total,
            "chunk_complete": True, "failures": 0,
            "output_save_sha": files["continuation.save"]["sha256"],
            "output_policy_sha": files["policy-state.bin"]["sha256"],
        }
        require(args.exit_code == 0 and REQUIRED <= paths.keys(), "Nonzero exit or missing raw evidence")
        require(all(final.get(k) == v for k, v in expected.items()), "Final receipt or checkpoint SHA/time mismatch")
        require(final.get("complete") == (args.start + CHUNK == args.total), "Final cumulative completion mismatch")
        reason = ""
    except (ValueError, KeyError, OSError, TypeError) as error:
        reason = str(error)
    status = "complete" if not reason else "partial"
    manifest = {
        "format": 2, "status": status, "reason": reason,
        "source": args.source, "baseline": BASELINE, "original_sha": ORIGINAL_SHA,
        "input_save_sha": args.input_sha, "prior_archive_sha": args.prior_archive_sha,
        "prior_library_id": args.prior_library_id, "total_minutes": args.total,
        "chunk_start": args.start, "chunk_end": args.start + CHUNK if status == "complete" else None,
        "actual_added_minutes": final.get("actual_added_minutes"), "exit_code": args.exit_code,
        "output_save_sha": files.get("continuation.save", {}).get("sha256"),
        "output_policy_sha": files.get("policy-state.bin", {}).get("sha256"), "files": files,
    }
    manifest_path = args.run / "manifest.json"
    with manifest_path.open("x", encoding="utf-8") as file:
        json.dump(manifest, file, ensure_ascii=False, indent=2, sort_keys=True)
        file.write("\n")
    archive_path = args.run / f"qa-a5-v2-{args.start:04d}-{args.start+CHUNK:04d}-{status}.tar.gz"
    with tarfile.open(archive_path, "x:gz") as archive:
        archive.add(manifest_path, arcname="manifest.json", recursive=False)
        for name, path in sorted(paths.items()):
            archive.add(path, arcname=name, recursive=False)
    # Verify the packaged bytes match each raw file before upload.
    with tarfile.open(archive_path, "r:gz") as archive:
        for name, info in files.items():
            with archive.extractfile(name) as file:
                require(digest(file) == info["sha256"], f"Archive integrity mismatch: {name}")
    print(json.dumps({"status": status, "archive": str(archive_path), "archive_sha256": sha(archive_path), "archive_bytes": archive_path.stat().st_size, "manifest": manifest}, ensure_ascii=False))
    return 0 if status == "complete" else 1


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="action", required=True)
    a = sub.add_parser("prepare")
    a.add_argument("archive", type=Path); a.add_argument("sha"); a.add_argument("library_id"); a.add_argument("destination", type=Path)
    a.add_argument("source"); a.add_argument("total", type=int); a.add_argument("start", type=int)
    b = sub.add_parser("pack")
    b.add_argument("run", type=Path); b.add_argument("exit_code", type=int)
    b.add_argument("source"); b.add_argument("total", type=int); b.add_argument("start", type=int)
    b.add_argument("input_sha"); b.add_argument("prior_archive_sha"); b.add_argument("prior_library_id")
    args = parser.parse_args()
    try:
        return prepare(args) if args.action == "prepare" else pack(args)
    except (ValueError, OSError, KeyError, TypeError, tarfile.TarError) as error:
        print(f"Private checkpoint rejected: {error}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
