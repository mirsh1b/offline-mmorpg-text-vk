extends "res://tests/visualfix_native_capture_q06.gd"
## Real isolated Main from Q06's pinned seeded arena, dungeon and guild
## fixtures. Manual meter is a sibling, default visible, exact canonical
## prefix data only. No injected events, no generated actors for meter.
const Stat=preload("res://scripts/battle_stats_presenter.gd")
const Live=preload("res://scripts/ui_manual_live_meter.gd")
var _meter_interactions:bool=false
var _meter_proofs:int=0
var _sorted_proofs:int=0
var _aggregate_proofs:int=0

func _meter_view()->Live:
	return ui.manual_ui.battle_meter as Live

func _meter_values(phase:String)->bool:
	var meter:Live=_meter_view()
	var snap:Dictionary=game.manual_state()
	if not ck(is_instance_valid(meter) and meter.is_visible_in_tree() and ui.manual_ui.meter_visible,"default mounted visible manual meter "+phase):return false
	var meter_rect:Rect2=meter.get_global_rect()
	var field:Rect2=ui.manual_ui.visual.get_global_rect()
	var scroll:Rect2=ui.center_scroll.get_global_rect()
	var dock:Control=ui.center.find_child("BattleDecisionDock",true,false)
	if not ck(meter.get_parent()==ui.center.find_child("BattleArenaRow",true,false) and not meter_rect.intersects(field) and not meter_rect.intersects(dock.get_global_rect()) and scroll.encloses(meter_rect) and root.get_visible_rect().encloses(meter_rect),"separate unclipped meter, no actor/arena/decision overlap"):return false
	if not ck(root.get_visible_rect().encloses(dock.get_global_rect()) and scroll.encloses(dock.get_global_rect()) and ui.center_scroll.scroll_vertical==0,"actual complete decision dock still visible without outer scroll"):return false
	var current:Dictionary=meter.meter_snapshot()
	var elapsed:int=0 if float(snap.get("canonical_duration",0.0))==0.0 else S.duration_ms(snap)
	if not ck(current.authoritative and current.visible_events==snap.events.size() and current.canonical_elapsed_ms==elapsed and current.rows.size()==snap.units.size(),"same exact Game committed prefix, authoritative report and canonical elapsed"):return false
	var selected_side:int=meter._team
	var chosen_count:int=0
	for actual in snap.units:
		var i:int=int(actual.index)
		var rendered:Dictionary=current.rows[i]
		var report:Dictionary=actual.get("report",{})
		if not ck(rendered.id==actual.id and rendered.side==actual.side and rendered.nick==actual.nick,"exact visible fighter identity "+str(i)):return false
		for key in ["damage","damage_taken","shield_absorbed","cc_applied","cc_turns","shield_granted","armor_prevented","hits","crits","turns","lifesteal_healed"]:
			if not ck(rendered.metrics.get(key)==report.get(key),"exact authoritative "+key+" actor "+str(i)):return false
		var dps:Variant=rendered.get("dps")
		if not ck((dps==null if elapsed<=0 else is_equal_approx(float(dps),float(report.get("damage",0))*1000.0/elapsed)),"exact HP DPS denominator "+str(i)):return false
		if int(rendered.side)!=selected_side:continue
		chosen_count+=1
		var row:Control=find_meta(meter,"manual_meter_row",i)
		if not ck(is_instance_valid(row) and row.get_meta("manual_meter_actor_id")==actual.id,"actual accessible meter row even when scrolled "+str(i)):return false
		for key in ["dps","damage","damage_taken","shield_absorbed","cc_applied"]:
			var cell:Control=find_meta(row,"manual_meter_metric",key)
			var value:String=Stat.formatted(Stat.metric(rendered,key,elapsed),key)
			if not ck(is_instance_valid(cell) and str(cell.get_meta("manual_meter_value"))==value and str(cell.text).ends_with(value),"actual exact formatted meter cell "+key+" actor "+str(i)):return false
	if not ck(meter._manual_rows.size()==chosen_count and chosen_count==_mode,"scroll list contains all actual selected-team fighters, no filler"):return false
	var detail:Control=find_meta(meter,"manual_meter_detail_actor")
	var selected:int=int(detail.get_meta("manual_meter_selected_index",-1))
	if not ck(selected in range(current.rows.size()) and current.rows[selected].side==selected_side and detail.get_meta("manual_meter_selected_id")==current.rows[selected].id and detail.text==current.rows[selected].nick,"full selected fighter identity and same team"):return false
	for key in ["damage","dps","damage_taken","shield_absorbed","cc_applied","cc_turns"]:
		var cell:Control=find_meta(find_meta(meter,"manual_meter_detail"),"manual_meter_metric",key)
		var value:String=Stat.formatted(Stat.metric(current.rows[selected],key,elapsed),key)
		if not ck(is_instance_valid(cell) and cell.get_meta("manual_meter_value")==value,"actual selected full exact "+key):return false
	_meter_proofs+=1
	_manifest[phase]["meter"]={"elapsed":elapsed,"events":current.visible_events,"authoritative":current.authoritative,"rows":current.rows.size(),"side":selected_side,"rect":str(meter_rect),"arena_rect":str(field),"dock_rect":str(dock.get_global_rect()),"selected":selected,"digest":Worker.digest(current)}
	return true

