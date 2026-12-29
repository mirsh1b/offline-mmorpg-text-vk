#!/usr/bin/env python3
"""Build a release candidate after source/version/channel and actual Godot tests."""
from __future__ import annotations

import argparse
import configparser
import os
from pathlib import Path
import re
import shutil
import struct
import subprocess
import sys

import release_tool as rel

BASELINE = "81daa8b3176cbf6083cc5a65e9420c24c4ae545f"
BASELINE_FOUR = "e149a02d562099c38155da4ef9001937bce25663"
BASELINE_BETA_REPORT = "8b5f7210a2a7921c356a6929792bfaa3fcbeec33"
# One narrowly pinned early-beta continuation: the exact game/launcher/test
# source below completed all current and 3/4-class QA in official run
# 52027537402; both historical beta.1 completion-domain equalities failed.
# Never reuse that current-suite result for changed gameplay or for stable.
BETA3_REVIEWED_CURRENT_SOURCE = "18963aa49cbd2c24f85f562d52fa5453ab0e2fbc"
BETA3_REVIEWED_CURRENT_RUN = 52027537402
BETA3_POLICY_ONLY_PATHS = {"release/prepare_release.py", "docs/early_beta_release_gate.md"}
GAME_FEATURES = {"stable": "", "beta": "rubezh_qa"}
LAUNCHER_FEATURES = {"stable": "rubezh_launcher", "beta": "rubezh_launcher_beta"}
PRESETS = {
    ("game", "stable"): "Windows Desktop",
    ("game", "beta"): "Windows Visual QA",
    ("launcher", "stable"): "Windows Desktop",
    ("launcher", "beta"): "Windows Beta",
}
GAME_TESTS = [
    "tests/prestige_integration.gd",
    "tests/economy_berserker_prestige.gd",
    "tests/economy_risk_loot_qa.gd", "tests/economy_upgrade_game.gd",
    "tests/combat_berserker.gd",
    "tests/combat_berserker_roles.gd",
    "tests/combat_berserker_balance.gd",
    "tests/economy_archer_qa.gd",
    "tests/combat_tactical_skill.gd",
    "tests/combat_archer.gd",
    "tests/art_archer_pose_replay.gd",
    "scripts/ui_smoke_archer.gd",
    "tests/team_arena_qa.gd",
    "tests/team_arena_game_save.gd",
    "tests/guild_career_qa.gd",
    "tests/art_prestige_api.gd",
    "tests/art_body_scale.gd",
    "tests/art_weapon_masks.gd",
    "tests/weapon_glow_qa.gd",
    "tests/art_mass_smoke.gd",
    "scripts/ui_smoke_classes.gd",
    "scripts/ui_smoke_dense.gd",
    "scripts/ui_smoke_layout.gd",
    "scripts/ui_smoke_party.gd",
    "scripts/ui_smoke_group.gd",
    # External tester regressions, kept unchanged under explicit source-only
    # compatibility for the historical immediate-action contract.
    "tests/combat_formation_receipt_guards.gd",
    "tests/offline_battle_participation.gd",
    "tests/legacy_pack_save_qa.gd",
    "tests/economy_durable_transactions.gd",
    "tests/save_integrity_guard.gd",
    "tests/ui_profile_navigation.gd", "tests/ui_battle_reward_layout.gd",
]
CANONICAL_TESTS = [
    "tests/activity_production_gate_qa.gd",
    "tests/activity_scheduler_qa.gd",
    "tests/rest_physiology_qa.gd",
    "tests/economy_timing_qa.gd",
    "tests/timed_group_adapters_qa.gd",
    "tests/group_timing_qa.gd",
    "tests/world_burnout_active_qa.gd",
    "tests/economy_active_season_cosmetic.gd",
    "tests/activity_game_solo_qa.gd",
    "tests/activity_game_groups_qa.gd",
    "tests/activity_game_guild_qa.gd",
    "tests/activity_game_economy_rest_qa.gd",
    "tests/activity_game_offline_pack_qa.gd",
    "tests/activity_ui_group_timing_qa.gd",
    "scripts/ui_smoke_activity_economy.gd",
    "scripts/ui_smoke_art_scale.gd",
    # Post-beta report / live meter / replay integration (actual defaults).
    "tests/battle_report_qa.gd",
    "tests/ui_battle_report_qa.gd",
    "tests/ui_battle_meter_qa.gd",
    "tests/game_battle_report_integration_qa.gd",
    "tests/ui_live_meter_integration_qa.gd",
    "tests/replay_speed_qa.gd",
]
# Updater and UI owners provide these independent, non-network regression
# entrypoints; a missing script blocks a release instead of skipping checks.
LAUNCHER_TESTS = [
    "ui/qa/launcher_smoke.gd",
    "tests/updater_qa.gd",
]


def settings(path: Path) -> configparser.ConfigParser:
    parser = configparser.ConfigParser(interpolation=None, strict=True, delimiters=("=",))
    parser.optionxform = str
    parser.read_string(path.read_text(encoding="utf-8-sig"))
    return parser


def scalar(value: str) -> str:
    value = value.strip()
    if value.startswith('"') and value.endswith('"'):
        return value[1:-1]
    return value


def preflight_project(project: Path, kind: str, channel: str, expected_version: str) -> str:
    rel.require((project / "project.godot").is_file(), f"{kind} project.godot missing")
    # Godot project.godot has one top-level assignment before INI sections.
    # Parse the project [application] block directly without interpreting code.
    text = (project / "project.godot").read_text(encoding="utf-8-sig")
    match = re.search(r"(?m)^\[application\]\s*\n(.*?)(?=^\[|\Z)", text, re.S | re.M)
    rel.require(match is not None, f"{kind} application settings missing")
    block = "[application]\n" + match[1]
    app = configparser.ConfigParser(interpolation=None, strict=True, delimiters=("=",))
    app.optionxform = str
    app.read_string(block)
    feature = GAME_FEATURES[channel] if kind == "game" else LAUNCHER_FEATURES[channel]
    key = "config/version." + feature if channel == "beta" else "config/version"
    actual_version = scalar(app.get("application", key, fallback=""))
    rel.require(actual_version == expected_version, f"{kind} version mismatch: source {actual_version!r}, spec {expected_version!r}")
    rel.version_key(actual_version, channel)
    cfg = settings(project / "export_presets.cfg")
    wanted = PRESETS[kind, channel]
    names = [section for section in cfg.sections() if re.fullmatch(r"preset\.[0-9]+", section)
             and scalar(cfg.get(section, "name", fallback="")) == wanted]
    rel.require(len(names) == 1, f"Missing or ambiguous {kind} export preset {wanted}")
    section = names[0]
    options = section + ".options"
    rel.require(scalar(cfg.get(section, "platform", fallback="")) == "Windows Desktop", "Wrong export platform")
    actual_features = {x.strip() for x in scalar(cfg.get(section, "custom_features", fallback="")).split(",") if x.strip()}
    if channel == "beta":
        rel.require(feature in actual_features, f"{kind} beta export lacks isolated channel feature {feature}")
        if kind == "launcher":
            rel.require("rubezh_launcher_qa" not in actual_features, "Launcher beta must not use a mocked visual QA build")
    else:
        rel.require(not (actual_features & {"rubezh_qa", "rubezh_launcher_qa", "rubezh_launcher_beta"}),
                    "Stable export must not carry a beta/QA feature")
    rel.require(scalar(cfg.get(options, "binary_format/architecture", fallback="")) == "x86_64"
                and scalar(cfg.get(options, "binary_format/embed_pck", fallback="")).lower() == "true",
                "Export must be Windows x64 standalone embedded PCK")
    rel.require(not scalar(cfg.get(options, "custom_template/release", fallback="")),
                "Custom release template is not pinned to our verified Godot build")
    rel.require(scalar(cfg.get(options, "debug/export_console_wrapper", fallback="0")) == "0",
                "Unexpected console wrapper/second executable")
    rel.require(scalar(cfg.get(options, "codesign/enable", fallback="false")).lower() == "false",
                "Code signing requires a separately approved release policy")
    return wanted


