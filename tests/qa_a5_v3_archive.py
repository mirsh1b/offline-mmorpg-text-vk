#!/usr/bin/env python3
"""Private synthetic V3 custody, fixed one new six-hour segment only."""
from __future__ import annotations

import argparse
import json
from pathlib import Path
import tarfile

import qa_a5_chunk_archive as v2

V2_SOURCE = "3a45222d235e6db7f28553b8538953a2685af49e"
V2_ARCHIVE_SHA = "8ad731a5567a6d9f1aafb0d2e7315ea8da269ced9e29c51c0e9d8f4d94fccdd5"
V2_SAVE_SHA = "5d453b70233604c08ae77db0da57056ad354085cb14a7407cf6652be67272bab"
V2_POLICY_SHA = "252e50178ef9343c118405d87b40a41f5f8d2962b9816fd495c212d2500b1cc3"
V2_MINUTES = 1440
V2_CHECKS = 7703
V2_CONTROLLER_CHECKS = 7702
V2_RECEIPTS = 56
V2_WORLD = 5760.0
V3_MINUTES = 360
START_GUARD_KIB = 5 * 1024 * 1024
LIVE_GUARD_KIB = 3 * 1024 * 1024
REQUIRED = v2.REQUIRED | {"resource-guard.jsonl"}
OPTIONAL = v2.OPTIONAL


def require(ok, message):
    v2.require(ok, message)


