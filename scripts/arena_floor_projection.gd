extends RefCounted
## Presentation-only reframe of existing painted backgrounds. The authored
## arena floor bounds were measured against the actual source painting, not inferred
## from actor location. Keeping this crop on the same stage as actors means
## zoom/pan, hit testing, formation indices, raw events and rewards stay intact.
## Beta11 supplies a separate original authored mass courtyard; legacy duel/PvE art is preserved.
## Scope: arena composition only. Non-arena PvE paintings remain exactly
## unreframed until their separate art-specific safe regions are validated.

# Conservative arena source-texture UV floor bounds (exclude architecture,
# balcony/walls, and near rail). Only this specific painting is measured.
const ARENA_FLOOR:=Rect2(.045,.445,.910,.412)
# ImageGen original 1672×941: all tiles below the distant wall at ~.155.
# Conservative exact inspected flat source bounds; no stretch/crop tricks.
const MASS_ART:Texture2D=preload("res://assets/art/generated/arena_beta11_mass.png")
const MASS_FLOOR:=Rect2(.02,.18,.96,.80)
const ARENA_MASS_CROP:=Rect2(0.0,.310,1.0,.610) # original legacy crop retained for archival comparison

static func source_crop(scene:String,mass:bool)->Rect2:
	return Rect2(0,0,1,1)

static func source_floor(scene:String,mass:bool=false)->Rect2:
	return (MASS_FLOOR if mass else ARENA_FLOOR) if scene=="arena" else Rect2()

static func source_uv(at:Vector2,extent:Vector2,scene:String,mass:bool)->Vector2:
	var crop:Rect2=source_crop(scene,mass)
	return crop.position+(at/extent)*crop.size

static func contains(at:Vector2,extent:Vector2,scene:String,mass:bool)->bool:
	return scene=="arena" and source_floor(scene,mass).has_point(source_uv(at,extent,scene,mass))

# Reviewed central horizontal floor strips on the existing painted
# forest/crypt/mine/volcano/dragon canvases. They apply ONLY to a 1v1
# attack advance on the near row, not to any unvalidated team placement.
# The viewport y is 365/476 (source ~.767). These conservative interior
# bands exclude foreground rocks, far walls, portal stairs and lava edges.
static func duel_corridor(at:Vector2,extent:Vector2,scene:String)->bool:
	if scene=="arena":return contains(at,extent,scene,false)
	var u:Vector2=at/extent
	var corridor:Rect2=Rect2(.24,.69,.52,.11)
	if scene=="volcano":corridor=Rect2(.28,.70,.44,.10)
	if not scene in ["forest","mine","crypt","volcano","boss","tower"]:return false
	return corridor.has_point(u)

static func reframe(texture:Texture2D,scene:String,mass:bool)->Texture2D:
	if scene=="arena" and mass:return MASS_ART
	if texture==null:return null
	var crop:Rect2=source_crop(scene,mass)
	if crop==Rect2(0,0,1,1):return texture
	var atlas:=AtlasTexture.new()
	atlas.atlas=texture
	atlas.region=Rect2(crop.position*texture.get_size(),crop.size*texture.get_size())
	atlas.filter_clip=true
	return atlas
