extends RefCounted
## Pure presentation. Rear shoulder contact measured in each *original source*
## raster. Attack anchors follow the shoulder (not the stance's ground center).
## The new ImageGen wings share a measured opaque clasp at exact canvas center.
const SOURCE_POINTS:Dictionary={
	"hero_warrior":Vector2(.37,.218),"hero_warrior_mid":Vector2(.405,.252),"hero_warrior_novice":Vector2(.428,.243),
	"hero_warrior_prestige_1":Vector2(.42,.188),"hero_warrior_prestige_2":Vector2(.43,.177),
	"hero_assassin":Vector2(.482,.243),"hero_assassin_mid":Vector2(.525,.322),"hero_assassin_novice":Vector2(.483,.235),
	"hero_assassin_prestige_1":Vector2(.47,.208),"hero_assassin_prestige_2":Vector2(.47,.208),
	"hero_mage":Vector2(.475,.221),"hero_mage_mid":Vector2(.472,.276),"hero_mage_novice":Vector2(.438,.239),
	"hero_mage_prestige_1":Vector2(.49,.187),"hero_mage_prestige_2":Vector2(.487,.202),
	"hero_archer":Vector2(.429,.204),"hero_archer_mid":Vector2(.431,.205),"hero_archer_novice":Vector2(.418,.205),
	"hero_archer_attack":Vector2(.371,.329),"hero_archer_mid_attack":Vector2(.371,.329),"hero_archer_novice_attack":Vector2(.371,.329),
	"hero_archer_prestige_1":Vector2(.422,.197),"hero_archer_prestige_1_attack":Vector2(.367,.306),
	"hero_archer_prestige_2":Vector2(.411,.202),"hero_archer_prestige_2_attack":Vector2(.369,.328),
	"hero_berserker":Vector2(.456,.222),"hero_berserker_mid":Vector2(.459,.231),"hero_berserker_novice":Vector2(.454,.231),
	"hero_berserker_attack":Vector2(.375,.235),"hero_berserker_mid_attack":Vector2(.372,.238),"hero_berserker_novice_attack":Vector2(.37,.241),
	"hero_berserker_prestige_1":Vector2(.457,.209),"hero_berserker_prestige_1_attack":Vector2(.372,.235),
	"hero_berserker_prestige_2":Vector2(.454,.217),"hero_berserker_prestige_2_attack":Vector2(.375,.232)
}
const STYLES:Array[String]=["frost","storm","sunfire","void","crimson","celestial","sovereign","astral"]
const SPAN:float=1.27
const AURA_CONTACT:float=444.0/512.0

static func source_point(name:String,source_size:Vector2)->Vector2:
	if not SOURCE_POINTS.has(name):return Vector2(-1,-1)
	return SOURCE_POINTS[name]*source_size

static func canvas_point(name:String,source_size:Vector2,layout:Dictionary)->Vector2:
	var raw:Vector2=source_point(name,source_size)
	if raw.x<0 or layout.is_empty():return Vector2(-1,-1)
	return Vector2(layout.position)+(raw-Vector2(layout.crop.position))*float(layout.scale)

static func layer_span(size:int)->int:
	return maxi(1,roundi(float(size)*SPAN))

## Fit a transparent square to a nominal centered world anchor. A padded
## texture never changes body or blade scale, nor shifts the foot baseline.
static func required_half_extent(name:String,source_size:Vector2,size:int,scale_factor:float,body_x:float,nominal_y:float,crop:Rect2i)->Vector2:
	var raw:Vector2=source_point(name,source_size)
	if raw.x<0:return Vector2.ZERO
	var root_x:float=(raw.x-body_x)*scale_factor
	var root_y:float=nominal_y+(raw.y-crop.position.y)*scale_factor
	# Exact conservative support across the eight 627px source cells
	# centered at 448: maximum x offset 314/896; maximum y 389/896.
	var half_x:float=layer_span(size)*.36
	var half_y:float=layer_span(size)*.44
	return Vector2(absf(root_x)+half_x+2.0,maxf(half_y-root_y,root_y+half_y-size)+2.0)