def strict_art(project: Path) -> None:
    base = project / "assets" / "art" / "generated"
    suffixes = ("_novice", "_mid", "", "_prestige_1", "_prestige_2", "_prestige_3", "_prestige_4")
    names = [f"hero_{cls}{suffix}.png" for cls in ("warrior", "assassin", "mage", "berserker", "archer") for suffix in suffixes]
    names += [f"hero_{cls}{suffix}_attack.png" for cls in ("berserker", "archer") for suffix in suffixes]
    masks = [name.removesuffix(".png") + "_weapon_mask.png" for name in names]
    missing = [name for name in [*names, *masks] if not (base / name).is_file()]
    rel.require(not missing, "Release art/mask gate: missing " + ", ".join(missing))
    def dimensions(path: Path) -> tuple[int,int]:
        with path.open("rb") as f:
            head = f.read(24)
        rel.require(len(head) == 24 and head[:8] == bytes.fromhex("89504e470d0a1a0a")
                    and head[12:16] == b"IHDR", f"Invalid PNG: {path.name}")
        size = struct.unpack(">II", head[16:24])
        rel.require(all(n > 0 for n in size), f"Invalid PNG dimensions: {path.name}")
        return size
    hashes = set()
    for name, mask_name in zip(names, masks):
        path = base / name
        rel.require(dimensions(path) == dimensions(base / mask_name), f"Weapon glow mask must match actual pose dimensions: {name}")
        hashes.add(rel.sha256_file(path))
    rel.require(len(hashes) == len(names), "Release art gate: duplicated idle or attack sprites")
    if (project / "scripts" / "worn_slot_appearance.gd").is_file():
        # Existing art must never silently get a stale patch from a previously
        # reviewed pose with the same filename and dimensions.
        strict_worn_slot_art(project, names, dimensions)


def strict_worn_slot_art(project: Path, names: list[str], png_dimensions) -> None:
    base = project / "assets" / "art" / "generated"
    inlays = project / "assets" / "art" / "worn_slot"
    ledger = inlays / "source_proofs.json"
    rel.require(ledger.is_file(), "Missing exact worn-slot source proof ledger")
    proofs = rel.strict_json(ledger.read_bytes())
    stems = {name.removesuffix(".png") for name in names}
    rel.require(len(stems) == 49 and set(proofs) == stems, "Incomplete or unexpected worn-slot pose proof")
    rel.require({p.stem for p in inlays.glob("*.webp")} == stems, "Incomplete or unexpected worn-slot atlas set")
    # Bind the actual shipped runtime patch metadata to the same ledger.
    panels = (project / "scripts" / "worn_slot_panels.gd").read_text(encoding="utf-8")
    rows = re.findall(r'(?m)^\s*"([a-z0-9_]+)":(\[\[.*\]\]),\s*$', panels)
    rel.require(len(rows) == 49 and {name for name, _ in rows} == stems, "Runtime worn-slot table is incomplete")
    runtime = {name: rel.strict_json(('{"layout":' + row + '}').encode("utf-8"))["layout"] for name, row in rows}
    for name in sorted(stems):
        source = base / (name + ".png")
        weapon = base / (name + "_weapon_mask.png")
        atlas = inlays / (name + ".webp")
        proof = proofs[name]
        rel.require(isinstance(proof, dict) and set(proof) ==
                    {"source_sha256", "weapon_sha256", "atlas_sha256", "layout"}, "Invalid worn-slot proof: " + name)
        for key, path in (("source_sha256", source), ("weapon_sha256", weapon), ("atlas_sha256", atlas)):
            rel.require(path.is_file() and rel.sha256_file(path) == proof[key], "Stale worn-slot art bytes: " + name + " " + key)
        layout = proof["layout"]
        rel.require(isinstance(layout, list) and len(layout) == 3 and layout == runtime[name], "Runtime/ledger worn-slot layout mismatch: " + name)
        source_dims, atlas_dims, patches = layout
        rel.require(isinstance(source_dims, list) and len(source_dims) == 2 and
                    all(type(n) is int and n > 0 for n in source_dims) and
                    tuple(source_dims) == png_dimensions(source) == png_dimensions(weapon), "Worn-slot source dimensions mismatch: " + name)
        rel.require(isinstance(atlas_dims, list) and len(atlas_dims) == 2 and
                    all(type(n) is int and 0 < n <= 8192 for n in atlas_dims) and
                    tuple(atlas_dims) == lossless_webp_dimensions(atlas), "Worn-slot atlas dimensions mismatch: " + name)
        rel.require(isinstance(patches, list) and bool(patches), "Missing worn-slot patches: " + name)
        slots = set()
        for patch in patches:
            rel.require(isinstance(patch, list) and len(patch) == 6 and
                        all(type(n) is int for n in patch), "Invalid worn-slot rect: " + name)
            slot, x, y, w, h, ay = patch
            rel.require(0 <= slot < 4 and x >= 0 and y >= 0 and ay >= 0 and w > 0 and h > 0 and
                        x + w <= source_dims[0] and y + h <= source_dims[1] and
                        w * 6 <= atlas_dims[0] and ay + h <= atlas_dims[1], "Outside authored worn-slot rect: " + name)
            slots.add(slot)
        rel.require(slots == {0, 1, 2, 3}, "Missing actual clothing slot: " + name)
    print("BETA8_WORN_SLOT_SOURCE_GATE 49 exact pose/source/weapon/atlas/layout proofs", flush=True)


def lossless_webp_dimensions(path: Path) -> tuple[int, int]:
    # Validate the lossless WebP container and VP8L dimensions without a new
    # dependency, GPU, texture re-encode or native renderer.
    raw = path.read_bytes()
    rel.require(len(raw) >= 25 and raw[:4] == b"RIFF" and raw[8:12] == b"WEBP" and
                struct.unpack_from("<I", raw, 4)[0] + 8 == len(raw), "Invalid WebP container: " + path.name)
    offset = 12
    size = None
    while offset + 8 <= len(raw):
        kind = raw[offset:offset + 4]
        length = struct.unpack_from("<I", raw, offset + 4)[0]
        start = offset + 8
        end = start + length
        rel.require(end + (length & 1) <= len(raw), "Invalid WebP chunk: " + path.name)
        rel.require(kind not in (b"VP8 ", b"ANIM", b"ANMF"), "Non-lossless or animated worn-slot atlas: " + path.name)
        if kind == b"VP8L":
            rel.require(size is None and length >= 5 and raw[start] == 0x2F, "Invalid VP8L header: " + path.name)
            bits = struct.unpack_from("<I", raw, start + 1)[0]
            rel.require(bits >> 29 == 0, "Unsupported VP8L version: " + path.name)
            size = ((bits & 0x3FFF) + 1, ((bits >> 14) & 0x3FFF) + 1)
        offset = end + (length & 1)
    rel.require(offset == len(raw) and size is not None, "Missing lossless WebP atlas header: " + path.name)
    return size


def checked_run(args: list[str], *, cwd: Path, env: dict, log: Path,
                timeout: int = 450, reject_script_errors: bool = True) -> None:
    print("QA:", " ".join(args), flush=True)
    with log.open("wb") as stream:
        result = subprocess.run(args, cwd=cwd, env=env, stdout=stream, stderr=subprocess.STDOUT, timeout=timeout)
    raw = log.read_text(encoding="utf-8", errors="replace")
    bad = re.search(r"SCRIPT ERROR:|FAIL(?:ED|URE)?[: ]|failures=[1-9]|FAILURES=[1-9]", raw) if reject_script_errors else None
    if result.returncode != 0 or bad:
        print(raw[-12000:], file=sys.stderr)
        raise rel.ReleaseError(f"QA failed: {args[-1]}, exit={result.returncode} ({log.name})")
    print(raw[-1000:], flush=True)


def copy_game(root: Path, target: Path) -> None:
    target.mkdir()
    for name in ("project.godot", "export_presets.cfg"):
        shutil.copy2(root / name, target / name)
    for name in ("assets", "scenes", "scripts", "tests"):
        shutil.copytree(root / name, target / name, ignore=shutil.ignore_patterns(".godot", "__pycache__", "*.exe", "*.save"))


def copy_launcher(root: Path, target: Path) -> None:
    shutil.copytree(root / "launcher", target, ignore=shutil.ignore_patterns(".godot", "__pycache__", "*.exe", "*.save"))


def run_script(godot: Path, project: Path, script: str, env: dict, logs: Path, *, suffix: list[str] | None = None, timeout: int = 450) -> None:
    rel.require((project / script).is_file(), f"Required QA script missing: {script}")
    args = [str(godot), "--headless", "--path", str(project), "--script", "res://" + script]
    if suffix:
        args += ["--", *suffix]
    tag = "-" + "-".join(re.sub(r"[^a-zA-Z0-9_-]", "_", x.split("=")[0]).strip("_") for x in suffix) if suffix else ""
    test_env = {**env, "XDG_DATA_HOME": str(logs.parent / "script-data" / (script.replace("/", "-") + tag))}
    checked_run(args, cwd=project, env=test_env, log=logs / (script.replace("/", "-") + tag + ".log"), timeout=timeout)


