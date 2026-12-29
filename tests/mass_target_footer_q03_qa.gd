extends "res://tests/visualfix_native_capture_q06.gd"
## Actual 60 member Game guild reservation, real selection/hover/zoom input.
## All target/role/status fields checked against the canonical pending snapshot
## and actual world metadata. No changes to actors or events beyond fixture.
var _selection_proofs:int=0
var _hover_proof:bool=false
var _zoom_proof:bool=false

func _check_context(label:String,hover:int=-1)->bool:
	await RenderingServer.frame_post_draw
	var f:TeamBattleView=_field()
	var snap:Dictionary=game.manual_state()
	var selected:int=ui.manual_ui.selected_target
	var actual:Dictionary={}
	for row in snap.units:
		if int(row.index)==selected:actual=row;break
	var display:Dictionary=f._mass_hud.get_meta("rendered_mass_target",{})
	if not ck(not actual.is_empty() and display.get("index")==selected and display.get("id")==actual.id and display.get("nick")==actual.nick and display.get("hp")=="%s/%s"%[actual.hp,actual.max_hp] and display.get("shield")==str(actual.get("shield","—")),"actual drawn selected actor/HP/shield "+label):return false
	var meta:Dictionary=f.actor_presentation(selected)
	var roles:PackedStringArray=[]
	if meta.has("vip"):roles.append("VIP %d"%meta.vip)
	if meta.has("guild_rank"):roles.append(meta.guild_rank)
	if meta.has("league"):roles.append(meta.league)
	if not ck(display.roles==roles and display.text.begins_with("ЦЕЛЬ: ") and ("HP "+display.hp) in display.text and ("Щит "+display.shield) in display.text and roles.size()==Array(roles).filter(func(r):return r in display.text).size() and f._mass_hud.font.get_string_size(display.text,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x<=906.0,"actual rank/VIP tags and status fit existing footer "+label):return false
	var overlay:Node=f.stage.get_node_or_null("MassNameplateOverlay")
	var marks:Dictionary=overlay.get_meta("rendered_manual_mass_marks",{}) if is_instance_valid(overlay) else {}
	if f.mass_label_visible(f.mass_nameplate_rect(selected)):
		if not ck(marks.get(selected,{}).get("role")=="target" and marks[selected].color==Color("f6cf83"),"actual gold selected nameplate "+label):return false
	if f.mass_label_visible(f.mass_nameplate_rect(f.active_index)):
		if not ck(marks.get(f.active_index,{}).get("role")=="actor" and marks[f.active_index].color==Color("69bfc4"),"actual cyan acting nameplate distinct from target "+label):return false
	if hover>=0:
		var inspect:Dictionary=f._mass_hud.get_meta("rendered_mass_inspection",{})
		var r:Dictionary=f.rows[hover]
		if not ck(inspect.get("index")==hover and inspect.get("id")==r.id and inspect.get("nick")==r.nick and ("HP %s/%s"%[r.hp,r.max_hp]) in inspect.text and f._mass_hud.font.get_string_size(inspect.text,HORIZONTAL_ALIGNMENT_LEFT,-1,10).x<=906.0,"separate actual hover inspection text; selection retained "+label):return false
		if hover!=f.active_index and hover!=selected and f.mass_label_visible(f.mass_nameplate_rect(hover)):
			if not ck(marks.get(hover,{}).get("role")=="hover" and marks[hover].color==Color("e6e0d0"),"actual distinct neutral hover marker "+label):return false
	if not ck(f._mass_hud.get_meta("rendered_fixed_hud_rects",[]).size()==4,"no new/old hover overlay on battle field "+label):return false
	_selection_proofs+=1
	return true

func _move_to(f:TeamBattleView,index:int)->void:
	var at:Vector2=f.stage.get_global_transform()*f.mass_nameplate_rect(index).get_center()
	var move:=InputEventMouseMotion.new();move.position=at;move.global_position=at;root.push_input(move,true)
	await frames(2)

func _zoom_input(f:TeamBattleView,index:int,button:MouseButton)->void:
	var at:Vector2=f.stage.get_global_transform()*f.mass_nameplate_rect(index).get_center()
	var ev:=InputEventMouseButton.new();ev.button_index=button;ev.pressed=true;ev.position=at;ev.global_position=at;root.push_input(ev,true)
	await frames(3)

func _capture(phase:String)->bool:
	if not await _check_context(phase):return false
	if not await super._capture(phase):return false
	if phase!="idle":return true
	var f:TeamBattleView=_field();var snap:Dictionary=game.manual_state();var id:String=active_id()
	var digest:String=Worker.digest(S.job(game,id).session)
	var first:int=f.target_index;var alternative:int=-1
	for candidate in f._valid_targets:
		if candidate==first:continue
		if alternative<0 or f.actor_presentation(candidate).has("vip"):alternative=candidate
	if not ck(alternative>=0,"real alternative legal recipient") or not await _click_field(f,alternative):return false
	if not await _check_context("alternative"):return false
	var hover:int=-1
	for candidate in f.rows.keys():
		if candidate in [alternative,f.active_index] or not f.mass_label_visible(f.mass_nameplate_rect(candidate)):continue
		hover=int(candidate);break
	if not ck(hover>=0,"real separate inspection actor"):return false
	await _move_to(f,hover)
	if not ck(f.hover_index==hover and f.target_index==alternative,"physical hover does not select") or not await _check_context("hover",hover):return false
	_hover_proof=true
	if not _write_frame("target-hover"):return false
	await _zoom_input(f,hover,MOUSE_BUTTON_WHEEL_UP)
	if not ck(f.zoom_level>1.0,"actual wheel zoom input"):return false
	var zoom_hover:int=-1
	for candidate in f.rows.keys():
		if candidate in [alternative,f.active_index] or not f.mass_label_visible(f.mass_nameplate_rect(candidate)):continue
		zoom_hover=int(candidate);break
	if not ck(zoom_hover>=0,"real visible zoom inspection actor"):return false
	await _move_to(f,zoom_hover)
	if not ck(f.hover_index==zoom_hover and f.target_index==alternative,"zoom hover keeps selected target") or not await _check_context("zoom-hover",zoom_hover):return false
	_zoom_proof=true
	if not _write_frame("target-zoom"):return false
	await _zoom_input(f,zoom_hover,MOUSE_BUTTON_RIGHT)
	if not ck(is_equal_approx(f.zoom_level,1.0),"physical right-click restores whole field") or not await _click_field(f,first):return false
	return ck(f.target_index==first and Worker.digest(S.job(game,id).session)==digest and Worker.digest(game.manual_state())==Worker.digest(snap),"selection, hover and camera never mutate canonical state")

func stop()->void:
	ck(_selection_proofs>=5 and _hover_proof and _zoom_proof,"real selected/hover/zoom footer and marker proofs, both boundaries")
	print("ROLLING_Q03_MASS_TARGET ","PASS" if failures==0 else "FAIL"," proofs=",_selection_proofs," hover=",_hover_proof," zoom=",_zoom_proof)
	super.stop()