# Independent arithmetic directly from the actual Game prefix, compared
# with the existing live per-fighter model and exact rendered Field text.
# Each checkpoint runs after the actual native frame, including impact.
func _aggregate_values(phase:String,meter_required:bool=true)->bool:
	var field:TeamBattleView=_field()
	var snap:Dictionary=game.manual_state()
	if not ck(is_instance_valid(field) and field._manual and field.events==snap.events and field.event_ndx==snap.events.size(),"aggregate exact current Game prefix "+phase):return false
	var hud:Node2D=field._mass_hud if field.mass_mode else field.stage
	var displayed:Array=hud.get_meta("rendered_team_summary",[])
	if not ck(hud.is_visible_in_tree() and displayed.size()==2,"actual both-side Field draw text "+phase):return false
	var elapsed:int=0 if float(snap.get("canonical_duration",0.0))==0.0 else S.duration_ms(snap)
	var damage:Array[int]=[0,0]
	var meter_damage:Array[int]=[0,0]
	var meter_dps:Array[float]=[0.0,0.0]
	for actor in snap.units:
		var actual:Variant=actor.report.get("damage")
		if not ck(actual is int and actual>=0 and actor.side in [0,1],"canonical HP damage actor "+str(actor.index)+" "+phase):return false
		damage[int(actor.side)]+=int(actual)
	if meter_required:
		var meter:Live=_meter_view()
		if not ck(is_instance_valid(meter) and meter.is_visible_in_tree(),"actual live fighter meter visible "+phase):return false
		var data:Dictionary=meter.meter_snapshot()
		if not ck(data.authoritative and data.visible_events==snap.events.size() and data.canonical_elapsed_ms==elapsed and data.rows.size()==snap.units.size(),"same authoritative live meter boundary "+phase):return false
		for row in data.rows:
			var side:int=int(row.side)
			meter_damage[side]+=int(row.metrics.damage)
			if elapsed>0:meter_dps[side]+=float(row.dps)
			elif not ck(row.get("dps")==null,"zero elapsed fighter DPS unknown "+phase):return false
		if not ck(meter_damage==damage,"both aggregate damage totals equal sum of every fighter "+phase):return false
	for side in [0,1]:
		var expected_dps:Variant=float(damage[side])*1000.0/elapsed if elapsed>0 else null
		var expected_text:String="Урон: %s · DPS %s"%[Stat.formatted(damage[side],"damage"),Stat.formatted(expected_dps,"dps")]
		var actual:Dictionary=displayed[side]
		if not ck(actual.side==side and actual.authoritative and actual.damage==damage[side] and actual.visible_events==snap.events.size() and actual.canonical_elapsed_ms==elapsed,"actual rendered team summary authoritative damage/time side "+str(side)+" "+phase):return false
		if not ck((actual.dps==null if elapsed<=0 else is_equal_approx(float(actual.dps),float(expected_dps))) and actual.text==expected_text and actual.dps_text==Stat.formatted(expected_dps,"dps"),"actual exact rendered one-decimal/unknown DPS side "+str(side)+" "+phase):return false
		if not ck(field.stage.font.get_string_size(actual.text,HORIZONTAL_ALIGNMENT_LEFT,-1,11).x<=268.0,"actual drawn aggregate text fits original HUD side "+str(side)+" "+phase):return false
		if meter_required and elapsed>0:
			if not ck(is_equal_approx(meter_dps[side],float(expected_dps)),"aggregate DPS equals unrounded sum of all fighter DPS side "+str(side)+" "+phase):return false
	if not _manifest.has("aggregate_summary"):_manifest["aggregate_summary"]={}
	_manifest.aggregate_summary[phase]={"visible_events":snap.events.size(),"canonical_elapsed_ms":elapsed,"actual_draw":displayed,"fighter_sum_damage":meter_damage if meter_required else null,"fighter_sum_dps":meter_dps if meter_required and elapsed>0 else null,"meter_visible":meter_required}
	_aggregate_proofs+=1
	print("Q06_AGGREGATE_PARITY ",phase," ",JSON.stringify(_manifest.aggregate_summary[phase]))
	return true