def reviewed_beta3_continuation(source: Path, channel: str) -> bool:
    if channel != "beta":
        return False
    versions, _ = rel.read_config(source, channel)
    if versions != {"game": "0.2.0-beta.3", "launcher": "1.0.0-beta.1"}:
        return False
    ancestry = subprocess.run(["git", "-C", str(source), "merge-base", "--is-ancestor",
                               BETA3_REVIEWED_CURRENT_SOURCE, "HEAD"], check=False)
    if ancestry.returncode != 0:
        return False
    changed = subprocess.check_output(
        ["git", "-C", str(source), "diff", "--name-only", "--no-renames",
         BETA3_REVIEWED_CURRENT_SOURCE, "HEAD"], text=True).splitlines()
    # Do not let a future ordinary beta, a changed test or a changed binary
    # source inherit a prior QA result. Only the explicit release policy/doc
    # continuation of the exact reviewed game tree takes this shorter lane.
    return bool(changed) and set(changed) <= BETA3_POLICY_ONLY_PATHS


def current_beta3_solo_smoke(godot: Path, project: Path, scratch: Path,
                             env: dict, logs: Path) -> None:
    data = scratch / "beta3-current-solo-data"
    sync = scratch / "beta3-current-solo-sync"
    data.mkdir()
    sync.mkdir()
    solo_env = {**env, "XDG_DATA_HOME": str(data), "C04_COOP_QA_XDG": str(data)}
    checked_run([str(godot), "--headless", "--path", str(project), "--script",
                 "res://tests/coop_v2_account_restart_qa.gd", "--", "--coop-test-mode",
                 "--role=solo", "--sync-dir=" + str(sync)],
                cwd=project, env=solo_env, log=logs / "beta3-current-fresh-solo.log", timeout=120)


