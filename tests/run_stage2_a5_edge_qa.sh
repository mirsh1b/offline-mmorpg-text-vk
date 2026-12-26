#!/usr/bin/env bash
# One separately approved exact Stage2 QA-only engine, no user/live save.
set -euo pipefail
BASE=8bb12851a476c58001dc1af6b38b28791d55048d
usage(){ echo "After explicit separate resource and wall-budget clearance: A5_STAGE2_EDGE_CLEARANCE=confirmed $0 season|pending-pair ABS_FRESH_PRIVATE_RUN GODOT_ABS_PATH EXACT_QA_SHA APPROVED_WALL_SECONDS_1_TO_300" >&2; exit 2; }
[ "${A5_STAGE2_EDGE_CLEARANCE:-}" = confirmed ] || usage
[ "$#" -eq 5 ] || usage
case "$1" in season) driver=tests/stage2_a5_season_cross_domain_driver.gd;; pending-pair) driver=tests/stage2_a5_pending_pair_driver.gd;; *) usage;; esac
[[ "$2" = /* && "$3" = /* && "$4" =~ ^[0-9a-f]{40}$ && "$5" =~ ^[1-9][0-9]{0,2}$ ]] && (( $5<=300 )) || usage
case_name="$1"; run_dir="$(realpath -m -- "$2")";engine="$3";expected_source="$4";wall_seconds="$5"
root="$(cd "$(dirname "$0")/.." && pwd -P)"
[ ! -e "$run_dir" ] && [ -x "$engine" ] || { echo 'Fresh private output and executable required'; exit 2; }
case "$run_dir/" in "$root/"*) echo 'Private data must remain outside checkout'; exit 2;; esac
head="$(git -C "$root" rev-parse HEAD)"
[ "$head" = "$expected_source" ] && git -C "$root" merge-base --is-ancestor "$BASE" "$head" || { echo 'Wrong exact corrected-source QA child'; exit 2; }
while IFS= read -r changed; do
  case "$changed" in
    docs/QA_STAGE2_CROSS_DOMAIN_A5.md|tests/stage2_a5_cross_domain_qa.gd|tests/stage2_a5_cross_domain_qa.gd.uid|tests/stage2_a5_season_cross_domain_driver.gd|tests/stage2_a5_season_cross_domain_driver.gd.uid|tests/stage2_a5_pending_pair_driver.gd|tests/stage2_a5_pending_pair_driver.gd.uid|tests/run_stage2_a5_edge_qa.sh|"") ;;
    *) echo "Unexpected production/source difference vs corrected owner: $changed" >&2; exit 2;;
  esac
done < <(git -C "$root" diff --name-only "$BASE" "$head")
[ -z "$(git -C "$root" status --porcelain)" ] || { echo 'Exact clean source required'; exit 2; }
available="$(awk '/^MemAvailable:/{print $2}' /proc/meminfo)"
[[ "$available" =~ ^[0-9]+$ ]] && ((available>=5242880)) || { echo 'Startup <5GiB, no engine'; exit 7; }
mkdir -m 700 -- "$run_dir"
mkdir -m 700 -- "$run_dir/data" "$run_dir/config" "$run_dir/cache"
export XDG_DATA_HOME="$run_dir/data" XDG_CONFIG_HOME="$run_dir/config" XDG_CACHE_HOME="$run_dir/cache" A5_STAGE2_EDGE_PRIVATE_XDG="$run_dir/data" GODOT_SILENCE_ROOT_WARNING=1
printf 'head=%s\ncorrected_owner_base=%s\ncase=%s\ndriver=%s\napproved_wall_seconds=%s\nstart_utc=%s\n' "$head" "$BASE" "$case_name" "$driver" "$wall_seconds" "$(date -u +%FT%TZ)" >"$run_dir/run-start.txt"
exec 9>"$run_dir/run.lock";flock -n 9 || exit 3
set +e
python3 - "$engine" "$root" "$run_dir" "$driver" "$wall_seconds" <<'PY'
import datetime,json,resource,subprocess,sys,time
from pathlib import Path
engine,root,run_dir,driver,budget=sys.argv[1:];run=Path(run_dir);start=time.monotonic();deadline=start+int(budget);process=None;reason='';minimum=None;rc=125

def available():
    with open('/proc/meminfo',encoding='ascii') as f:
        for line in f:
            if line.startswith('MemAvailable:'):return int(line.split()[1])
    return 0

with (run/'resource-guard.jsonl').open('x') as guard,(run/'run-console.log').open('xb') as out:
    def sample(phase):
        global minimum
        a=available();minimum=a if minimum is None else min(minimum,a)
        guard.write(json.dumps({'utc':datetime.datetime.now(datetime.timezone.utc).isoformat(),'phase':phase,'available_kib':a,'wall_elapsed_seconds':time.monotonic()-start,'stop_reason':reason})+'\n');guard.flush();return a
    if sample('startup')>=5*1024*1024:
        try:
            process=subprocess.Popen(['nice','-n','10',engine,'--headless','--path',root,'--script',driver],stdout=out,stderr=subprocess.STDOUT)
            (run/'engine-pid.txt').write_text(str(process.pid)+'\n')
            while process.poll() is None:
                if sample('live')<=3*1024*1024:
                    reason='memory';sample('guard_stop');process.terminate()
                    try:process.wait(timeout=min(2,max(0,deadline-time.monotonic())))
                    except subprocess.TimeoutExpired:process.kill();process.wait()
                    break
                remaining=deadline-time.monotonic()
                if remaining<=0:
                    reason='wall_timeout';sample('wall_stop');process.kill();process.wait();break
                time.sleep(min(2,remaining))
            rc=process.wait()
            if not reason and time.monotonic()>deadline:reason='wall_observed_overrun'
            sample('engine_exit')
            if reason:rc=124 if reason in ('wall_timeout','wall_observed_overrun') else 125
        except OSError as e:
            out.write(str(e).encode()+b'\n');out.flush()
            if process is not None and process.poll() is None:process.kill();process.wait()
            reason='launch_or_guard_error';rc=125
    else:reason='startup_memory';sample('startup_blocked')
usage=resource.getrusage(resource.RUSAGE_CHILDREN)
(run/'run-resources.txt').write_text(json.dumps({'exit_code':rc,'wall_seconds':time.monotonic()-start,'approved_wall_seconds':int(budget),'peak_rss_kib':usage.ru_maxrss,'minimum_available_kib':minimum,'stop_reason':reason,'launch_count':int(process is not None)},indent=2)+'\n')
sys.exit(rc)
PY
rc=$?
set -e
printf 'exit=%s\nend_utc=%s\n' "$rc" "$(date -u +%FT%TZ)" >"$run_dir/run-exit.txt"
# Private raw logs and any actual synthetic fixture/save/checkpoint retained,
# including blocked/not-positive or safety-aborted run. No automatic retry.
find "$run_dir/data" -type f -name '*.save' -print0 | sort -z | xargs -0 -r sha256sum -- >"$run_dir/private-save-hashes.txt"
git -C "$root" status --porcelain >"$run_dir/source-status-after.txt"
if (( rc != 0 )); then echo 'Actual QA incomplete/failed; preserve private logs and fixture bytes';fi
exit "$rc"
