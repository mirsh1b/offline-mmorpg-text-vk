#!/usr/bin/env python3
"""Read-only future integration custody/manifest preflight. NEVER runs Godot.

Usage (after a candidate is pinned, and before any resource permission):
  python qa_a5_future_integration_preflight.py --repo /candidate/checkout \
      --manifest /private/manifest.json --report /private/preflight.json

The manifest is PRIVATE, outside every Git worktree. Its parent is the
separate staged custody root containing all protected archive/save copies.
The original live user-data directory is never a fixture root. Format:
{
  "format": "a5-future-integration-v1",
  "candidate": {"commit": "<40 hex>", "tree": "<40 hex>",
    "recovered_base": "2818d86f30c80dff24ff360db5aeb5658d89504f",
    "release_beta1_source": "<actual old release commit>",
    "release_beta2_source": "<actual readable release commit>",
    "release_base_method": "ancestor"},
  "feature_inputs": {
    "season": {"commit": "<approved exact input>", "method": "ancestor", "merged_blobs": {"<all required paths>": "<exact candidate blob SHA>"}},
    "command": {"commit": "<approved exact input>", "method": "hand_reviewed", "merged_blobs": {"<all required paths>": "<exact candidate blob SHA>"}},
    "market_privacy": { ... }, "weekly": { ... }, "presentation": { ... }
  },
  "fixtures": {
    "beta1_completed": {"writer_commit": "<actual old writer>",
       "capture_kind": "actual_engine", "capture_receipt": "<actual private log Library ID>",
       "library_id": "<actual private archive/raw-save Library ID>",
       "archive_kind": "tar", "archive_path": "/private/exact.tar.gz",
       "archive_sha256": "<64 hex>", "archive_member": "<exact member name>",
       "save_path": "/private/extracted.save", "save_sha256": "<64 hex>"},
    "beta1_pending_manual": { ... }, "beta2_pending_ordinary": { ... },
    "beta2_pending_manual": { ... }, "v3_final": { ... }
  }
}
For a direct Library raw-save artifact, archive_kind="raw", archive_path and
save_path must identify the same bytes and archive_member is omitted. For a
zip use archive_kind="zip". Archive members are hashed without extraction.
Actual capture receipt existence/provenance is separately verified by the
owner; this tool does not contact Library or parse private save contents.
"""
from __future__ import annotations

import argparse
import datetime as dt
import hashlib
import json
from pathlib import Path, PurePosixPath
import re
import subprocess
import tarfile
import zipfile

