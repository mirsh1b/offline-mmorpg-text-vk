extends "res://tests/beta9_manual_choice_c02_qa.gd"
## Run the released actual manual choice test unchanged, observing the
## native rendered decision dock and actor plates after real reservations.
var _out:String=""
var _source:String=""
var _observed:Dictionary={}
var _pending:String=""

func _initialize()->void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):_out=arg.trim_prefix("--out=")
		if arg.begins_with("--source-sha="):_source=arg.trim_prefix("--source-sha=")
	if DisplayServer.get_name()=="headless" or _out.is_empty() or _source.length()!=40:
		printerr("BETA11_MANUAL_NATIVE real renderer, output and exact source SHA required");quit(2);return
	RenderingServer.frame_post_draw.connect(_native_frame)
	super._initialize()

func verify_surface(id:String)->bool:
	var ok:bool=super.verify_surface(id)
	if ok:_pending=id
	return ok

func _native_frame()->void:
	if _pending.is_empty() or not is_instance_valid(ui) or ui.current_tab!="manual" or not is_instance_valid(game):return
	if _pending!=active_id():return
	var snap:Dictionary=game.manual_state()
	var key:String="solo" if snap.get("units",[]).size()==2 else "team"
	if _observed.has(key):return
	var view:Variant=ui.manual_ui.visual
	if not is_instance_valid(view) or not is_instance_valid(view.team_view):return
	var field:TeamBattleView=view.team_view
	if field.rows.size()!=snap.get("units",[]).size():return
	var valid:bool=true
	for row in snap.get("units",[]):
		var id:int=int(row.index)
		var f:Dictionary=field.small_nameplate_fields(id)
		valid=valid and f.get("nick")==str(row.get("nick","—")) and f.get("detail")=="ур.%s · ГС %s"%[str(row.get("level","—")),str(row.get("gear_score","—"))] and f.get("hp")=="%s/%s"%[str(row.get("hp","—")),str(row.get("max_hp","—"))]
	if not valid:return
	var image:Image=root.get_texture().get_image()
	if image==null or image.is_empty() or image.get_size()!=Vector2i(1920,1080):return
	if image.save_png(_out.path_join("beta11-manual-"+key+".png"))!=OK:return
	_observed[key]=true
	print("BETA11_MANUAL_NATIVE format=",key," canonical_rows=",field.rows.size()," actual_selected=",ui.manual_ui.selected_target," source=",_source)

func stop()->void:
	ck(_observed.has("solo") and _observed.has("team"),"raw solo and team manual decision frames of real legal Game choices")
	super.stop()
