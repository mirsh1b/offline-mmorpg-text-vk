#!/usr/bin/env bash
# Separately authorized fixed six-hour V3 after completed V2, one worker only.
set -euo pipefail
BASELINE=2818d86f30c80dff24ff360db5aeb5658d89504f
V2_SOURCE=3a45222d235e6db7f28553b8538953a2685af49e
SYNTHETIC_SHA=53028577301ebf1b4a58394934abc9cd1799ff4da291ca41c834647b9589a784
V2_ARCHIVE_SHA=8ad731a5567a6d9f1aafb0d2e7315ea8da269ced9e29c51c0e9d8f4d94fccdd5
V2_SAVE_SHA=5d453b70233604c08ae77db0da57056ad354085cb14a7407cf6652be67272bab
V2_POLICY_SHA=252e50178ef9343c118405d87b40a41f5f8d2962b9816fd495c212d2500b1cc3
usage(){ echo "After explicit V3 resource clearance only: A5_V3_RESOURCE_CLEARANCE=confirmed $0 ABS_SYNTHETIC_ORIGINAL ABS_FRESH_V3_DIR GODOT_ABS_PATH PRIOR_V2_ARCHIVE_ABS PRIOR_V2_ARCHIVE_SHA PRIOR_V2_LIBRARY_ID" >&2; exit 2; }
[ "${A5_V3_RESOURCE_CLEARANCE:-}" = confirmed ] || usage
[ "$#" -eq 6 ] || usage
[[ "$1" = /* && "$2" = /* && "$3" = /* && "$4" = /* && "$5" = "$V2_ARCHIVE_SHA" && "$6" = libfile* ]] || usage
source_save="$(realpath -e -- "$1")"; run_dir="$(realpath -m -- "$2")"; engine="$3"
prior="$(realpath -e -- "$4")"; prior_archive_sha="$5"; prior_library_id="$6"
root="$(cd "$(dirname "$0")/.." && pwd -P)"
helper="$root/tests/qa_a5_v3_archive.py"
[ -x "$engine" ] && [ -f "$source_save" ] && [ -f "$prior" ] && [ ! -e "$run_dir" ] || { echo 'Exact files, engine, and fresh directory required'; exit 2; }
for path in "$run_dir/" "$source_save" "$prior"; do case "$path" in "$root/"*) echo 'Private evidence must remain outside Git checkout'; exit 2;; esac; done
[ "$(sha256sum -- "$source_save" | cut -d' ' -f1)" = "$SYNTHETIC_SHA" ] && [ "$(sha256sum -- "$prior" | cut -d' ' -f1)" = "$V2_ARCHIVE_SHA" ] || { echo 'Refusing anything except verified immutable V1 original and V2 final archive'; exit 2; }
head="$(git -C "$root" rev-parse HEAD)"
git -C "$root" merge-base --is-ancestor "$BASELINE" "$V2_SOURCE" && git -C "$root" merge-base --is-ancestor "$V2_SOURCE" "$head" || { echo 'Wrong beta.2 or V2 source'; exit 2; }
# V2 test/doc source and every production file remain identical to audited V2.
while IFS= read -r changed; do
  case "$changed" in
    docs/QA_NATURAL_V3_A5.md|tests/qa_a5_natural_v3.gd|tests/qa_a5_natural_v3.gd.uid|tests/qa_a5_v3_archive.py|tests/run_qa_a5_natural_v3.sh) ;;
    "") ;;
    *) echo "Unexpected source difference vs exact completed V2: $changed" >&2; exit 2;;
  esac
done < <(git -C "$root" diff --name-only "$V2_SOURCE" "$head")
[ -z "$(git -C "$root" status --porcelain)" ] || { echo 'Commit and verify all changes before execution'; exit 2; }
available="$(awk '/^MemAvailable:/{print $2}' /proc/meminfo)"
[[ "$available" =~ ^[0-9]+$ ]] && ((available>=5242880)) || { echo 'Fresh V3 startup resource guard below 5GiB, no engine launched'; exit 7; }
mkdir -- "$run_dir"
chmod 700 "$run_dir"
userdata="$run_dir/data/godot/app_userdata/Рубеж"
mkdir -p "$userdata" "$run_dir/config" "$run_dir/cache" "$run_dir/input"
working="$userdata/qa-a5-continuation.save"
export PYTHONDONTWRITEBYTECODE=1
verified="$(python3 "$helper" prepare "$prior" "$prior_archive_sha" "$prior_library_id" "$run_dir/input")"
read -r input_sha policy_sha <<< "$verified"
[ "$input_sha" = "$V2_SAVE_SHA" ] && [ "$policy_sha" = "$V2_POLICY_SHA" ] || { echo 'Exact V2 output receipt mismatch'; exit 2; }
cp -- "$run_dir/input/continuation.save" "$working"
cp -- "$run_dir/input/policy-state.bin" "$userdata/qa-a5-prior-policy.bin"
chmod 600 "$working" "$userdata/qa-a5-prior-policy.bin"
chmod 400 "$run_dir/input/continuation.save" "$run_dir/input/policy-state.bin"
[ "$(sha256sum -- "$working" | cut -d' ' -f1)" = "$input_sha" ] && [ "$(sha256sum -- "$userdata/qa-a5-prior-policy.bin" | cut -d' ' -f1)" = "$policy_sha" ] || { echo 'Exact work copy hash mismatch'; exit 2; }
exec 9>"$run_dir/run.lock"
flock -n 9 || { echo 'Already running'; exit 3; }
printf 'phase=V3\nhead=%s\nbaseline=%s\nv2_source=%s\nsynthetic_base_sha256=%s\ninput_save_sha256=%s\ninput_policy_sha256=%s\nprior_v2_archive_sha256=%s\nstart_utc=%s\nv2_final_world_min=5760\nv3_fixed_minutes=360\nv3_final_world_min=6120\n' "$head" "$BASELINE" "$V2_SOURCE" "$SYNTHETIC_SHA" "$input_sha" "$policy_sha" "$prior_archive_sha" "$(date -u +%FT%TZ)" >"$run_dir/run-start.txt"
export XDG_DATA_HOME="$run_dir/data" XDG_CONFIG_HOME="$run_dir/config" XDG_CACHE_HOME="$run_dir/cache"
export GODOT_SILENCE_ROOT_WARNING=1
# Recheck immediately before the single engine launch (not just before archive
# staging); continuously guard only our process. Stop honestly if unsafe.
set +e
python3 - "$engine" "$root" "$run_dir" "$head" "$input_sha" "$source_save" "$policy_sha" "$prior_archive_sha" <<'PYRUN'
import datetime, json, resource, subprocess, sys, time
from pathlib import Path
engine, root, run_dir, head, sha, origin, policy, prior = sys.argv[1:]
run = Path(run_dir)
started = time.monotonic()
process = None
rc = 125
minimum = None
stopped = False

def available_kib():
    with open('/proc/meminfo',encoding='ascii') as f:
        for line in f:
            if line.startswith('MemAvailable:'):return int(line.split()[1])
    return 0

with (run/'resource-guard.jsonl').open('x',encoding='utf-8') as guard, (run/'run-console.log').open('wb') as out:
    def sample(phase, stop=False):
        global minimum
        available=available_kib();minimum=available if minimum is None else min(available,minimum)
        guard.write(json.dumps({'utc':datetime.datetime.now(datetime.timezone.utc).isoformat(),'phase':phase,'available_kib':available,'stopped':stop})+'\n');guard.flush()
        return available
    if sample('startup')>=5*1024*1024:
        try:
            process=subprocess.Popen(['nice','-n','10',engine,'--headless','--path',root,'--script','tests/qa_a5_natural_v3.gd','--',f'--source={head}',f'--expected-sha={sha}',f'--origin={origin}',f'--prior-policy-sha={policy}',f'--prior-archive-sha={prior}'],stdout=out,stderr=subprocess.STDOUT)
            (run/'engine-pid.txt').write_text(str(process.pid)+'\n')
            while process.poll() is None:
                if sample('live')<=3*1024*1024:
                    stopped=True;sample('guard_stop',True)
                    process.terminate()
                    try:process.wait(timeout=10)
                    except subprocess.TimeoutExpired:process.kill();process.wait()
                    break
                time.sleep(2)
            rc=process.wait()
            sample('engine_exit',stopped)
            if stopped:rc=125
        except (OSError,ValueError) as error:
            out.write(str(error).encode()+b'\n');out.flush()
            if process is not None and process.poll() is None:process.terminate();process.wait()
            sample('launch_error',True);rc=125
    else:
        sample('startup_blocked',True)
usage=resource.getrusage(resource.RUSAGE_CHILDREN)
(run/'run-resources.txt').write_text(json.dumps({'exit_code':rc,'wall_seconds':time.monotonic()-started,'peak_rss_kib':usage.ru_maxrss,'user_seconds':usage.ru_utime,'system_seconds':usage.ru_stime,'minimum_available_kib':minimum,'guard_stopped':stopped,'launch_count':int(process is not None)},indent=2)+'\n')
sys.exit(rc)
PYRUN
rc=$?
set -e
printf 'exit=%s\nend_utc=%s\n' "$rc" "$(date -u +%FT%TZ)" >"$run_dir/run-exit.txt"
{ sha256sum -- "$source_save" "$prior"; if [ -f "$working" ]; then sha256sum -- "$working"; else echo 'working save missing (partial)'; fi; } >"$run_dir/final-save-hashes.txt"
[ "$(sha256sum -- "$source_save" | cut -d' ' -f1)" = "$SYNTHETIC_SHA" ] && [ "$(sha256sum -- "$prior" | cut -d' ' -f1)" = "$V2_ARCHIVE_SHA" ] && [ "$(sha256sum -- "$run_dir/input/continuation.save" | cut -d' ' -f1)" = "$input_sha" ] && [ "$(sha256sum -- "$run_dir/input/policy-state.bin" | cut -d' ' -f1)" = "$policy_sha" ] || { echo 'Protected synthetic source or V2 archive changed!'; exit 6; }
python3 "$helper" pack "$run_dir" "$rc" "$head" "$prior_library_id" | tee "$run_dir/package-receipt.json"