FORMAT = "a5-future-integration-v1"
RECOVERED = "2818d86f30c80dff24ff360db5aeb5658d89504f"
V3_WRITER = "4e393f174d4f0f514f1f78cb658bf4ffee3754db"
FEATURES = {
    "season": {
        "scripts/game.gd", "scripts/guilds.gd", "scripts/world_seasons.gd",
        "scripts/season_tournament.gd", "scripts/season_tournament_adapter.gd",
        "scripts/raid_presentation.gd", "scripts/ui_season_tournament.gd",
    },
    "command": {
        "scripts/game.gd", "scripts/guilds.gd", "scripts/activity_scheduler.gd",
        "scripts/combat.gd", "scripts/guild_tactics.gd", "scripts/tactics_experience.gd",
        "scripts/ui_guild.gd", "scripts/ui_tactics.gd",
    },
    "market_privacy": {
        "scripts/game.gd", "scripts/activity_scheduler.gd", "scripts/game_provenance.gd",
        "scripts/receipt_provenance.gd", "scripts/world_chat.gd", "scripts/world_dialogue.gd",
        "scripts/save_integrity.gd", "scripts/ui_auction.gd", "scripts/ui_chat.gd",
    },
    "weekly": {
        "scripts/game.gd", "scripts/team_arena.gd", "scripts/weekly_planner.gd",
        "scripts/ui_weekly_planner.gd", "scripts/ui_calendar.gd",
    },
    "presentation": {
        "project.godot", "scripts/ui.gd", "scripts/ui_chat.gd", "scripts/ui_guild.gd",
        "scripts/ui_profile.gd", "scripts/ui_rankings.gd", "scripts/battle_view.gd",
        "scripts/team_battle_view.gd", "scripts/ui_battle_meter.gd",
    },
}
REQUIRED_FIXTURES = {
    "beta1_completed", "beta1_pending_manual", "beta2_pending_ordinary",
    "beta2_pending_manual", "v3_final",
}
REQUIRED_TESTS = {
    "tests/beta_report_migration_qa.gd", "tests/legacy_pack_save_qa.gd",
    "tests/save_format.gd", "tests/save_integrity_guard.gd", "tests/save_lease_process.gd",
    "tests/run_save_lease_regression.py", "tests/async_save.gd",
    "tests/activity_production_gate_qa.gd", "tests/activity_game_solo_qa.gd",
    "tests/activity_game_world_parity_qa.gd", "tests/activity_game_world_soak_qa.gd",
    "tests/activity_game_offline_pack_qa.gd", "tests/activity_ui_group_timing_qa.gd",
    "tests/season_tournament_qa.gd", "tests/season_mass_legacy_qa.gd",
    "tests/season_tournament_ui_qa.gd", "tests/guild_canonical_actor_guard_qa.gd",
    "tests/guild_receipt_timed_guard_qa.gd", "tests/guild_manual_transaction.gd",
    "tests/guild_tactics_qa.gd", "tests/guild_tactics_durable_integration_qa.gd",
    "tests/ui_tactics_pointer_qa.gd", "tests/team_arena_game_save.gd",
    "tests/game_battle_report_integration_qa.gd", "tests/post_beta_provenance_game_qa.gd",
    "tests/post_beta_economy_dialogue_qa.gd", "tests/post_beta_guild_chat_privacy_qa.gd",
    "tests/post_beta_provenance_pointer_qa.gd", "tests/economy_guild_transfer.gd",
    "tests/economy_timing_qa.gd", "tests/weekly_planner_qa.gd",
    "tests/mass_arena_layout_qa.gd", "tests/ui_battle_report_qa.gd",
    "tests/ui_live_meter_integration_qa.gd", "tests/ui_battle_reward_layout.gd",
}
GATES = ["M1", "M2", "S1", "S2", "C1", "C2", "P1", "P2", "W1", "I1", "D1", "UI1"]
HEX40 = re.compile(r"[0-9a-f]{40}\Z")
HEX64 = re.compile(r"[0-9a-f]{64}\Z")


def require(ok: bool, message: str) -> None:
    if not ok:
        raise ValueError(message)


def is_sha(value, regexp):
    return isinstance(value, str) and regexp.fullmatch(value) is not None


def git(repo: Path, *args: str, allow_failure: bool = False) -> subprocess.CompletedProcess:
    # Only Git metadata reads, never execution of candidate code, external
    # tools, checkout, fetch, hooks, game or network.
    result = subprocess.run(["git", "-C", str(repo), *args], text=True, capture_output=True, check=False)
    if not allow_failure:
        require(result.returncode == 0, f"Git metadata check failed ({args[0]})")
    return result


def commit_exists(repo: Path, sha: str) -> bool:
    return is_sha(sha, HEX40) and git(repo, "cat-file", "-t", sha, allow_failure=True).stdout.strip() == "commit"


def blob_at(repo: Path, commit: str, path: str) -> str:
    require(isinstance(path, str) and not path.startswith("/") and ".." not in PurePosixPath(path).parts, "Invalid source path")
    # ls-tree protects against symlink/gitlink or tree instead of a tracked source file.
    result = git(repo, "ls-tree", commit, "--", path)
    lines = result.stdout.splitlines()
    require(len(lines) == 1, f"Missing or nonunique tracked source file: {path}")
    meta, sep, actual = lines[0].partition("\t")
    fields = meta.split()
    require(bool(sep) and actual == path and len(fields) == 3 and fields[0] in ["100644", "100755"] and fields[1] == "blob" and is_sha(fields[2], HEX40), f"Not a regular tracked blob: {path}")
    return fields[2]


