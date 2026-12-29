extends "res://tests/visualfix_native_capture_q06.gd"
## Real settled Game/Main result, scoreboard, archived receipt. The native
## frames are from genuine manual choices handed to the actual auto command.
const Present=preload("res://scripts/battle_stats_presenter.gd")
const Report=preload("res://scripts/battle_report.gd")
var _baseline_observe:bool=false
var _actual:Dictionary={}
var _receipt:String=""
var _receipt_hash:String=""
var _result_hash:String=""
var _archive_hash:String=""
var _result_proofs:int=0

func _initialize()->void:
	_baseline_observe="--baseline-observe" in OS.get_cmdline_user_args()
	super._initialize()

func _receipt_row()->Dictionary:
	for r in game.activity_data.get("receipts",[]):
		if r.get("id")==_receipt:return r
	return {}

func _surface_result()->bool:
	var panel:Control=ui.center.get_node_or_null("ResultPanel")
	var current:Dictionary=ui.battle_result.duplicate(true);current.erase("ui_replay_complete")
	if not ck(ui.current_tab=="battle" and is_instance_valid(panel) and ui.battle_result.get("ui_replay_complete",false) and Worker.digest(current)==_result_hash,"exact actual completed result with sole UI marker"):return false
	if not ck(Worker.digest(_receipt_row())==_receipt_hash and Worker.digest(game.last_battle)==_result_hash and Worker.digest(game.battle_report_archive())==_archive_hash,"actual receipt/archive/result unchanged by UI"):return false
	var visible:bool=ui.center_scroll.get_global_rect().encloses(panel.get_global_rect())
	_manifest["result_surface"]={"panel":str(panel.get_global_rect()),"viewport":str(ui.center_scroll.get_global_rect()),"fully_visible":visible,"outcome":_actual.winner,"events_digest":Worker.digest(_actual.events),"result_digest":_result_hash,"receipt_digest":_receipt_hash,"archive_digest":_archive_hash,"players":_actual.get("scoreboard",[]).size(),"reward":_actual.get("reward",{}),"rating_delta":_actual.get("rating_delta",0)}
	if not _baseline_observe and not ck(visible,"actual complete outcome, recorded summary and real reward/actions visible on arrival"):return false
	if not _baseline_observe:
		var outcome:Control=find_meta(panel,"postbattle_outcome")
		if not ck(is_instance_valid(outcome) and int(outcome.get_meta("postbattle_outcome"))==int(_actual.winner),"actual native victory or defeat badge"):return false
		var rows:Array=_actual.get("scoreboard",[]);var own:Dictionary={}
		for r in rows:
			if r.id=="player":own=r;break
		var ms:int=Present.duration_ms(_actual)
		for metric in ["damage","dps","damage_taken","shield_absorbed","cc_turns"]:
			var cell:Control=find_meta(panel,"postbattle_personal_metric",metric)
			if not ck(is_instance_valid(cell) and cell.get_meta("postbattle_value")==Present.formatted(Present.metric(own,metric,ms),metric),"real personal result "+metric):return false
		var reward:Dictionary=_actual.get("reward",{})
		for key in ["gold","xp","crystals"]:
			if not reward.has(key) or (key=="crystals" and int(reward[key])<=0):continue
			var value:Label=find_meta(panel,"postbattle_reward_key",key) as Label
			if not ck(is_instance_valid(value) and value.get_meta("postbattle_reward_amount")==reward[key] and value.get_line_count()==1 and value.get_global_rect().size.x>=value.get_theme_font("font").get_string_size(value.text,HORIZONTAL_ALIGNMENT_LEFT,-1,value.get_theme_font_size("font_size")).x,"visible exact horizontal reward "+key):return false
		for item in reward.get("items",[]):
			if item is Dictionary:
				var name_label:Control=find_meta(panel,"postbattle_loot_name",str(item.get("name","Предмет")))
				if not ck(is_instance_valid(name_label) and name_label.text==str(item.get("name","Предмет")) and name_label.get_global_rect().size.x>=100,"visible real loot name and usable layout"):return false
	_result_proofs+=1
	return true

func _verify_scoreboard()->bool:
	var tree:Tree=ui.center.find_child("ScoreRoster",true,false) as Tree
	var rows:Array=_actual.get("scoreboard",[])
	if not ck(ui.current_tab=="scoreboard" and is_instance_valid(tree) and tree.get_root()!=null,"actual full postbattle scoreboard"):return false
	var seen:Dictionary={};var ms:int=Present.duration_ms(_actual)
	var item:TreeItem=tree.get_root().get_first_child()
	while item!=null:
		var row:Dictionary=item.get_metadata(0);var idx:int=int(row.index)
		if not ck(idx>=0 and idx<rows.size() and row==rows[idx] and not seen.has(idx),"actual exact scoreboard identity "+str(idx)):return false
		seen[idx]=true
		for col in 6:
			var key:String=["damage","dps","tanking","shield_absorbed","cc_turns","share"][col]
			var wanted:String=Present.formatted(Present.metric(row,key,ms,Present.side_total(rows,int(row.side),"damage")),key)
			if not ck(item.get_text(col+2)==wanted,"canonical actual scoreboard "+key+" "+str(idx)):return false
		item=item.get_next()
	return ck(seen.size()==rows.size(),"all actual fighters available, no fillers")

