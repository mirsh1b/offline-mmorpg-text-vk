#!/usr/bin/env bash
# One separately cleared future prototype engine; no live user save.
set -euo pipefail
BASE=27d44f1d65929aabb7317b60cfc811fe760768a2
INPUT_SHA=6be8eec93a5dec854a287363a62bd94698bfca0774bfd52bae3f6d45973c8a15
usage(){ echo "After explicit resource and wall-budget clearance: A5_CHAT_PRESENTATION_CLEARANCE=confirmed $0 ABS_SYNTHETIC_PROTECTED_V3 ABS_FRESH_PRIVATE_RUN GODOT_ABS_PATH EXACT_SOURCE_SHA APPROVED_WALL_SECONDS_1_TO_300" >&2; exit 2; }
[ "${A5_CHAT_PRESENTATION_CLEARANCE:-}" = confirmed ] || usage
[ "$#" -eq 5 ] || usage
[[ "$1" = /* && "$2" = /* && "$3" = /* && "$4" =~ ^[0-9a-f]{40}$ && "$5" =~ ^[1-9][0-9]{0,2}$ ]] && (( $5<=300 )) || usage
source_save="$(realpath -e -- "$1")"; run_dir="$(realpath -m -- "$2")"; engine="$3"; expected_source="$4"; wall_seconds="$5"
root="$(cd "$(dirname "$0")/.." && pwd -P)"
[ -f "$source_save" ] && [ ! -e "$run_dir" ] && [ -x "$engine" ] || { echo 'Exact file, fresh private output directory and engine required'; exit 2; }
for path in "$run_dir/" "$source_save"; do case "$path" in "$root/"*) echo 'Private data must remain outside checkout'; exit 2;; esac; done
[ "$(sha256sum -- "$source_save" | cut -d' ' -f1)" = "$INPUT_SHA" ] || { echo 'Refusing anything except verified synthetic V3 final bytes'; exit 2; }
head="$(git -C "$root" rev-parse HEAD)"
[ "$head" = "$expected_source" ] && git -C "$root" merge-base --is-ancestor "$BASE" "$head" || { echo 'Wrong exact future prototype source'; exit 2; }
while IFS= read -r changed; do
  case "$changed" in
    docs/QA_CHAT_PRESENTATION_A5.md|scripts/chat_presentation.gd|scripts/chat_presentation.gd.uid|tests/chat_presentation_contract_qa.gd|tests/chat_presentation_contract_qa.gd.uid|tests/chat_presentation_world_qa.gd|tests/chat_presentation_world_qa.gd.uid|tests/run_chat_presentation_world_qa.sh) ;;
    "") ;;
    *) echo "Unexpected source difference vs exact owner custody base: $changed" >&2; exit 2;;
  esac
done < <(git -C "$root" diff --name-only "$BASE" "$head")
[ -z "$(git -C "$root" status --porcelain)" ] || { echo 'Exact clean source required'; exit 2; }
available="$(awk '/^MemAvailable:/{print $2}' /proc/meminfo)"
[[ "$available" =~ ^[0-9]+$ ]] && ((available>=5242880)) || { echo 'Startup <5GiB, no engine'; exit 7; }
mkdir -m 700 -- "$run_dir"
userdata="$run_dir/data/godot/app_userdata/Рубеж"
mkdir -p "$userdata" "$run_dir/config" "$run_dir/cache"
working="$userdata/qa-a5-chat-presentation.save"
cp -- "$source_save" "$working";chmod 600 "$working"
[ "$(sha256sum -- "$working" | cut -d' ' -f1)" = "$INPUT_SHA" ] || exit 2
printf 'head=%s\nowner_custody_base=%s\ninput_sha=%s\ncanonical_minutes_per_lane=30\napproved_wall_seconds=%s\nstart_utc=%s\n' "$head" "$BASE" "$INPUT_SHA" "$wall_seconds" "$(date -u +%FT%TZ)" >"$run_dir/run-start.txt"
export XDG_DATA_HOME="$run_dir/data" XDG_CONFIG_HOME="$run_dir/config" XDG_CACHE_HOME="$run_dir/cache" GODOT_SILENCE_ROOT_WARNING=1
exec 9>"$run_dir/run.lock";flock -n 9 || exit 3
set +e
python3 - "$engine" "$root" "$run_dir" "$head" "$source_save" "$wall_seconds" <<'PY'
import datetime,json,resource,subprocess,sys,time
from pathlib import Path
engine,root,run_dir,head,origin,budget=sys.argv[1:];run=Path(run_dir);start=time.monotonic();deadline=start+int(budget);process=None;stopped=False;reason='';minimum=None;rc=125

def available():
    with open('/proc/meminfo',encoding='ascii') as f:
        for line in f:
            if line.startswith('MemAvailable:'):return int(line.split()[1])
    return 0

with (run/'resource-guard.jsonl').open('x') as guard,(run/'run-console.log').open('xb') as out:
    def sample(phase):
        global minimum
        a=available();minimum=a if minimum is None else min(minimum,a)
        guard.write(json.dumps({'utc':datetime.datetime.now(datetime.timezone.utc).isoformat(),'phase':phase,'available_kib':a,'wall_elapsed_seconds':time.monotonic()-start,'stopped':stopped,'stop_reason':reason})+'\n');guard.flush();return a
    if sample('startup')>=5*1024*1024:
        try:
            process=subprocess.Popen(['nice','-n','10',engine,'--headless','--path',root,'--script','tests/chat_presentation_world_qa.gd','--',f'--source={head}',f'--protected={origin}'],stdout=out,stderr=subprocess.STDOUT)
            (run/'engine-pid.txt').write_text(str(process.pid)+'\n')
            while process.poll() is None:
                if sample('live')<=3*1024*1024:
                    stopped=True;reason='memory';sample('guard_stop');process.terminate()
                    try:process.wait(timeout=min(2,max(0,deadline-time.monotonic())))
                    except subprocess.TimeoutExpired:process.kill();process.wait()
                    break
                remaining=deadline-time.monotonic()
                if remaining<=0:
                    # The actual child has a bounded wall budget, independent
                    # of canonical clock progress. Do not retry or continue.
                    stopped=True;reason='wall_timeout';sample('wall_stop');process.kill();process.wait();break
                time.sleep(min(2,remaining))
            rc=process.wait()
            if not stopped and time.monotonic()>deadline:
                # Conservative if scheduling delayed observation of exit.
                stopped=True;reason='wall_observed_overrun'
            sample('engine_exit')
            if stopped:rc=124 if reason in ('wall_timeout','wall_observed_overrun') else 125
        except OSError as e:
            out.write(str(e).encode()+b'\n');out.flush()
            if process is not None and process.poll() is None:process.kill();process.wait()
            stopped=True;reason='launch_or_guard_error';rc=125
    else:stopped=True;reason='startup_memory';sample('startup_blocked')
usage=resource.getrusage(resource.RUSAGE_CHILDREN)
(run/'run-resources.txt').write_text(json.dumps({'exit_code':rc,'wall_seconds':time.monotonic()-start,'approved_wall_seconds':int(budget),'peak_rss_kib':usage.ru_maxrss,'minimum_available_kib':minimum,'guard_stopped':stopped,'stop_reason':reason,'launch_count':int(process is not None)},indent=2)+'\n')
sys.exit(rc)
PY
rc=$?
set -e
printf 'exit=%s\nend_utc=%s\n' "$rc" "$(date -u +%FT%TZ)" >"$run_dir/run-exit.txt"
sha256sum -- "$source_save" "$working" >"$run_dir/final-input-hashes.txt"
[ "$(sha256sum -- "$source_save" | cut -d' ' -f1)" = "$INPUT_SHA" ] && [ "$(sha256sum -- "$working" | cut -d' ' -f1)" = "$INPUT_SHA" ] || { echo 'Protected synthetic bytes changed'; exit 6; }
# Partial or complete logs retained; caller verifies actual final check counts,
# uploads private evidence, and never selects a replacement run automatically.
if (( rc != 0 )); then echo 'Actual QA incomplete/failed; preserve private logs';fi
exit "$rc"