def outside_git(path: Path) -> bool:
    for query in ["--is-inside-work-tree", "--is-inside-git-dir"]:
        inside = git(path, "rev-parse", query, allow_failure=True)
        if inside.returncode == 0 and inside.stdout.strip() == "true":
            return False
    return True


def private_file(value, role: str) -> Path:
    require(isinstance(value, str) and Path(value).is_absolute(), f"{role}: absolute private file required")
    p = Path(value).resolve(strict=True)
    require(p.is_file(), f"{role}: missing/nonregular private file")
    require(outside_git(p.parent), f"{role}: private fixture inside Git worktree or Git storage")
    return p


def digest(stream) -> str:
    h = hashlib.sha256()
    for block in iter(lambda: stream.read(1024 * 1024), b""):
        h.update(block)
    return h.hexdigest()


def file_sha(path: Path) -> str:
    with path.open("rb") as stream:
        return digest(stream)


def verify_fixture(role: str, fixture: dict, writer: str, repo: Path, custody_root: Path) -> dict:
    require(isinstance(fixture, dict), f"{role}: missing fixture metadata")
    required = {"writer_commit", "capture_kind", "capture_receipt", "library_id", "archive_kind", "archive_path", "archive_sha256", "save_path", "save_sha256"}
    require(required <= fixture.keys(), f"{role}: incomplete private provenance")
    require(fixture["writer_commit"] == writer and commit_exists(repo, writer), f"{role}: writer commit mismatch/unavailable")
    require(fixture["capture_kind"] == "actual_engine", f"{role}: actual engine capture declaration required")
    for key in ["capture_receipt", "library_id"]:
        require(isinstance(fixture[key], str) and fixture[key].startswith("libfile") and len(fixture[key]) > 12, f"{role}: missing actual Library custody reference")
    require(is_sha(fixture["archive_sha256"], HEX64) and is_sha(fixture["save_sha256"], HEX64), f"{role}: invalid fixture SHA")
    archive = private_file(fixture["archive_path"], f"{role} archive")
    save = private_file(fixture["save_path"], f"{role} save")
    require(archive.is_relative_to(custody_root) and save.is_relative_to(custody_root), f"{role}: fixture is not under isolated staged custody root")
    require(file_sha(archive) == fixture["archive_sha256"] and file_sha(save) == fixture["save_sha256"], f"{role}: exact original bytes mismatch")
    kind = fixture["archive_kind"]
    if kind == "raw":
        require("archive_member" not in fixture and fixture["archive_sha256"] == fixture["save_sha256"], f"{role}: raw Library bytes do not equal extracted save")
    else:
        member = fixture.get("archive_member")
        require(isinstance(member, str) and not member.startswith("/") and ".." not in PurePosixPath(member).parts and "\\" not in member and bool(member), f"{role}: unsafe/missing exact archive member")
        if kind == "tar":
            with tarfile.open(archive, "r:*") as tf:
                rows = [m for m in tf.getmembers() if m.name == member]
                require(len(rows) == 1 and rows[0].isfile(), f"{role}: missing or duplicate/nonfile archive member")
                with tf.extractfile(rows[0]) as stream:
                    require(digest(stream) == fixture["save_sha256"], f"{role}: archive member does not match exact save bytes")
        elif kind == "zip":
            with zipfile.ZipFile(archive) as zf:
                rows = [m for m in zf.infolist() if m.filename == member]
                require(len(rows) == 1 and not rows[0].is_dir(), f"{role}: missing or duplicate/nonfile archive member")
                with zf.open(rows[0], "r") as stream:
                    require(digest(stream) == fixture["save_sha256"], f"{role}: archive member does not match exact save bytes")
        else:
            raise ValueError(f"{role}: unsupported archive format")
    require(file_sha(archive) == fixture["archive_sha256"] and file_sha(save) == fixture["save_sha256"], f"{role}: fixture changed while hashing")
    # Never include paths, raw bytes or Library IDs in the preflight report.
    # Writer provenance itself is asserted by manifest/owner, not parsed.
    return {"role": role, "writer_commit": writer, "save_sha256": fixture["save_sha256"],
            "archive_sha256": fixture["archive_sha256"], "bytes_verified": True,
            "writer_capture": "declared actual; independent receipt review required"}


