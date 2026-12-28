extends "res://tests/solo_visual_replay_acceptance.gd"
## Preserve the complete released native 1v1/2v2/5v5/30v30 replay fixture,
## including its raw prefix, motions, grounded soles, exact data and photos.
## Add only independent checks for the new original PNG and actual committed
## raster contacts. No synthetic viewport, simulation step or generated event.
const ContactArt=preload("res://scripts/battle_impact_art.gd")
const MASS_PATH:String="res://assets/art/generated/arena_beta11_mass.png"
const OLD_ARENA_PATH:String="res://assets/art/generated/background_arena_painted.png"
var _captured_contacts:Dictionary={}

func _initialize()->void:
	super._initialize()
	RenderingServer.frame_post_draw.connect(_observe_contact)

func _inspect_field(arena:TeamBattleView)->void:
	super._inspect_field(arena)
	var texture:Texture2D=arena.stage.background
	_check(texture!=null and texture.resource_path==MASS_PATH and not texture is AtlasTexture and texture.get_size()==Vector2(1672,941),"actual mass field uses the new original RGBA-free courtyard with no crop")
	# Independent source bounds read from the generated painting, not from
	# ArenaFloor constants: all tiles, architecture above approx y=.155.
	var safe:=Rect2(.02,.18,.96,.80)
	var correct:bool=true
	for body in arena.bodies.values():
		var sprite:Sprite2D=body.get_node("BaseSprite")
		var foot:Vector2=arena.stage.get_global_transform_with_canvas().affine_inverse()*(sprite.get_global_transform_with_canvas()*Vector2(sprite.get_meta("foot_offset",Vector2.ZERO)))
		correct=correct and safe.has_point(foot/arena.arena_dimensions()) and foot.distance_to(body.position)<=.10 and Grounded.planted_error(sprite)<=.05
	_check(correct and arena.rows.size()==60,"all 60 actual fitted soles touch separately measured new original courtyard")
	var original:Texture2D=Art.background("arena")
	_check(original!=null and original.resource_path==OLD_ARENA_PATH and ArenaFloor.reframe(original,"arena",false)==original,"approved original duel painting retained unmodified")
	print("BETA11_MASS_ART source=",source_sha," texture=",texture.resource_path," safe_soles=",correct," count=",arena.rows.size())

func _observe_contact()->void:
	if source_sha.length()!=40 or not is_instance_valid(current_scene) or full_path.is_empty():return
	var view:Variant=current_scene.get("active_battle")
	if not is_instance_valid(view):return
	var field:TeamBattleView=view.team_view as TeamBattleView
	if not is_instance_valid(field) or field.complete or not is_instance_valid(field._team_visual_layer):return
	var key:String="mass" if field.mass_mode else "duel"
	if key=="duel" and not field._is_duel():return
	if _captured_contacts.has(key):return
	for clip in field._team_visual_layer.clips:
		if clip.get("phase")!="impact" or not clip.has("original_impact_painted"):continue
		var ix:int=int(clip.get("index",-1))
		if ix<0 or ix>=field._preview_meter.consumed or ix>=field.events.size() or float(clip.age)/maxf(.001,float(clip.span))>.65:continue
		var event:Dictionary=field.events[ix];var cue:Dictionary=clip.cue
		if event.get("kind")!="attack" or int(event.get("damage",0))+int(event.get("absorbed",0))<=0:continue
		if event.get("actor")!=cue.get("actor") or event.get("target")!=cue.get("target") or event.get("skill")!=cue.get("skill") or event.get("damage")!=cue.get("damage") or event.get("absorbed")!=cue.get("absorbed"):continue
		if ContactArt.cell(cue)!=clip.original_impact_painted:continue
		var capture:String=full_path.get_base_dir().path_join("beta11-"+key+"-impact.png")
		if super._snapshot(capture):
			_captured_contacts[key]=true
			print("BETA11_ACTUAL_IMPACT format=",key," event=",ix," prefix=",field._preview_meter.consumed," skill=",event.skill," damage=",event.damage," absorbed=",event.absorbed," cell=",clip.original_impact_painted," source=",source_sha)
		break

func _snapshot(path:String)->bool:
	if path==duel_path and is_instance_valid(current_scene):
		var view:Variant=current_scene.get("active_battle")
		if is_instance_valid(view) and is_instance_valid(view.team_view):
			var field:TeamBattleView=view.team_view
			var exact:bool=not field.rows.is_empty()
			for id in field.rows:
				var row:Dictionary=field.rows[id];var f:Dictionary=field.small_nameplate_fields(id)
				exact=exact and f.nick==str(row.get("nick","—")) and f.detail=="ур.%s · ГС %s"%[str(row.get("level","—")),str(row.get("gear_score","—"))] and f.hp=="%s/%s"%[str(row.get("hp","—")),str(row.get("max_hp","—"))]
			_check(exact,"real moving duel name/level/GS/HP values are exact")
	return super._snapshot(path)
