extends RefCounted
## Original RGBA strike-pigment sheet. Only validated committed contact
## consumers may draw it, and only HP damage / verified shield absorption.
const ATLAS:Texture2D=preload("res://assets/art/generated/battle_impact_beta11_sheet.png")
const CENTERS:Array[Vector2]=[Vector2(356,331),Vector2(930-627,337),Vector2(335,957-627),Vector2(941-627,950-627)]
static var _textures:Array[AtlasTexture]=[]

static func cell(cue:Dictionary)->int:
	if cue.get("kind")!="attack" or not bool(cue.get("contact",false)) or int(cue.get("damage",0))+int(cue.get("absorbed",0))<=0:return -1
	if int(cue.get("damage",0))<=0 and int(cue.get("absorbed",0))>0:return 1
	var style:String=str(cue.get("style",""))
	if style in ["arcane_orb","arcane_bolt","shield_bash"]:return 1
	if style in ["cleave","great_swing","blood_rush","fire_wave"]:return 2
	if style in ["quick_blade","hidden_blade","shadow_cut"]:return 3
	return 0

static func texture(index:int)->AtlasTexture:
	if index<0 or index>=4:return null
	if _textures.is_empty():
		var size:Vector2=ATLAS.get_size()*.5
		for k in range(4):
			var tile:=AtlasTexture.new();tile.atlas=ATLAS;tile.region=Rect2(Vector2(k%2,k/2)*size,size);tile.filter_clip=true
			_textures.append(tile)
	return _textures[index]

# Original atlas, with different local envelopes per actual class action.
# The centre is held at the verified contact pixel, never moved to an
# assumed collision; mass impact geometry retains its prior exact envelope.
static func footprint(cue:Dictionary,t:float,mass:bool)->Vector2:
	if mass:return Vector2.ONE
	if int(cue.get("damage",0))<=0:return Vector2(.92,1.10)
	match str(cue.get("style","")):
		"steel_slice","guard_cut":return Vector2(1.19,.86)
		"shield_bash":return Vector2(.97,1.19)
		"quick_blade","hidden_blade","shadow_cut":return Vector2(1.14,.79)
		"arcane_orb","arcane_bolt":return Vector2.ONE*(1.02+.14*t)
		"fire_wave":return Vector2(1.28,.97)
		"great_swing","cleave","blood_rush":return Vector2(1.32,1.10)
		"arrow","aim_arrow","volley_arrow":return Vector2(.90,.70)
		_:return Vector2.ONE

static func paint(layer:CanvasItem,cue:Dictionary,at:Vector2,direction:Vector2,t:float,scale_factor:float,mass:bool)->bool:
	var index:int=cell(cue)
	if index<0 or t<0.0 or t>.82:return false
	var tile:AtlasTexture=texture(index)
	var diameter:float=(79.0 if mass else 91.0)*scale_factor*(1.0+.23*t)*(1.12 if cue.get("crit",false) else 1.0)
	var alpha:float=pow(1.0-clampf(t/.82,0.0,1.0),1.45)*(.84 if mass else .91)
	if alpha<=.02:return false
	var flip:float=-1.0 if direction.x<0 else 1.0
	var v:Vector2=Vector2(diameter,diameter)*footprint(cue,t,mass)
	var center:Vector2=CENTERS[index]/tile.get_size()
	# Reflection preserves the opaque contact core exactly. Rotation gives
	# real directional energy while preventing a large bloom on neighbours.
	layer.draw_set_transform(at,clampf(atan2(direction.y,absf(direction.x)),-.6,.6),Vector2(flip,1))
	layer.draw_texture_rect(tile,Rect2(-center*v,v),false,Color(1,1,1,alpha))
	layer.draw_set_transform(Vector2.ZERO)
	return true
