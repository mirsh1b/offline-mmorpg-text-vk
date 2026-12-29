extends "res://tests/manual_live_meter_q03_qa.gd"
## Real Game/Main manual battle UI, no mocks or injected counters.
## New material/layout assertions supplement the existing exact meter,
## target, HP, actions, aggregate DPS and actual native geometry gates.
var _hud_proofs:int=0
var _locked_click:bool=false

func _check_hud(phase:String)->bool:
	var m=ui.manual_ui
	var choice:Dictionary=game.manual_state().choice
	var dock:Control=ui.center.find_child("BattleDecisionDock",true,false)
	var header:Control=ui.center.find_child("BattleCommandHeader",true,false)
	var scroll:Rect2=ui.center_scroll.get_global_rect()
	if not ck(is_instance_valid(dock) and dock.get_meta("manual_hud_material","")=="dock" and is_instance_valid(header) and scroll.encloses(header.get_global_rect()) and scroll.encloses(dock.get_global_rect()),"visible separate native command deck and new header "+phase):return false
	var timer:Control=find_meta(ui.center,"manual_timing_label")
	var bar:ProgressBar=find_meta(ui.center,"manual_timing_meter") as ProgressBar
	if not ck(is_instance_valid(timer) and is_instance_valid(bar) and bar.max_value==60.0 and bar.value==60.0 and header.get_global_rect().encloses(timer.get_global_rect()) and header.get_global_rect().encloses(bar.get_global_rect()),"native nested real 60-second command clock "+phase):return false
	var offered:Dictionary={}
	for skill in choice.skills:offered[skill.id]=skill
	var ids:Array=[]
	for b in m.action_buttons:
		var key:String=b.get_meta("skill_id","");ids.append(key)
		var card:Control=find_meta(ui.center,"manual_skill_slot",key)
		var label:Label=find_meta(ui.center,"manual_skill_status",key)
		if not ck(is_instance_valid(card) and card.has_meta("manual_hud_material") and b.get_meta("manual_hud_button","")=="skill" and is_instance_valid(label) and label.is_visible_in_tree() and card.get_global_rect().encloses(b.get_global_rect()) and card.get_global_rect().encloses(label.get_global_rect()) and scroll.encloses(card.get_global_rect()) and label.get_global_rect().size.x>=200 and b.icon!=null and not label.text.is_empty(),"one actual icon, skill and readable status card "+key):return false
		var legal:bool=offered.has(key) and m.selected_target in offered[key].target_indices
		if not ck(b.disabled==not legal and card.get_meta("manual_hud_skill_ready")==legal,"native visual state matches exact legal pair "+key):return false
		if not offered.has(key):
			for cd in choice.cooldowns:
				if cd.id!=key:continue
				if not ck(b.get_meta("skill_name")==cd.name and (int(cd.actions_remaining)==0 or ("%d атак"%cd.actions_remaining) in label.text),"exact actual locked resource/cooldown "+key):return false
	if not ck(ids==["basic","primary","utility"],"three stable native action card identities"):return false
	var meter:Control=m.battle_meter
	var feed:Control=meter._feed_panel
	var snap:Dictionary=game.manual_state()
	if not ck(is_instance_valid(feed) and feed.get_meta("manual_meter_event_feed",false) and feed.is_visible_in_tree()==(_mode==1),"real history fills duel sidebar only, team/mass keeps entire roster"):return false
	if feed.visible:
		if not ck(int(feed.get_meta("manual_meter_feed_count",-1))==snap.events.size(),"history count is exact committed boundary"):return false
		for index in range(maxi(0,snap.events.size()-6),snap.events.size()):
			var actual:Control=find_meta(feed,"manual_meter_feed_text",index)
			if not ck(is_instance_valid(actual) and actual.text==str(snap.events[index].get("text",snap.events[index].get("skill",""))),"history native real event text "+str(index)):return false
	_hud_proofs+=1
	return true

func _surface(id:String,phase:String)->bool:
	return super._surface(id,phase) and _check_hud(phase)

func _capture(phase:String)->bool:
	if phase=="idle":
		var before:String=Worker.digest(S.job(game,active_id()).session)
		for b in ui.manual_ui.action_buttons:
			if b.disabled and b.get_meta("skill_id")!="basic":
				if not await pointer(b,false):return false
				_locked_click=true;break
		if not ck(Worker.digest(S.job(game,active_id()).session)==before,"locked material card cannot act or mutate canonical session"):return false
	if not await super._capture(phase):return false
	if phase=="idle":
		var meter:Control=ui.manual_ui.battle_meter
		if not await pointer(find_meta(meter,"manual_meter_sort","dps")):return false
		if not ck(meter._sort=="dps","restore same initial sort for matching before/after capture"):return false
	return true

func stop()->void:
	ck(_hud_proofs>=2 and (_mode==30 or _locked_click),"visible native material deck and real disabled click at two canonical boundaries")
	print("ROLLING_Q03_HUD ","PASS" if failures==0 else "FAIL"," proofs=",_hud_proofs," mode=",_mode," size=",_size," checks=",checks)
	super.stop()
