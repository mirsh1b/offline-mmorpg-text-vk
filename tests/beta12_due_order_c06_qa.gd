extends SceneTree
# Controlled adversarial timestamps, real actors and public Game reservations.
# No fabricated combat result; actual canonical settle/compute handles every job.
const S=preload("res://scripts/activity_scheduler.gd")
const W=preload("res://scripts/activity_combat_worker.gd")
var g:Node
var failures:int=0
var checks:int=0
func _initialize()->void:_run.call_deferred()
func ck(ok:bool,msg:String)->bool:
	checks+=1
	if not ok:failures+=1;printerr("FAIL ",msg)
	return ok
func stop()->void:
	if g!=null:g.save_enabled=false
	print("BETA12_DUE_ORDER_C06 checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
func snapshot()->String:
	return W.digest([g.activity_data,g.player,g.npcs,g.rng.state])
func reject(id:String,label:String)->void:
	var before:String=snapshot()
	ck(not S.complete(g,id,Callable(g,"_activity_settle")).get("ok",false) and snapshot()==before,label)
func _run()->void:
	var isolated:String=OS.get_environment("RUBEZH_SOLO_QA_XDG").simplify_path()
	if not ck(isolated.is_absolute_path() and OS.get_environment("XDG_DATA_HOME").simplify_path()==isolated and ProjectSettings.globalize_path("user://").simplify_path().begins_with(isolated.trim_suffix("/")+"/"),"isolated test data"):stop();return
	g=root.get_node("Game");g.set_process(false);g.save_enabled=false;g.activity_worker_count=0;g.save_path="user://beta12_due_order_c06.save"
	if not ck(g.player.is_empty() and not FileAccess.file_exists(g.save_path) and g.create_character("QA order",0,"warrior","QA Due order","f2p",927431).get("ok",false),"fresh real 1000 NPC"):stop();return
	var first:Dictionary=g.rest_player(5)
	if not ck(first.get("ok",false) and g.activity_process_due_until(1000).get("ok",false),"earlier actual player short rest"):stop();return
	var ids:Array=[]
	for i in 36:
		var r:Dictionary=g.activity_start_rest(g.npcs[i],"rest",5)
		if not ck(r.get("ok",false),"real independent NPC short rest "+str(i)):stop();return
		ids.append(r["job_id"])
	ck(S.next_due_ms(g)==300000 and g.activity_data["jobs"].size()==37,"actual indexed canonical earliest, 37 pending")
	# Adversarial direct completion attempts do not run the clock; restore
	# the test-only stamp before the authoritative dispatcher consumes jobs.
	g.time_min=S.to_minutes(301000)
	reject(ids[0],"earlier due timestamp wins independent full map scan")
	g.time_min=S.to_minutes(1000)
	ck(g.activity_process_due_until(300000).get("ok",false) and not g.player_resting,"actual earlier rest settled at exact timestamp")
	g.time_min=S.to_minutes(300999)
	reject(ids[0],"one millisecond early cannot settle")
	g.time_min=S.to_minutes(301000)
	reject(ids[-1],"same timestamp lower sequence wins")
	var raw:Dictionary=g.activity_data["jobs"][ids[0]]
	raw["due_ms"]=302000
	reject(ids[0],"target due bound independently rejects inconsistent job")
	raw["due_ms"]=301000
	var pending:Dictionary=g.player_dungeon(0,1,false)
	if not ck(pending.get("ok",false) and S.job(g,pending["job_id"])["status"]=="reserved","actual player combat reserved at same rest timestamp"):stop();return
	# All 36 timed NPC completions precede even a legitimate compute event
	# at the same timestamp; dispatcher must produce exact sequence.
	ck(g.activity_process_due_until(301000).get("ok",false),"actual canonical dispatcher processes tied completion and compute")
	var ended:Array=[]
	for row in g.activity_data["receipts"]:
		if row["end_ms"]==301000:ended.append(row["id"])
	ck(ended==ids,"all 36 real tied receipts exact sequence, no skips")
	var j:Dictionary=S.job(g,pending["job_id"])
	if not ck(j.get("status")=="timed" and j["end_ms"]>301000,"actual computed player's combat retained"):stop();return
	ck(g.activity_process_due_until(j["end_ms"]).get("ok",false),"actual player's completion")
	ck(g.activity_data["receipts"].filter(func(r):return r["id"]==pending["job_id"]).size()==1,"one real player battle receipt")
	reject(pending["job_id"],"duplicate completion cannot create receipt or reward")
	ck(g.activity_data["jobs"].is_empty() and g.activity_data["busy"].is_empty() and g._activity_clock_error.is_empty(),"exact released custody")
	stop()
