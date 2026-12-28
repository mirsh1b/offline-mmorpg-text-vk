extends SceneTree
# Actual Control layout in real independent SubViewport sizes. Uses the real
# pure Scheduler fixture (four completed combat jobs, no world/day/settlement
# rewards). No existing UI scene or user save is loaded.
const UI=preload("res://scripts/ui_battle_report.gd")
const QA=preload("res://tests/battle_report_qa.gd")
const Report=preload("res://scripts/battle_report.gd")
const S=preload("res://scripts/activity_scheduler.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const Present=preload("res://scripts/battle_stats_presenter.gd")
var checks:int=0
var failures:int=0
var fixture
var ids:Dictionary={}
func _initialize()->void:_run.call_deferred()
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("FAIL: ",label)
func _actor(i:int)->Dictionary:return fixture.get_actor("player" if i==0 else "npc_%03d"%i)
func _job(kind:String,left:Array,right:Array,passive:Array=[],detailed:bool=true)->String:
	var ctx:Dictionary={"actor_id":left[0]["id"],"kind":kind}
	if not passive.is_empty():ctx["passive_defense"]=true
	var costs:Dictionary={}
	for lane in [left,right]:
		for a in lane:
			if not a["id"] in passive:costs[a["id"]]=10
	# Fixture advances actual clock between controlled jobs; no rewards,
	# level/gear/progress modifications given by any report or view.
	fixture.time_min+=60.0
	var started:Dictionary=S.reserve_combat(fixture,kind,ctx,left,right,costs,{"detailed":detailed,"passive_ids":passive})
	check(started.get("ok",false),"actual reserve "+kind)
	if not started.get("ok",false):return ""
	var id:String=started["job_id"]
	check(S.resolve_batch(fixture,[id],1).get("ok",false),"actual resolved combat "+kind)
	var j:Dictionary=S.job(fixture,id)
	fixture.stamp(int(j["end_ms"]))
	check(S.complete(fixture,id,fixture.settle).get("ok",false) and fixture.captured.get("ok",false),"actual canonical completion and capture "+kind+" "+str(fixture.captured.get("error","")))
	var append:Dictionary=Report.append_completed(fixture,fixture.archive,fixture.captured)
	check(append.get("ok",false),"actual receipt confirmed "+kind)
	if not append.get("ok",false):return ""
	fixture.archive=append["archive"]
	return id
func _rect(label:String,node:Control,vp:Vector2i)->void:
	if not node.is_visible_in_tree():return
	var r:Rect2=node.get_global_rect()
	check(r.position.x>=-1.0 and r.position.y>=-1.0 and r.end.x<=float(vp.x)+1.0 and r.end.y<=float(vp.y)+1.0 and r.size.x>0 and r.size.y>0,label+" fits "+str(vp)+" "+str(r))
	check(node.get_combined_minimum_size().x<=r.size.x+1.0,label+" actual horizontal min "+str(node.get_combined_minimum_size())+" area "+str(r.size))
func _row_count(tree:Tree)->int:
	var count:int=0;var r:TreeItem=tree.get_root()
	if r!=null:
		var item:=r.get_first_child()
		while item!=null:count+=1;item=item.get_next()
	return count
func _scrollbar(tree:Tree,vertical:bool)->ScrollBar:
	for child in tree.get_children(true):
		if vertical and child is VScrollBar:return child
		if not vertical and child is HScrollBar:return child
	return null
func _wait()->void:
	await process_frame
	await process_frame
	await process_frame
func _geometry(ui:Control,vp:Vector2i,tab:int)->void:
	ui.detail_tabs.current_tab=tab
	await _wait()
	_rect("root report",ui,vp);_rect("header",ui.top_bar,vp);_rect("history",ui.history_card,vp);_rect("history role",ui.role_option,vp);_rect("history mode",ui.mode_option,vp);_rect("history list",ui.history_list,vp);_rect("main report",ui.main_card,vp);_rect("tab container",ui.detail_tabs,vp);_rect("title",ui.result_title,vp);_rect("actual result badge",ui.result_badge,vp);_rect("actual result stamp",ui.result_stamp,vp)
	match tab:
		0:
			_rect("team 1",ui.team_cards[0],vp);_rect("team 2",ui.team_cards[1],vp)
			_rect("side",ui.side_option,vp);_rect("sort",ui.sort_option,vp);_rect("search",ui.search_box,vp);_rect("details CTA",ui.inspector_button,vp);_rect("roster",ui.roster_tree,vp)
			var vbar:ScrollBar=_scrollbar(ui.roster_tree,true)
			check(vbar!=null and (vbar.visible or _row_count(ui.roster_tree)<18),"mass actual internal vertical scroll")
			var hbar:ScrollBar=_scrollbar(ui.roster_tree,false)
			check(hbar!=null and not hbar.visible,"no horizontal roster scrollbar "+str(vp))
		1:
			_rect("detail title",ui.detail_title,vp);_rect("detail subtitle",ui.detail_meta,vp);_rect("detail scroll",ui.detail_scroll,vp)
		2:
			_rect("replay notice",ui.replay_notice,vp);_rect("seek slider",ui.seek_slider,vp);_rect("seek row",ui.replay_nav,vp);_rect("first action",ui.first_button,vp);_rect("final action",ui.final_button,vp);_rect("event label",ui.event_label,vp);_rect("event text",ui.event_text,vp);_rect("observation",ui.replay_observation,vp);_rect("replay roster",ui.replay_tree,vp)
			var hbar:ScrollBar=_scrollbar(ui.replay_tree,false)
			check(hbar!=null and not hbar.visible,"no horizontal replay scrollbar "+str(vp))
	print("VIEWPORT ",vp," tab=",tab," panel=",ui.size," history=",ui.history_card.size," content=",ui.main_card.size," main_table=",ui.roster_tree.size," replay_table=",ui.replay_tree.size)

func _run()->void:
	var real_game:Node=root.get_node_or_null("Game")
	if real_game!=null:real_game.save_enabled=false;real_game.set_process(false)
	fixture=QA.Fixture.new(731219,60)
	ids["active"]=_job("arena",[_actor(0)],[_actor(1)],["npc_001"],true)
	ids["passive"]=_job("arena",[_actor(1)],[_actor(0)],["player"],true)
	var left5:Array=[];var right5:Array=[];var left30:Array=[];var right30:Array=[]
	for i in 30:
		left30.append(_actor(i));right30.append(_actor(i+30))
		if i<5:left5.append(_actor(i));right5.append(_actor(i+5))
	ids["silent"]=_job("team_arena_5v5",left5,right5,[],false)
	ids["mass"]=_job("guild_mass_war",left30,right30,[],true)
	for k in ids:
		if str(ids[k]).is_empty():quit(1);return
	var original:String=Worker.digest([fixture.archive,fixture.activity_data,fixture.actors,fixture.rng.state])
	var mass:Dictionary=Report.report_for_receipt(fixture.archive,ids["mass"])["report"]
	check(mass["aggregate"]["actors"].size()==60 and mass["timeline"]["status"]=="recorded","actual retained 60-fighter report")
	var partial:int=-1
	for i in mass["timeline"]["frames"].size():
		if not mass["timeline"]["frames"][i]["full"]:partial=i;break
	check(partial>=0,"actual partial mass event")
	if partial<0:quit(1);return
	var expected:Dictionary=Report.replay_frame(mass,partial)
	var actors:Array=mass["aggregate"]["actors"];var recorded:Dictionary=actors[0];var ms:int=mass["duration_ms"]
	var damage:int=recorded["metrics"]["damage"];var accepted:int=recorded["metrics"]["damage_taken"]+recorded["metrics"]["shield_absorbed"]
	check(is_equal_approx(float(Present.metric(recorded,"dps",ms)),1000.0*damage/ms),"DPS uses actual canonical duration")
	check(Present.metric(recorded,"tanking")==accepted,"tank sums actual HP and shield only")
	check(Present.metric(recorded,"dps",-1)==null and Present.metric({"damage_taken":1},"tanking")==null and Present.metric({"damage":0},"share",ms,0)==null,"missing and zero denominator stay unknown")
	check(Present.metric({"damage":0},"dps",1000)==0.0,"observed zero preserved")
	check(Present.positive_leader([{"side":0,"damage":0}],0,"damage").is_empty(),"zero is never MVP")
	check(Present.positive_leader([{"side":0,"damage":1},{"side":0}],0,"damage").is_empty(),"incomplete side is never MVP")
	var actual_board:Array=[]
	for actor in actors:
		var row:Dictionary=actor["metrics"].duplicate()
		for key in ["id","index","side"]:row[key]=actor[key]
		actual_board.append(row)
	var board:Dictionary={"receipt":ids["mass"],"kind":mass["kind"],"winner":mass["aggregate"]["winner"]}
	var found:Dictionary=Present.matched_report(board,actual_board,fixture.archive,"player")
	check(found==mass and Present.duration_ms(board,found)==ms,"exact matching canonical receipt and participants")
	board["receipt"]="unknown_legacy_nonce"
	check(Present.matched_report(board,actual_board,fixture.archive,"player").is_empty() and Present.duration_ms(board)==-1,"unmatched old board never borrowed duration")
	board["receipt"]=ids["mass"];actual_board[0]["damage"]+=1
	check(Present.matched_report(board,actual_board,fixture.archive,"player").is_empty(),"same receipt but different counters rejected")
	for vp in [Vector2i(1280,720),Vector2i(1920,1080),Vector2i(2560,1440)]:
		# Independent actual SubViewport (not root project's 1920 stretch).
		var viewport:=SubViewport.new();viewport.size=vp;root.add_child(viewport)
		var ui=UI.new();viewport.add_child(ui);ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		await _wait()
		check(ui.get_viewport_rect().size==Vector2(vp),"real actual viewport "+str(vp)+" "+str(ui.get_viewport_rect()))
		check(ui.configure(fixture.archive,"player",ids["mass"]),"actual authorized archive selection")
		await _wait()
		check(ui.view_snapshot()["history_count"]==4 and ui.view_snapshot()["receipt"]==ids["mass"],"actual selected receipt and history")
		check(_row_count(ui.roster_tree)==60 and ui.view_snapshot()["visible_roster_ids"].size()==60,"all actual 60 mass roster rows")
		await _geometry(ui,vp,0)
		var first:TreeItem=ui.roster_tree.get_root().get_first_child();var first_id:String=first.get_metadata(0)
		for a in actors:
			if a["id"]==first_id:
				check(first.get_text(4)==Present.formatted(Present.metric(a,"dps",ms),"dps") and first.get_text(5)==Present.formatted(Present.metric(a,"tanking"),"tanking"),"visible report DPS and tank match exact source")
		check(ui.set_side_filter(1) and _row_count(ui.roster_tree)==30,"actual opposite side filter")
		check(ui.set_sort_metric("armor_prevented"),"actual mitigation sort")
		var order:Array=ui.view_snapshot()["visible_roster_ids"]
		var prior:int=0x7fffffffffffffff
		for id in order:
			for a in mass["aggregate"]["actors"]:
				if a["id"]==id:
					check(int(a["metrics"]["armor_prevented"])<=prior,"actual sort descending mitigation");prior=int(a["metrics"]["armor_prevented"]);break
		ui.set_query("npc_031");check(_row_count(ui.roster_tree)==1 and ui.view_snapshot()["selected_actor"]=="npc_031","actual name search selects matching row")
		ui.set_query("");ui.set_side_filter(-1)
		# Actual actor inspector only exposes fields that exist. Mage row
		# must not get invented Berserker or Archer counters.
		ui.set_query("npc_002");check(ui.view_snapshot()["selected_actor"]=="npc_002","select actual mage")
		check(not _has_label(ui.detail_sections,"Ярость накоплена"),"missing class-specific metric not rendered as zero")
		check(_has_label(ui.detail_sections,"Предотвращено бронёй") and _has_label(ui.detail_sections,"Вампиризм"),"actual aggregate mitigation/vamp metrics present")
		check(ui.set_comparison("player") and ui.view_snapshot()["comparison_actor"]=="player" and not ui.set_comparison("npc_002"),"compare another actual actor, never self")
		check(_has_label(ui.detail_sections,"СРАВНЕНИЕ В ОДНОМ БОЮ"),"actual comparison visible")
		await _geometry(ui,vp,1)
		ui.set_query("");ui.set_side_filter(-1)
		check(ui.seek_event(partial) and ui.view_snapshot()["replay_observed"]==expected["observed"] and ui.view_snapshot()["replay_event"]==expected["event"],"actual partial seek exact event and observed indices")
		check(_row_count(ui.replay_tree)==60 and ui.replay_observation.text.contains("последнее записанное наблюдение"),"partial mass rows marked as last observed")
		var item:TreeItem=ui.replay_tree.get_root().get_first_child();var stale:int=0;var current:int=0
		while item!=null:
			if item.get_text(5).begins_with("Ранее"):stale+=1
			elif item.get_text(5)=="Точный снимок":current+=1
			item=item.get_next()
		check(current==expected["observed"].size() and stale==60-current,"actual visible fresh/stale labels")
		await _geometry(ui,vp,2)
		ui.set_query("npc_002")
		ui.only_actor_events.set_pressed_no_signal(true);ui.seek_event(-1);ui._step_replay(1)
		var filtered_event:Dictionary=ui.view_snapshot()["replay_event"];var selected_index:int=2
		check(not filtered_event.is_empty() and (filtered_event["actor"]==selected_index or filtered_event["target"]==selected_index),"filtered event step uses actual source or target")
		ui.only_actor_events.set_pressed_no_signal(false);ui.set_query("")
		check(ui.seek_event(-1) and ui.previous_button.disabled and ui.first_button.disabled,"actual initial seek controls")
		check(ui.seek_event(mass["timeline"]["event_count"]) and ui.next_button.disabled and ui.final_button.disabled and ui.event_label.text.contains("Итог"),"actual authoritative final seek")
		check(not ui.seek_event(mass["timeline"]["event_count"]+1),"out of range rejected")
		check(ui.set_role_filter("passive") and ui.view_snapshot()["history_count"]==1 and ui.view_snapshot()["receipt"]==ids["passive"],"passive history distinct")
		check(not ui.select_receipt(ids["active"]),"active result not selectable under passive filter")
		check(ui.set_role_filter("active") and ui.view_snapshot()["history_count"]==3,"active history distinct")
		check(ui.set_mode_filter("team_arena_5v5") and ui.view_snapshot()["history_count"]==1 and ui.view_snapshot()["receipt"]==ids["silent"],"mode filter exact actual silent team")
		check(ui.view_snapshot()["replay_status"]=="silent" and not ui.seek_event(0) and not ui.seek_slider.editable and ui.first_button.disabled and ui.replay_notice.text.contains("Без записи"),"silent replay disabled with explicit honest reason")
		check(not ui.select_receipt("activity_job:999999"),"unknown report not selectable")
		check(Worker.digest([fixture.archive,fixture.activity_data,fixture.actors,fixture.rng.state])==original,"UI read-only, no reward/actual state mutation")
		viewport.queue_free();await _wait()
	print("BATTLE REPORT UI ","PASS" if failures==0 else "FAIL"," checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
func _has_label(parent:Node,text:String)->bool:
	if parent is Label and parent.text==text:return true
	for child in parent.get_children():
		if _has_label(child,text):return true
	return false