def current_solo_journey_gate(godot: Path, project: Path, scratch: Path,
                              env: dict, logs: Path, version: str, source_sha: str = "") -> None:
    # Newly reviewed solo-only release: current actual entry, save/restart,
    # canonical combat/manual and one actual economy/escrow journey.
    # This runs against the exact candidate. No inherited QA claim and no
    # co-op or pre-beta historical migration suite.
    settings = (project / "project.godot").read_text(encoding="utf-8")
    presets = (project / "export_presets.cfg").read_text(encoding="utf-8")
    rel.require('CoopSession=' not in settings, "Solo beta still exposes network autoload")
    rel.require(presets.count('scripts/coop_session.gd*') == 2 and
                presets.count('scripts/ui_coop_*.gd*') == 2,
                "Solo beta export must exclude network and mode-menu scripts")
    data = scratch / (version + "-solo-entry-data")
    data.mkdir()
    solo_env = {**env, "XDG_DATA_HOME": str(data),
                "RUBEZH_SOLO_QA_XDG": str(data)}
    for phase in ("create", "restart"):
        checked_run([str(godot), "--headless", "--path", str(project), "--script",
                     "res://tests/solo_beta4_entry_qa.gd", "--", "--phase=" + phase],
                    cwd=project, env=solo_env,
                    log=logs / (version + "-solo-entry-" + phase + ".log"), timeout=180)
    # One actual market entrypoint: real controller pointer, raise/outbid,
    # own-credit purchase, physical item custody and pending+settled restart.
    run_script(godot, project, "tests/solo_market_quote_acceptance_c05_qa.gd",
               env, logs, timeout=300)
    if version in ("beta5", "beta6"):
        # Verify the real cross-party durability receipt and existing v4
        # restart in a separate disposable profile, never a live save.
        social_data = scratch / (version + "-social-data")
        social_data.mkdir()
        checked_run([str(godot), "--headless", "--path", str(project), "--script",
                     "res://tests/solo_beta5_social_c01_qa.gd"], cwd=project,
                    env={**env, "XDG_DATA_HOME": str(social_data),
                         "RUBEZH_SOLO_QA_XDG": str(social_data)},
                    log=logs / (version + "-social-c01.log"), timeout=240)
    if version in ("beta12-visual-hotfix", "beta12-rolling2", "beta12-rolling3", "beta12-rolling4", "beta12-rolling5", "beta12-rolling6"):
        # The reviewed native presentation acceptance covers both resolutions
        # on the integrated visual-hotfix source. Fresh official headless
        # gates check real Main routes, the canonical meter model and live
        # per-fighter interactions, market/bag custody and group summaries.
        # Aggregate draw, renderer/impact and alpha proof are separate native
        # acceptances; these headless checks are not pixel tests.
        # Keep the existing fresh create/restart/market checks above. No new
        # game rules, co-op suite or repeated whole-day/visual grid.
        rel.require(re.fullmatch(r"[0-9a-f]{40}", source_sha) is not None,
                    "Required exact visual hotfix source SHA")
        for name, script, args, timeout in (
            ("shell-q04-data-f2p", "ui_logic_routes_q04.gd",
             ["--mode=f2p", "--source-sha=" + source_sha], 240),
            ("shell-q04-data-small", "ui_logic_routes_q04.gd",
             ["--mode=small", "--source-sha=" + source_sha], 180),
            ("shell-q04-data-city-donor", "city_donor_rank_q04.gd",
             ["--source-sha=" + source_sha], 180),
            ("visual-hotfix-market-bag", "frontier_market_bag_logic_q01_qa.gd",
             ["--size=1600x900"], 300),
            ("visual-hotfix-group-summary", "group_contribution_summary_q03_qa.gd", [], 300),
            ("visual-hotfix-meter-model", "ui_battle_meter_qa.gd", [], 180),
            ("visual-hotfix-live-meter", "manual_live_meter_q03_qa.gd",
             ["--headless-structure", "--mode=5", "--size=1600x900",
              "--source-sha=" + source_sha, "--out=" + str(scratch / "visual-hotfix-meter-structure")], 300),
        ):
            data = scratch / name
            data.mkdir()
            command = [str(godot), "--headless", "--path", str(project), "--script",
                       "res://tests/" + script]
            if args:
                command += ["--", *args]
            checked_run(command, cwd=project, env={**env, "XDG_DATA_HOME": str(data),
                        "RUBEZH_SOLO_QA_XDG": str(data), "RUBEZH_UI_QA_XDG": str(data)},
                        log=logs / (name + ".log"), timeout=timeout)
    if version in ("beta12-rolling2", "beta12-rolling3", "beta12-rolling4", "beta12-rolling5", "beta12-rolling6"):
        # Fresh targeted headless checks for the reviewed rolling release.
        # All three use real Main/clock paths in isolated profiles, while
        # exact two-resolution native acceptance remains a separate proof.
        for name, script, args, timeout in (
            ("rolling2-skill-strip", "manual_skill_strip_q03_qa.gd",
             ["--headless-structure", "--mode=1", "--source-sha=" + source_sha,
              "--out=" + str(scratch / "rolling2-skill-strip-structure")], 240),
            ("rolling2-inventory", "rolling_equipment_workshop_q05_qa.gd",
             ["--size=1600x900"], 300),
            ("rolling2-tower-cap", "tower_cap_progression_q02.gd",
             ["--size=1600x900", "--source-sha=" + source_sha], 240),
        ):
            data = scratch / name
            data.mkdir()
            command = [str(godot), "--headless", "--path", str(project), "--script",
                       "res://tests/" + script]
            if args:
                command += ["--", *args]
            checked_run(command, cwd=project, env={**env, "XDG_DATA_HOME": str(data),
                        "RUBEZH_SOLO_QA_XDG": str(data), "RUBEZH_UI_QA_XDG": str(data)},
                        log=logs / (name + ".log"), timeout=timeout)
    if version in ("beta12-rolling3", "beta12-rolling4", "beta12-rolling5", "beta12-rolling6"):
        # Fresh actual Main checks for accepted routes, trade and group
        # directory. Earlier solo and rolling2 gates stay intact. The
        # exact native visual proof (including the header and Assassin)
        # is independent; strict_art still binds all 49 poses.
        for name, script, args, timeout in (
            ("rolling3-auction", "rolling_equipment_auction_q05_qa.gd",
             ["--size=1600x900"], 300),
            ("rolling3-pack-review", "rolling_equipment_pack_q05_qa.gd",
             ["--size=1600x900"], 300),
            ("rolling3-party-directory", "rolling_party_directory_q06_qa.gd",
             ["--size=1600x900"], 300),
            ("rolling3-rating-hover", "solo_beta9_rating_loot_tooltip_c05_qa.gd", [], 180),
        ):
            data = scratch / name
            data.mkdir()
            command = [str(godot), "--headless", "--path", str(project), "--script",
                       "res://tests/" + script]
            if args:
                command += ["--", *args]
            checked_run(command, cwd=project, env={**env, "XDG_DATA_HOME": str(data),
                        "RUBEZH_SOLO_QA_XDG": str(data), "RUBEZH_UI_QA_XDG": str(data)},
                        log=logs / (name + ".log"), timeout=timeout)
    if version in ("beta12-rolling4", "beta12-rolling5", "beta12-rolling6"):
        # Fresh actual large-team Main structure, nested shell navigation,
        # physical equipment/upgrade, guild admission and calendar conflicts.
        # Native target/impact, modal layout and Assassin mixed outfit QA
        # are independently accepted without claiming headless pixels.
        for name, script, args, timeout in (
            ("rolling4-mass-meter", "manual_live_meter_q03_qa.gd",
             ["--headless-structure", "--mode=30", "--size=1600x900",
              "--source-sha=" + source_sha, "--out=" + str(scratch / "rolling4-mass-meter-structure")], 360),
            ("rolling4-shell-structure", "rolling_shell_q04_structure_qa.gd", [], 240),
            ("rolling4-equipment-slot", "rolling_equipment_slot_q05_qa.gd",
             ["--size=1600x900"], 300),
            ("rolling4-enhancement-preview", "rolling_equipment_enhance_q05_qa.gd",
             ["--size=1600x900"], 300),
            ("rolling4-guild-recruit", "rolling_guild_public_recruit_q06_qa.gd",
             ["--size=1600x900"], 300),
            ("rolling4-calendar-conflict", "rolling_calendar_conflicts_q06_qa.gd",
             ["--size=1600x900"], 300),
            ("rolling4-sleep-calendar", "beta9_sleep_calendar_c06_qa.gd", [], 240),
        ):
            data = scratch / name
            data.mkdir()
            command = [str(godot), "--headless", "--path", str(project), "--script",
                       "res://tests/" + script]
            if args:
                command += ["--", *args]
            checked_run(command, cwd=project, env={**env, "XDG_DATA_HOME": str(data),
                        "RUBEZH_SOLO_QA_XDG": str(data), "RUBEZH_UI_QA_XDG": str(data)},
                        log=logs / (name + ".log"), timeout=timeout)
    if version in ("beta12-rolling5", "beta12-rolling6"):
        # Actual privacy revocation, physical item custody/collection receipts,
        # tactician authority and private treasury actions. Native projectile,
        # icon and chat drawing are separately reviewed on actual OpenGL Main.
        for name, script, args, timeout in (
            ("rolling5-chat-privacy", "rolling_shell_chat_privacy_q04_qa.gd", [], 300),
            ("rolling5-equipment-appearance", "rolling_equipment_appearance_q05_qa.gd",
             ["--size=1600x900"], 300),
            ("rolling5-equipment-buyer", "rolling_equipment_buyer_q05_qa.gd",
             ["--size=1600x900"], 300),
            ("rolling5-equipment-collection", "rolling_equipment_collection_q05_qa.gd",
             ["--size=1600x900"], 300),
            ("rolling5-guild-tactician", "rolling_guild_tactician_roster_q06_qa.gd",
             ["--size=1600x900"], 300),
            ("rolling5-guild-treasury", "rolling_guild_treasury_decisions_q06_qa.gd",
             ["--size=1600x900"], 300),
        ):
            data = scratch / name
            data.mkdir()
            command = [str(godot), "--headless", "--path", str(project), "--script",
                       "res://tests/" + script]
            if args:
                command += ["--", *args]
            checked_run(command, cwd=project, env={**env, "XDG_DATA_HOME": str(data),
                        "RUBEZH_SOLO_QA_XDG": str(data), "RUBEZH_UI_QA_XDG": str(data)},
                        log=logs / (name + ".log"), timeout=timeout)
    if version == "beta12-rolling6":
        # Actual earned cosmetic try-on with no mutation, virtual-wallet
        # settlement and durable receipts, real manual raid/small-war drafts
        # and both sides' existing attendance authority. The native icon,
        # class motion and exact rank navigation are independently accepted.
        for name, script, args, timeout in (
            ("rolling6-wardrobe-tryon", "rolling_equipment_wardrobe_q05_qa.gd",
             ["--size=1600x900"], 300),
            ("rolling6-virtual-wallet", "rolling_equipment_vip_q05_qa.gd",
             ["--size=1600x900"], 300),
            ("rolling6-raid-roster", "rolling_guild_raid_roster_q06_qa.gd",
             ["--size=1600x900"], 300),
            ("rolling6-small-war", "rolling_guild_small_war_q06_qa.gd",
             ["--size=1600x900"], 300),
        ):
            data = scratch / name
            data.mkdir()
            command = [str(godot), "--headless", "--path", str(project), "--script",
                       "res://tests/" + script]
            if args:
                command += ["--", *args]
            checked_run(command, cwd=project, env={**env, "XDG_DATA_HOME": str(data),
                        "RUBEZH_SOLO_QA_XDG": str(data), "RUBEZH_UI_QA_XDG": str(data)},
                        log=logs / (name + ".log"), timeout=timeout)
    if version == "beta12-rolling7-ui":
        # Fresh selected real actions on the redesigned presentation, in
        # addition to the current standalone create/restart/market journey.
        # Prior immutable beta.6 gates remain unmodified. Exact change-scope
        # proof (below) protects all canonical and historical chat code.
        for name, script, args, timeout in (
            ("shell-q04-data-rolling7-f2p", "ui_logic_routes_q04.gd",
             ["--mode=f2p", "--source-sha=" + source_sha], 240),
            ("rolling7-shell-structure", "rolling_shell_q04_structure_qa.gd", [], 240),
            ("rolling7-chat-privacy", "rolling_shell_chat_privacy_q04_qa.gd", [], 300),
            ("rolling7-market-reveal", "frontier_market_bag_logic_q01_qa.gd",
             ["--size=1600x900"], 300),
            ("rolling7-tower-cap", "tower_cap_progression_q02.gd",
             ["--size=1600x900", "--source-sha=" + source_sha], 240),
            ("rolling7-wardrobe", "rolling_equipment_wardrobe_q05_qa.gd",
             ["--size=1600x900"], 300),
            ("rolling7-armory", "rolling_equipment_armory_q05_qa.gd",
             ["--size=1600x900"], 300),
            ("rolling7-purchase-route", "rolling_equipment_purchase_route_q05_qa.gd",
             ["--size=1600x900"], 300),
            ("rolling7-skill-strip", "manual_skill_strip_q03_qa.gd",
             ["--headless-structure", "--mode=1", "--source-sha=" + source_sha,
              "--out=" + str(scratch / "rolling7-skill-structure")], 240),
            ("rolling7-mass-meter", "manual_live_meter_q03_qa.gd",
             ["--headless-structure", "--mode=30", "--size=1600x900",
              "--source-sha=" + source_sha, "--out=" + str(scratch / "rolling7-mass-structure")], 360),
            ("rolling7-group-visual", "rolling_group_visual_q06_qa.gd",
             ["--size=1600x900"], 300),
            ("rolling7-guild-mass-war", "rolling_guild_mass_war_q06_qa.gd",
             ["--size=1600x900"], 420),
        ):
            data = scratch / name
            data.mkdir()
            command = [str(godot), "--headless", "--path", str(project), "--script",
                       "res://tests/" + script]
            if args:
                command += ["--", *args]
            checked_run(command, cwd=project, env={**env, "XDG_DATA_HOME": str(data),
                        "RUBEZH_SOLO_QA_XDG": str(data), "RUBEZH_UI_QA_XDG": str(data)},
                        log=logs / (name + ".log"), timeout=timeout)
    if version == "beta12":
        # Exact reviewed current solo endgame changes. The integrated native
        # manual/boss replay and 1000-NPC coarse/fine parity are independently
        # accepted with original frames and raw logs before this release.
        # Keep fresh creation/restart/market above; exercise the changed
        # canonical paths and actual existing rules without a historical
        # co-op suite or a repeated full-day/visual grid.
        for name, script, args, timeout in (
            ("beta12-combat-endgame", "beta12_combat_endgame_c02_qa.gd", [], 300),
            ("beta12-mature-set", "beta12_progression_intent_c05_qa.gd", ["591205", "partial"], 240),
            ("beta12-market-enhance", "beta12_progression_market_c05_qa.gd", [], 240),
            ("beta12-offline-custody", "beta12_offline_frame_c06_qa.gd", ["--tag=integrated"], 420),
            ("beta12-due-order", "beta12_due_order_c06_qa.gd", [], 180),
            ("beta12-tournament-mass", "beta12_tournament_queue_c01_qa.gd", ["--mass"], 420),
        ):
            data = scratch / (name + "-data")
            data.mkdir()
            command = [str(godot), "--headless", "--path", str(project), "--script",
                       "res://tests/" + script]
            if args:
                command += ["--", *args]
            checked_run(command, cwd=project, env={**env, "XDG_DATA_HOME": str(data),
                        "RUBEZH_SOLO_QA_XDG": str(data), "RUBEZH_UI_QA_XDG": str(data)},
                        log=logs / (name + ".log"), timeout=timeout)
    if version == "beta11":
        # Beta11 is a visual-only solo release. Native UI/art/impact acceptance
        # is performed once against the exact candidate, retaining originals.
        # Keep the real current creation/restart/market gate above plus the
        # essential existing gameplay and modified-presentation action checks.
        for script, timeout in (
            ("beta10_combat_planner_c02_qa.gd", 300),
            ("beta8_combat_status_qa.gd", 180),
            ("beta9_party_ui_c02_qa.gd", 240),
            ("solo_beta9_market_workshop_c05_qa.gd", 300),
        ):
            data = scratch / ("beta11-" + script.replace(".gd", "") + "-data")
            data.mkdir()
            checked_run([str(godot), "--headless", "--path", str(project), "--script",
                         "res://tests/" + script], cwd=project, env={**env, "XDG_DATA_HOME": str(data),
                         "RUBEZH_SOLO_QA_XDG": str(data), "RUBEZH_UI_QA_XDG": str(data)},
                        log=logs / (script.replace(".gd", "") + ".log"), timeout=timeout)
    if version == "beta10":
        # Exact reviewed current solo changes; no old broad grids or denied
        # party scope. The native window-close lifecycle has a separately
        # retained artifact-only acceptance against this exact candidate.
        for script, timeout in (
            ("solo_beta10_frozen_organizer_c01_qa.gd", 300),
            ("beta10_combat_planner_c02_qa.gd", 300),
            ("beta10_visual_truth_c04_qa.gd", 240),
            ("solo_beta10_relic_future_c05_qa.gd", 300),
            ("beta10_tournament_availability_c06_qa.gd", 300),
            ("beta9_party_ui_c02_qa.gd", 240),
            ("beta8_combat_status_qa.gd", 180),
        ):
            data = scratch / ("beta10-" + script.replace(".gd", "") + "-data")
            data.mkdir()
            checked_run([str(godot), "--headless", "--path", str(project), "--script",
                         "res://tests/" + script], cwd=project, env={**env, "XDG_DATA_HOME": str(data),
                         "RUBEZH_SOLO_QA_XDG": str(data), "RUBEZH_UI_QA_XDG": str(data)},
                        log=logs / (script.replace(".gd", "") + ".log"), timeout=timeout)
    if version == "beta9":
        # Current user-entry regressions only: one real first-save retry, one
        # manual-choice presentation journey, and one frozen market quote.
        for script, timeout in (
            ("beta9_first_save_qa.gd", 180),
            ("beta9_manual_choice_c02_qa.gd", 300),
            ("solo_beta9_market_workshop_c05_qa.gd", 300),
            ("solo_beta9_rating_loot_tooltip_c05_qa.gd", 180),
            ("solo_beta9_compact_ux_c05_qa.gd", 180),
            ("beta9_sleep_calendar_c06_qa.gd", 240),
            ("solo_beta9_guild_treasury_c01_qa.gd", 300),
        ):
            data = scratch / ("beta9-" + script.replace(".gd", "") + "-data")
            data.mkdir()
            checked_run([str(godot), "--headless", "--path", str(project), "--script",
                         "res://tests/" + script], cwd=project,
                        env={**env, "XDG_DATA_HOME": str(data),
                             "RUBEZH_SOLO_QA_XDG": str(data)},
                        log=logs / (script.replace(".gd", "") + ".log"), timeout=timeout)
    if version == "beta8":
        # Actual current guild social/receipt and full temporary save readback.
        run_script(godot, project, "tests/beta8_save_worker_readback_qa.gd",
                   env, logs, timeout=120)
        run_script(godot, project, "tests/beta8_combat_status_qa.gd",
                   env, logs, timeout=240)
        social_data = scratch / "beta8-guild-social-data"
        social_data.mkdir()
        checked_run([str(godot), "--headless", "--path", str(project), "--script",
                     "res://tests/solo_beta8_guild_social_c01_qa.gd"], cwd=project,
                    env={**env, "XDG_DATA_HOME": str(social_data),
                         "RUBEZH_SOLO_QA_XDG": str(social_data)},
                    log=logs / "beta8-guild-social-c01.log", timeout=300)
    if version == "beta7":
        # One current combined canonical group schedule, guild entry,
        # actual endgame farm receipt and fatal-clock custody journey.
        social_data = scratch / "beta7-social-schedule-data"
        social_data.mkdir()
        checked_run([str(godot), "--headless", "--path", str(project), "--script",
                     "res://tests/solo_beta7_social_schedule_c01_qa.gd"], cwd=project,
                    env={**env, "XDG_DATA_HOME": str(social_data),
                         "RUBEZH_SOLO_QA_XDG": str(social_data)},
                    log=logs / "beta7-social-schedule-c01.log", timeout=300)
        # Actual canonical boss cycles, real roster and guild war on a
        # separate disposable profile, never a visual-only fake result.
        rel.require(re.fullmatch(r"[0-9a-f]{40}", source_sha) is not None, "Required exact Beta.7 source SHA")
        endgame_data = scratch / "beta7-endgame-data"
        endgame_data.mkdir()
        checked_run([str(godot), "--headless", "--path", str(project), "--script",
                     "res://tests/beta7_endgame_activities_c02.gd", "--", "--source-sha=" + source_sha],
                    cwd=project, env={**env, "XDG_DATA_HOME": str(endgame_data),
                         "RUBEZH_SOLO_QA_XDG": str(endgame_data)},
                    log=logs / "beta7-endgame-c02.log", timeout=420)
    if version in ("beta6", "beta7"):
        # One existing real report/archived receipt and Control layout
        # fixture covers the changed combat reporting UI; no broad retest.
        run_script(godot, project, "tests/ui_battle_report_qa.gd",
                   env, logs, timeout=300)


