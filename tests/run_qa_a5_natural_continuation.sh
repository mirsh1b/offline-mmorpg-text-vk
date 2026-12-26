#!/usr/bin/env bash
# Guarded independent V2 natural continuation. Do NOT run until the full
# branch gate owner explicitly clears resources. This is not a release gate.
set -euo pipefail
BASELINE=2818d86f30c80dff24ff360db5aeb5658d89504f
# Exact preserved SYNTHETIC checkpoint, not a user save. Digest only; the
# private archive/report/log/actors or actual save are not stored in Git.
SYNTHETIC_SHA=53028577301ebf1b4a58394934abc9cd1799ff4da291ca41c834647b9589a784
usage(){ echo "After resource clearance only: A5_RESOURCE_CLEARANCE=confirmed $0 ABS_SYNTHETIC_SAVE ABS_FRESH_RUN_DIR 1440|2880 [GODOT_ABS_PATH]" >&2; exit 2; }
[ "${A5_RESOURCE_CLEARANCE:-}" = confirmed ] || usage
[ "$#" -ge 3 ] && [ "$#" -le 4 ] || usage
[[ "$1" = /* && "$2" = /* ]] || usage
[[ "$3" = 1440 || "$3" = 2880 ]] || usage
source_save="$(realpath -e -- "$1")"; run_dir="$(realpath -m -- "$2")"; minutes="$3"
root="$(cd "$(dirname "$0")/.." && pwd -P)"
engine="${4:-$(command -v godot || true)}"
[ -n "$engine" ] && [[ "$engine" = /* ]] && [ -x "$engine" ] || { echo 'Godot executable is required'; exit 2; }
[ -f "$source_save" ] && [ ! -e "$run_dir" ] || { echo 'Exact file and fresh output directory required'; exit 2; }
case "$run_dir/" in "$root/"*) echo 'Private data directory must be outside the Git checkout'; exit 2;; esac
case "$source_save" in "$root/"*) echo 'Private synthetic original must be outside the Git checkout'; exit 2;; esac
[ "$(sha256sum -- "$source_save" | cut -d' ' -f1)" = "$SYNTHETIC_SHA" ] || { echo 'Refusing anything except verified synthetic V1 bytes'; exit 2; }
head="$(git -C "$root" rev-parse HEAD)"
git -C "$root" merge-base --is-ancestor "$BASELINE" "$head" || { echo 'Wrong beta.2 baseline'; exit 2; }
# Only this QA branch's source/test/doc additions may differ from the frozen baseline.
# If testing another product revision, prepare and separately authorize a fresh harness.
while IFS= read -r changed; do
  case "$changed" in
    docs/QA_COMMANDER_ABILITY_MATRIX_A5.md|docs/QA_NATURAL_CONTINUATION_A5.md|tests/qa_a5_real_ability_events.gd|tests/qa_a5_real_ability_events.gd.uid|tests/qa_a5_natural_continuation.gd|tests/qa_a5_natural_continuation.gd.uid|tests/run_qa_a5_natural_continuation.sh) ;;
    "") ;;
    *) echo "Unexpected source difference vs exact recovered baseline: $changed" >&2; exit 2;;
  esac
done < <(git -C "$root" diff --name-only "$BASELINE" "$head")
git -C "$root" diff --quiet && git -C "$root" diff --cached --quiet || { echo 'Commit and verify all changes before execution'; exit 2; }
# mkdir without -p for the run root is the one-attempt guard. No resume/retry
# overwrites old evidence; preserve any partial migration/load failure too.
mkdir -- "$run_dir"
chmod 700 "$run_dir"
mkdir -p "$run_dir/data/godot/app_userdata/Рубеж" "$run_dir/config" "$run_dir/cache"
working="$run_dir/data/godot/app_userdata/Рубеж/qa-a5-continuation.save"
cp -- "$source_save" "$working"; chmod 600 "$working"
[ "$(sha256sum -- "$working" | cut -d' ' -f1)" = "$SYNTHETIC_SHA" ] || { echo 'Work copy hash mismatch'; exit 2; }
exec 9>"$run_dir/run.lock"
flock -n 9 || { echo 'Already running'; exit 3; }
# Source hash, date and engine identity are private local evidence.
printf 'head=%s\nbaseline=%s\nsynthetic_base_sha256=%s\nstart_utc=%s\nminutes=%s\n' "$head" "$BASELINE" "$SYNTHETIC_SHA" "$(date -u +%FT%TZ)" "$minutes" >"$run_dir/run-start.txt"
export XDG_DATA_HOME="$run_dir/data" XDG_CONFIG_HOME="$run_dir/config" XDG_CACHE_HOME="$run_dir/cache"
export GODOT_SILENCE_ROOT_WARNING=1
set +e
python3 - "$engine" "$root" "$run_dir" "$minutes" "$head" "$SYNTHETIC_SHA" "$source_save" <<'PYRUN'
import json, resource, subprocess, sys, time
from pathlib import Path
engine, root, run_dir, minutes, head, sha, origin = sys.argv[1:]
run = Path(run_dir)
started = time.monotonic()
with (run/'run-console.log').open('wb') as out:
    process = subprocess.Popen(['nice','-n','10',engine,'--headless','--path',root,'--script','tests/qa_a5_natural_continuation.gd','--',f'--minutes={minutes}',f'--source={head}',f'--expected-sha={sha}',f'--origin={origin}'], stdout=out, stderr=subprocess.STDOUT)
    (run/'engine-pid.txt').write_text(str(process.pid)+'\n')
    rc=process.wait()
usage = resource.getrusage(resource.RUSAGE_CHILDREN)
(run/'run-resources.txt').write_text(json.dumps({'exit_code':rc,'wall_seconds':time.monotonic()-started,'peak_rss_kib':usage.ru_maxrss,'user_seconds':usage.ru_utime,'system_seconds':usage.ru_stime},indent=2)+'\n')
sys.exit(rc)
PYRUN
rc=$?
set -e
printf 'exit=%s\nend_utc=%s\n' "$rc" "$(date -u +%FT%TZ)" >"$run_dir/run-exit.txt"
sha256sum -- "$source_save" "$working" >"$run_dir/final-save-hashes.txt"
if [ "$(sha256sum -- "$source_save" | cut -d' ' -f1)" != "$SYNTHETIC_SHA" ]; then echo 'Protected synthetic source hash changed!'; exit 6; fi
exit "$rc"
