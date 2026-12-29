extends "res://tests/visualfix_native_capture_q06.gd"
## Same real Game/native scene fixture as release visual QA. Inspect the live
## drawn dock, compare against real committed choice, and click a disabled
## recovery button through the actual input path without mutating state.
var _locked_click:=false
var _strip_proofs:=0

func _check_strip()->bool:
	var choice:Dictionary=game.manual_state().choice
	var m=ui.manual_ui
	var ids:Array=[]
	var offered:Dictionary={}
	for skill in choice.skills:offered[skill.id]=skill
	var dock:Control=ui.center.find_child("BattleDecisionDock",true,false)
	var scroll:Rect2=ui.center_scroll.get_global_rect()
	var stage:Rect2=m.visual.get_global_rect()
	if not ck(is_instance_valid(dock) and scroll.encloses(dock.get_global_rect()) and not stage.intersects(dock.get_global_rect()) and ui.center_scroll.scroll_vertical==0,"entire dock visible without overlap or scroll"):return false
	for b in m.action_buttons:
		var id:String=b.get_meta("skill_id","");ids.append(id)
		var label:Label=find_meta(ui.center,"manual_skill_status",id)
		if not ck(is_instance_valid(label) and label.is_visible_in_tree() and root.get_visible_rect().encloses(label.get_global_rect()) and scroll.encloses(b.get_global_rect()) and label.get_global_rect().size.x>=200 and not label.text.is_empty(),"exact visible stable status for "+id):return false
		if offered.has(id):
			var legal:bool=m.selected_target in offered[id].target_indices
			if not ck(b.disabled==not legal and ("Готова".to_lower() in label.text.to_lower() if legal else "Цель защищена" in label.text),"legal selected-pair status "+id):return false
		else:
			var cd:Dictionary={}
			for c in choice.cooldowns:
				if c.id==id:cd=c;break
			if not ck(not cd.is_empty() and not cd.ready and b.disabled and b.get_meta("skill_name")==cd.name and (int(cd.actions_remaining)==0 or ("%d атак"%cd.actions_remaining) in label.text),"actual locked skill and exact remaining attack count "+id):return false
			if int(cd.get("rage_required",0))>int(choice.get("rage",0)) and not ck("Ярость " in label.text or "Требуется ярость" in label.text,"actual visible resource requirement"):return false
	if not ck(ids==["basic","primary","utility"],"three stable positions, including unready abilities"):return false
	_strip_proofs+=1
	return true

func _surface(id:String,phase:String)->bool:
	return super._surface(id,phase) and _check_strip()

func _capture(phase:String)->bool:
	if phase=="idle":
		var before:String=Worker.digest(S.job(game,active_id()).session)
		for b in ui.manual_ui.action_buttons:
			if b.disabled and b.get_meta("skill_id")!="basic":
				if not await pointer(b,false):return false
				_locked_click=true;break
		if not ck(_locked_click and Worker.digest(S.job(game,active_id()).session)==before,"locked action cannot mutate actual canonical session"):return false
		if not await pointer(find_button(ui.center,"Тактика")):return false
		if not ck(not ui.manual_ui.tactical_visible and _check_strip() and Worker.digest(S.job(game,active_id()).session)==before,"cooldowns remain visible with tactical forecast hidden"):return false
		if not await pointer(find_button(ui.center,"Показать тактику")):return false
		if not _check_strip():return false
	return await super._capture(phase)

func stop()->void:
	ck(_locked_click and _strip_proofs>=4,"locked input and stable ability strip proved across both boundaries")
	print("ROLLING_Q03_STRIP ","PASS" if failures==0 else "FAIL"," proofs=",_strip_proofs," locked=",_locked_click)
	super.stop()