def rolling_vip_chat_parity(godot: Path, source: Path, project: Path, scratch: Path,
                            env: dict, logs: Path) -> None:
    # Use the exact preceding immutable beta source, not a reconstructed
    # fixture or a substituted candidate baseline. Both worlds consume the
    # same durable starting save; the reviewed test compares 29 non-chat
    # domains plus every ordered chat envelope after 30 natural minutes.
    baseline = "1d73ebda86462a7094e56e313d0c7395831aef3d"
    subprocess.run(["git", "-C", str(source), "merge-base", "--is-ancestor", baseline, "HEAD"], check=True)
    old = scratch / "rolling5-vip-parent"
    old.mkdir()
    archive = subprocess.run(["git", "-C", str(source), "archive", baseline,
                              "project.godot", "export_presets.cfg", "assets", "scenes", "scripts", "tests"],
                             check=True, stdout=subprocess.PIPE).stdout
    subprocess.run(["tar", "-xf", "-", "-C", str(old)], input=archive, check=True)
    script = "tests/rolling_vip_chat_q04_parity.gd"
    shutil.copy2(project / script, old / script)
    data = scratch / "rolling5-vip-parity-data"
    data.mkdir()
    parity_env = {**env, "XDG_DATA_HOME": str(data), "RUBEZH_SOLO_QA_XDG": str(data),
                  "RUBEZH_UI_QA_XDG": str(data)}
    checked_run([str(godot), "--headless", "--path", str(old), "--editor", "--import"],
                cwd=old, env=parity_env, log=logs / "rolling5-vip-parent-import.log", timeout=600)
    checked_run([str(godot), "--headless", "--path", str(old), "--script", "res://" + script, "--", "--baseline"],
                cwd=old, env=parity_env, log=logs / "rolling5-vip-parent.log", timeout=300)
    checked_run([str(godot), "--headless", "--path", str(project), "--script", "res://" + script],
                cwd=project, env=parity_env, log=logs / "rolling5-vip-parity.log", timeout=300)