func _run()->void:
	var expected:String=OS.get_environment("RUBEZH_SOLO_QA_XDG").simplify_path()
	if not ck(_native and _source.length()==40 and expected.is_absolute_path() and expected==OS.get_environment("XDG_DATA_HOME").simplify_path() and ProjectSettings.globalize_path("user://").simplify_path().begins_with(expected.trim_suffix("/")+"/") and DirAccess.make_dir_recursive_absolute(_out)==OK,"isolated native postbattle Game fixture"):stop();return
	_manifest={"source":_source,"mode":_mode,"case":_case_name(),"resolution":[_size.x,_size.y],"renderer":DisplayServer.get_name(),"fixture":"actual production Game/Main, true manual auto settlement and report"}
	Engine.max_fps=60;root.borderless=true;root.position=Vector2i.ZERO;root.size=_size
	game=root.get_node_or_null("Game")
	if not ck(is_instance_valid(game) and game.player.is_empty() and not FileAccess.file_exists(game.save_path) and root.get_node_or_null("CoopSession")==null,"fresh standalone actual world"):stop();return
	game.set_process(false);game.activity_worker_count=1;game.save_enabled=false;game.save_path="user://q03-postbattle-native.save"
	if not ck(game.create_character("QA Рубеж",0,"warrior","QA Визуал","f2p",928137 if _pve else 549813).get("ok",false) and game.npcs.size()==1000,"actual new Warrior and 1000 NPCs"):stop();return
	game.set_speed(0)
	if not ck(change_scene_to_file("res://scenes/main.tscn")==OK,"actual Main scene entry"):stop();return
	await frames(8);ui=current_scene
	var ticket:Dictionary=await _start();_receipt=str(ticket.get("job_id",""))
	if not ck(ticket.get("ok",false) and ticket.get("pending",false) and not _receipt.is_empty(),"actual canonical combat reservation"):stop();return
	if not ck(await boundary(_receipt) and ui.current_tab=="manual","actual legal manual decision boundary"):stop();return
	game.save_enabled=true
	if not await pointer(find_button(ui.center,"Завершить автобоем")) or not ck(await boundary(_receipt,false) and has_receipt(_receipt),"actual settled once via real manual-auto command"):stop();return
	await frames(8)
	_actual=game.last_battle.duplicate(true)
	if not ck(not _actual.is_empty() and int(_actual.winner) in [0,1] and _actual.get("canonical_job_id")==_receipt,"canonical settled Game outcome and exact job"):stop();return
	_result_hash=Worker.digest(_actual);_receipt_hash=Worker.digest(_receipt_row());_archive_hash=Worker.digest(game.battle_report_archive())
	var replay_skip:Button=find_button(ui.center,"Пропустить")
	if is_instance_valid(replay_skip) and not replay_skip.disabled:
		if not await pointer(replay_skip):stop();return
		await frames(4)
	if not _surface_result():stop();return
	await RenderingServer.frame_post_draw
	if not ck(_write_frame("result-open"),"native result arrival frame"):stop();return
	if _baseline_observe:
		ui.center_scroll.ensure_control_visible(ui.center.get_node("ResultPanel"));await frames(3);await RenderingServer.frame_post_draw
		_write_frame("result-visible")
	var board:Button=find_button(ui.center,"ИТОГОВАЯ ТАБЛИЦА · урон, щиты, лечение, контроль и MVP")
	if not await pointer(board) or not _verify_scoreboard():stop();return
	await RenderingServer.frame_post_draw
	if not ck(_write_frame("scoreboard"),"native full result scoreboard frame"):stop();return
	if not await pointer(find_button(ui.center,"‹ К результату")) or not _surface_result():stop();return
	var archive_button:Button=find_button(ui.center,"Подробный архив боя")
	if not await pointer(archive_button):stop();return
	await frames(4)
	var view:Control=null
	for c in ui.center.get_children():
		if c.has_method("configure") and c.get_script().resource_path=="res://scripts/ui_battle_report.gd":view=c;break
	if not ck(ui.current_tab=="battle_reports" and is_instance_valid(view) and str(view._selected_id)==_receipt,"actual archived receipt selected, never alternate result"):stop();return
	await RenderingServer.frame_post_draw
	if not ck(_write_frame("report"),"native actual archived battle report"):stop();return
	if not await pointer(find_button(ui.center,"Закрыть  ×")) or not _surface_result():stop();return
	ck(Worker.digest(game.battle_report_archive())==_archive_hash and Worker.digest(_receipt_row())==_receipt_hash and has_receipt(_receipt),"actual result/scoreboard/archive path is read-only, one real receipt")
	stop()

func stop()->void:
	ck(_result_proofs>=3,"actual result and both restorable navigation paths")
	print("ROLLING_Q03_POSTBATTLE ","PASS" if failures==0 else "FAIL"," proofs=",_result_proofs," mode=",_mode," size=",_size," checks=",checks)
	# This journey starts/ends at a completed receipt, not a live action.
	_manifest["checks"]=checks;_manifest["failures"]=failures;_manifest["originals"]=_originals
	if not _out.is_empty():
		var f:=FileAccess.open(_out.path_join("manifest.json"),FileAccess.WRITE)
		if f!=null:f.store_string(JSON.stringify(_manifest,"  "));f.close()
	game.save_enabled=false
	quit(0 if failures==0 else 1)