def prepare(args):
    require(args.sha == V2_ARCHIVE_SHA, "Expected the exact completed V2 archive, not another horizon or a local substitute")
    # The original V2 helper checks the full immutable member/manifest chain
    # and copies only the exact Game/controller bytes, never editing either.
    v2.prepare(argparse.Namespace(start=V2_MINUTES, archive=args.archive, sha=args.sha, library_id=args.library_id,
                                  source=V2_SOURCE, total=V2_MINUTES, destination=args.destination))
    require(v2.sha(args.destination / "continuation.save") == V2_SAVE_SHA, "Unexpected V2 final Game bytes")
    require(v2.sha(args.destination / "policy-state.bin") == V2_POLICY_SHA, "Unexpected V2 final controller bytes")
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
    files = {name: {"bytes": p.stat().st_size, "sha256": v2.sha(p)} for name, p in paths.items()}
    final = {}
    initial = {}
    reason = "engine did not deliver exact successful separate V3 final"
    try:
        require(args.exit_code == 0 and REQUIRED <= paths.keys(), "Nonzero exit or missing raw evidence")
        rows = [json.loads(line) for line in paths["continuation.log.jsonl"].open(encoding="utf-8")]
        final_rows = [r for r in rows if r.get("type") == "v3_final"]
        initial_rows = [r for r in rows if r.get("type") == "v3_initial_public_window"]
        base_rows = [r for r in rows if r.get("type") == "v3_base_loaded"]
        require(len(final_rows) == len(initial_rows) == len(base_rows) == 1, "Missing/duplicate phase receipts")
        final = final_rows[0]["data"]
        initial = initial_rows[0]["data"]
        expected = {
            "phase": "V3", "source": args.source, "baseline": v2.BASELINE,
            "v2_source": V2_SOURCE, "v2_minutes": V2_MINUTES, "v2_checks": V2_CHECKS,
            "v2_controller_checks": V2_CONTROLLER_CHECKS, "v2_receipts": V2_RECEIPTS,
            "original_sha": v2.ORIGINAL_SHA, "input_save_sha": V2_SAVE_SHA,
            "input_policy_sha": V2_POLICY_SHA, "prior_v2_archive_sha": V2_ARCHIVE_SHA,
            "actual_added_minutes": V3_MINUTES, "required_added_minutes": V3_MINUTES,
            "complete": True, "failures": 0, "durable_actions": True,
            "output_save_sha": files["continuation.save"]["sha256"],
            "output_policy_sha": files["policy-state.bin"]["sha256"],
        }
        require(all(final.get(k) == val for k, val in expected.items()), "Final V3 receipt or checkpoint SHA/time mismatch")
        require(base_rows[0]["time_min"] == initial_rows[0]["time_min"] == V2_WORLD and final_rows[0]["time_min"] == V2_WORLD + V3_MINUTES,
                "Not exact contiguous V3 world clock")
        require(rows.index(base_rows[0]) < rows.index(initial_rows[0]) < rows.index(final_rows[0]), "Phase evidence ordering mismatch")
        require(all(rows.index(initial_rows[0]) < index for index, row in enumerate(rows) if row.get("type") == "player_action_attempt"), "Initial live public V3 observation must predate action")
        require(initial.get("phase") == "V3" and initial.get("calendar_min") == 6840.0, "Wrong initial public view clock")
        require(final.get("cumulative_receipts") == V2_RECEIPTS + final.get("new_receipts", -1), "V2/V3 receipt accounting mismatch")
        require(final.get("cumulative_checks") == V2_CHECKS + final.get("checks", -1) and final.get("checks", 0) > 0, "V2/V3 check accounting mismatch")
        battle_rows = [r["data"] for r in rows if r.get("type") == "player_battle_receipt"]
        ids = {r.get("receipt") for r in battle_rows}
        require(None not in ids and "" not in ids and len(ids) == len(battle_rows) == final["new_receipts"], "New actual receipt delta/uniqueness mismatch")
        active5 = [r["data"] for r in rows if r.get("type") == "v3_active5_actual"]
        require(len(active5) == final.get("confirmed_active5") == final.get("gates", {}).get("new_active_5v5", -1) - final.get("v2_gates", {}).get("new_active_5v5", 0), "Active5 evidence count mismatch")
        require(sum(not r.get("forfeit", True) for r in active5) == final.get("confirmed_nonforfeit_active5"), "Nonforfeit active5 evidence count mismatch")
        actual_active5_ids = set()
        for row in active5:
            career = row.get("career", {})
            receipt = row.get("receipt")
            require(row.get("actual") is True and row.get("durable") is True and row.get("asynchronous") is False and "player" not in row.get("passive_ids", []), "Not an actual durable active5 completion")
            require(len(set(row.get("participant_ids", []))) == 10 and "player" in row["participant_ids"], "Active5 lacks ten distinct actual participants")
            require(career.get("receipt") == receipt and career.get("kind") == "team_arena_5v5" and not career.get("passive_defense", False), "Active5 career receipt mismatch")
            require(receipt in ids and receipt not in actual_active5_ids and career in battle_rows, "Active5 actual completion not linked to distinct new career receipt")
            actual_active5_ids.add(receipt)
        guards = [json.loads(line) for line in paths["resource-guard.jsonl"].open(encoding="utf-8")]
        require(bool(guards) and guards[0].get("phase") == "startup" and guards[0].get("available_kib", 0) >= START_GUARD_KIB, "V3 initial resource threshold not observed")
        require(all(g.get("available_kib", 0) > LIVE_GUARD_KIB and not g.get("stopped", False) for g in guards), "Live guard stopped/unsafe")
        require(guards[-1].get("phase") == "engine_exit", "Missing final resource evidence")
        reason = ""
    except (ValueError, KeyError, OSError, TypeError) as error:
        reason = str(error)
    status = "complete" if not reason else "partial"
    manifest = {
        "format": 3, "phase": "V3", "status": status, "reason": reason,
        "source": args.source, "baseline": v2.BASELINE, "v2_source": V2_SOURCE,
        "original_sha": v2.ORIGINAL_SHA, "input_save_sha": V2_SAVE_SHA, "input_policy_sha": V2_POLICY_SHA,
        "prior_v2_archive_sha": V2_ARCHIVE_SHA, "prior_library_id": args.prior_library_id,
        "v2_minutes": V2_MINUTES, "v3_fixed_minutes": V3_MINUTES,
        "v3_actual_minutes": final.get("actual_added_minutes"), "v2_final_world_min": V2_WORLD,
        "v3_final_world_min": V2_WORLD+V3_MINUTES if status == "complete" else None,
        "exit_code": args.exit_code, "output_save_sha": files.get("continuation.save", {}).get("sha256"),
        "output_policy_sha": files.get("policy-state.bin", {}).get("sha256"),
        "confirmed_active5": final.get("confirmed_active5"), "confirmed_nonforfeit_active5": final.get("confirmed_nonforfeit_active5"),
        "initial_public_window_observed": bool(initial), "files": files,
    }
    manifest_path = args.run / "manifest.json"
    with manifest_path.open("x", encoding="utf-8") as file:
        json.dump(manifest, file, ensure_ascii=False, indent=2, sort_keys=True)
        file.write("\n")
    archive_path = args.run / f"qa-a5-v3-0000-0360-{status}.tar.gz"
    with tarfile.open(archive_path, "x:gz") as archive:
        archive.add(manifest_path, arcname="manifest.json", recursive=False)
        for name, path in sorted(paths.items()):
            archive.add(path, arcname=name, recursive=False)
    # Never choose among runs. Complete/partial raw bytes are equally immutable.
    verify(argparse.Namespace(archive=archive_path, sha=v2.sha(archive_path), source=args.source))
    print(json.dumps({"status": status, "archive": str(archive_path), "archive_sha256": v2.sha(archive_path), "archive_bytes": archive_path.stat().st_size, "manifest": manifest}, ensure_ascii=False))
    return 0 if status == "complete" else 1


