extends "res://tests/visualfix_native_capture_q06.gd"
## Actual Game/Combat pending decisions and native draw metadata; no fake
## actor records, target sets, events or art. Real legal and protected input.
var _proofs:int=0
var _protected:bool=false
var _alternative:bool=false

func _check_cues(phase:String)->bool:
	await RenderingServer.frame_post_draw
	var f:TeamBattleView=_field();var snap:Dictionary=game.manual_state()
	var chosen:int=ui.manual_ui.selected_target;var acting:int=int(snap.choice.actor_index)
	var legal:Dictionary=exact_choices(snap);var enemy_count:int=0
	var acting_row:Dictionary=f.rows[acting]
	for row in snap.units:
		var idx:int=int(row.index);var expected:String=""
		if int(row.hp)>0:
			if idx==chosen:expected="target"
			elif idx==acting:expected="actor"
			elif row.side!=acting_row.side:
				expected="available" if legal.has(idx) else "protected"
				enemy_count+=1
			elif idx==f.hover_index:expected="hover"
			if idx==chosen:enemy_count+=1
		var plate:Node2D=f._small_plates.get(idx) as Node2D
		var mark:Dictionary=plate.get_meta("rendered_small_target_cue",{}) if is_instance_valid(plate) else {}
		if not ck(is_instance_valid(plate) and str(mark.get("role",""))==expected,"actual visible exact current choice cue %s %d %s"%[phase,idx,expected]):return false
		if not mark.is_empty():
			var color:Color={"target":Color("f6cf83"),"actor":Color("69bfc4"),"available":Color("c8aa77"),"protected":Color("8194a0"),"hover":Color("e6e0d0")}[expected]
			if not ck(mark.color==color and Rect2(plate.get_meta("rendered_local_rect")).encloses(Rect2(mark.rect)),"actual cue color and drawn bounds inside existing plate"):return false
	if not f._is_duel():
		var footer:Dictionary=f.stage.get_meta("rendered_small_target_summary",{})
		var row:Dictionary=f.rows[chosen]
		if not ck(footer.get("index")==chosen and footer.get("id")==row.id and footer.nick==row.nick and footer.hp=="%s/%s"%[row.hp,row.max_hp] and footer.shield==str(row.get("shield","—")) and footer.legal_count==legal.size() and footer.enemy_count==enemy_count and f.stage.font.get_string_size(footer.text,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x<=906.0,"actual selected target and exact legal count in same footer "+phase):return false
	_proofs+=1
	return true

func _capture(phase:String)->bool:
	if not await _check_cues(phase) or not await super._capture(phase):return false
	if phase!="idle" or _mode==1:return true
	var f:TeamBattleView=_field();var initial:Dictionary=game.manual_state();var id:String=active_id();var digest:String=Worker.digest(S.job(game,id).session)
	var chosen:int=f.target_index;var alt:int=-1;var blocked:int=-1
	for row in initial.units:
		if row.side!=1 or int(row.hp)<=0 or int(row.index)==chosen:continue
		if row.index in f._valid_targets:alt=int(row.index)
		elif int(row.formation_row)>0:blocked=int(row.index)
	if not ck(alt>=0 and blocked>=0,"actual legal alternative and protected living rear in 5v5"):return false
	if not await _click_field(f,alt) or not await _check_cues("alternative"):return false
	_alternative=true
	var at:Vector2=f.stage.get_global_transform()*f.small_nameplate_rect(blocked).get_center()
	var motion:=InputEventMouseMotion.new();motion.position=at;motion.global_position=at;root.push_input(motion,true);await frames(2)
	if not ck(f.hover_index==blocked and f.target_index==alt and "Защищён линией" in f.tooltip_text,"actual protected tooltip, hover cannot select"):return false
	var fired:Array=[];var observer:Callable=func(idx:int):fired.append(idx)
	f.target_selected.connect(observer)
	for down in [true,false]:
		var ev:=InputEventMouseButton.new();ev.button_index=MOUSE_BUTTON_LEFT;ev.pressed=down;ev.position=at;ev.global_position=at;root.push_input(ev,true);await process_frame
	await frames(2);f.target_selected.disconnect(observer)
	if not ck(fired.is_empty() and f.target_index==alt,"actual protected click refused") or not await _check_cues("protected-hover"):return false
	_protected=true
	if not _write_frame("target-protected"):return false
	if not await _click_field(f,chosen):return false
	return ck(f.target_index==chosen and Worker.digest(S.job(game,id).session)==digest and Worker.digest(game.manual_state())==Worker.digest(initial),"small targeting cues and hover do not change canonical state")

func stop()->void:
	ck(_proofs>=(2 if _mode==1 else 4) and (_mode==1 or (_protected and _alternative)),"actual small targeting cues at real boundaries and legal/protected input")
	print("ROLLING_Q03_SMALL_TARGET ","PASS" if failures==0 else "FAIL"," proofs=",_proofs," protected=",_protected," alternative=",_alternative)
	super.stop()
