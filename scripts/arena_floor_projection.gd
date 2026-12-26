extends RefCounted
## Presentation-only reframe of existing painted backgrounds. The authored
## arena floor bounds were measured against the actual source painting, not inferred
## from actor location. Keeping this crop on the same stage as actors means
## zoom/pan, hit testing, formation indices, raw events and rewards stay intact.
## No new raster art, texture generator, synthetic world or borrowed assets.
## Scope: arena composition only. Non-arena PvE paintings remain exactly
## unreframed until their separate art-specific safe regions are validated.

# Conservative arena source-texture UV floor bounds (exclude architecture,
# balcony/walls, and near rail). Only this specific painting is measured.
const ARENA_FLOOR:=Rect2(.045,.445,.910,.412)
const ARENA_MASS_CROP:=Rect2(0.0,.310,1.0,.610)

static func source_crop(scene:String,mass:bool)->Rect2:
	return ARENA_MASS_CROP if scene=="arena" and mass else Rect2(0,0,1,1)

static func source_floor(scene:String)->Rect2:
	return ARENA_FLOOR if scene=="arena" else Rect2()

static func source_uv(at:Vector2,extent:Vector2,scene:String,mass:bool)->Vector2:
	var crop:Rect2=source_crop(scene,mass)
	return crop.position+(at/extent)*crop.size

static func contains(at:Vector2,extent:Vector2,scene:String,mass:bool)->bool:
	return scene=="arena" and source_floor(scene).has_point(source_uv(at,extent,scene,mass))

static func reframe(texture:Texture2D,scene:String,mass:bool)->Texture2D:
	if texture==null:return null
	var crop:Rect2=source_crop(scene,mass)
	if crop==Rect2(0,0,1,1):return texture
	var atlas:=AtlasTexture.new()
	atlas.atlas=texture
	atlas.region=Rect2(crop.position*texture.get_size(),crop.size*texture.get_size())
	atlas.filter_clip=true
	return atlas