def verify(args):
    require(v2.sha(args.archive) == args.sha, "V3 archive bytes differ")
    with tarfile.open(args.archive, "r:gz") as archive:
        members=archive.getmembers();names={m.name for m in members}
        require(len(names)==len(members) and all(m.isfile() for m in members), "Only unique ordinary flat files allowed")
        with archive.extractfile("manifest.json") as file:
            manifest=json.load(file)
        require(manifest.get("format")==3 and manifest.get("phase")=="V3" and manifest.get("source")==args.source and manifest.get("baseline")==v2.BASELINE and manifest.get("v2_source")==V2_SOURCE, "Wrong V3 phase/source")
        require(manifest.get("prior_v2_archive_sha")==V2_ARCHIVE_SHA and manifest.get("input_save_sha")==V2_SAVE_SHA and manifest.get("input_policy_sha")==V2_POLICY_SHA, "Wrong V2 custody chain")
        require(set(manifest.get("files", {}))==names-{"manifest.json"} and names <= REQUIRED|OPTIONAL|{"manifest.json"}, "Manifest raw member mismatch")
        for name, info in manifest["files"].items():
            member=archive.getmember(name)
            with archive.extractfile(member) as file:
                require(member.size==info.get("bytes") and v2.digest(file)==info.get("sha256"), f"Raw V3 bytes changed: {name}")
        if manifest.get("status")=="complete":
            require(REQUIRED<=names and manifest.get("exit_code")==0 and manifest.get("v3_actual_minutes")==V3_MINUTES and manifest.get("v3_final_world_min")==V2_WORLD+V3_MINUTES, "Invalid complete V3 phase")
            require(manifest["files"]["continuation.save"]["sha256"]==manifest["output_save_sha"] and manifest["files"]["policy-state.bin"]["sha256"]==manifest["output_policy_sha"], "V3 Game/controller output custody mismatch")
        else:
            require(manifest.get("status")=="partial", "Unknown V3 phase state")
    return 0


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    sub=parser.add_subparsers(dest="action",required=True)
    p=sub.add_parser("prepare");p.add_argument("archive",type=Path);p.add_argument("sha");p.add_argument("library_id");p.add_argument("destination",type=Path)
    p=sub.add_parser("pack");p.add_argument("run",type=Path);p.add_argument("exit_code",type=int);p.add_argument("source");p.add_argument("prior_library_id")
    p=sub.add_parser("verify");p.add_argument("archive",type=Path);p.add_argument("sha");p.add_argument("source")
    args=parser.parse_args()
    try:
        return {"prepare":prepare,"pack":pack,"verify":verify}[args.action](args)
    except (ValueError,OSError,KeyError,TypeError,tarfile.TarError) as error:
        parser.exit(2,f"Private V3 checkpoint rejected: {error}\n")


if __name__ == "__main__":
    raise SystemExit(main())
