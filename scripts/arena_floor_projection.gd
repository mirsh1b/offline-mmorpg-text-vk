extends RefCounted
## Presentation-only reframe of existing painted backgrounds. The authored
## floor bounds were measured against the actual source painting, not inferred
## from actor location. Keeping this crop on the same stage as actors means
## zoom/pan, hit testing, formation indices, raw events and rewards stay intact.
## No new raster art, texture generator, synthetic world or borrowed assets.

# Conservative source-texture UV floor bounds (exclude architecture, far
# balcony/walls, and near rail/rocks). All playable foot anchors lie within
# these flat ground bands, including the extreme mirrored slots.
const ARENA_FLOOR:=Rect2(.045,.445,.910,.412)
const ENVIRONMENT_FLOOR:=Rect2(.045,.610,.910,.221)
const ARENA_MASS_CROP:=Rect2(0.0,.310,1.0,.610)
const ENVIRONMENT_MASS_CROP:=Rect2(0.0,.550,1.0,.295)
const ENVIRONMENT_SMALL_CROP:=Rect2(0.0,.360,1.0,.520)

static func source_crop(scene:String,mass:bool)->Rect2:
	if scene=="arena":return ARENA_MASS_CROP if mass else Rect2(0,0,1,1)
	return ENVIRONMENT_MASS_CROP if mass else ENVIRONMENT_SMALL_CROP

static func source_floor(scene:String)->Rect2:
	return ARENA_FLOOR if scene=="arena" else ENVIRONMENT_FLOOR

static func source_uv(at:Vector2,extent:Vector2,scene:String,mass:bool)->Vector2:
	var crop:Rect2=source_crop(scene,mass)
	return crop.position+(at/extent)*crop.size

static func contains(at:Vector2,extent:Vector2,scene:String,mass:bool)->bool:
	return source_floor(scene).has_point(source_uv(at,extent,scene,mass))

static func reframe(texture:Texture2D,scene:String,mass:bool)->Texture2D:
	if texture==null:return null
	var crop:Rect2=source_crop(scene,mass)
	if crop==Rect2(0,0,1,1):return texture
	var atlas:=AtlasTexture.new()
	atlas.atlas=texture
	atlas.region=Rect2(crop.position*texture.get_size(),crop.size*texture.get_size())
	atlas.filter_clip=true
	return atlas
