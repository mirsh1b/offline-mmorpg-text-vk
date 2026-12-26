extends SceneTree
## Future actual 1000-NPC parity + retained-corpus display quality QA.
## Never executed until explicit release/resource owner clearance. Requires
## separate private exact V3 synthetic input, never a live user save. No
## production UI wiring here: the helper is invoked ONLY after real Game read
## policy authorizes the exact raw row. Compare full ordinary canonical state.
const Presentation=preload("res://scripts/chat_presentation.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const INPUT_SHA="6be8eec93a5dec854a287363a62bd94698bfca0774bfd52bae3f6d45973c8a15"
const MINUTES:int=30
var game:Node
var checks:int=0
var failures:int=0
var source_sha:String=""
var protected_path:String=""
func _initialize()->void:_run.call_deferred()
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("FAIL "+msg)
func snapshot()->Dictionary:
	var saved:Dictionary=game._capture_save_state(0.0);var out:Dictionary={}
	for key in saved:
		if key in ["saved_at_unix","carry","time_scale"]:continue
		out[key]=Worker.digest(saved[key])
	return out
func live_read_digest()->String:
	# Lightweight per-minute view guard; entire canonical save is compared
	# at initial/reference/reload/final boundaries, not rehashed 60 times.
	return Worker.digest([game.chat,game.events,game.activity_data.get("receipts",[]),game.rng.state])
func observe_visible()->Dictionary:
	var raw_unique:Dictionary={};var display_unique:Dictionary={};var eligible_raw:Dictionary={};var eligible_display:Dictionary={};var families:Dictionary={}
	var read_count:int=0;var changed:int=0
	for row in game.chat:
		var channel:String=str(row.get("channel","Мир"))
		if not game.chat_entry_visible(row,channel):
			var hidden:Dictionary=Presentation.project_visible(row,false)
			check(hidden.get("ok")==false and hidden.get("text")=="","unreadable exact raw row never projected")
			continue
		var copy:Dictionary=row.duplicate(true)
		var d:Dictionary=Presentation.project_visible(row,true)
		check(d.get("ok")==true and row==copy,"actual visible row projection never mutates canonical source")
		read_count+=1;raw_unique[str(row.get("text",""))]=true;display_unique[str(d.get("text",""))]=true
		var family:String=str(d.get("family",""))
		if family.is_empty():continue
		eligible_raw[str(row["text"])]=true;eligible_display[str(d["text"])]=true
		if not families.has(family):families[family]={"n":0,"changed":0,"raw":{},"display":{},"max_frequency":0}
		var stat:Dictionary=families[family];stat["n"]+=1;stat["changed"]+=int(d.get("changed",false));changed+=int(d.get("changed",false))
		var text:String=str(d["text"]);stat["raw"][str(row["text"])]=true;stat["display"][text]=int(stat["display"].get(text,0))+1;stat["max_frequency"]=maxi(int(stat["max_frequency"]),int(stat["display"][text]))
	# Typed private/history projection remains exact and is not included in
	# ordinary generic-family count. Game itself filters the live audience.
	for typed_row in game.dialogue_messages():
		var typed:Dictionary=Presentation.project_visible(typed_row,true)
		check(typed.get("ok")==true and typed.get("text")==typed_row.get("text") and not bool(typed.get("changed",true)),"actual authorized typed row exact")
	var aggregates:Dictionary={}
	for key in families:
		var stat:Dictionary=families[key]
		aggregates[key]={"n":stat["n"],"changed":stat["changed"],"raw_unique":stat["raw"].size(),"display_unique":stat["display"].size(),"max_display_frequency":stat["max_frequency"]}
	return {"visible_rows":read_count,"raw_unique":raw_unique.size(),"display_unique":display_unique.size(),"eligible_raw_unique":eligible_raw.size(),"eligible_display_unique":eligible_display.size(),"changed_rows":changed,"families":aggregates}
func finish(ok:bool)->void:
	game.save_enabled=false
	print("CHAT PRESENTATION WORLD ",JSON.stringify({"source":source_sha,"canonical_minutes_per_lane":MINUTES,"checks":checks,"failures":failures,"complete":ok and failures==0,"engine_save_mutation":false}))
	quit(0 if ok and failures==0 else 1)
func _run()->void:
	if OS.get_environment("A5_CHAT_PRESENTATION_CLEARANCE")!="confirmed":printerr("Not authorized to run chat presentation world QA");quit(2);return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--source="):source_sha=arg.trim_prefix("--source=")
		if arg.begins_with("--protected="):protected_path=arg.trim_prefix("--protected=")
	if source_sha.length()!=40 or protected_path.is_empty():printerr("Exact source and protected synthetic input required");quit(2);return
	game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_enabled=true
	game.save_path="user://qa-a5-chat-presentation.save"
	var working:String=ProjectSettings.globalize_path(game.save_path)
	check(working!=protected_path and FileAccess.get_sha256(working)==INPUT_SHA and FileAccess.get_sha256(protected_path)==INPUT_SHA,"exact synthetic private V3 input and independent protected original")
	if failures>0 or not game.load_game(false):check(false,"actual load without offline catch-up");finish(false);return
	game.save_enabled=false
	check(game.time_min==6120.0 and game.npcs.size()==1000 and game.activity_scheduler_enabled(),"actual same 1000-NPC V3 canonical world clock")
	check(FileAccess.get_sha256(working)==INPUT_SHA and FileAccess.get_sha256(protected_path)==INPUT_SHA,"exact bytes retained after non-offline load")
	if failures>0:finish(false);return
	var initial:Dictionary=snapshot()
	var corpus:Dictionary=observe_visible()
	check(snapshot()==initial,"actual V3 visible projection leaves entire Game/RNG/chat/events/receipts exact")
	var trade:Dictionary=corpus.get("families",{}).get("trade_generic",{})
	check(int(trade.get("n",0))==42 and int(trade.get("raw_unique",0))==1,"exact real retained dominant trade family, no reconstructed corpus")
	check(int(trade.get("display_unique",0))>=6 and int(trade.get("max_display_frequency",42))<42,"actual capped trade display diversity increases without extra rows")
	check(int(corpus.get("eligible_display_unique",0))>int(corpus.get("eligible_raw_unique",0)),"actual retained eligible display diversity increases")
	print("CHAT PRESENTATION ACTUAL RETAINED ",JSON.stringify(corpus))
	if failures>0:finish(false);return
	# Reference and observed lanes use the same actual source/save, same one
	# worker, real ordinary clock, no actor/resource edits and no user actions.
	game.advance_minutes(MINUTES,false)
	var first:Dictionary=snapshot()
	check(game.time_min==6120.0+MINUTES and str(game.activity_status().get("clock_error","")).is_empty(),"actual ordinary reference chronological advance")
	check(FileAccess.get_sha256(working)==INPUT_SHA and FileAccess.get_sha256(protected_path)==INPUT_SHA,"reference left exact source copies unchanged")
	check(game.load_game(false),"recover identical actual private V3 input for observed lane")
	game.save_enabled=false;game.activity_worker_count=1
	check(game.time_min==6120.0 and snapshot()==initial,"observed lane starts with exactly identical migrated world")
	if failures>0:finish(false);return
	for minute in MINUTES:
		game.advance_minutes(1,false)
		var before:String=live_read_digest()
		observe_visible()
		check(live_read_digest()==before,"read-only exact visibility/render query at actual minute "+str(minute+1))
		if failures>0:finish(false);return
	var second:Dictionary=snapshot()
	check(game.time_min==6120.0+MINUTES and str(game.activity_status().get("clock_error","")).is_empty(),"actual observed chronological advance")
	check(first.keys()==second.keys(),"same canonical fields")
	for key in first:check(first[key]==second.get(key),"exact same-source canonical field "+str(key))
	check(first.get("chat")==second.get("chat") and first.get("events")==second.get("events") and first.get("activity_data")==second.get("activity_data") and first.get("rng_state")==second.get("rng_state") and first.get("npcs")==second.get("npcs") and first.get("player")==second.get("player"),"same actual event order, cooldown/social state, RNG, canonical receipts and actor state")
	check(FileAccess.get_sha256(working)==INPUT_SHA and FileAccess.get_sha256(protected_path)==INPUT_SHA,"all protected inputs remain exact")
	finish(true)
