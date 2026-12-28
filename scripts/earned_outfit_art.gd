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
	"hero_berserker_prestige_2_attack": ["mantle_sun", Rect2i(-240,104,840,405)],
	"hero_warrior_prestige_1": ["b6_mantle_warrior_trophy", Rect2i(-97,140,455,650)],
	"hero_warrior_prestige_2": ["b6_mantle_warrior_relic", Rect2i(-108,130,505,720)],
	"hero_assassin_prestige_1": ["b6_mantle_assassin_trophy", Rect2i(-100,144,478,650)],
	"hero_assassin_prestige_2": ["b6_mantle_assassin_relic", Rect2i(-110,134,510,708)],
	"hero_mage_prestige_1": ["b6_mantle_mage_trophy", Rect2i(-80,145,470,680)],
	"hero_mage_prestige_2": ["b6_mantle_mage_relic", Rect2i(-100,134,520,735)]
}
## Tier 4 has an originally drawn compact shoulder-wing pair. Tier 5/6
## already have approved full wings in the immutable character raster;
## never composite a second pair there. A real selected wardrobe wing
## takes precedence over these new tier 4 gear wings.
const WINGS := {
	"hero_warrior_prestige_2": ["b6_wing_knight", Rect2i(-80,15,930,440)],
	"hero_assassin_prestige_2": ["b6_wing_shadow", Rect2i(-101,-35,950,528)],
	"hero_mage_prestige_2": ["b6_wing_arcanum", Rect2i(-75,-35,970,560)],
	"hero_archer_prestige_2": ["b6_wing_archer", Rect2i(-30,-45,1130,770)],
	"hero_archer_prestige_2_attack": ["b6_wing_archer", Rect2i(-72,180,1050,700)],
	"hero_berserker_prestige_2": ["b7_berserker_wing_steel", Rect2i(-345,-184,1335,672)],
	"hero_berserker_prestige_2_attack": ["b7_berserker_wing_steel", Rect2i(-210,-235,1135,500)]
}
const WING_TITLES := {
	"b6_wing_knight":"Крылья стального ордена",
	"b6_wing_shadow":"Крылья сумрачного клинка",
	"b6_wing_arcanum":"Крылья арканум-кристалла",
	"b6_wing_archer":"Крылья лесного рассвета",
	"b6_wing_astral":"Крылья небесной стали",
	"b6_wing_crimson":"Багряные крылья клинка +10",
	"b7_berserker_wing_steel":"Крылья небесной стали",
	"b7_berserker_wing_crimson":"Багряные крылья клинка"
}
const TITLES := {
	"warrior":["Дорожные доспехи","Стальной щит","Доспех стражи","Плащ коронной стражи","Мантия северного ордена","Доспех красного дракона","Крылья звёздного стража"],
	"assassin":["Дорожная перевязь","Теневая кожа","Доспех ночного клинка","Мантия сумрачной стали","Лунная шелковая мантия","Крылья ночного клинка","Крылья астральной тени"],
	"mage":["Дорожная роба","Роба ученика","Роба высшего арканума","Мантия небесных карт","Мантия золотого арканума","Крылья ночного кристалла","Крылья небесного кристалла"],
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

static func wing_placement(name: String) -> Rect2i:
	return WINGS[name][1] if WINGS.has(name) else Rect2i()

static func wing_key(name: String,upgrade:int=0) -> String:
	if not WINGS.has(name):return ""
	# The broad feather pair is remounted against both immutable poses.
	# Only the genuine +9/+10 blade earns the crimson material; its
	# weapon glow stays independent and from the exact authored mask.
	if name.begins_with("hero_berserker") and upgrade>=9:return "b7_berserker_wing_crimson"
	return str(WINGS[name][0])

static func wing_title(key:String)->String:
	return str(WING_TITLES.get(key,""))

## Unit-scale preserving body/weapon coordinates come from Art._hero_layout.
## This separately fitted back layer is drawn once per cached texture, never
## per frame. Source textures and the owner's hero/weapon pixels are immutable.
static func draw_behind(canvas: Image,tex: Texture2D,source_name: String,layout: Dictionary) -> void:
	draw_layer(canvas,tex,placement(source_name),layout)

static func draw_layer(canvas: Image,tex: Texture2D,rect:Rect2i,layout: Dictionary) -> void:
	if tex == null or layout.is_empty(): return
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
