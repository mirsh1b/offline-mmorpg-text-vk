extends SceneTree
## Same actual saved 1000-NPC world / natural advancement on parent and
## candidate. Baseline is captured once BEFORE the wording patch; candidate
## compares exact all non-chat snapshot digests + ordered chat envelopes.
## No synthetic chat / explicit actor activity / randomized template picks.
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

func vip_level(row:Dictionary)->int:
	var text:String=str(row.get("text",""))
	if str(row.get("channel",""))!="Мир" or not text.begins_with("VIP ") or not text.ends_with(", теперь проверим паки.") or row.get("context",{}).get("kind")!="loot":return -1
	var number:String=text.trim_prefix("VIP ").trim_suffix(", теперь проверим паки.")
	return int(number) if number.is_valid_int() else -1

func confirmed_promotion(row:Dictionary,level:int)->bool:
	var actor:Dictionary=game.get_actor(str(row.get("actor_id","")))
	if actor.is_empty():return false
	var expected:String="%s повысил VIP до %d!"%[actor.get("nick",""),level]
	return actor.get("memory",[]).any(func(m):return m.get("category")=="VIP" and m.get("text")==expected and is_equal_approx(float(m.get("time_min",-1)),float(row.get("time",-2))))

func digests(snapshot:Dictionary)->Dictionary:
	var out:Dictionary={}
	for key in snapshot:
		if key!="chat":out[key]=W.digest(snapshot[key])
	return out

func _run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg=="--baseline":baseline=true
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not check(xdg.is_absolute_path() and ProjectSettings.globalize_path("user://").simplify_path().begins_with(xdg.trim_suffix("/")+"/"),"isolated canonical save profile"):quit(2);return
	game=root.get_node("Game");game.set_process(false);game.save_enabled=false;game.activity_worker_count=1;game.save_path="user://q04_vip_chat_initial.save"
	var proof:String="user://q04_vip_chat_parent_snapshot.bin"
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
	var snapshot:Dictionary=game._capture_save_state(0.0)
	var current:Dictionary={"initial_sha":start_sha,"digests":digests(snapshot),"chat":game.chat.duplicate(true)}
	print("VIP_CHAT_WORLD minutes=",game.time_min," NPC=",game.npcs.size()," messages=",game.chat.size()," RNG=",game.rng.state," jobs=",game.activity_data.jobs.size()," receipts=",game.activity_data.receipts.size())
	check(game.time_min==30.0 and game.activity_data.receipts.size()>0 and game._activity_clock_error.is_empty() and FileAccess.get_sha256(game.save_path)==start_sha,"canonical world advances without mutating starting save")
	if baseline:
		var actual_vip:Array=game.chat.filter(func(r):return vip_level(r)>=0)
		check(actual_vip.size()>=4,"natural parent VIP promotion messages available")
		for row in actual_vip:check(confirmed_promotion(row,vip_level(row)),"parent actual VIP promotion memory")
		var out:=FileAccess.open(proof,FileAccess.WRITE)
		if not check(out!=null,"write local exact baseline proof"):quit(2);return
		out.store_var(current,false);out.flush();out.close()
		print("VIP_CHAT_PARENT baseline=",actual_vip.size()," checks=",checks," failures=",failures)
		quit(0 if failures==0 else 1);return
	var input:=FileAccess.open(proof,FileAccess.READ)
	if not check(input!=null,"parent captured before source change"):quit(2);return
	var old:Dictionary=input.get_var(false);input.close()
	check(old.get("initial_sha")==start_sha,"same exact initial save bytes")
	for key in current["digests"]:check(old.get("digests",{}).get(key)==current["digests"][key],"non-chat canonical digest unchanged "+str(key))
	var prior_rows:Array=old["chat"];var rows:Array=current["chat"]
	if not check(prior_rows.size()==rows.size(),"exact chat count (no extra spam)"):quit(1);return
	var vip_threads:Dictionary={};var old_variants:Dictionary={};var new_variants:Dictionary={};var changed:int=0;var reactions:int=0
	for row in prior_rows:
		if vip_level(row)>=0:vip_threads[str(row.get("thread_id",""))]=vip_level(row)
	for i in prior_rows.size():
		var before:Dictionary=prior_rows[i];var after:Dictionary=rows[i]
		var level:int=vip_level(before);var thread:String=str(before.get("thread_id",""))
		if level>=0:
			var normalized:Dictionary=after.duplicate(true)
			check(after.get("context",{}).get("kind")=="vip" and str(after.get("text","")).contains("VIP %d"%level) and not str(after["text"]).contains("теперь проверим паки"),"actual promotion labelled VIP without invented loot")
			check(confirmed_promotion(after,level),"candidate text belongs to actual canonical VIP promotion memory")
			normalized["context"]["kind"]="loot";normalized["text"]=before["text"]
			check(normalized==before,"exact actor/time/channel/thread/source envelope except corrected kind/text")
			old_variants[str(before["text"])]=true;new_variants[str(after["text"])]=true;changed+=1
			print("VIP_CHAT_NATURAL ",after.get("nick")," : ",after.get("text"))
		elif vip_threads.has(thread) and before.get("context",{}).get("kind")=="reaction" and before.get("context",{}).get("source",{}).get("kind")=="loot":
			var normalized:Dictionary=after.duplicate(true)
			check(after.get("context",{}).get("source",{}).get("kind")=="vip" and not str(after.get("text","")).to_lower().contains("такие находки") and not str(after.get("text","")).to_lower().contains("удачное открытие"),"autonomous response tied to real VIP instead of false loot")
			normalized["context"]["source"]["kind"]="loot";normalized["text"]=before["text"]
			check(normalized==before,"exact reaction actor/time/thread/source envelope except corrected kind/text")
			reactions+=1
		else:check(after==before,"all unrelated chat rows including private audience unchanged index "+str(i))
	check(changed>=4 and new_variants.size()>old_variants.size(),"genuine natural VIP wording diversity exceeds original")
	print("VIP_CHAT_VARIATION_PARITY ","PASS" if failures==0 else "FAIL"," checks=",checks," failures=",failures," vip=",changed," reactions=",reactions," old_distinct=",old_variants.size()," new_distinct=",new_variants.size()," non_chat=",current["digests"].size())
	quit(0 if failures==0 else 1)
