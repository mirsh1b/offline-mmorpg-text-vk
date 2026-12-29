extends "res://tests/beta9_manual_choice_c02_qa.gd"
## Use the released actual Main/manual Game fixture unchanged. The only
## extra operations are viewport sizing, read-only rendering assertions and
## original frame captures. No injected events, mocked snapshots or save.
const B12Cue=preload("res://scripts/ability_event_presentation.gd")
var _out:String=""
var _source:String=""
var _size:=Vector2i(1920,1080)
var _native:bool=true
var _pending:String=""
var _formats:Dictionary={}
var _observed:Dictionary={}
var _sized:bool=false
var _action_seen:bool=false

func _initialize()->void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):_out=arg.trim_prefix("--out=")
		if arg.begins_with("--source-sha="):_source=arg.trim_prefix("--source-sha=")
		if arg=="--size=1600x900":_size=Vector2i(1600,900)
		if arg=="--headless-structure":_native=false
	if _source.length()!=40 or (_native and (DisplayServer.get_name()=="headless" or _out.is_empty())):
		printerr("BETA12_MANUAL_LAYOUT requires exact source and native output (or explicit headless structure)");quit(2);return
	if _native:RenderingServer.frame_post_draw.connect(_native_frame)
	else:process_frame.connect(_observe_headless_damage)
	super._initialize()

func boundary(id:String,stop_at_choice:bool=true)->bool:
	var ok:bool=await super.boundary(id,stop_at_choice)
	if ok and not _sized and is_instance_valid(ui) and ui.current_tab=="manual":
		root.size=_size
		await frames(8)
		_sized=true
		if not ck(root.size==_size and (not _native or DisplayServer.window_get_size()==_size),"actual requested window "+str(_size)+" logical="+str(root.get_visible_rect().size)):return false
	return ok

func verify_surface(id:String)->bool:
	if not super.verify_surface(id):return false
	var snap:Dictionary=game.manual_state()
	var key:String="solo" if snap.get("units",[]).size()==2 else "team"
	var field:TeamBattleView=ui.manual_ui.visual.team_view
	var actor_card:Control=find_meta(ui.center,"manual_actor_card")
	var target_card:Control=find_meta(ui.center,"manual_target_card")
	if not ck(is_instance_valid(actor_card) and is_instance_valid(target_card) and int(actor_card.get_meta("manual_combatant_index",-1))==int(snap.choice.actor_index) and int(target_card.get_meta("manual_combatant_index",-1))==ui.manual_ui.selected_target,"actual flank current actor / selected legal target identity"):return false
	if not ck(field.events==snap.events and field.event_ndx==snap.events.size(),"field only actual committed Game prefix"):return false
	if not _formats.has(key):
		var view:Control=ui.manual_ui.visual
		var dock:Control=ui.center.find_child("BattleDecisionDock",true,false)
		var active_size:Vector2=field.arena_dimensions()*field.stage.scale
		var scroll:Rect2=ui.center_scroll.get_global_rect()
		var dock_rect:Rect2=dock.get_global_rect()
		var viewport:Rect2=root.get_visible_rect()
		var lower_bound:float=minf(scroll.end.y,viewport.end.y)
		var no_scroll:bool=ui.center_scroll.scroll_vertical==0 and dock_rect.end.y<=lower_bound+1.0
		if not ck(active_size.y>=605.0 and active_size.x>=1220.0 and active_size.y>=scroll.size.y*.57 and no_scroll,"expanded actual aspect-correct arena size="+str(active_size)+" field="+str(view.size)+" dock="+str(dock_rect)+" scroll="+str(scroll)):return false
		if not ck(absf(field.stage.scale.x-field.stage.scale.y)<.001 and field.size.x>=active_size.x-.1 and field.size.y>=active_size.y-.1,"no stretched scene / cropped active battle world"):return false
		for button in ui.manual_ui.action_buttons+[ui.manual_ui.speed_control,ui.manual_ui.auto_control,ui.manual_ui.forfeit_control]:
			if not ck(is_instance_valid(button) and viewport.encloses(button.get_global_rect()) and scroll.encloses(button.get_global_rect()),"actual action entirely visible without scrolling "+str(button.text)):return false
		_formats[key]=true
		print("B12_LAYOUT ",key," logical=",viewport.size," stage=",active_size," from actual field=",view.size," dock_end=",dock_rect.end.y," viewport_end=",lower_bound)
	_pending=id
	return true