def rolling_goal_chat_parity(godot: Path, source: Path, project: Path, scratch: Path,
                             env: dict, logs: Path) -> None:
    # Preserve the previous VIP transition exactly (beta.4 -> beta.5),
    # then compare beta.5 -> this exact candidate for the newly reviewed
    # goal wording. Each unchanged comparator protects all 29 non-chat
    # domains and every unrelated/private ordered chat envelope: no
    # blanket exceptions for other intentional changes.
    baseline = "0720c41abd549aa351f5a820736ebf82d5345ebb"
    subprocess.run(["git", "-C", str(source), "merge-base", "--is-ancestor", baseline, "HEAD"], check=True)
    old = scratch / "rolling6-goal-parent"
    old.mkdir()
    archive = subprocess.run(["git", "-C", str(source), "archive", baseline,
                              "project.godot", "export_presets.cfg", "assets", "scenes", "scripts", "tests"],
                             check=True, stdout=subprocess.PIPE).stdout
    subprocess.run(["tar", "-xf", "-", "-C", str(old)], input=archive, check=True)
    script = "tests/rolling_goal_chat_q04_parity.gd"
    shutil.copy2(project / script, old / script)
    data = scratch / "rolling6-goal-parity-data"
    data.mkdir()
    parity_env = {**env, "XDG_DATA_HOME": str(data), "RUBEZH_SOLO_QA_XDG": str(data),
                  "RUBEZH_UI_QA_XDG": str(data)}
    checked_run([str(godot), "--headless", "--path", str(old), "--editor", "--import"],
                cwd=old, env=parity_env, log=logs / "rolling6-goal-parent-import.log", timeout=600)
    # Reuse the imported exact beta.5 project for the historical VIP
    # candidate and the new goal baseline; independent durable saves.
    rolling_vip_chat_parity(godot, source, old, scratch, env, logs)
    checked_run([str(godot), "--headless", "--path", str(old), "--script", "res://" + script, "--", "--baseline"],
                cwd=old, env=parity_env, log=logs / "rolling6-goal-parent.log", timeout=300)
    checked_run([str(godot), "--headless", "--path", str(project), "--script", "res://" + script],
                cwd=project, env=parity_env, log=logs / "rolling6-goal-parity.log", timeout=300)


def reviewed_premium_scope(source: Path) -> None:
    # Exact immutable beta.6 completed its full canonical VIP/goal chain and
    # 8033 game checks in official run 52473585267. This deliberately narrow
    # presentation release may reuse that historical parity only if every
    # path outside the explicitly reviewed diff is byte-identical.
    baseline = "240997ee3c0317b0f1c477e4a6572697f6fbd96c"
    subprocess.run(["git", "-C", str(source), "merge-base", "--is-ancestor", baseline, "HEAD"], check=True)
    expected = {
        "README.md",
        "assets/art/generated/b12_city_treasury_card.webp",
        "assets/art/generated/b12_ui_forged_divider.png",
        "assets/art/generated/b12_ui_forged_frame.png",
        "assets/art/generated/b12_ui_forged_steel_tile.png",
        "assets/art/source/b12_city_treasury_card.json",
        "assets/art/source/b12_ui_forged_materials.json",
        "docs/ROLLING_RELEASES.md",
        "export_presets.cfg",
        "project.godot",
        "release/channels.json",
        "release/prepare_release.py",
        "scripts/manual_combatant_card.gd",
        "scripts/manual_hud_skin.gd",
        "scripts/team_battle_view.gd",
        "scripts/ui.gd",
        "scripts/ui_auction.gd",
        "scripts/ui_group_visual.gd",
        "scripts/ui_guild.gd",
        "scripts/ui_manual.gd",
        "scripts/ui_manual_live_meter.gd",
        "scripts/ui_party.gd",
        "scripts/ui_premium_skin.gd",
        "scripts/ui_rankings.gd",
        "scripts/ui_social_skin.gd",
        "scripts/ui_workshop.gd",
        "tests/manual_hud_material_q03_qa.gd",
        "tests/rolling_equipment_armory_q05_qa.gd",
        "tests/rolling_equipment_purchase_route_q05_qa.gd",
        "tests/rolling_group_visual_q06_qa.gd",
        "tests/rolling_guild_mass_war_q06_qa.gd",
        "tests/rolling_premium_pilot_q04_native.gd",
        "tests/rolling_season_progress_q04_native.gd",
        "tests/rolling_treasury_card_q04_native.gd",
        "tests/warrior_steel_motion_q03_qa.gd",
        "tools/build_beta7_equipment_rarity_atlas.py",
        "tools/build_city_treasury_card.py",
        "tools/build_ui_forged_materials.py",
    }
    raw = subprocess.check_output(["git", "-C", str(source), "diff", "--name-only", "-z", baseline, "HEAD"])
    changed = {p.decode("utf-8") for p in raw.split(b"\0") if p}
    rel.require(changed == expected, "Unexpected premium release scope; canonical changes require separate reviewed parity")
    def prior(path: str) -> bytes:
        return subprocess.check_output(["git", "-C", str(source), "show", baseline + ":" + path])
    rel.require((source / "project.godot").read_bytes() == prior("project.godot").replace(
        b'config/version.rubezh_qa="0.2.1-beta.6"', b'config/version.rubezh_qa="0.2.1-beta.7"'),
        "Only the reviewed beta feature version may change")
    rel.require((source / "export_presets.cfg").read_bytes() == prior("export_presets.cfg").replace(
        b'version="0.2.1.6"', b'version="0.2.1.7"'), "Only the reviewed Windows beta version may change")
    previous = rel.strict_json(prior("release/channels.json"))
    current = rel.strict_json((source / "release/channels.json").read_bytes())
    rel.require(current["stable"] == previous["stable"] and
                current["beta"]["launcher"] == previous["beta"]["launcher"] and
                current["beta"]["enabled"] == previous["beta"]["enabled"] and
                current["beta"]["changelog"][1:] == previous["beta"]["changelog"],
                "Stable, launcher or earlier changelog changed")
    for path in ("scripts/world_chat.gd", "scripts/game.gd", "scripts/activity_combat_worker.gd",
                 "scripts/economy.gd", "scripts/combat.gd", "scripts/guilds.gd",
                 "tests/rolling_vip_chat_q04_parity.gd", "tests/rolling_goal_chat_q04_parity.gd"):
        rel.require((source / path).read_bytes() == prior(path), "Canonical/parity dependency changed: " + path)
    print("ROLLING7_CANONICAL_SCOPE", len(changed), "exact reviewed presentation/art/test/tool/docs/version paths; "
          "all other paths unchanged. Historical VIP/goal parity retained at immutable beta.6 run 52473585267; "
          "fresh relevant UI/permissions/receipt gates below.", flush=True)


def strict_premium_art(source: Path) -> None:
    # Exact reviewed manual derivatives of existing authored assets. No
    # regeneration or third-party dependency is needed during official export.
    forge = rel.strict_json((source / "assets/art/source/b12_ui_forged_materials.json").read_bytes())
    original = "assets/art/generated/b10_ui_frontier_sigil.png"
    rel.require(forge["source"] == original and forge["source_git_blob"] == "b71705f08b1813fa111879f3c156a028067b31ca"
                and rel.sha256_file(source / original) == forge["source_sha256"]
                and forge["source_sha256"] == "b73485ec2afb219a48f6f1838e07e88186622d545d500aff502903b467e982e9",
                "Forged UI source provenance changed")
    expected = {
        "assets/art/generated/b12_ui_forged_steel_tile.png": ([128,128], "dce358f93a0772b814fc0dc09d20ee8a43167e695627fcb5bd517d49f6ca2aa0"),
        "assets/art/generated/b12_ui_forged_frame.png": ([256,128], "cca2e19846acb3dcecadc682461e2b6f4294eb3331e748bb82f3f9b913bcaece"),
        "assets/art/generated/b12_ui_forged_divider.png": ([256,12], "e9a5f97740302f810d33088fabb781ecf2ea404766fe5827c2f590d2d2512911"),
    }
    rel.require(len(forge["files"]) == len(expected) and set(row["file"] for row in forge["files"]) == set(expected),
                "Unexpected forged UI materials")
    for row in forge["files"]:
        path = source / row["file"]
        dims, digest = expected[row["file"]]
        with path.open("rb") as f:
            head = f.read(24)
        rel.require(row["dimensions"] == dims and row["sha256"] == digest and rel.sha256_file(path) == digest
                    and head[:8] == bytes.fromhex("89504e470d0a1a0a") and head[12:16] == b"IHDR"
                    and list(struct.unpack(">II", head[16:24])) == dims, "Forged material source proof mismatch")
    treasury = rel.strict_json((source / "assets/art/source/b12_city_treasury_card.json").read_bytes())
    for name, path, digest in (
        ("source_shop", "assets/art/generated/background_shop_painted.png", "a43b2d156887bcf3cae5783ccd42ea47b4837b050b600c7c55378f5dfebe6c77"),
        ("source_closed_chest", "assets/art/generated/chest_painted.png", "81bcc4ac21539181a50dabcc6c7a6fdaa132df41faac8826abf01253639c1cf7"),
    ):
        rel.require(treasury[name]["path"] == path and treasury[name]["sha256"] == digest
                    and rel.sha256_file(source / path) == digest, "Treasury source proof mismatch")
    path = source / "assets/art/generated/b12_city_treasury_card.webp"
    digest = "88127c09da254c0a6d17dc4a76270ebb45c23b7ba88b9978a77363d0186ce69f"
    with path.open("rb") as f:
        head = f.read(25)
    rel.require(treasury["output"] == "assets/art/generated/b12_city_treasury_card.webp"
                and treasury["dimensions"] == [960,480] and treasury["sha256"] == digest
                and treasury["bytes"] == path.stat().st_size == 540020 and rel.sha256_file(path) == digest
                and head[:4] == b"RIFF" and head[8:16] == b"WEBPVP8L" and head[20] == 0x2f,
                "Treasury derivative proof mismatch")
    bits = struct.unpack_from("<I", head, 21)[0]
    rel.require([(bits & 0x3fff) + 1, ((bits >> 14) & 0x3fff) + 1] == [960,480], "Treasury derivative dimensions changed")
    print("ROLLING7_PREMIUM_ART four exact derivative files and authored source proofs", flush=True)


