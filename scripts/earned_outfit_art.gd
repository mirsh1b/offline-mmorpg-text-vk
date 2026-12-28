extends RefCounted
## Pure presentation. These additions belong to the existing earned outfit, not
## the cosmetic inventory. Nothing here can award gear, experience or power.
## Rects are artist-placed against each *actual* source pose, not square atlas
## proportions. The clasp is upper right, behind the corresponding shoulder.
const LAYERS := {
	"hero_archer_prestige_1": ["mantle_pine", Rect2i(-200,203,650,560)],
	"hero_archer_prestige_1_attack": ["mantle_pine", Rect2i(-220,433,650,460)],
	"hero_archer_prestige_2": ["mantle_moon", Rect2i(-260,185,725,700)],
	"hero_archer_prestige_2_attack": ["mantle_moon", Rect2i(-325,409,765,570)],
	"hero_berserker_prestige_1": ["mantle_wild", Rect2i(-120,225,600,700)],
	"hero_berserker_prestige_1_attack": ["mantle_wild", Rect2i(-75,143,675,335)],
	"hero_berserker_prestige_2": ["mantle_sun", Rect2i(-205,220,710,765)],
	"hero_berserker_prestige_2_attack": ["mantle_sun", Rect2i(-240,104,840,405)]
}
const TITLES := {
	"archer":["Дорожная куртка","Доспех дозорного","Доспех следопыта","Плащ хвойной стражи","Мантия лунного двора","Крылья изумрудной чащи","Крылья северного сияния"],
	"berserker":["Наёмник","Стальная перевязь","Латный рубака","Трофейная волчья шкура","Солнечная парча","Багряные крылья","Крылья звёздного клинка"]
}
const STAGE_NAMES := ["Базовый","Усиленный","Элитный","Трофейный","Реликтовый","Легендарный","Астральный"]

static func caption(cls: String,tier: int) -> String:
	var titles: Array = TITLES.get(cls,STAGE_NAMES)
	return str(titles[clampi(tier,0,titles.size()-1)])

static func placement(name: String) -> Rect2i:
	return LAYERS[name][1] if LAYERS.has(name) else Rect2i()

static func asset_key(name: String) -> String:
	return str(LAYERS[name][0]) if LAYERS.has(name) else ""

## Unit-scale preserving body/weapon coordinates come from Art._hero_layout.
## This separately fitted back layer is drawn once per cached texture, never
## per frame. Source textures and the owner's hero/weapon pixels are immutable.
static func draw_behind(canvas: Image,tex: Texture2D,source_name: String,layout: Dictionary) -> void:
	if tex == null or layout.is_empty(): return
	var rect := placement(source_name)
	if not rect.has_area(): return
	var raw: Image = tex.get_image()
	if raw == null or raw.is_empty(): return
	var layer: Image = raw.duplicate()
	if layer.is_compressed(): layer.decompress()
	layer.convert(Image.FORMAT_RGBA8)
	var scale_factor := float(layout.scale)
	var crop: Rect2i = layout.crop
	var offset := Vector2i((Vector2(rect.position - crop.position) * scale_factor).round())
	var target := Vector2i((Vector2(rect.size)*scale_factor).round()).max(Vector2i.ONE)
	layer.resize(target.x,target.y,Image.INTERPOLATE_LANCZOS)
	canvas.blend_rect(layer,Rect2i(Vector2i.ZERO,target),Vector2i(layout.position)+offset)
