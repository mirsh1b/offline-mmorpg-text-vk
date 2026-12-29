extends SceneTree
## Same actual saved seeded world before/after; only the public idle goal
## wording may differ. No injected NPC rows or extra RNG calls.
const W=preload("res://scripts/activity_combat_worker.gd")
var game:Node
var checks:int=0
var failures:int=0
var baseline:bool=false
func _initialize()->void:_run.call_deferred()
func check(ok:bool,message:String)->bool:
	checks+=1
	if not ok:failures+=1;printerr("FAIL ",message)
	return ok
func goal(row:Dictionary)->String:
	var text:String=str(row.get("text",""))
	if row.get("channel")!="Мир" or row.get("context",{}).get("kind")!="plan" or not text.begins_with("Моя текущая цель: "):return ""
	return text.trim_prefix("Моя текущая цель: ").trim_suffix(".")
func digests(snapshot:Dictionary)->Dictionary:
	var out:Dictionary={}
	for key in snapshot:
		if key!="chat":out[key]=W.digest(snapshot[key])
	return out
func _run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg=="--baseline":baseline=true
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not check(xdg.is_absolute_path() and ProjectSettings.globalize_path("user://").simplify_path().begins_with(xdg.trim_suffix("/")+"/"),"isolated canonical profile"):quit(2);return
	game=root.get_node("Game");game.set_process(false);game.save_enabled=false;game.activity_worker_count=1;game.save_path="user://q04_goal_chat_initial.save"
	var proof:String="user://q04_goal_chat_parent_snapshot.bin"
	if baseline:
		if not check(game.player.is_empty() and not FileAccess.file_exists(game.save_path) and not FileAccess.file_exists(proof) and game.create_character("QA Дозорный",0,"warrior","QA Рубеж","f2p",928137).get("ok",false) and game.npcs.size()==1000,"actual fresh seeded solo world"):
			quit(2);return
		game.set_speed(0);game.save_enabled=true
		if not check(game.save_game(),"actual same starting save durable"):quit(2);return
	if not check(FileAccess.file_exists(game.save_path) and game.load_game(false) and game.npcs.size()==1000 and game.time_min==0.0,"same exact starting save loaded before natural advancement"):
		quit(2);return
	game.save_enabled=false;game.set_speed(0)
	var start_sha:String=FileAccess.get_sha256(game.save_path)
	game.advance_minutes(30,false)
	var current:Dictionary={"initial_sha":start_sha,"digests":digests(game._capture_save_state(0.0)),"chat":game.chat.duplicate(true)}
	print("GOAL_CHAT_WORLD minutes=",game.time_min," NPC=",game.npcs.size()," messages=",game.chat.size()," RNG=",game.rng.state," jobs=",game.activity_data.jobs.size()," receipts=",game.activity_data.receipts.size())
	check(game.time_min==30.0 and game.activity_data.receipts.size()>0 and game._activity_clock_error.is_empty() and FileAccess.get_sha256(game.save_path)==start_sha,"world advances without altering initial save")
	if baseline:
		var actual:Array=game.chat.filter(func(r):return not goal(r).is_empty())
		check(actual.size()>=2,"natural parent public goal statements available")
		for row in actual:print("GOAL_CHAT_PARENT ",row.get("nick")," : ",row.get("text"))
		var out:=FileAccess.open(proof,FileAccess.WRITE)
		if not check(out!=null,"local parent proof"):quit(2);return
		out.store_var(current,false);out.flush();out.close()
		print("GOAL_CHAT_PARENT baseline=",actual.size()," checks=",checks," failures=",failures)
		quit(0 if failures==0 else 1);return
	var input:=FileAccess.open(proof,FileAccess.READ)
	if not check(input!=null,"parent captured before source change"):quit(2);return
	var old:Dictionary=input.get_var(false);input.close()
	check(old.get("initial_sha")==start_sha,"same exact initial save bytes")
	for key in current["digests"]:check(old.get("digests",{}).get(key)==current["digests"][key],"non-chat canonical digest unchanged "+str(key))
	var prior_rows:Array=old["chat"];var rows:Array=current["chat"]
	if not check(prior_rows.size()==rows.size(),"exact message count (no extra spam)"):quit(1);return
	var old_variants:Dictionary={};var new_variants:Dictionary={};var changed:int=0
	for i in prior_rows.size():
		var before:Dictionary=prior_rows[i];var after:Dictionary=rows[i]
		var true_goal:String=goal(before)
		if true_goal.is_empty():check(after==before,"unrelated row/including private audience unchanged index "+str(i));continue
		var normalized:Dictionary=after.duplicate(true);normalized["text"]=before["text"]
		check(normalized==before,"all event/actor/thread/focus/audience keys exactly unchanged")
		check(str(after["text"]).contains(true_goal) and str(after["text"]).contains("ур.") and after["text"]!=before["text"],"real original goal retained with actual progress wording")
		check(not game.get_actor(str(after.get("actor_id",""))).is_empty(),"existing actual NPC actor")
		old_variants[str(before["text"])]=true;new_variants[str(after["text"])]=true;changed+=1
		print("GOAL_CHAT_NATURAL ",after.get("nick")," : ",after.get("text"))
	check(changed>=2 and new_variants.size()>old_variants.size(),"goal wording diversity improves across real natural speakers")
	print("GOAL_CHAT_VARIATION_PARITY ","PASS" if failures==0 else "FAIL"," checks=",checks," failures=",failures," goal_rows=",changed," old_distinct=",old_variants.size()," new_distinct=",new_variants.size()," non_chat=",current["digests"].size())
	quit(0 if failures==0 else 1)