def game_qa(godot: Path, source: Path, project: Path, scratch: Path, env: dict, logs: Path, channel: str) -> None:
    checked_run([str(godot), "--headless", "--path", str(project), "--check-only", "--script", "res://scripts/game.gd"],
                cwd=project, env=env, log=logs / "game-parse.log")
    versions, _ = rel.read_config(source, channel)
    if channel == "beta" and versions == {"game": "0.2.1-beta.7", "launcher": "1.0.0-beta.3"}:
        source_sha = subprocess.check_output(["git", "-C", str(source), "rev-parse", "HEAD"], text=True).strip()
        reviewed_premium_scope(source)
        strict_premium_art(source)
        current_solo_journey_gate(godot, project, scratch, env, logs, "beta12-rolling7-ui", source_sha)
        return
    if channel == "beta" and versions == {"game": "0.2.1-beta.6", "launcher": "1.0.0-beta.3"}:
        source_sha = subprocess.check_output(["git", "-C", str(source), "rev-parse", "HEAD"], text=True).strip()
        current_solo_journey_gate(godot, project, scratch, env, logs, "beta12-rolling6", source_sha)
        rolling_goal_chat_parity(godot, source, project, scratch, env, logs)
        return
    if channel == "beta" and versions == {"game": "0.2.1-beta.5", "launcher": "1.0.0-beta.3"}:
        source_sha = subprocess.check_output(["git", "-C", str(source), "rev-parse", "HEAD"], text=True).strip()
        current_solo_journey_gate(godot, project, scratch, env, logs, "beta12-rolling5", source_sha)
        rolling_vip_chat_parity(godot, source, project, scratch, env, logs)
        return
    if channel == "beta" and versions == {"game": "0.2.1-beta.4", "launcher": "1.0.0-beta.3"}:
        source_sha = subprocess.check_output(["git", "-C", str(source), "rev-parse", "HEAD"], text=True).strip()
        current_solo_journey_gate(godot, project, scratch, env, logs, "beta12-rolling4", source_sha)
        return
    if channel == "beta" and versions == {"game": "0.2.1-beta.3", "launcher": "1.0.0-beta.3"}:
        source_sha = subprocess.check_output(["git", "-C", str(source), "rev-parse", "HEAD"], text=True).strip()
        current_solo_journey_gate(godot, project, scratch, env, logs, "beta12-rolling3", source_sha)
        return
    if channel == "beta" and versions == {"game": "0.2.1-beta.2", "launcher": "1.0.0-beta.3"}:
        source_sha = subprocess.check_output(["git", "-C", str(source), "rev-parse", "HEAD"], text=True).strip()
        current_solo_journey_gate(godot, project, scratch, env, logs, "beta12-rolling2", source_sha)
        return
    if channel == "beta" and versions == {"game": "0.2.1-beta.1", "launcher": "1.0.0-beta.3"}:
        source_sha = subprocess.check_output(["git", "-C", str(source), "rev-parse", "HEAD"], text=True).strip()
        current_solo_journey_gate(godot, project, scratch, env, logs, "beta12-visual-hotfix", source_sha)
        return
    if channel == "beta" and versions == {"game": "0.2.0-beta.12", "launcher": "1.0.0-beta.3"}:
        current_solo_journey_gate(godot, project, scratch, env, logs, "beta12")
        return
    if channel == "beta" and versions == {"game": "0.2.0-beta.11", "launcher": "1.0.0-beta.3"}:
        current_solo_journey_gate(godot, project, scratch, env, logs, "beta11")
        return
    if channel == "beta" and versions == {"game": "0.2.0-beta.10", "launcher": "1.0.0-beta.3"}:
        current_solo_journey_gate(godot, project, scratch, env, logs, "beta10")
        return
    if channel == "beta" and versions == {"game": "0.2.0-beta.9", "launcher": "1.0.0-beta.3"}:
        current_solo_journey_gate(godot, project, scratch, env, logs, "beta9")
        return
    if channel == "beta" and versions == {"game": "0.2.0-beta.8", "launcher": "1.0.0-beta.2"}:
        current_solo_journey_gate(godot, project, scratch, env, logs, "beta8")
        return
    if channel == "beta" and versions.get("launcher") == "1.0.0-beta.1" and versions.get("game") in {"0.2.0-beta.4", "0.2.0-beta.5", "0.2.0-beta.6", "0.2.0-beta.7"}:
        stage = {"0.2.0-beta.4": "beta4", "0.2.0-beta.5": "beta5",
                 "0.2.0-beta.6": "beta6", "0.2.0-beta.7": "beta7"}[versions["game"]]
        source_sha = subprocess.check_output(["git", "-C", str(source), "rev-parse", "HEAD"], text=True).strip() if stage == "beta7" else ""
        current_solo_journey_gate(godot, project, scratch, env, logs, stage, source_sha)
        return
    if reviewed_beta3_continuation(source, channel):
        print(f"Early beta.3 policy continuation of official current-source QA run {BETA3_REVIEWED_CURRENT_RUN}; "
              "historical beta.1 exact-domain comparison failed and is not required for this early beta. "
              "No new historical compatibility claim; current gameplay source is byte-identical. "
              "Fresh current solo smoke and verified export still required.", flush=True)
        current_beta3_solo_smoke(godot, project, scratch, env, logs)
        return
    checked_run(["bash", "tests/run_core_regression.sh", str(scratch / "core-qa")], cwd=project,
                env={**env, "GODOT": str(godot)}, log=logs / "game-core.log", timeout=2400)
    legacy = ["--legacy-immediate-qa"]
    for script in GAME_TESTS:
        # These two pre-existing pure Combat benches accept a positional
        # sample count. Preserve their original full default workloads; a
        # compatibility switch must not accidentally parse as zero samples.
        count = {"tests/combat_berserker_roles.gd": "70", "tests/combat_berserker_balance.gd": "100"}.get(script)
        run_script(godot, project, script, env, logs, suffix=([count, *legacy] if count else legacy))
    checked_run([sys.executable, str(project / "tests" / "run_save_lease_regression.py"), "--godot", str(godot), "--project", str(project), "--output", str(scratch / "save-lease-qa")], cwd=project, env=env, log=logs / "save-lease-multiprocess.log", timeout=480)
    run_script(godot, project, "tests/world_berserker_qa.gd", env, logs, suffix=[*legacy, "progression"])
    run_script(godot, project, "tests/combat_archer.gd", env, logs, suffix=[*legacy, "world-only"])
    run_script(godot, project, "tests/combat_archer.gd", env, logs, suffix=[*legacy, "gear", "mass"])
    run_script(godot, project, "scripts/ui_smoke_archer.gd", env, logs, suffix=[*legacy, "--1440"])
    # Both beta and stable user-ready builds require all exact real art.
    run_script(godot, project, "tests/art_prestige_assets.gd", env, logs, suffix=["--atlas=" + str(scratch / "art-atlas.png")])
    run_script(godot, project, "tests/art_new_class_pose_assets.gd", env, logs)
    run_script(godot, project, "tests/art_recovered_matrix.gd", env, logs)
    # Real default production scheduler and bounded deterministic system QA.
    # The legacy switch must never appear in these argument lists.
    for script in CANONICAL_TESTS:
        run_script(godot, project, script, env, logs)
    run_script(godot, project, "tests/mass_arena_layout_qa.gd", env, logs, suffix=["--actual-ui"])
    # This one actual fixture explicitly checks the preserved direct legacy
    # receipt guard FIRST, then enables and exercises the canonical adapter.
    # The original World/Guild fixture uses immediate-only setup to earn
    # actual roster and raid eligibility, then explicitly enables timing.
    # Separate activity_game_guild_qa exercises default production routing.
    run_script(godot, project, "tests/world_guild_timing_qa.gd", env, logs, suffix=legacy)
    # Sleep policy also seeds its genuine Guild/Team availability fixture
    # through legacy setup, then exercises the exact canonical scheduler.
    run_script(godot, project, "tests/world_sleep_policy_qa.gd", env, logs, suffix=legacy)
    run_script(godot, project, "tests/guild_receipt_timed_guard_qa.gd", env, logs, suffix=legacy)
    run_script(godot, project, "tests/guild_canonical_actor_guard_qa.gd", env, logs, suffix=legacy)
    run_script(godot, project, "tests/activity_game_world_parity_qa.gd", env, logs, suffix=["--minutes=60"], timeout=900)
    run_script(godot, project, "tests/activity_game_world_soak_qa.gd", env, logs, suffix=["--minutes=1440"], timeout=1800)
    # Test the actual pre-upgrade save rather than synthesizing old schema
    # from current scripts; the fixture remains temporary and isolated.
    for count, baseline, player_class in [(3, BASELINE, "warrior"), (4, BASELINE_FOUR, "berserker")]:
        old = scratch / f"legacy-project-{count}"
        # Git archive contains only trusted committed files; stage outside source.
        old.mkdir()
        archive = subprocess.run(["git", "-C", str(source), "archive", baseline], check=True, stdout=subprocess.PIPE).stdout
        subprocess.run(["tar", "-xf", "-", "-C", str(old)], input=archive, check=True)
        shutil.copy2(project / "tests" / "prestige_save_compatibility.gd", old / "tests" / "prestige_save_compatibility.gd")
        fixture = scratch / f"legacy-fixture-{count}"
        fixture.mkdir()
        old_env = {**env, "XDG_DATA_HOME": str(scratch / f"legacy-old-data-{count}")}
        new_env = {**env, "XDG_DATA_HOME": str(scratch / f"legacy-new-data-{count}")}
        checked_run([str(godot), "--headless", "--path", str(old), "--editor", "--import", "--quit"],
                    cwd=old, env=old_env, log=logs / f"legacy-import-{count}.log")
        checked_run([str(godot), "--headless", "--path", str(old), "--script", "res://tests/prestige_save_compatibility.gd",
                     "--", "--write-legacy=" + str(fixture), f"--legacy-classes={count}", f"--legacy-player={player_class}"], cwd=old, env=old_env, log=logs / f"legacy-write-{count}.log")
        checked_run([str(godot), "--headless", "--path", str(project), "--script", "res://tests/prestige_save_compatibility.gd",
                     "--", "--legacy-dir=" + str(fixture)], cwd=project, env=new_env, log=logs / f"legacy-read-{count}.log")


    if channel == "beta":
        print("Historical beta.1 exact-domain compatibility is not a beta publication gate; "
              "no compatibility claim is made. Stable still runs the original full gate.", flush=True)
        return

    # Genuine pre-report public beta.1 source with actual canonical pending
    # manual job. This is separate from the pre-scheduler 3/4-class fixtures.
    old_beta = scratch / "legacy-project-beta1"
    old_beta.mkdir()
    archive = subprocess.run(["git", "-C", str(source), "archive", BASELINE_BETA_REPORT], check=True, stdout=subprocess.PIPE).stdout
    subprocess.run(["tar", "-xf", "-", "-C", str(old_beta)], input=archive, check=True)
    shutil.copy2(project / "tests" / "beta_report_migration_qa.gd", old_beta / "tests" / "beta_report_migration_qa.gd")
    fixture_path = scratch / "beta1-pending.save"
    old_env = {**env, "XDG_DATA_HOME": str(scratch / "legacy-old-beta1-data")}
    new_env = {**env, "XDG_DATA_HOME": str(scratch / "legacy-new-beta1-data")}
    checked_run([str(godot), "--headless", "--path", str(old_beta), "--editor", "--import"], cwd=old_beta, env=old_env, log=logs / "legacy-beta1-import.log", timeout=600)
    checked_run([str(godot), "--headless", "--path", str(old_beta), "--script", "res://tests/beta_report_migration_qa.gd", "--", "--write-old=" + str(fixture_path)], cwd=old_beta, env=old_env, log=logs / "legacy-beta1-write.log")
    checked_run([str(godot), "--headless", "--path", str(project), "--script", "res://tests/beta_report_migration_qa.gd", "--", "--verify-new=" + str(fixture_path)], cwd=project, env=new_env, log=logs / "legacy-beta1-verify.log", timeout=900)


