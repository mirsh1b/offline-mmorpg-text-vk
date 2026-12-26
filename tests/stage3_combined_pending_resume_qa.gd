extends SceneTree
## QA-only continuation of the actual fresh Stage3 synthetic checkpoint from
## the incomplete 0a6e run; never generate a world or another combat seed.
## Copy exact private input to an unused, isolated user:// file. The actual
## previously computed #12 job and prior #11 report are the sole prerequisites.
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Experience=preload("res://scripts/tactics_experience.gd")
const Report=preload("res://scripts/battle_report.gd")
const Combined=preload("res://tests/stage3_combined_pending_helper.gd")
const INPUT_SHA="a7892f5e0328b00f06ad5da240145fc0dd0aeeaa5ca20440a26c8baa138c688d"
const INPUT_SIZE=5009391
const FIXED_JOB="activity_job:12"
const FIXED_ISSUER="npc_776"
const FIXED_SEAL="a3a032aa34a311ac63bd2f634f60e66ef5475188218293761b6d83b03d726f30"
var checks:int=0
var failures:int=0
var game:Node
var input:String=""
func _initialize()->void:_run.call_deferred()
func check(ok:bool,msg:String)->bool:
	checks+=1
	if not ok:failures+=1;push_error("FAIL "+msg)
	return ok
func stop()->void:
	if not input.is_empty():check(FileAccess.file_exists(input) and FileAccess.get_sha256(input)==INPUT_SHA,"actual archived original remains byte-identical")
	if game!=null:game.save_enabled=false
	print("STAGE3 COMBINED PENDING RESUME QA checks=",checks," failures=",failures)
	quit(failures if checks>0 else 1)
func _run()->void:
	var declared:String=OS.get_environment("C03_STAGE3_PENDING_QA_XDG").simplify_path()
	var actual:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	var root_path:String=ProjectSettings.globalize_path("user://").simplify_path()
	if not check(OS.get_environment("C03_STAGE3_PENDING_QA_CLEARANCE")=="confirmed" and declared.is_absolute_path() and not declared.is_empty() and declared==actual and root_path.begins_with(declared.trim_suffix("/")+"/"),"isolated QA-only clearance and actual user path"):stop();return
	var selected:String=OS.get_environment("C03_STAGE3_RESUME_INPUT").simplify_path()
	if not check(selected.is_absolute_path() and not selected.begins_with(root_path.trim_suffix("/")+"/") and FileAccess.file_exists(selected),"specified isolated synthetic input path, separate from output"):stop();return
	var source:FileAccess=FileAccess.open(selected,FileAccess.READ)
	var input_size:int=source.get_length() if source!=null else -1
	source=null
	if not check(input_size==INPUT_SIZE and FileAccess.get_sha256(selected)==INPUT_SHA,"exact actual fresh frozen synthetic input size and SHA, not a user/old source save"):stop();return
	input=selected
	game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1
	game.save_enabled=false
	game.save_path="user://stage3_crossfault_resume_%d.save"%OS.get_process_id()
	var destination:String=ProjectSettings.globalize_path(game.save_path)
	if not check(game.player.is_empty() and not FileAccess.file_exists(destination) and not FileAccess.file_exists(destination+".manual") and not DirAccess.dir_exists_absolute(destination),"fresh isolated Game and unused copy destination"):stop();return
	if not check(DirAccess.copy_absolute(input,destination)==OK and FileAccess.get_sha256(destination)==INPUT_SHA,"actual byte-identical fresh QA copy before load"):stop();return
	game.save_enabled=true
	if not check(game.load_game(false) and game.npcs.size()==1000 and not game.is_processing() and not game.offline_catchup_active and FileAccess.get_sha256(destination)==INPUT_SHA,"actual no-catchup Game loads the exact frozen synthetic copy, no world generation"):stop();return
	var job:Dictionary=Scheduler.job(game,FIXED_JOB)
	var plan:Dictionary=job.get("context",{}).get("tactic_plan",{})
	var raw:Dictionary=job.get("result",{})
	var holder:Dictionary=game.get_actor(FIXED_ISSUER)
	if not check(job.get("kind")=="guild_raid" and job.get("status")=="timed" and not "player" in job.get("real_ids",[]) and plan.get("issuer_id")==FIXED_ISSUER and plan.get("seal")==FIXED_SEAL and raw.get("tactic_seal")==FIXED_SEAL and raw.get("tactic_events",[]).size()==27 and not holder.is_empty() and not holder.get("tactics_experience",{}).get("receipts",[]).any(func(r):return r.get("id")==FIXED_JOB),"exact previously computed real NPC-only job remains timed and unawarded"):stop();return
	var qualification:Dictionary=Experience.qualified(plan,raw)
	var diagnostic:Dictionary=Experience.diagnostics(plan,raw)
	var expected:int=mini(int(qualification.get("xp",0)),Experience.MAX_XP-int(Experience.view(holder)["xp"]))
	var prior:Dictionary=Report.report_for_receipt(game.battle_report_archive(),"activity_job:11")
	if not check(expected==1 and diagnostic.get("eligible_count")==1 and prior.get("ok",false),"actual original +1 qualification and actual retained prior #11 report, no new RNG or combat result"):stop();return
	var result:Dictionary=await Combined.run(game,self,job.duplicate(true),FIXED_ISSUER,expected)
	checks+=int(result.get("checks",0));failures+=int(result.get("failures",0))
	check(result.get("ok",false),"actual intended failed typed write/older async/newest NPC barrier complete")
	stop()
