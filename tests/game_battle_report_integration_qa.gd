extends SceneTree
## Actual production Game dispatcher, player-only report archive, exact raw
## source digest, same durable save boundary, passive defense and failure retry.
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Report=preload("res://scripts/battle_report.gd")
const Custody=preload("res://scripts/game_battle_reports.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
var game:Node
var checks:=0
var failures:=0
func _initialize()->void:_run.call_deferred()
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures+=1;push_error("FAIL "+msg)
func advance(ms:int)->bool:
	var actual:Dictionary=game.activity_process_due_until(ms)
	check(actual.get("ok",false),"actual canonical boundary "+str(ms)+" "+str(actual.get("error","")))
	return bool(actual.get("ok",false))
func prepare(actor:Dictionary,kind:String,args:Dictionary,manual:bool=false)->Dictionary:
	actor["online"]=true;actor["energy"]=100.0;actor["energy_time"]=game.time_min
	Scheduler.transition_presence(game,str(actor["id"]),true)
	var ticket:Dictionary=game.activity_start_solo(actor,kind,args,true,manual)
	check(ticket.get("ok",false) and ticket.get("pending",false),"actual reserve "+kind+" "+str(ticket.get("error","")))
	if not ticket.get("ok",false):return {}
	if not advance(Scheduler.now_ms(game)):return {}
	return Scheduler.job(game,ticket["job_id"])
func owned_count()->int:return game.battle_report_archive().get("reports",[]).size()
func find_button(node:Node,label:String)->Button:
	if node is Button and node.text==label and node.is_visible_in_tree():return node
	for child in node.get_children():
		var button:=find_button(child,label)
		if button!=null:return button
	return null
func click(button:Button,label:String)->void:
	if not is_instance_valid(button):check(false,"actual missing control "+label);return
	var count:=[0];button.pressed.connect(func():count[0]+=1,CONNECT_ONE_SHOT)
	var pos:=button.get_global_rect().get_center()
	var move:=InputEventMouseMotion.new();move.position=pos;move.global_position=pos;root.push_input(move,true)
	for press in [true,false]:
		var event:=InputEventMouseButton.new();event.button_index=MOUSE_BUTTON_LEFT;event.pressed=press;event.position=pos;event.global_position=pos;root.push_input(event,true)
		await process_frame
	check(count[0]==1,"one real GUI input "+label)
func report_browser(shell:Control)->Control:
	for child in shell.center.get_children():
		if child.has_method("configure") and child.get_script().resource_path=="res://scripts/ui_battle_report.gd":return child
	return null
func show_own_report_ui(expected:Dictionary,last_result:Dictionary)->void:
	root.size=Vector2i(1920,1080)
	var shell:Control=load("res://scenes/main.tscn").instantiate();root.add_child(shell)
	for _i in 3:await process_frame
	shell._profile("player");shell._show_actor_stats("player")
	for _i in 3:await process_frame
	var origin:Dictionary=shell.profile_detail_parent.duplicate(true)
	await click(find_button(shell,"Отчёты и повторы"),"own statistics archive")
	for _i in 3:await process_frame
	check(shell.current_tab=="battle_reports","actual archive screen route")
	var browser:=report_browser(shell)
	check(is_instance_valid(browser) and browser.get("_actor_id")=="player" and browser.get("_all_history").size()==expected["reports"].size(),"actual own durable archive browser")
	await click(find_button(shell,"Закрыть  ×"),"archive close from stats")
	for _i in 3:await process_frame
	check(shell.current_tab=="stats" and shell.profile_detail_parent==origin,"actual archive close restores exact profile context")
	await click(find_button(shell,"Отчёты и повторы"),"reopen own archive")
	for _i in 3:await process_frame
	await click(find_button(shell,"‹ Назад"),"report back")
	for _i in 3:await process_frame
	check(shell.current_tab=="stats" and shell.profile_detail_parent==origin,"exact originating profile context restored")
	shell._open_battle_reports("activity_job:999999")
	for _i in 3:await process_frame
	browser=report_browser(shell)
	check(is_instance_valid(browser) and browser.get("_selected_id")=="" and str(browser.result_meta.text).contains("Запрошенный бой не сохранён"),"explicit unavailable requested receipt, no substituted battle")
	await click(find_button(shell,"Закрыть  ×"),"close unavailable report")
	for _i in 3:await process_frame
	if not last_result.is_empty():
		shell._on_battle(last_result)
		for _i in 3:await process_frame
		var skip_button:=find_button(shell,"Пропустить")
		if is_instance_valid(skip_button) and not skip_button.disabled:await click(skip_button,"actual completed replay skip")
		for _i in 3:await process_frame
		var open_report:=find_button(shell,"Подробный архив боя")
		if is_instance_valid(open_report):shell.center_scroll.ensure_control_visible(open_report)
		for _i in 3:await process_frame
		await click(open_report,"actual result archive button")
		for _i in 3:await process_frame
		browser=report_browser(shell)
		check(shell.current_tab=="battle_reports" and is_instance_valid(browser) and browser.get("_selected_id")==str(last_result.get("canonical_job_id","")),"result archive selects exact own receipt")
		await click(find_button(shell,"Закрыть  ×"),"archive close from real result")
		for _i in 3:await process_frame
		check(shell.current_tab=="battle" and shell.battle_result.get("ui_replay_complete",false),"actual result origin restored without replay restart")
	check(game.battle_report_archive()==expected,"UI reads but never changes durable archive")
	root.remove_child(shell);shell.queue_free();await process_frame
func _run()->void:
	game=root.get_node("Game");game.set_process(false);game.save_enabled=false;game.activity_worker_count=1
	game.save_path="user://battle_report_game_%d.save"%OS.get_process_id()
	check(game.create_character("Отчёт",0,"warrior","QA","f2p",5193781).get("ok",false),"actual 1000 NPC world")
	game.set_speed(0);game.save_enabled=true
	check(game.save_game(),"initial actual save")
	var real_path:String=game.save_path
	var job:=prepare(game.player,"dungeon",{"dungeon_id":0,"stage":1})
	if job.is_empty():quit(1);return
	check(owned_count()==0,"no early archive before actual due")
	var source:Dictionary=job["result"].duplicate(true);var id:String=job["id"];var digest:String=job["digest"]
	check(advance(int(job["end_ms"])-1) and owned_count()==0,"one millisecond before due no report")
	check(advance(job["end_ms"]) and owned_count()==1,"confirmed real report after atomic save")
	var archive:Dictionary=game.battle_report_archive();var actual:Dictionary=Report.report_for_receipt(archive,id)
	check(actual.get("ok",false) and actual["report"]["source_digest"]==digest,"exact raw scheduler digest not enriched UI result")
	if not actual.get("ok",false):quit(1);return
	var report:Dictionary=actual["report"]
	check(report["aggregate"]["actors"][0]["id"]=="player" and report["aggregate"]["actors"][0]["role"]=="active","own real active participant")
	check(report["aggregate"]["winner"]==source["winner"] and report["duration_ms"]==Scheduler.duration_ms(source),"actual source winner/time")
	var history:Dictionary=Report.history(archive,"player")
	check(history["active"].size()==1 and history["passive"].is_empty(),"own active archive history")
	check(Report.validate_archive(archive),"detached bounded valid archive")
	archive["reports"][0]["kind"]="counterfeit"
	check(game.battle_report_archive()["reports"][0]["kind"]=="dungeon","external view cannot change archive")
	# Actual failed atomic completion must hide the optional report too.
	job=prepare(game.player,"dungeon",{"dungeon_id":0,"stage":1})
	if job.is_empty():quit(1);return
	var second_id:String=job["id"]
	game.save_path="user://report-missing-parent-%d/save.dat"%OS.get_process_id()
	check(advance(job["end_ms"]) and owned_count()==1 and game.activity_status()["pending_save"],"unwritable save hides new report and blocks actions")
	check(not Report.report_for_receipt(game.battle_report_archive(),second_id).get("ok",false),"no premature archive reveal")
	game.save_path=real_path
	check(game.save_game() and owned_count()==2 and not game.activity_status()["pending_save"],"retry commits actual same report once")
	var saved:Dictionary=game.battle_report_archive()
	check(game.save_game() and game.battle_report_archive()==saved,"no duplicate after another save")
	check(game.load_game(false) and game.battle_report_archive()==saved,"actual archive serialized roundtrip")
	# Unrelated NPC results never fill the personal archive.
	var a:Dictionary=game.npcs[0];var b:Dictionary=game.npcs[1]
	job=prepare(a,"arena",{"npc_id":str(b["id"])})
	if job.is_empty():quit(1);return
	check(advance(job["end_ms"]) and game.battle_report_archive()==saved,"no unrelated NPC report or storage growth")
	# Actual passive defense earns no XP/gold/item reward, but retains true role.
	var pre_gold:int=game.player["gold"];var pre_xp:int=game.player["xp"];var pre_items:Variant=game.player["inventory"].duplicate(true)
	job=prepare(a,"arena",{"npc_id":"player"})
	if job.is_empty():quit(1);return
	check(advance(job["end_ms"]) and owned_count()==3,"actual player passive defense receives report on due")
	history=Report.history(game.battle_report_archive(),"player")
	check(history["active"].size()==2 and history["passive"].size()==1 and int(game.player["gold"])==pre_gold and int(game.player["xp"])==pre_xp and game.player["inventory"]==pre_items,"passive role separate, no duplicated assets")
	# A structurally valid but wrong-source receipt is rejected against live ledger.
	var bad:Dictionary=game.battle_report_archive();var forged:Dictionary=bad["reports"][0]
	forged["source_digest"]="a".repeat(64);forged.erase("report_digest");forged["report_digest"]=Worker.digest(forged)
	var actor_ids:Dictionary={"player":true}
	for npc in game.npcs:actor_ids[str(npc["id"])]=true
	check(Report.validate_archive(bad) and not Custody.validate_loaded(bad,game.activity_data,actor_ids,Scheduler.now_ms(game),game.world_nonce),"structural report cannot replace retained actual source digest")
	check(not Custody.validate_loaded(game.battle_report_archive(),game.activity_data,actor_ids,Scheduler.now_ms(game),"different_world"),"no report archive from another world")
	# The actual manual wait has no completed report. Finish via the same
	# real auto command, with an older background snapshot still in flight.
	job=prepare(game.player,"dungeon",{"dungeon_id":0,"stage":1},true)
	if job.is_empty():quit(1);return
	if job.get("status")=="manual_turn":advance(int(job["due_ms"]))
	job=Scheduler.job(game,str(job["id"]))
	check(job.get("status")=="manual_wait" and owned_count()==3 and not game.manual_state().is_empty(),"manual choice before canonical completion has no archive")
	check(game.request_save(),"older genuine autosave requested while manual wait")
	check(game.manual_auto().get("ok",false),"actual legal auto completion of manual session")
	job=Scheduler.job(game,str(job["id"]))
	check(job.get("status")=="timed" and owned_count()==3,"manual auto computed future, report still unavailable")
	check(advance(int(job["end_ms"])) and owned_count()==4,"real manual report durably appended only at final boundary")
	var manual_report:Dictionary=Report.report_for_receipt(game.battle_report_archive(),str(job["id"]))
	check(manual_report.get("ok",false) and manual_report.get("report",{}).get("manual",false),"actual manual mode metadata")
	var original:Dictionary=game.battle_report_archive()
	var last_result:Dictionary=game.last_battle.duplicate(true)
	game._drain_autosave(true)
	check(game.battle_report_archive()==original,"older background save cannot replace confirmed newer report archive")
	check(game.save_game() and game.load_game(false) and game.battle_report_archive()==original,"active/passive/manual real archive exact reload")
	await show_own_report_ui(original,last_result)
	# One controlled actual Game world (no added real-time workload): force
	# retention through genuine paid battle jobs, using explicit in-memory QA
	# mode until a final verified atomic snapshot. Every result is engine-run.
	game.save_enabled=false
	for _attempt in 25:
		job=prepare(game.player,"dungeon",{"dungeon_id":0,"stage":1})
		if job.is_empty():quit(1);return
		if not advance(int(job["end_ms"])):quit(1);return
	var retained:Dictionary=game.battle_report_archive();var replays:=0
	for row in retained["reports"]:
		if row["timeline"]["status"]=="recorded":replays+=1
	check(Report.validate_archive(retained) and retained["reports"].size()==24 and int(retained["evicted_reports"])>=5 and replays<=4,"actual more-than-24 player encounters retain bounded reports/replays")
	check(not Report.report_for_receipt(retained,id).get("ok",false),"oldest actual player receipt report evicted")
	# Existing global Scheduler receipt ring can age out older own reports.
	# Reuse this exact world for one true hour; no synthetic receipt rows.
	var retained_id:String=retained["reports"][12]["receipt"] # allow genuine newer passive reports to evict the oldest
	game.advance_minutes(60,false)
	var ledger_has:=false
	for receipt in game.activity_data["receipts"]:
		if receipt["id"]==retained_id:ledger_has=true;break
	check(not ledger_has and Report.report_for_receipt(game.battle_report_archive(),retained_id).get("ok",false),"actual older report survives expired canonical receipt ring after real World tick")
	var aged:Dictionary=game.battle_report_archive()
	game.save_enabled=true
	check(game.save_game() and game.load_game(false) and game.battle_report_archive()==aged,"actual bounded archive with older evicted global receipt saves/loads exactly")
	# A new slot truly has no old-world reports; no fictitious backfill.
	game.save_enabled=false;game.reset_game()
	check(owned_count()==0,"world reset clears report archive")
	print("GAME BATTLE REPORT INTEGRATION checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