def preflight(repo: Path, manifest_file: Path) -> dict:
    require(repo.is_dir(), "Candidate checkout unavailable")
    custody_root = manifest_file.parent
    require("app_userdata" not in custody_root.parts, "Manifest root cannot be a live Godot user-data directory")
    root = Path(git(repo, "rev-parse", "--show-toplevel").stdout.strip()).resolve()
    require(root == repo, "Pass exact candidate checkout root")
    # Suppress Git's optional index-refresh writes. No source mutation.
    require(not git(repo, "--no-optional-locks", "status", "--porcelain", "--untracked-files=normal").stdout.strip(), "Candidate checkout is not clean")
    with manifest_file.open(encoding="utf-8") as file:
        manifest = json.load(file)
    require(isinstance(manifest, dict) and manifest.get("format") == FORMAT, "Unknown private integration manifest format")
    candidate = manifest.get("candidate")
    require(isinstance(candidate, dict) and candidate.get("recovered_base") == RECOVERED, "Wrong original recovered baseline")
    commit = candidate.get("commit")
    tree = candidate.get("tree")
    require(is_sha(commit, HEX40) and is_sha(tree, HEX40) and git(repo, "rev-parse", "HEAD").stdout.strip() == commit and git(repo, "rev-parse", "HEAD^{tree}").stdout.strip() == tree, "Candidate does not equal pinned commit/tree")
    require(commit_exists(repo, RECOVERED) and git(repo, "merge-base", "--is-ancestor", RECOVERED, commit, allow_failure=True).returncode == 0, "Candidate lacks original recovered ancestry")
    beta1, beta2 = candidate.get("release_beta1_source"), candidate.get("release_beta2_source")
    require(commit_exists(repo, beta1) and commit_exists(repo, beta2) and beta1 != beta2, "Actual distinct old release source commits unavailable")
    # The actual exported/readable beta.2 source must be carried forward or
    # explicitly hand reviewed. Its exact source is part of presentation input.
    features = manifest.get("feature_inputs")
    require(isinstance(features, dict) and set(features) == set(FEATURES), "Missing/unknown approved feature source inputs")
    checked = []
    for name, paths in FEATURES.items():
        item = features[name]
        require(isinstance(item, dict) and commit_exists(repo, item.get("commit")), f"{name}: exact approved input source unavailable")
        method = item.get("method")
        require(method in ["ancestor", "hand_reviewed"], f"{name}: explicit integration method required")
        if method == "ancestor":
            require(git(repo, "merge-base", "--is-ancestor", item["commit"], commit, allow_failure=True).returncode == 0, f"{name}: claimed ancestor absent")
        mapping = item.get("merged_blobs")
        require(isinstance(mapping, dict) and paths <= mapping.keys(), f"{name}: missing exact reviewed candidate blob mapping")
        for path, sha in mapping.items():
            require(is_sha(sha, HEX40) and blob_at(repo, commit, path) == sha, f"{name}: merged blob mapping mismatch: {path}")
        checked.append({"feature": name, "input_commit": item["commit"], "method": method,
                        "mapped_blobs": len(mapping), "semantics_reviewed_by_owner_not_proved_here": True})
    base_method = candidate.get("release_base_method")
    require(base_method in ["ancestor", "hand_reviewed"], "Explicit released beta.2 integration method required")
    if base_method == "ancestor":
        require(git(repo, "merge-base", "--is-ancestor", beta2, commit, allow_failure=True).returncode == 0, "Released beta.2 source absent from candidate ancestry")
    else:
        mapping = candidate.get("release_base_merged_blobs")
        required_base = FEATURES["presentation"] | {"scripts/game.gd", "scripts/guilds.gd", "scripts/activity_scheduler.gd", "scripts/save_integrity.gd"}
        require(isinstance(mapping, dict) and required_base <= mapping.keys(), "Released beta.2 hand-merge requires exact shared/UI blob mapping")
        for path, sha in mapping.items():
            require(is_sha(sha, HEX40) and blob_at(repo, commit, path) == sha, f"Released beta.2 merged blob mapping mismatch: {path}")
    # Presence, never a claim that the tests run/pass on this candidate.
    for path in sorted(REQUIRED_TESTS):
        blob_at(repo, commit, path)
    fixtures = manifest.get("fixtures")
    require(isinstance(fixtures, dict) and set(fixtures) == REQUIRED_FIXTURES, "Missing/extra required migration specimen roles (no substitutions)")
    writers = {"beta1_completed": beta1, "beta1_pending_manual": beta1,
               "beta2_pending_ordinary": beta2, "beta2_pending_manual": beta2,
               "v3_final": V3_WRITER}
    records = [verify_fixture(role, fixtures[role], writers[role], repo, custody_root) for role in sorted(REQUIRED_FIXTURES)]
    require(len({r["save_sha256"] for r in records}) == len(records), "Do not relabel one save as multiple required fixtures")
    return {"format": FORMAT, "preflight": "SOURCE_AND_BYTE_CUSTODY_ONLY", "runtime": "NOT_RUN",
            "candidate_commit": commit, "candidate_tree": tree, "recovered_base": RECOVERED,
            "release_beta1_source": beta1, "release_beta2_source": beta2, "release_base_method": base_method,
            "feature_mappings": checked, "fixtures": records, "tracked_test_entrypoints": sorted(REQUIRED_TESTS),
            "gates": {g: "NOT_RUN" for g in GATES}, "engine_launch_count": 0,
            "launch_permission": "NONE: must separately clear one protected runtime process",
            "caveat": "Source and exact byte checks only. Writer provenance, current release artifact, semantic merges and all runtime gates need independent owner evidence."}