func _write_frame(phase:String)->bool:
	# Continue saving the original even when arithmetic fails, for diagnosis.
	if _native and _mode>1:_aggregate_values(phase,true)
	return super._write_frame(phase)

func _surface(id:String,phase:String)->bool:
	if not super._surface(id,phase):return false
	return _meter_values(phase)

func _interact_meter()->bool:
	var id:String=active_id()
	var digest:String=Worker.digest(S.job(game,id).session)
	var active_target:int=ui.manual_ui.selected_target
	var snap_before:String=Worker.digest(game.manual_state())
	var meter:Live=_meter_view()
	if not await pointer(find_meta(meter,"manual_meter_team",1)):return false
	if not ck(meter._team==1 and meter._manual_rows.size()==_mode,"real enemy tab shows exact opponent roster"):return false
	var selected_enemy:int=-1
	for key in meter._manual_rows:
		selected_enemy=int(key);break
	if not ck(selected_enemy>=0,"actual selectable enemy in meter"):return false
	if not await pointer(find_meta(meter,"manual_meter_select_actor",selected_enemy)):return false
	if not ck(find_meta(meter,"manual_meter_detail_actor").get_meta("manual_meter_selected_index")==selected_enemy,"real independent meter selection, not combat target"):return false
	if not await pointer(find_button(meter,"Развернуть")):return false
	if not ck(meter._extra_grid.is_visible_in_tree(),"actual expanded full recorded details visible in same dock"):return false
	var detail_panel:Control=find_meta(meter,"manual_meter_detail")
	if not ck(meter.get_global_rect().encloses(detail_panel.get_global_rect()) and root.get_visible_rect().encloses(detail_panel.get_global_rect()) and ui.center_scroll.get_global_rect().encloses(ui.center.find_child("BattleDecisionDock",true,false).get_global_rect()),"expanded details and decision dock remain fully visible without overlap"):return false
	if _native:
		await RenderingServer.frame_post_draw
		if not ck(_write_frame("meter-expanded"),"original actual expanded meter with opponent details"):return false
	# Actual visible sort tab, not directly setting a GDScript state.
	var sort_damage:Button=find_meta(meter,"manual_meter_sort","damage") as Button
	if not await pointer(sort_damage):return false
	if not ck(meter._sort=="damage" and sort_damage.button_pressed,"actual sort selected canonical HP damage"):return false
	var ordering:Array[int]=[]
	for index in meter._ordered_indices():
		if int(meter._roster[index].side)==1:ordering.append(index)
	var displayed:Array[int]=[]
	for row in meter._list.get_children():displayed.append(int(row.get_meta("manual_meter_row")))
	if not ck(ordering==displayed,"actual visible row order matches canonical ranking sort"):return false
	_sorted_proofs+=1
	if _mode==30:
		var wheel_at:Vector2=meter._manual_scroll.get_global_rect().get_center()
		for i in 12:
			for down in [true,false]:
				var ev:=InputEventMouseButton.new()
				ev.button_index=MOUSE_BUTTON_WHEEL_DOWN;ev.pressed=down;ev.factor=1.0;ev.position=wheel_at;ev.global_position=wheel_at
				root.push_input(ev,true);await process_frame
		await frames(3)
		if not ck(meter._manual_scroll.scroll_vertical>0 and ui.center_scroll.scroll_vertical==0,"actual wheel scrolls 30-fighter meter without moving arena/controls"):return false
		var scroll_rect:Rect2=meter._manual_scroll.get_global_rect()
		var scrolled_actor:int=-1
		for index in meter._manual_rows:
			var candidate:Control=find_meta(meter,"manual_meter_select_actor",index)
			if index!=selected_enemy and scroll_rect.encloses(candidate.get_global_rect()):scrolled_actor=int(index);break
		if not ck(scrolled_actor>=0,"scrolled lower fighter visibly accessible"):return false
		if not await pointer(find_meta(meter,"manual_meter_select_actor",scrolled_actor)):return false
		selected_enemy=scrolled_actor
		if not ck(find_meta(meter,"manual_meter_detail_actor").get_meta("manual_meter_selected_index")==selected_enemy,"actual scrolled fighter exact detail identity"):return false
		if _native:
			await RenderingServer.frame_post_draw
			if not ck(_write_frame("meter-scrolled"),"original actual scrolled meter with selected lower-row fighter"):return false
	# Explicit hide restores arena without changing the combat, then reopen
	# restores the user's selected team/actor and expanded preference.
	if not await pointer(find_meta(ui.center,"manual_meter_toggle")):return false
	if not ck(not ui.manual_ui.meter_visible and not is_instance_valid(_meter_view()),"actual compact header can hide the independent meter"):return false
	if _native and _mode>1:
		await RenderingServer.frame_post_draw
		if not _aggregate_values("meter-hidden",false):return false
	if not await pointer(find_meta(ui.center,"manual_meter_toggle")):return false
	meter=_meter_view()
	if not ck(is_instance_valid(meter) and meter._team==1 and meter._expanded and meter._sort=="damage" and find_meta(meter,"manual_meter_detail_actor").get_meta("manual_meter_selected_index")==selected_enemy,"actual reopen preserves explicit inspection preference"):return false
	if not await pointer(find_button(meter,"Компактно")):return false
	if not await pointer(find_meta(meter,"manual_meter_team",0)):return false
	if not ck(meter._team==0 and not meter._expanded,"actual compact friendly panel restored"):return false
	return ck(Worker.digest(S.job(game,id).session)==digest and Worker.digest(game.manual_state())==snap_before and ui.manual_ui.selected_target==active_target,"independent meter never changes canonical combat, choice or target")

func _capture(phase:String)->bool:
	if not await super._capture(phase):return false
	if phase=="idle" and not _meter_interactions:
		_meter_interactions=await _interact_meter()
		return _meter_interactions
	return true

func stop()->void:
	ck(_meter_proofs>=2 and _meter_interactions and _sorted_proofs==1,"actual idle/committed default meter, real team/select/expand/hide/scroll path")
	if _native and _mode>1:ck(_aggregate_proofs>=(6 if _mode==30 else 5) and _manifest.get("aggregate_summary",{}).has("committed") and _manifest.get("aggregate_summary",{}).has("impact"),"actual aggregate parity idle, committed, effect and meter controls")
	print("Q03_MANUAL_LIVE_METER proofs=",_meter_proofs," mode=",_mode," size=",_size," checks=",checks," failures=",failures)
	super.stop()