func _current_real_damage(field:TeamBattleView,snap:Dictionary)->bool:
	var es:Array=snap.get("events",[])
	for effect in field._effects:
		if not is_instance_valid(effect) or not effect is Label or not effect.has_meta("combat_cue_target"):continue
		var target:int=int(effect.get_meta("combat_cue_target"))
		for event in es.slice(maxi(0,es.size()-6)):
			if int(event.get("target",-2))!=target or int(event.get("damage",0))<=0:continue
			var raw_actor:int=int(event.get("actor",-1))
			if not field.rows.has(raw_actor) or not field.rows.has(target):continue
			var cue:Dictionary=B12Cue.describe(event,field.rows[raw_actor],field.rows[target])
			if cue.is_empty() or effect.text!=cue.label:continue
			# At least this real visible committed label must leave its own
			# name/HP box unobstructed. Mass mode is intentionally unaffected.
			var own_anchor:Vector2=field.small_nameplate_anchor(target)
			var w:float=field.small_plate_width(target)
			var plate:=Rect2(own_anchor-Vector2(w*.5,38),Vector2(w,44))
			if Rect2(effect.position,effect.size).intersects(plate):continue
			return true
	return false

func _observe_headless_damage()->void:
	if _action_seen or _pending.is_empty() or not is_instance_valid(ui) or ui.current_tab!="manual" or _pending!=active_id() or not _formats.has("team"):return
	var view:Variant=ui.manual_ui.visual
	if not is_instance_valid(view) or not is_instance_valid(view.team_view):return
	var snap:Dictionary=game.manual_state()
	if snap.get("units",[]).size()==10 and view.team_view.events==snap.events and _current_real_damage(view.team_view,snap):_action_seen=true

func _native_frame()->void:
	if _pending.is_empty() or not is_instance_valid(ui) or ui.current_tab!="manual" or not is_instance_valid(game) or _pending!=active_id():return
	var snap:Dictionary=game.manual_state()
	# A rendered frame can occur between authoritative manual snapshots.
	if not snap.get("events") is Array or not snap.get("units") is Array:return
	var view:Variant=ui.manual_ui.visual
	if not is_instance_valid(view) or not is_instance_valid(view.team_view):return
	var field:TeamBattleView=view.team_view
	if field.events!=snap.events or field.event_ndx!=snap.events.size():return
	var key:String="solo" if snap.get("units",[]).size()==2 else "team"
	if not _formats.has(key):return
	if key=="team" and _observed.has(key):
		if not _current_real_damage(field,snap):return
		_action_seen=true
		key="team-action"
	if _observed.has(key):return
	var img:Image=root.get_texture().get_image()
	if img==null or img.is_empty() or img.get_size()!=_size or DisplayServer.window_get_size()!=_size:return
	var dest:String=_out.path_join("beta12-manual-%dx%d-%s.png"%[_size.x,_size.y,key])
	if img.save_png(dest)!=OK:return
	_observed[key]=true
	print("B12_NATIVE_RAW ",dest," size=",img.get_size()," source=",_source," prefix=",field.event_ndx," selected=",ui.manual_ui.selected_target)

func stop()->void:
	ck(_formats.has("solo") and _formats.has("team"),"real solo and team expanded arena structure")
	ck(_action_seen,"actual positive committed label observed clear of its own HP/nameplate")
	if _native:ck(_observed.has("solo") and _observed.has("team") and _observed.has("team-action") and _observed.size()==3,"three original frames incl actual committed damage clear of target HP")
	print("BETA12_MANUAL_LAYOUT ","PASS" if failures==0 else "FAIL"," checks=",checks," failures=",failures," originals=",_observed.size()," source=",_source," size=",str(_size)," clicks=",clicks," native=",_native)
	super.stop()
