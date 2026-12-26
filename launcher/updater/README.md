# Rubezh updater core

Godot 4.8, the separate `launcher/` project. This updater touches **only the directory containing the exported launcher**: `Rubezh.exe`, `RubezhLauncher.exe`, and known files in `.rubezh-updater/`. It does not open, move, or delete the game's `user://` saves. Keep beta and stable launchers in separate portable folders; the channel marker prevents mixing existing installations. No administrator access, shell interpreter, archive extraction, or remote command is used.

## Public Godot API

`res://updater/launcher_updater.gd` is a `Node`. Before displaying UI or creating a normal instance, call its static `handle_helper_startup()`; return immediately if true. Otherwise create one updater, attach it, connect `state_changed(snapshot)`, `progress_changed(downloaded,total,phase)`, and `operation_finished(ok,error)`, then call `initialize()` (it schedules the initial check). `get_state()` gives a snapshot with authoritative capabilities. Actions: `check_updates()`, `install_game()`, `update_launcher()`, `cancel()`, `retry()`, `launch_game()` / `play()`. Game startup uses only the locally verified adjacent executable.

## Manifest contract and trust

Stable: `https://github.com/mirsh1b/offline-mmorpg-text-vk/releases/latest/download/update.json`. Export feature `rubezh_launcher_beta` selects only the separately fixed GitHub raw `refs/heads/beta-channel/update.json` pointer. Stable accepts stable versions; beta accepts prerelease versions. Current launcher version is taken from `application/config/version` with feature overrides. The schema is:

```json
{
  "schema": 1,
  "game": {"version": "0.2.0-beta.1", "url": "https://github.com/mirsh1b/offline-mmorpg-text-vk/releases/download/<tag>/Rubezh.exe", "sha256": "<64 hex digits>", "size_bytes": 12345678},
  "launcher": {"version": "1.0.0-beta.1", "url": "https://github.com/mirsh1b/offline-mmorpg-text-vk/releases/download/<tag>/RubezhLauncher.exe", "sha256": "<64 hex digits>", "size_bytes": 12345678},
  "changelog": [{"title": "Название", "body": "Изменения", "date": "2026-12-26"}]
}
```

The example is illustrative, not a published release. Actual direct binary URLs must have immutable versioned tags, exact names and the fixed repository. Every redirect is inspected; only the repo and its explicitly recognized signed GitHub release-asset CDN may be followed. No authorization headers or credentials. TLS verifies the requested hostname against platform/default trusted roots, including an optional OS-configured unauthenticated HTTP CONNECT proxy. Manifest limit 256 KiB; each binary limit 1 GiB and exact declared length, SHA-256, x86-64 PE executable format. `ZIP` payloads are not supported. The trust anchor is the designated public HTTPS repository and its release manifest; SHA checks detect altered/mismatched bytes, not a malicious modification by the repository publisher or an attacker who can rewrite both local binary and local verified metadata.

Downloads are staged on the same volume; old executable and its metadata are preserved by a filesystem journal until the verified replacement is committed. A failed transfer or canceled operation leaves the old verified game playable, including when the network is unavailable. On the next startup a valid interrupted journal either finishes a confirmed verified rename or restores the previous bytes. Symlinks and path traversal are rejected. The updater serializes access with a portable PID lock and inspects actual Windows processes through fixed `System32/tasklist.exe` arguments; it checks that the game is stopped before replacing either executable. If process state cannot be confirmed, replacement stops. Godot's file-path checks are not a security boundary against a hostile concurrent local process already able to rewrite the portable directory.

Self-update copies the current locally verified launcher to `RubezhUpdaterHelper.exe` in staging. The helper confirms readiness with a nonce, waits for the current process to exit, verifies the exact staged hash/size again, uses the same transaction protocol, then restarts the fixed launcher name with a local readiness nonce. If the replacement fails to start or exits before acknowledging, the helper restores and relaunches the old binary. If a replacement remains running without confirming startup, no forced kill or overwrite is attempted: the journal and old backup are retained for safe recovery. No downloaded script is executed.

## QA

From repository root, with Godot 4.8 and isolated `XDG_DATA_HOME` (or equivalent test profile):

```sh
godot --headless --path launcher --script res://tests/updater_qa.gd
godot --headless --path launcher --script res://tests/updater_live_endpoint.gd -- beta assets
```

The first command is deterministic offline/transaction/security QA with test-double network and Windows process launch, and actual local file/hash/rollback checks. The second is read-only live HTTPS QA against the fixed public beta pointer and exact release EXE bytes; omit `assets` for manifest-only. It deliberately exits nonzero while the endpoint is absent or not valid, and does not install or run the downloaded release. Windows native helper/relaunch must also be exercised on Windows; a Linux test double is not evidence that Windows process and filesystem behavior was executed.
