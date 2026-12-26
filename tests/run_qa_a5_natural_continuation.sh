#!/usr/bin/env bash
# One independent V2 natural continuation chunk (360 canonical minutes).
# Do NOT run until the gate owner explicitly clears resources. Not a release gate.
set -euo pipefail
BASELINE=2818d86f30c80dff24ff360db5aeb5658d89504f
SYNTHETIC_SHA=53028577301ebf1b4a58394934abc9cd1799ff4da291ca41c834647b9589a784
usage(){ echo "After resource clearance only: A5_RESOURCE_CLEARANCE=confirmed $0 ABS_SYNTHETIC_SAVE ABS_FRESH_RUN_DIR 1440|2880 CHUNK_START GODOT_ABS_PATH [PRIOR_ARCHIVE_ABS PRIOR_ARCHIVE_SHA PRIOR_LIBRARY_ID]" >&2; exit 2; }
[ "${A5_RESOURCE_CLEARANCE:-}" = confirmed ] || usage
[ "$#" -eq 5 ] || [ "$#" -eq 8 ] || usage
[[ "$1" = /* && "$2" = /* && "$5" = /* ]] || usage
[[ "$3" = 1440 || "$3" = 2880 ]] || usage
[[ "$4" =~ ^(0|[1-9][0-9]{0,3})$ ]] || usage
source_save="$(realpath -e -- "$1")"; run_dir="$(realpath -m -- "$2")"; total="$3"; start="$4"; engine="$5"
(( start % 360 == 0 && start + 360 <= total )) || usage
if (( start == 0 )); then [ "$#" -eq 5 ] || usage; else [ "$#" -eq 8 ] && [[ "$6" = /* && "$7" =~ ^[0-9a-f]{64}$ && "$8" = libfile* ]] || usage; fi
root="$(cd "$(dirname "$0")/.." && pwd -P)"
helper="$root/tests/qa_a5_chunk_archive.py"
[ -x "$engine" ] || { echo 'Godot executable is required'; exit 2; }
[ -f "$source_save" ] && [ ! -e "$run_dir" ] || { echo 'Exact file and fresh output directory required'; exit 2; }
case "$run_dir/" in "$root/"*) echo 'Private data directory must be outside the Git checkout'; exit 2;; esac
case "$source_save" in "$root/"*) echo 'Private synthetic original must be outside the Git checkout'; exit 2;; esac
[ "$(sha256sum -- "$source_save" | cut -d' ' -f1)" = "$SYNTHETIC_SHA" ] || { echo 'Refusing anything except verified synthetic V1 bytes'; exit 2; }
head="$(git -C "$root" rev-parse HEAD)"
git -C "$root" merge-base --is-ancestor "$BASELINE" "$head" || { echo 'Wrong beta.2 baseline'; exit 2; }
# Only this QA branch's source/test/doc additions may differ from frozen beta.2.
while IFS= read -r changed; do
  case "$changed" in
    docs/QA_COMMANDER_ABILITY_MATRIX_A5.md|docs/QA_NATURAL_CONTINUATION_A5.md|tests/qa_a5_real_ability_events.gd|tests/qa_a5_real_ability_events.gd.uid|tests/qa_a5_natural_continuation.gd|tests/qa_a5_natural_continuation.gd.uid|tests/run_qa_a5_natural_continuation.sh|tests/qa_a5_chunk_archive.py) ;;
    "") ;;
    *) echo "Unexpected source difference vs exact recovered baseline: $changed" >&2; exit 2;;
  esac
done < <(git -C "$root" diff --name-only "$BASELINE" "$head")
git -C "$root" diff --quiet && git -C "$root" diff --cached --quiet || { echo 'Commit and verify all changes before execution'; exit 2; }
# One fresh run directory and one process. Do not select among repeated
# attempts. Any incomplete chunk is retained and isn't a resumable checkpoint.
mkdir -- "$run_dir"
chmod 700 "$run_dir"
userdata="$run_dir/data/godot/app_userdata/Рубеж"
mkdir -p "$userdata" "$run_dir/config" "$run_dir/cache" "$run_dir/input"
working="$userdata/qa-a5-continuation.save"
input_sha="$SYNTHETIC_SHA"; policy_sha=""; prior_archive_sha=""; prior_library_id=""
if (( start == 0 )); then
  cp -- "$source_save" "$working"
else
  prior="$(realpath -e -- "$6")"; prior_archive_sha="$7"; prior_library_id="$8"
  case "$prior" in "$root/"*) echo 'Private prior archive must be outside checkout'; exit 2;; esac
  # Caller must have confirmed the prior Library upload succeeded, retained
  # its actual library ID and SHA separately; never resume on a local-only file.
  verified="$(python3 "$helper" prepare "$prior" "$prior_archive_sha" "$prior_library_id" "$run_dir/input" "$head" "$total" "$start")"
  read -r input_sha policy_sha <<< "$verified"
  cp -- "$run_dir/input/continuation.save" "$working"
  cp -- "$run_dir/input/policy-state.bin" "$userdata/qa-a5-prior-policy.bin"
  [ "$(sha256sum -- "$userdata/qa-a5-prior-policy.bin" | cut -d' ' -f1)" = "$policy_sha" ] || { echo 'Policy copy hash mismatch'; exit 2; }
fi
chmod 600 "$working"
[ "$(sha256sum -- "$working" | cut -d' ' -f1)" = "$input_sha" ] || { echo 'Work copy hash mismatch'; exit 2; }
exec 9>"$run_dir/run.lock"
flock -n 9 || { echo 'Already running'; exit 3; }
printf 'head=%s\nbaseline=%s\nsynthetic_base_sha256=%s\ninput_save_sha256=%s\nprior_archive_sha256=%s\nstart_utc=%s\ntotal_minutes=%s\nchunk_start=%s\nchunk_end=%s\n' "$head" "$BASELINE" "$SYNTHETIC_SHA" "$input_sha" "$prior_archive_sha" "$(date -u +%FT%TZ)" "$total" "$start" "$((start+360))" >"$run_dir/run-start.txt"
export XDG_DATA_HOME="$run_dir/data" XDG_CONFIG_HOME="$run_dir/config" XDG_CACHE_HOME="$run_dir/cache"
export GODOT_SILENCE_ROOT_WARNING=1
set +e
python3 - "$engine" "$root" "$run_dir" "$total" "$start" "$head" "$input_sha" "$source_save" "$policy_sha" "$prior_archive_sha" <<'PYRUN'
import json, resource, subprocess, sys, time
from pathlib import Path
engine, root, run_dir, total, start, head, sha, origin, policy, prior = sys.argv[1:]
run = Path(run_dir)
started = time.monotonic()
with (run/'run-console.log').open('wb') as out:
    process = subprocess.Popen(['nice','-n','10',engine,'--headless','--path',root,'--script','tests/qa_a5_natural_continuation.gd','--',f'--total-minutes={total}',f'--chunk-start={start}',f'--source={head}',f'--expected-sha={sha}',f'--origin={origin}',f'--prior-policy-sha={policy}',f'--prior-archive-sha={prior}'], stdout=out, stderr=subprocess.STDOUT)
    (run/'engine-pid.txt').write_text(str(process.pid)+'\n')
    rc=process.wait()
usage = resource.getrusage(resource.RUSAGE_CHILDREN)
(run/'run-resources.txt').write_text(json.dumps({'exit_code':rc,'wall_seconds':time.monotonic()-started,'peak_rss_kib':usage.ru_maxrss,'user_seconds':usage.ru_utime,'system_seconds':usage.ru_stime},indent=2)+'\n')
sys.exit(rc)
PYRUN
rc=$?
set -e
printf 'exit=%s\nend_utc=%s\n' "$rc" "$(date -u +%FT%TZ)" >"$run_dir/run-exit.txt"
{ sha256sum -- "$source_save"; if [ -f "$working" ]; then sha256sum -- "$working"; else echo "working save missing (partial)"; fi; } >"$run_dir/final-save-hashes.txt"
if [ "$(sha256sum -- "$source_save" | cut -d' ' -f1)" != "$SYNTHETIC_SHA" ]; then echo 'Protected synthetic source hash changed!'; exit 6; fi
# Package exact raw evidence even on partial/failure, but only a verified
# completed manifest can be used as continuation input. Upload it to the
# private Library before any next chunk. The helper does not upload data.
python3 "$helper" pack "$run_dir" "$rc" "$head" "$total" "$start" "$input_sha" "$prior_archive_sha" "$prior_library_id" | tee "$run_dir/package-receipt.json"