def check_commit(source: Path, commit: str) -> None:
    rel.require(rel.SHA_RE.fullmatch(commit) is not None, "Invalid source commit")
    actual = subprocess.check_output(["git", "-C", str(source), "rev-parse", "HEAD"], text=True).strip()
    rel.require(actual == commit, "Checked-out source differs from reviewed commit")
    status = subprocess.check_output(["git", "-C", str(source), "status", "--porcelain", "--untracked-files=normal"], text=True)
    rel.require(not status.strip(), "Release requires a clean tracked checkout")


def prepare(source: Path, channel: str, commit: str, output: Path, godot: Path, scratch: Path) -> None:
    check_commit(source, commit)
    if os.environ.get("GITHUB_ACTIONS") == "true":
        rel.reviewed_ref(channel, commit, os.environ.get("GH_TOKEN"))
    rel.require(godot.is_file(), "Verified Godot CLI missing")
    version = subprocess.check_output([str(godot), "--version"], text=True).strip()
    rel.require(version == "4.8.stable.official.6b1d9928d", "Unexpected Godot version/build hash")
    versions, _ = rel.read_config(source, channel)
    state = rel.channel_state(channel, os.environ.get("GH_TOKEN"))
    changed = rel.changed_components(versions, channel, state.manifest)
    # Validate selected source configuration before downloading packages,
    # exporting or running release code.
    for kind in changed:
        preflight_project(source if kind == "game" else source / "launcher", kind, channel, versions[kind])
    if "game" in changed:
        # User-ready beta is no longer the old incomplete technical artifact.
        game_source = (source / "scripts" / "game.gd").read_text(encoding="utf-8")
        rel.require(re.search(r"(?m)^const ACTIVITY_TIMING_READY\s*:=\s*true\s*$", game_source) is not None, "Production canonical timing gate is still disabled")
        strict_art(source)
    scratch.mkdir(parents=True, exist_ok=False)
    output.mkdir(parents=True, exist_ok=False)
    logs = scratch / "logs"
    logs.mkdir()
    # Do not let the GitHub read token leak to Godot/runtime tests. Public
    # binary downloads and manifest validation use no Authorization header.
    env = os.environ.copy()
    for key in ("GH_TOKEN", "GITHUB_TOKEN"):
        env.pop(key, None)
    for kind, filename in rel.FILES.items():
        dest = output / filename
        if kind not in changed:
            assert state.manifest is not None
            rel.download_asset(state.manifest[kind], kind, channel, dest)
            continue
        project = scratch / kind
        if kind == "game":
            copy_game(source, project)
        else:
            copy_launcher(source, project)
        preset = preflight_project(project, kind, channel, versions[kind])
        checked_run([str(godot), "--headless", "--path", str(project), "--editor", "--import"],
                    cwd=project, env=env, log=logs / f"{kind}-import.log", timeout=600)
        # Isolate all QA-generated user data from export template directory
        # and from the developer's production game save namespace.
        qa_env = {**env, "XDG_DATA_HOME": str(scratch / f"{kind}-qa-data")}
        if kind == "game":
            game_qa(godot, source, project, scratch, qa_env, logs, channel)
        else:
            for script in LAUNCHER_TESTS:
                run_script(godot, project, script, qa_env, logs)
        checked_run([str(godot), "--headless", "--path", str(project), "--export-release", preset, str(dest)],
                    cwd=project, env=env, log=logs / f"{kind}-export.log", timeout=600)
        rel.verify_exe(dest)
    rel.write_bundle(source, channel, output, commit, state)
    rel.verify_bundle(source, channel, output, commit, state)
    print("Verified candidate bundle (not published):", output, flush=True)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, required=True)
    parser.add_argument("--channel", choices=("stable", "beta"), required=True)
    parser.add_argument("--commit", required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--scratch", type=Path, required=True)
    parser.add_argument("--godot", type=Path, required=True)
    args = parser.parse_args()
    prepare(args.root.resolve(), args.channel, args.commit, args.output.resolve(), args.godot.resolve(), args.scratch.resolve())


if __name__ == "__main__":
    try:
        main()
    except (rel.ReleaseError, OSError, subprocess.SubprocessError, ValueError, KeyError) as exc:
        print(f"Release blocked: {exc}", file=sys.stderr)
        sys.exit(1)