def main() -> int:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--repo", required=True, type=Path)
    p.add_argument("--manifest", required=True, type=Path)
    p.add_argument("--report", type=Path)
    args = p.parse_args()
    result = {"format": FORMAT, "preflight": "BLOCKED", "runtime": "NOT_RUN", "engine_launch_count": 0, "gates": {g: "NOT_RUN" for g in GATES}}
    report = None
    try:
        repo = args.repo.resolve(strict=True)
        manifest = private_file(str(args.manifest.resolve(strict=True)), "manifest")
        if args.report is not None:
            require(args.report.is_absolute(), "Report must be a new absolute private file")
            proposed = args.report.resolve()
            require(not proposed.exists() and proposed.parent.is_dir(), "Report must be a new file in an existing private directory")
            require(outside_git(proposed.parent), "Report must not be in a Git worktree or Git storage")
            require(proposed.is_relative_to(manifest.parent), "Report must remain under the staged custody root")
            report = proposed
        result = preflight(repo, manifest)
        rc = 0
    except (ValueError, KeyError, TypeError, OSError, tarfile.TarError, zipfile.BadZipFile, subprocess.SubprocessError) as error:
        # Avoid leaking private paths or raw identifiers in OS exceptions.
        result["reason"] = str(error) if isinstance(error, (ValueError, KeyError, TypeError)) else type(error).__name__
        rc = 2
    result["checked_utc"] = dt.datetime.now(dt.timezone.utc).isoformat()
    if report is not None:
        with report.open("x", encoding="utf-8") as file:
            json.dump(result, file, ensure_ascii=False, indent=2, sort_keys=True)
            file.write("\n")
    print(json.dumps(result, ensure_ascii=False, sort_keys=True))
    return rc


if __name__ == "__main__":
    raise SystemExit(main())
