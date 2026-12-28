class_name RubezhArt
extends RefCounted
## Original illustrated fantasy art, cached runtime textures and generated/original offline bitmap assets.
static var _cache: Dictionary = {}
static var _missing_assets:Dictionary={}
static var _warned_missing_heroes:Dictionary={}
const HERO_CLASSES:Array[String]=["warrior","assassin","mage","berserker","archer"]
const HERO_TIER_SUFFIXES:Array[String]=["_novice","_mid","","_prestige_1","_prestige_2","_prestige_3","_prestige_4"]
const HERO_BODY_HEIGHT_RATIO:float=.88
const EarnedOutfit=preload("res://scripts/earned_outfit_art.gd")
const EnchantStyle=preload("res://scripts/weapon_upgrade_visual.gd")
const BodyAnchors=preload("res://scripts/art_body_anchors.gd")
const WornSlotProof=preload("res://scripts/worn_slot_appearance.gd")
const WornSlotCompositor=preload("res://scripts/worn_slot_compositor.gd")
const WardrobeWing=preload("res://scripts/wardrobe_wing_layout.gd")
static var _dynamic_cache_order:Array[String]=[]
const DYNAMIC_CACHE_LIMIT:int=384
static var _theme: Theme
static var _battle_font:Font
const ASSET_DIR:String="res://assets/art/generated/"
const RARITIES = ["common", "uncommon", "rare", "epic", "legendary", "mythic"]
const RARITY_HEX = ["9e9a92", "6ebd67", "62addc", "be79df", "f7c75d", "f56667"]
const EDGE = Color("#17111c")
const GOLD = Color("#bd9953")
const GOLD_LIGHT = Color("#f0d7a0")
const TEXT = Color("#dfd5ba")
const MUTED = Color("#a49b88")

static func rarity_index(rarity: Variant) -> int:
	if rarity is int or rarity is float:
		return clampi(int(rarity), 0, 5)
	var key: String = str(rarity).to_lower()
	var idx: int = RARITIES.find(key)
	if idx >= 0:
		return idx
	var russian: Array = ["обыч", "необыч", "редк", "эпич", "легенд", "мифич"]
	for n in range(5, -1, -1):
		if key.contains(str(russian[n])):
			return n
	return 0

static func rarity_color(rarity: Variant) -> Color:
	return Color(RARITY_HEX[rarity_index(rarity)])

static func box(fill: Color, outline: Color, width: int = 2, pad: int = 12) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = fill
	b.border_color = outline
	b.set_border_width_all(width)
	b.set_corner_radius_all(6)
	b.shadow_color = Color(0.01, 0.008, 0.012, 0.7)
	b.shadow_size = 5
	b.shadow_offset = Vector2(0, 2)
	b.content_margin_left = pad
	b.content_margin_top = pad
	b.content_margin_right = pad
	b.content_margin_bottom = pad
	b.anti_aliasing = true
	return b

static func battle_font()->Font:
	if _battle_font!=null:return _battle_font
	if ResourceLoader.exists("res://assets/fonts/NotoSans-Bold.ttf"):
		var embedded=load("res://assets/fonts/NotoSans-Bold.ttf")
		if embedded is Font:
			_battle_font=embedded
			return _battle_font
	# Dedicated MSDF face for camera-scaled battle labels. Native UI retains its own regular font.
	var f:=SystemFont.new()
	f.font_names=PackedStringArray(["Noto Sans","DejaVu Sans","Arial"])
	f.multichannel_signed_distance_field=true
	f.msdf_size=64
	f.msdf_pixel_range=14
	f.font_weight=600
	_battle_font=f
	return _battle_font

static func theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Noto Sans", "DejaVu Sans", "Arial"])
	t.default_font = load("res://assets/fonts/NotoSans-Regular.ttf") if ResourceLoader.exists("res://assets/fonts/NotoSans-Regular.ttf") else f
	t.default_font_size = 18
	var panel := box(Color("#17151e"),Color("#6b5340"),1,14)
	var button := metallic_box(Color("#183644"),Color("#67a7b3"),10)
	var hover := metallic_box(Color("#28515b"),Color("#dbbd80"),10)
	var pressed := metallic_box(Color("#142c39"),Color("#e2c182"),10)
	var disabled := metallic_box(Color("#26303a"),Color("#596a72"),10)
	var edit := metallic_box(Color("#102631"),Color("#476b78"),9)
	for node_type in ["Panel","PanelContainer","PopupPanel","AcceptDialog","Window"]:
		t.set_stylebox("panel",node_type,panel)
	for node_type in ["Button","OptionButton","CheckButton","CheckBox","MenuButton"]:
		t.set_stylebox("normal",node_type,button)
		t.set_stylebox("hover",node_type,hover)
		t.set_stylebox("pressed",node_type,pressed)
		t.set_stylebox("disabled",node_type,disabled)
		t.set_stylebox("focus",node_type,box(Color(0,0,0,0),Color("#eccf8a"),1,0))
		t.set_color("font_color",node_type,TEXT)
		t.set_color("font_hover_color",node_type,GOLD_LIGHT)
		t.set_color("font_pressed_color",node_type,GOLD_LIGHT)
		t.set_color("font_disabled_color",node_type,Color("#746f68"))
		t.set_constant("outline_size",node_type,2)
		t.set_color("font_outline_color",node_type,Color("#111018"))
	t.set_stylebox("normal","LineEdit",edit)
	t.set_stylebox("focus","LineEdit",hover)
	t.set_stylebox("read_only","LineEdit",disabled)
	t.set_color("font_color","LineEdit",TEXT)
	t.set_color("font_placeholder_color","LineEdit",MUTED)
	t.set_color("caret_color","LineEdit",GOLD_LIGHT)
	t.set_color("font_color","Label",TEXT)
	t.set_color("font_outline_color","Label",Color("#111017"))
	t.set_constant("outline_size","Label",1)
	t.set_color("default_color","RichTextLabel",TEXT)
	t.set_color("font_outline_color","RichTextLabel",Color("#14111c"))
	t.set_stylebox("normal","RichTextLabel",StyleBoxEmpty.new())
	t.set_stylebox("normal","TextEdit",edit)
	t.set_stylebox("panel","TooltipPanel",box(Color("#211b25"),GOLD,1,7))
	t.set_color("font_color","TooltipLabel",TEXT)
	t.set_stylebox("background","ProgressBar",box(Color("#100f18"),Color("#6f5336"),1,0))
	t.set_stylebox("fill","ProgressBar",box(Color("#7b6333"),Color("#d4af64"),1,0))
	t.set_color("font_color","ProgressBar",GOLD_LIGHT)
	for scroll_type in ["HScrollBar","VScrollBar"]:
		t.set_stylebox("scroll",scroll_type,box(Color("#120f18"),Color("#332a2b"),1,1))
		t.set_stylebox("grabber",scroll_type,box(Color("#755638"),GOLD,1,2))
		t.set_stylebox("grabber_highlight",scroll_type,hover)
		t.set_stylebox("grabber_pressed",scroll_type,pressed)
	t.set_stylebox("panel","PopupMenu",panel)
	t.set_stylebox("hover","PopupMenu",hover)
	t.set_color("font_color","PopupMenu",TEXT)
	t.set_color("font_hover_color","PopupMenu",GOLD_LIGHT)
	t.set_stylebox("panel","ItemList",edit)
	t.set_stylebox("selected","ItemList",pressed)
	t.set_stylebox("selected_focus","ItemList",hover)
	t.set_color("font_color","ItemList",TEXT)
	t.set_stylebox("panel","TabContainer",panel)
	t.set_stylebox("tab_selected","TabContainer",hover)
	t.set_stylebox("tab_unselected","TabContainer",button)
	t.set_color("font_selected_color","TabContainer",GOLD_LIGHT)
	t.set_color("font_unselected_color","TabContainer",TEXT)
	t.set_constant("separation","HBoxContainer",8)
	t.set_constant("separation","VBoxContainer",8)
	t.set_constant("h_separation","GridContainer",8)
	t.set_constant("v_separation","GridContainer",8)
	_theme = t
	return t

static func _img(w: int,h: int) -> Image:
	var i := Image.create_empty(w,h,false,Image.FORMAT_RGBA8)
	i.fill(Color(0,0,0,0))
	return i

static func _rgb(s: String) -> Color:
	return Color(s)

static func _rect(i: Image,x: int,y: int,w: int,h: int,c: Color) -> void:
	var r := Rect2i(x,y,w,h).intersection(Rect2i(0,0,i.get_width(),i.get_height()))
	if r.has_area():
		i.fill_rect(r,c)

static func _px(i: Image,x: int,y: int,c: Color) -> void:
	if x>=0 and y>=0 and x<i.get_width() and y<i.get_height():
		i.set_pixel(x,y,c)

static func _line(i: Image, x1: int, y1: int, x2: int, y2: int,c: Color,width: int=1) -> void:
	var dx: int = absi(x2-x1)
	var dy: int = -absi(y2-y1)
	var sx: int = 1 if x1<x2 else -1
	var sy: int = 1 if y1<y2 else -1
	var e: int = dx+dy
	var x: int = x1
	var y: int = y1
	while true:
		if width>1:
			_rect(i,x-width/2,y-width/2,width,width,c)
		else:
			_px(i,x,y,c)
		if x==x2 and y==y2:
			break
		var e2: int = 2*e
		if e2>=dy:
			e+=dy
			x+=sx
		if e2<=dx:
			e+=dx
			y+=sy

static func _poly(i: Image,pts: Array,c: Color, outline: Color=Color(0,0,0,0)) -> void:
	var ymin: int = 100000
	var ymax: int = -100000
	for q in pts:
		ymin = mini(ymin,int(q[1]))
		ymax = maxi(ymax,int(q[1]))
	for y in range(maxi(0,ymin),mini(i.get_height()-1,ymax)+1):
		var xs: Array[float] = []
		for n in pts.size():
			var a: Array = pts[n]
			var b: Array = pts[(n+1)%pts.size()]
			if (a[1]<=y and b[1]>y) or (b[1]<=y and a[1]>y):
				xs.append(float(a[0])+float(y-a[1])*float(b[0]-a[0])/float(b[1]-a[1]))
		xs.sort()
		for p in range(0,xs.size()-1,2):
			var l: int = ceili(xs[p])
			var r: int = floori(xs[p+1])
			_rect(i,l,y,r-l+1,1,c)
	if outline.a>0:
		for n in pts.size():
			var a: Array = pts[n]
			var b: Array = pts[(n+1)%pts.size()]
			_line(i,a[0],a[1],b[0],b[1],outline)

static func _ellipse(i: Image,cx: int,cy: int,rx: int,ry: int,c: Color) -> void:
	for y in range(-ry,ry+1):
		var sx: int = roundi(rx*sqrt(maxf(0,1.0-float(y*y)/float(ry*ry))))
		_rect(i,cx-sx,cy+y,2*sx+1,1,c)

static func _texture(i: Image, target: Vector2i=Vector2i.ZERO) -> Texture2D:
	if target!=Vector2i.ZERO and target!=i.get_size():
		i.resize(target.x,target.y,Image.INTERPOLATE_NEAREST)
	return ImageTexture.create_from_image(i)

static func _rng(key: String) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash(key)
	return r

static func _class_key(raw: Variant) -> String:
	if raw is Dictionary:
		var variant: String = str(raw.get("art_variant",""))
		return _class_key(variant if not variant.is_empty() else raw.get("class_id","warrior"))
	var key: String = str(raw).to_lower()
	if key in ["0","воин"]:
		return "warrior"
	if key in ["1","убийца"]:
		return "assassin"
	if key in ["2","маг"]:
		return "mage"
	if key in ["3","берсерк"]:
		return "berserker"
	if key in ["4","лучник"]:
		return "archer"
	return key

static func _draw_hero(i: Image, key: String, skin: int) -> void:
	# Hand-built silhouettes in a 72x72 atlas: shadowed outlines, material highlights, readable class props.
	var cloth: Color = Color(["#683837","#3a5368","#46544d","#64476f"][posmod(skin,4)])
	var lighter: Color = cloth.lightened(.25)
	var steel: Color = Color("#8f9699")
	var glint: Color = Color("#d7d4be")
	var bronze: Color = Color("#b38a4a")
	var shade: Color = Color("#3d424f")
	var flesh: Color = Color(["#c09773","#a67354","#d6ae88","#9a6456"][posmod(skin,4)])
	# rear drape and boots
	if key=="mage":
		_poly(i,[[29,25],[44,23],[50,41],[54,65],[48,67],[20,66],[24,44]],cloth.darkened(.24),EDGE)
		_poly(i,[[32,31],[38,31],[42,64],[26,64]],lighter)
		_rect(i,26,63,22,3,bronze)
	else:
		_poly(i,[[27,27],[45,27],[51,54],[45,65],[24,66],[21,52]],cloth.darkened(.25),EDGE)
		_poly(i,[[29,45],[36,45],[34,61],[31,65],[22,65],[22,60]],shade,EDGE)
		_poly(i,[[38,45],[44,44],[48,62],[54,62],[54,66],[40,66]],shade,EDGE)
		_line(i,24,57,32,55,steel,2)
		_line(i,41,57,48,57,steel,2)
	# body
	if key=="warrior":
		_poly(i,[[26,25],[33,21],[42,23],[48,29],[46,44],[40,50],[28,47],[23,33]],steel,EDGE)
		_poly(i,[[30,28],[39,27],[42,31],[38,39],[32,39]],glint,shade)
		_poly(i,[[28,41],[43,39],[42,45],[35,49],[29,46]],shade,EDGE)
		_rect(i,28,44,15,3,bronze)
		_rect(i,32,44,4,3,GOLD_LIGHT)
		_poly(i,[[21,27],[26,22],[31,25],[29,33],[21,34]],bronze,EDGE)
		_poly(i,[[42,23],[48,24],[53,29],[50,35],[43,33]],bronze,EDGE)
		_poly(i,[[25,34],[29,36],[26,46],[20,47]],shade,EDGE)
		_poly(i,[[48,34],[52,36],[56,44],[51,48],[47,43]],steel,EDGE)
	elif key=="assassin":
		_poly(i,[[27,22],[43,22],[47,31],[44,43],[40,49],[29,47],[23,33]],Color("#34323e"),EDGE)
		_poly(i,[[27,24],[34,23],[42,36],[39,39],[28,32]],cloth,EDGE)
		_line(i,27,42,44,35,bronze,2)
		_rect(i,28,45,17,3,Color("#6b4932"))
		_rect(i,35,45,4,3,bronze)
		_poly(i,[[22,27],[28,25],[29,37],[24,43],[19,41]],shade,EDGE)
		_poly(i,[[44,26],[50,30],[54,39],[51,45],[45,40]],cloth.darkened(.12),EDGE)
		_line(i,21,36,26,37,bronze,2)
		_line(i,48,35,51,39,bronze,2)
	else:
		_poly(i,[[27,23],[42,22],[48,30],[45,43],[43,56],[26,56],[25,44],[20,32]],cloth,EDGE)
		_poly(i,[[30,27],[40,27],[38,46],[32,46]],lighter,EDGE)
		_line(i,29,25,32,51,bronze,2)
		_line(i,42,25,39,51,bronze,2)
		_rect(i,28,42,14,3,Color("#4d3832"))
		_rect(i,34,41,4,5,GOLD_LIGHT)
		_poly(i,[[23,26],[28,31],[24,42],[17,46],[16,38]],cloth.darkened(.18),EDGE)
		_poly(i,[[44,26],[50,31],[54,40],[50,45],[45,39]],lighter,EDGE)
	# head and rank-specific helmet/hood
	_rect(i,32,20,7,5,flesh)
	if key=="warrior":
		_poly(i,[[27,11],[32,6],[41,7],[45,13],[44,22],[39,25],[30,22]],shade,EDGE)
		_poly(i,[[28,12],[32,8],[39,9],[42,13],[40,18],[29,18]],steel,EDGE)
		_line(i,31,9,38,10,glint,2)
		_rect(i,32,18,8,2,Color("#17121c"))
		_px(i,33,18,Color("#f0d7a0"))
		_px(i,38,18,Color("#f0d7a0"))
		_rect(i,35,18,2,7,bronze)
		_poly(i,[[32,7],[34,3],[38,4],[41,8]],cloth,EDGE)
	elif key=="assassin":
		_poly(i,[[25,15],[31,6],[40,7],[47,16],[42,25],[28,24]],cloth.darkened(.2),EDGE)
		_poly(i,[[29,15],[33,10],[40,11],[43,15],[40,19],[32,19]],Color("#181722"))
		_rect(i,32,15,8,2,flesh)
		_px(i,33,15,Color("#a3d8ba"))
		_px(i,39,15,Color("#a3d8ba"))
		_line(i,28,19,40,22,lighter,2)
		_line(i,31,7,28,14,lighter,2)
	else:
		_poly(i,[[26,13],[31,8],[41,9],[45,15],[42,24],[29,25]],cloth.darkened(.12),EDGE)
		_poly(i,[[30,15],[35,12],[41,15],[40,22],[33,21]],flesh,EDGE)
		_rect(i,33,15,2,2,Color("#18131a"))
		_rect(i,38,15,2,2,Color("#18131a"))
		_poly(i,[[29,20],[31,23],[36,27],[41,22],[42,19],[36,22]],Color("#aaa591"),EDGE)
		_poly(i,[[22,13],[30,10],[33,4],[37,1],[39,8],[44,12],[48,14]],cloth.darkened(.2),EDGE)
		_rect(i,28,11,15,2,bronze)
	# weapons and distinct silhouettes
	if key=="warrior":
		_poly(i,[[10,31],[16,27],[24,29],[29,34],[28,47],[19,55],[10,49]],shade,EDGE)
		_poly(i,[[12,33],[19,30],[25,34],[24,46],[19,51],[13,47]],bronze,EDGE)
		_poly(i,[[17,35],[21,32],[24,37],[21,44],[18,46],[15,40]],glint,shade)
		_line(i,18,34,18,49,steel,2)
		_line(i,50,45,53,52,Color("#6c4332"),3)
		_line(i,48,48,57,45,bronze,3)
		_poly(i,[[51,43],[54,19],[60,8],[63,7],[61,22],[57,46]],steel,EDGE)
		_line(i,57,24,60,11,glint,2)
		_line(i,53,43,56,28,Color("#4e5460"),1)
	elif key=="assassin":
		_poly(i,[[18,43],[18,54],[9,60],[11,47],[16,41]],steel,EDGE)
		_line(i,11,55,16,45,glint,2)
		_line(i,17,41,22,46,bronze,2)
		_poly(i,[[52,45],[56,40],[65,31],[65,39],[57,50]],steel,EDGE)
		_line(i,56,46,63,36,glint,2)
		_line(i,51,43,57,49,bronze,2)
	else:
		_line(i,57,65,58,14,EDGE,5)
		_line(i,57,65,58,14,Color("#75513e"),3)
		_line(i,56,60,57,18,bronze,1)
		_poly(i,[[51,15],[53,6],[59,2],[65,7],[66,15],[60,20]],Color("#46748e"),EDGE)
		_poly(i,[[55,12],[59,5],[63,11],[60,17]],Color("#95def1"),Color("#354d6e"))
		_rect(i,58,8,2,5,Color("#e3ffff"))
		_rect(i,54,18,10,2,bronze)
	# small detailing: leather, clasps, shoulder highlights.
	_px(i,27,27,GOLD_LIGHT)
	_px(i,44,27,GOLD_LIGHT)

static func _draw_enemy(i: Image,key: String,skin: int) -> void:
	if key in ["dragon_boss","world_boss","drake"]:
		_dragon_sprite(i,key)
		return
	if key in ["golem","mine_boss","sentinel"]:
		_golem_sprite(i,key)
		return
	if key=="skeleton":
		_skeleton_sprite(i)
		return
	if key in ["fire_imp","fire_boss"]:
		_fire_sprite(i,key)
		return
	var is_dragon: bool = key.contains("dragon") or key.contains("drake") or key=="world_boss"
	var is_fire: bool = key.contains("fire") or key=="sentinel"
	var is_skeleton: bool = key.contains("skeleton") or key.contains("lich") or key.contains("necromancer")
	var is_go: bool = key.contains("goblin")
	var is_beast: bool = key.contains("rat") or key.contains("hound")
	var boss: bool = key.contains("boss")
	var skin_c: Color = Color("#8ba45d") if is_go else Color("#a87659") if is_fire or is_dragon else Color("#aaa0a0")
	var shade: Color = skin_c.darkened(.48)
	var bright: Color = skin_c.lightened(.25)
	var metal: Color = Color("#4c4854")
	var eye: Color = Color("#ffb26a") if is_fire or is_dragon else Color("#b2f6d5")
	if is_dragon:
		_poly(i,[[30,34],[9,10],[3,12],[5,30],[15,25],[17,42],[24,35],[28,50]],Color("#864442"),EDGE)
		_poly(i,[[42,34],[62,10],[69,10],[66,30],[59,25],[55,41],[48,35],[44,51]],Color("#864442"),EDGE)
		_line(i,9,14,24,35,bright,2)
		_line(i,64,15,48,35,bright,2)
		_poly(i,[[41,43],[62,48],[67,61],[55,60],[48,53],[42,55]],shade,EDGE)
	if is_beast:
		_poly(i,[[13,32],[23,26],[40,31],[55,36],[60,42],[53,48],[49,59],[43,63],[38,60],[39,52],[24,51],[22,63],[14,63],[16,49],[9,44]],skin_c,EDGE)
		_poly(i,[[9,26],[17,19],[29,26],[29,39],[19,46],[6,42],[1,36]],skin_c,EDGE)
		_poly(i,[[8,28],[8,17],[16,20],[19,28]],shade,EDGE)
		_poly(i,[[19,26],[25,17],[31,21],[28,31]],shade,EDGE)
		_rect(i,10,31,5,3,eye)
		_rect(i,8,38,6,2,EDGE)
		_px(i,10,41,GOLD_LIGHT)
		_poly(i,[[42,35],[53,30],[66,22],[70,16],[70,28],[57,39]],shade,EDGE)
		_line(i,23,29,39,34,bright,2)
		return
	# hulking or humanoid enemies
	_poly(i,[[25,28],[44,26],[50,37],[46,50],[51,62],[55,65],[43,67],[37,51],[31,53],[28,66],[17,66],[20,60],[22,46],[20,34]],shade,EDGE)
	_poly(i,[[26,27],[40,26],[47,31],[45,45],[39,50],[27,46],[22,34]],skin_c,EDGE)
	_poly(i,[[29,33],[39,30],[42,35],[37,42],[30,40]],bright,shade)
	_poly(i,[[22,29],[27,32],[22,42],[16,46],[12,42],[15,33]],skin_c,EDGE)
	_poly(i,[[43,29],[50,31],[57,42],[54,49],[48,44],[45,37]],skin_c,EDGE)
	_rect(i,27,44,16,4,metal)
	_rect(i,33,44,5,4,Color("#b28a57"))
	if is_go:
		_poly(i,[[27,17],[15,11],[17,20],[26,24],[28,25],[44,25],[46,20],[55,14],[54,25],[46,27]],skin_c,EDGE)
	elif is_dragon or is_fire:
		_poly(i,[[27,18],[22,4],[31,9],[33,16],[42,16],[48,6],[50,5],[47,19]],metal,EDGE)
	else:
		_poly(i,[[27,13],[31,7],[40,7],[45,14],[44,23],[39,28],[31,26],[26,22]],shade,EDGE)
	_poly(i,[[27,16],[31,11],[41,12],[45,17],[44,24],[36,29],[28,25]],bright,EDGE)
	_rect(i,30,18,4,3,EDGE)
	_rect(i,39,18,4,3,EDGE)
	_px(i,32,19,eye)
	_px(i,40,19,eye)
	_rect(i,34,22,6,2,shade)
	_line(i,31,25,40,25,EDGE)
	_px(i,32,25,GOLD_LIGHT)
	_px(i,39,25,GOLD_LIGHT)
	if is_skeleton:
		for y in [33,37,41]:
			_line(i,27,y,42,y-1,Color("#cac6ae"),2)
		_rect(i,34,29,3,14,Color("#ddd4b5"))
		_rect(i,34,22,3,3,EDGE)
		_rect(i,29,25,14,2,Color("#dcd2ae"))
	elif boss or key.contains("golem") or key=="tower_guard" or key=="dragon_guard":
		_poly(i,[[15,26],[23,21],[31,28],[25,35],[16,34]],metal,EDGE)
		_poly(i,[[41,27],[50,22],[57,27],[56,36],[46,35]],metal,EDGE)
		_line(i,18,26,24,24,bright,2)
		_line(i,48,26,54,27,bright,2)
		_poly(i,[[29,31],[38,29],[43,35],[39,42],[29,41]],metal,EDGE)
		_px(i,36,35,eye)
	# weapon silhouette
	if key.contains("mage") or key.contains("shaman") or key.contains("lich") or key.contains("necromancer"):
		_line(i,57,62,58,10,EDGE,4)
		_line(i,57,62,58,10,Color("#83613d"),2)
		_poly(i,[[52,13],[55,4],[62,5],[66,12],[59,18]],metal,EDGE)
		_ellipse(i,59,11,3,4,eye)
	elif key.contains("archer"):
		_line(i,56,22,62,32,shade,2)
		_line(i,62,32,61,44,shade,2)
		_line(i,61,44,55,53,shade,2)
		_line(i,56,22,55,53,GOLD_LIGHT)
	else:
		_line(i,53,46,59,15,EDGE,4)
		_line(i,53,46,59,15,Color("#82603f"),2)
		_poly(i,[[54,13],[62,7],[67,11],[65,20],[58,23]],metal,EDGE)
		_line(i,61,9,65,12,bright,2)

static func _appearance_tier(actor:Variant)->int:
	if not actor is Dictionary:return 0
	# A live actor derives its appearance from real equipment and completed achievements.
	# Replay/compact snapshots may only contain the already-validated appearance tier.
	if actor.has("equipment"):
		var economy=load("res://scripts/economy.gd")
		if economy!=null and economy.has_method("gear_visual_tier"):
			return clampi(int(economy.gear_visual_tier(actor)),0,HERO_TIER_SUFFIXES.size()-1)
		return 0
	if actor.has("gear_visual_tier"):
		return clampi(int(actor.gear_visual_tier),0,HERO_TIER_SUFFIXES.size()-1)
	return 0

static func outfit_caption(actor:Dictionary)->String:
	return EarnedOutfit.caption(_class_key(actor),_appearance_tier(actor))

static func enchant_caption(actor:Dictionary)->String:
	return EnchantStyle.caption(EnchantStyle.level(actor))

static func _base_actor(actor:Variant)->Dictionary:
	var key:String=_class_key(actor)
	return {"class_id":key,"art_variant":key,"gear_visual_tier":_appearance_tier(actor),"worn_slot_appearance":WornSlotProof.proof(actor)}

static func _has_worn_wardrobe_wing(actor:Variant)->bool:
	var row:Variant=_cosmetic_visuals(actor).get("wing",{})
	return row is Dictionary and str(row.get("style","none")) not in ["none",""]

static func _baked_wings(actor:Variant)->bool:
	return _class_key(actor) in HERO_CLASSES and _appearance_tier(actor)>=5

static func _wardrobe_wing_active(actor:Variant)->bool:
	return not _baked_wings(actor) and _has_worn_wardrobe_wing(actor)

static func _gear_wing_variant(actor:Variant,source_name:String)->String:
	if _appearance_tier(actor)!=4 or _has_worn_wardrobe_wing(actor):return ""
	return EarnedOutfit.wing_key(source_name,EnchantStyle.level(actor))

## Same precedence in the hero/profile, wardrobe, gallery and replay.
## An equipped cosmetic is not destroyed or silently claimed as displayed
## if the original higher-tier outfit already contains a full wing pair.
static func wing_caption(actor:Dictionary)->String:
	var selected:Dictionary=_cosmetic_visuals(actor).get("wing",{})
	var worn:bool=_has_worn_wardrobe_wing(actor)
	if _baked_wings(actor):
		return "Встроенные крылья комплекта. Выбранные крылья шкафа сохранены, но не накладываются." if worn else "Встроенные крылья комплекта"
	if worn:return str(selected.get("name","Крылья шкафа"))
	var name:String=_hero_source_name(_class_key(actor),_appearance_tier(actor),int(actor.get("avatar",0)),"idle")
	return EarnedOutfit.wing_title(_gear_wing_variant(actor,name))

static func weapon_skin_caption(actor:Dictionary)->String:
	var selected:Variant=_cosmetic_visuals(actor).get("weapon_skin",{})
	if not selected is Dictionary or str(selected.get("style","none")) in ["none",""]:return ""
	return "Облик «%s» сохранён. Дополнительное лезвие не рисуется."%str(selected.get("name","Оружие"))

static func _visible_cosmetics(actor:Variant)->Dictionary:
	var result:Dictionary=_cosmetic_visuals(actor).duplicate()
	# No generic second weapon; the sole physical weapon uses its genuine
	# class/pose-specific mask and actual equipped enhancement. The preview
	# catalog may still show samples independently, clearly marked as such.
	result.erase("weapon_skin")
	if _baked_wings(actor):result.erase("wing")
	return result

static func sprite(class_id: Variant, size: int=144, skin: int=0) -> Texture2D:
	var key: String = _class_key(class_id)
	var tier:int=_appearance_tier(class_id)
	var visuals:Dictionary=_visible_cosmetics(class_id)
	var signature:String=_cosmetic_signature(visuals)
	var wing:String=_gear_wing_variant(class_id,_hero_source_name(key,tier,skin,"idle"))
	if not signature.is_empty():
		var ck:String="cosmetic_sprite_%s_%d_%d_%d_%s_%s_%d"%[key,size,skin,tier,wing,signature,WornSlotProof.proof(class_id)]
		if _cache.has(ck):return _cache[ck]
		var base:Texture2D=_base_sprite_render(class_id,size,skin)
		var merged:Image=_img(base.get_width(),base.get_height())
		var layout:Dictionary=hero_render_layout(class_id,size,skin)
		var aura:Texture2D=_cosmetic_layer(visuals,"aura",size)
		if aura!=null:
			if layout.is_empty():_blend_texture_centered(merged,aura)
			else:_blend_texture_at(merged,aura,Vector2(layout.body_x_canvas-size*.5,layout.feet_y-size*WardrobeWing.AURA_CONTACT))
		var frame:Dictionary=wardrobe_wing_frame(class_id,size,skin)
		if not frame.is_empty():
			var layer:Texture2D=frame.texture
			_blend_texture_at(merged,layer,Vector2(frame.root_canvas)-layer.get_size()*.5)
		_blend_texture_centered(merged,base)
		var rendered:Texture2D=ImageTexture.create_from_image(merged)
		_put_dynamic(ck,rendered)
		return rendered
	return _base_sprite_render(class_id,size,skin)

static func _base_sprite_render(actor:Variant,size:int,skin:int)->Texture2D:
	var key:String=_class_key(actor)
	var tier:int=_appearance_tier(actor)
	var source_name:String=_hero_source_name(key,tier,skin,"idle")
	var wing:String=_gear_wing_variant(actor,source_name)
	var worn:int=WornSlotProof.proof(actor)
	var wardrobe:bool=_wardrobe_wing_active(actor)
	var k: String = "sprite_%s_%d_%d_%d_%s_%d_%s" % [key,size,skin,tier,wing,worn,wardrobe]
	if _cache.has(k):
		return _cache[k]
	var generated:Texture2D=_generated_unit(key,skin,"idle",tier)
	if generated!=null:
		var texture:Texture2D=_fit_generated(generated,size,skin,source_name,wing,worn,wardrobe)
		_put_dynamic(k,texture)
		return texture
	var i: Image
	if key in HERO_CLASSES:
		_warn_missing_hero(key,tier)
		if key in ["berserker","archer"] or tier>=3:
			# Mandatory new generated art must exist to ship; never substitute another
			# hero, enemy, or tier's sprite for a new class/earned prestige silhouette.
			var absent:Texture2D=ImageTexture.create_from_image(_img(size,size))
			_put_dynamic(k,absent)
			return absent
		i=_premium_hero(key,skin)
	else:
		i=_img(72,72)
		_draw_enemy(i,key,skin)
		i=_surface_detail(i,216,216,key,false,.075)
	var tx: Texture2D = _texture(i,Vector2i(size,size))
	_put_dynamic(k,tx)
	return tx

static func portrait(class_id: Variant, size: int=96, skin: int=0) -> Texture2D:
	var key: String = _class_key(class_id)
	var tier:int=_appearance_tier(class_id)
	var visuals:Dictionary=_cosmetic_visuals(class_id)
	var frame:Texture2D=_cosmetic_layer(visuals,"frame",size)
	if frame!=null:
		var ck:String="cosmetic_portrait_%s_%d_%d_%d_%s_%d"%[key,size,skin,tier,_cosmetic_signature(visuals),WornSlotProof.proof(class_id)]
		if _cache.has(ck):return _cache[ck]
		var merged:Image=_img(size,size)
		_blend_texture(merged,portrait(_base_actor(class_id),size,skin))
		_blend_texture(merged,frame)
		var result:Texture2D=ImageTexture.create_from_image(merged)
		_put_dynamic(ck,result)
		return result
	var worn:int=WornSlotProof.proof(class_id)
	var k: String = "portrait_%s_%d_%d_%d_%d" % [key,size,skin,tier,worn]
	if _cache.has(k):
		return _cache[k]
	# Hero portraits derive from the same exact-tier outfit as the full figure.
	# Optional standalone enemy portraits continue to use their existing asset path.
	if key not in HERO_CLASSES:
		var p_tex:Texture2D=_asset("portrait_%s_%d"%[key,posmod(skin,4)])
		if p_tex==null:p_tex=_asset("portrait_"+key)
		if p_tex!=null:
			var tx:Texture2D=_fit_generated(p_tex,size,skin)
			_put_dynamic(k,tx)
			return tx
	var hero_tex:Texture2D=_generated_unit(key,skin,"idle",tier)
	if hero_tex!=null:
		var tx:Texture2D=_portrait_generated(hero_tex,size,key,skin,_hero_source_name(key,tier,skin,"idle"),worn)
		_put_dynamic(k,tx)
		return tx
	if key in HERO_CLASSES:
		_warn_missing_hero(key,tier)
		if key in ["berserker","archer"] or tier>=3:
			# An absent hero sprite is an explicit QA failure, not a reskinned enemy.
			var absent:Texture2D=ImageTexture.create_from_image(_img(size,size))
			_put_dynamic(k,absent)
			return absent
	var i: Image=_img(160,160)
	var col:Color=Color("#354958") if key=="warrior" else Color("#4b3b58") if key=="assassin" else Color("#294951")
	var r:RandomNumberGenerator=_rng(k)
	for y in range(160):
		for x in range(160):
			var dist:float=Vector2(x-80,y-60).length()/110.0
			var c:Color=col.darkened(clampf(dist*.68,0,.68))
			c=c.lightened(.1+float((x*41+y*29)%17)/400.0)
			i.set_pixel(x,y,c)
	for n in range(92):
		var x:int=r.randi_range(5,154)
		var y:int=r.randi_range(5,154)
		_px(i,x,y,col.lightened(.28))
	_glow(i,79,49,60,col.lightened(.45),.23)
	var s:Image
	if key in ["warrior","assassin","mage"]:
		s=_premium_hero(key,skin)
		s=s.get_region(Rect2i(44,4,104,111))
	else:
		s=_img(72,72)
		_draw_enemy(s,key,skin)
		var crop:=Rect2i(18,0,36,40)
		if key.contains("rat") or key.contains("hound"):
			crop=Rect2i(0,15,36,40)
		elif key in ["dragon_boss","drake","world_boss"]:
			crop=Rect2i(29,8,36,40)
		s=s.get_region(crop)
	s.resize(150,160,Image.INTERPOLATE_LANCZOS)
	i.blend_rect(s,Rect2i(0,0,150,160),Vector2i(5,5))
	_rect(i,0,0,160,3,Color("#4e3829"))
	_rect(i,0,157,160,3,Color("#4e3829"))
	_rect(i,0,0,3,160,Color("#4e3829"))
	_rect(i,157,0,3,160,Color("#4e3829"))
	for y in [4,155]:
		_line(i,4,y,155,y,GOLD,2)
	for x in [4,155]:
		_line(i,x,4,x,155,GOLD,2)
	for p in [[5,5],[154,5],[5,154],[154,154]]:
		_poly(i,[[p[0]-3,p[1]],[p[0],p[1]-3],[p[0]+3,p[1]],[p[0],p[1]+3]],GOLD_LIGHT,EDGE)
	var tx:Texture2D=_texture(i,Vector2i(size,size))
	_cache[k]=tx
	return tx

static func icon(item_or_slot: Variant, rarity: Variant="common", size: int=32) -> Texture2D:
	var key: String = str(item_or_slot).to_lower()
	if item_or_slot is Dictionary:
		key = str(item_or_slot.get("slot",item_or_slot.get("name","weapon"))).to_lower()
		var item_name: String = str(item_or_slot.get("name","")).to_lower()
		if key=="weapon":
			if str(item_or_slot.get("affinity",""))=="berserker" or item_name.contains("двуруч") or item_name.contains("клеймор"):
				key="greatsword"
			elif str(item_or_slot.get("weapon_type",""))=="bow" or str(item_or_slot.get("affinity",""))=="archer" or item_name.contains("лук"):
				key="bow"
			elif item_name.contains("посох") or item_name.contains("жезл"):
				key="staff"
			elif item_name.contains("кинжал") or item_name.contains("нож"):
				key="dagger"
		elif key=="helmet" and (item_name.contains("корон") or item_name.contains("венец")):
			key="crown"
		elif key=="amulet" and (item_name.contains("сердце") or item_name.contains("филактер")):
			key="relic"
		rarity = item_or_slot.get("rarity",rarity)
	var rid: int = rarity_index(rarity)
	var k: String = "item_%s_%d_%d" % [key,rid,size]
	if _cache.has(k):
		return _cache[k]
	var asset:Texture2D=_asset("item_%s_%d"%[key,rid])
	if asset==null:asset=_asset("item_"+key)
	if asset!=null:
		var tx:Texture2D=_fit_generated(asset,size,0)
		_cache[k]=tx
		return tx
	var material_key:String="item_material_%s_%d"%[key,rid]
	if not _cache.has(material_key):_cache[material_key]=_premium_item(key,rid)
	var premium:Image=_cache[material_key].duplicate()
	premium.resize(size,size,Image.INTERPOLATE_LANCZOS)
	var tx:Texture2D=ImageTexture.create_from_image(premium)
	_cache[k]=tx
	return tx

static func _sky(i: Image,top: Color,lower: Color, key: String) -> void:
	var r: RandomNumberGenerator = _rng("sky"+key)
	for y in range(i.get_height()):
		var h: float = floorf(float(y)/3.0)*3.0/float(i.get_height())
		_rect(i,0,y,i.get_width(),1,top.lerp(lower,h))
	for n in range(96):
		var x: int = r.randi_range(0,i.get_width()-1)
		var y: int = r.randi_range(2,95)
		_px(i,x,y,top.lerp(lower,.6).lightened(r.randf_range(.04,.18)))
	# clusters of streaky clouds, deliberately restrained
	for n in range(22):
		var x: int = r.randi_range(-35,300)
		var y: int = r.randi_range(10,95)
		_rect(i,x,y,r.randi_range(8,38),r.randi_range(1,3),top.lerp(lower,float(y)/180.0).lightened(.025))

static func _mountains(i: Image,key: String,base: int,peak: int,color: Color) -> void:
	var r: RandomNumberGenerator = _rng("mountain"+key)
	var pts: Array = [[0,base]]
	var x: int = -20
	while x<350:
		pts.append([x,r.randi_range(peak,base-10)])
		x += r.randi_range(15,35)
	pts.append([320,base])
	pts.append([320,180])
	pts.append([0,180])
	_poly(i,pts,color)

static func _brick(i: Image,x: int,y: int,w: int,h: int,base: Color,key: String) -> void:
	_rect(i,x,y,w,h,base)
	var r: RandomNumberGenerator = _rng(key)
	for row in range(y+2,y+h-1,5):
		_line(i,x,row,x+w-1,row,base.darkened(.2))
		var off: int = 4 if posmod(row,2)==0 else 0
		for xx in range(x+off,x+w-2,9):
			_line(i,xx,row,xx,row+4,base.darkened(.16))
	for n in range(int(w*h/27)):
		_rect(i,r.randi_range(x,x+w-2),r.randi_range(y,y+h-1),r.randi_range(1,3),1,base.lightened(.08))

static func _window(i: Image,x: int,y: int,w: int=4,h: int=8, lit: bool=true) -> void:
	_poly(i,[[x,y+3],[x+w/2,y],[x+w,y+3],[x+w,y+h],[x,y+h]],Color("#161523"))
	if lit:
		_glow(i,x+w/2,y+5,7,Color("#d58f4f"),.10)
		_rect(i,x+1,y+4,w-1,h-4,Color("#bd7945"))
		_px(i,x+w/2,y+5,Color("#f5c074"))
		_line(i,x+w/2,y+3,x+w/2,y+h,Color("#57392d"))

static func _tower(i: Image,x: int,y: int,w: int,h: int,c: Color,roof: Color, lit: bool=true) -> void:
	_brick(i,x,y,w,h,c,str(x)+str(y))
	_rect(i,x,y,3,h,c.darkened(.23))
	_rect(i,x+w-3,y,3,h,c.lightened(.15))
	_rect(i,x-3,y-3,w+6,5,c.lightened(.12))
	_poly(i,[[x-5,y-3],[x+w/2,y-36],[x+w+5,y-3]],roof,Color("#221d2c"))
	_line(i,x+w/2,y-36,x+w+3,y-4,roof.lightened(.35),2)
	_line(i,x+w/2,y-36,x+w/2,y-42,GOLD,1)
	for n in range(2):
		_window(i,x+w/2-3,y+8+n*19,5,10,lit)

static func _house(i: Image,x: int,y: int,w: int,h: int,col: Color,roof: Color, key: String) -> void:
	_brick(i,x,y,w,h,col,key)
	_poly(i,[[x-4,y],[x+w/2,y-14],[x+w+4,y]],roof,Color("#1b1924"))
	_line(i,x+w/2,y-13,x+w+2,y-1,roof.lightened(.23),2)
	for yy in range(y-11,y-1,3):
		var span: int=roundi(float(yy-(y-14))*float(w+7)/28.0)
		_line(i,x+w/2-span,yy,x+w/2+span,yy,roof.darkened(.21))
	_rect(i,x,y,2,h,col.darkened(.22))
	_rect(i,x+w-3,y,3,h,col.lightened(.13))
	for xx in range(x+5,x+w-6,9):
		_window(i,xx,y+4,4,7,true)
	_rect(i,x+w/2-3,y+h-10,6,10,Color("#221a21"))
	_rect(i,x+w/2-2,y+h-9,1,8,col.lightened(.12))

static func _city(i: Image) -> void:
	_sky(i,Color("#15162c"),Color("#c18b71"),"city")
	_ellipse(i,240,37,18,18,Color("#f0c1a0"))
	_ellipse(i,236,34,15,14,Color("#dca38f"))
	_mountains(i,"city_back",122,51,Color("#51445e"))
	_mountains(i,"city_mid",137,78,Color("#39374c"))
	# Distant spires and crenellated walls
	var r: RandomNumberGenerator = _rng("city")
	for n in range(24):
		var x: int = n*14-3
		var w: int = r.randi_range(9,18)
		var y: int = r.randi_range(88,121)
		var c: Color = Color("#4b4049").lightened(r.randf_range(-.10,.09))
		_rect(i,x,y,w,40,c)
		_poly(i,[[x-2,y],[x+w/2,y-r.randi_range(8,24)],[x+w+2,y]],Color("#302d40"))
		if n%3==0:
			_px(i,x+w/2,y+5,Color("#a98460"))
	_brick(i,42,108,236,34,Color("#69636a"),"outerwall")
	for x in range(43,278,15):
		_rect(i,x,102,9,8,Color("#6a6368"))
		_rect(i,x,102,9,2,Color("#94807a"))
	# central citadel, architectural focal point
	_brick(i,123,71,75,56,Color("#777078"),"citadel")
	_tower(i,113,68,24,58,Color("#77717d"),Color("#75464c"))
	_tower(i,184,68,24,58,Color("#77717d"),Color("#75464c"))
	_tower(i,144,42,32,76,Color("#89818a"),Color("#66394a"))
	_rect(i,147,42,4,75,Color("#6e6571"))
	_window(i,156,56,8,17,true)
	_window(i,156,82,8,17,true)
	_poly(i,[[149,105],[160,94],[171,105],[171,128],[149,128]],Color("#262231"),Color("#a69a8b"))
	_rect(i,155,108,10,20,Color("#171925"))
	_rect(i,145,98,30,3,Color("#a49783"))
	_line(i,160,1,160,17,GOLD_LIGHT)
	_poly(i,[[160,3],[174,6],[160,10]],Color("#a6584a"))
	# forward buildings & warm streets
	_poly(i,[[0,152],[95,135],[225,135],[320,151],[320,180],[0,180]],Color("#44414a"))
	_poly(i,[[140,126],[180,126],[219,180],[93,180]],Color("#726366"))
	for n in range(115):
		var y: int = r.randi_range(134,179)
		var offset: int = roundi((y-124)*.7+14)
		var x: int = r.randi_range(160-offset,160+offset)
		_rect(i,x,y,r.randi_range(1,4),1,Color("#958074").darkened(r.randf_range(0,.3)))
	_house(i,12,117,43,38,Color("#82685f"),Color("#684453"),"h1")
	_house(i,53,121,34,35,Color("#655760"),Color("#5a4557"),"h2")
	_house(i,86,111,33,42,Color("#917263"),Color("#7a4650"),"h3")
	_house(i,213,112,39,44,Color("#81705f"),Color("#684453"),"h4")
	_house(i,253,119,41,38,Color("#6c616d"),Color("#524357"),"h5")
	_house(i,293,128,31,45,Color("#8b6a62"),Color("#704552"),"h6")
	# banner and lanterns with gold highlights
	for x in [106,215]:
		_line(i,x,122,x,163,Color("#2b2327"),2)
		_rect(i,x-2,121,5,3,GOLD)
		_poly(i,[[x-6,123],[x+5,123],[x+5,143],[x,140],[x-6,144]],Color("#824c42"),Color("#422c33"))
		_line(i,x-5,124,x+4,124,Color("#c28b54"))
		for y in [128,138]:
			_px(i,x,y,GOLD_LIGHT)
	for x in [125,194]:
		_rect(i,x,140,2,24,Color("#2b272f"))
		_rect(i,x-2,138,6,6,Color("#eeaa56"))
		_rect(i,x-3,137,8,2,Color("#523b32"))
		_px(i,x,140,Color("#ffe3a0"))
	# Market signs, timber details, small silhouettes and amber atmospheric windows.
	for x in [36,99,235,274]:
		_line(i,x,127,x,139,Color("#392b31"),2)
		_line(i,x,128,x+7,128,GOLD.darkened(.20))
		_rect(i,x+3,130,9,7,Color("#4f3b35"))
		_rect(i,x+4,131,7,5,Color("#a47545"))
		_px(i,x+7,133,GOLD_LIGHT)
		_px(i,x+8,132,GOLD_LIGHT)
	for x in [125,194]:
		_glow(i,x,141,16,Color("#e7a65a"),.24)
	for n in range(12):
		var y: int = r.randi_range(137,174)
		var xx: int = r.randi_range(134-(y-137)/3,186+(y-137)/3)
		var h: int=3+(y-137)/7
		var c: Color=Color(["#37242f","#353d43","#694c42","#544155"][r.randi_range(0,3)])
		_ellipse(i,xx,y+h,3,1,Color("#3e3033"))
		_rect(i,xx-1,y,2,h,c)
		_px(i,xx-1,y-1,Color("#aa8c72"))
		_px(i,xx,y-1,Color("#b2977c"))
	# thick silhouetted foreground framing
	for n in range(45):
		var side: int = -1 if n%2==0 else 1
		var x: int = r.randi_range(0,35) if side<0 else r.randi_range(285,319)
		_rect(i,x,r.randi_range(162,179),r.randi_range(2,8),r.randi_range(2,7),Color("#25232e"))

static func _arena(i: Image,key: String) -> void:
	_sky(i,Color("#171627"),Color("#6b4c54"),key)
	_ellipse(i,245,30,15,15,Color("#b98991"))
	_mountains(i,"arena",100,45,Color("#443c51"))
	var col: Color = Color("#736465")
	var floor_c: Color = Color("#62545b")
	if key in ["tower"]:
		col = Color("#4e6171")
		floor_c=Color("#455164")
	if key in ["boss","dragon","fire","volcano"]:
		col=Color("#785050")
		floor_c=Color("#533b40")
	if key=="mine":
		col=Color("#5f5966")
		floor_c=Color("#49404b")
	if key in ["crypt","grave"]:
		col=Color("#4f6b6b")
		floor_c=Color("#3f535b")
	_brick(i,0,65,320,54,col,key+"walls")
	# arches, columns, banners, blazing torches
	for x in range(-7,320,51):
		_poly(i,[[x+13,115],[x+13,82],[x+20,72],[x+27,68],[x+35,72],[x+42,83],[x+42,115]],Color("#211d2b"),col.lightened(.25))
		_brick(i,x,46,10,77,col.lightened(.05),str(x)+key)
		_rect(i,x-3,44,16,4,col.lightened(.24))
		_rect(i,x-3,120,16,4,col.lightened(.12))
		_rect(i,x+1,49,2,69,col.darkened(.24))
		_rect(i,x+7,49,2,69,col.lightened(.21))
		_poly(i,[[x+19,50],[x+35,50],[x+35,75],[x+27,72],[x+19,76]],Color("#72474b"),Color("#31232f"))
		_line(i,x+20,51,x+34,51,GOLD)
		_line(i,x+27,54,x+27,67,Color("#b99557"))
		if posmod(x,3)!=0:
			_rect(i,x+3,90,4,10,Color("#30252e"))
			_poly(i,[[x+2,91],[x+5,82],[x+8,89],[x+6,95]],Color("#df8f4e"),Color("#a45d43"))
			_rect(i,x+4,88,2,4,Color("#ffe1a0"))
	_rect(i,0,121,320,59,floor_c)
	# patterned perspective paving slabs
	var r: RandomNumberGenerator = _rng("arena"+key)
	for n in range(330):
		var yy: int = r.randi_range(123,179)
		var xx: int = r.randi_range(0,319)
		_rect(i,xx,yy,r.randi_range(1,6),1,floor_c.lightened(r.randf_range(-.15,.12)))
	for x in range(-140,500,40):
		_line(i,160+(x-160)/5,121,x,179,floor_c.darkened(.28))
	for yy in [125,130,139,152,170]:
		_line(i,0,yy,319,yy,floor_c.darkened(.36))
	_line(i,0,121,319,121,col.lightened(.20),2)
	# engraved duel circle
	_ellipse(i,160,155,52,10,Color("#a07853"))
	_ellipse(i,160,155,49,8,floor_c)
	_ellipse(i,160,155,29,5,Color("#8a6c58"))
	_ellipse(i,160,155,27,4,floor_c)
	_line(i,160,149,160,160,Color("#8a6c58"))

static func _forest(i: Image,key: String) -> void:
	_sky(i,Color("#111e24"),Color("#62806d"),key)
	_ellipse(i,164,45,16,16,Color("#aab8a0"))
	var r: RandomNumberGenerator = _rng("forest"+key)
	for n in range(60):
		var x: int = r.randi_range(-15,325)
		var start: int = r.randi_range(-20,75)
		var c: Color = Color("#2d493f").lightened(r.randf_range(-.15,.16))
		var w: int = r.randi_range(4,12)
		_poly(i,[[x-w,start],[x+2,start+10],[x+w,133],[x-w,139]],c)
		for y in range(start+5,113,23):
			var dir: int = 1 if r.randf()>.5 else -1
			_line(i,x,y,x+dir*r.randi_range(8,22),y-13,c,3)
		for m in range(4):
			_ellipse(i,x+r.randi_range(-8,8),start+r.randi_range(-6,13),r.randi_range(7,15),r.randi_range(4,9),c)
	_poly(i,[[0,128],[67,120],[124,130],[200,123],[271,120],[320,130],[320,180],[0,180]],Color("#354943"))
	_poly(i,[[144,122],[176,122],[243,180],[65,180]],Color("#65594d"))
	for n in range(400):
		var x: int = r.randi_range(0,319)
		var y: int = r.randi_range(128,179)
		_rect(i,x,y,r.randi_range(1,5),1,Color("#464e3e").lightened(r.randf_range(-.12,.14)))
	for n in range(18):
		var x: int = r.randi_range(0,319)
		if x>110 and x<210:
			continue
		var y: int = r.randi_range(130,174)
		_ellipse(i,x,y,3,2,Color("#c79c70"))
		_rect(i,x,y,1,4,Color("#8b8b71"))
	# glowing motes at midground
	for n in range(24):
		_px(i,r.randi_range(12,306),r.randi_range(75,144),Color("#b3ca75"))

static func _shop(i: Image,key: String) -> void:
	_sky(i,Color("#211821"),Color("#775342"),key)
	_brick(i,0,0,320,132,Color("#4e3b38"),"shopwall")
	_rect(i,17,0,6,132,Color("#372329"))
	_rect(i,297,0,6,132,Color("#372329"))
	_rect(i,23,40,274,4,Color("#74523c"))
	_rect(i,23,80,274,4,Color("#74523c"))
	var r: RandomNumberGenerator = _rng("shop"+key)
	for row in [38,78]:
		for x in range(29,292,16):
			var c: Color = Color(["#815644","#5e7b6c","#92734c","#6b5b79"][r.randi_range(0,3)])
			_poly(i,[[x,row],[x-2,row-12],[x+2,row-16],[x+7,row-16],[x+10,row-11],[x+9,row]],c,Color("#241b24"))
			_rect(i,x+1,row-18,6,3,Color("#987759"))
			_px(i,x+1,row-12,c.lightened(.45))
	_rect(i,0,126,320,54,Color("#3d3134"))
	for y in [134,145,161]:
		_line(i,0,y,320,y,Color("#251d27"))
	_rect(i,73,118,176,35,Color("#714d38"))
	_rect(i,70,113,182,6,Color("#ae8053"))
	_rect(i,79,123,164,5,Color("#4e342d"))
	for x in [84,228]:
		_rect(i,x,126,9,27,Color("#936c44"))
		_rect(i,x+3,128,2,23,GOLD.darkened(.2))
	for x in [93,163,225]:
		_ellipse(i,x,102,5,2,Color("#e2a35a"))
		_rect(i,x-1,91,3,12,Color("#c29f6a"))
		_poly(i,[[x-2,93],[x,86],[x+2,92]],Color("#ffcc69"))
	# inset arch on central counter/pack sanctuary
	if key=="packs":
		_ellipse(i,160,120,38,7,Color("#c1965c"))
		_poly(i,[[140,103],[146,92],[175,92],[180,103],[180,117],[140,117]],Color("#80533f"),EDGE)
		for y in [104,113]:
			_rect(i,140,y,41,3,GOLD)
		_rect(i,156,104,9,9,GOLD_LIGHT)
		_rect(i,159,107,3,4,EDGE)

static func background(scene_id: String) -> Texture2D:
	var key: String = scene_id.to_lower()
	var k: String = "bg_"+key
	if _cache.has(k):
		return _cache[k]
	var canonical:String=_background_asset_key(key)
	var asset:Texture2D=_asset("background_"+canonical+"_painted")
	if asset==null:asset=_asset("background_"+canonical)
	if asset==null and canonical=="shop":asset=_asset("background_city_painted")
	if asset==null and canonical=="tower":asset=_asset("background_dragon_painted")
	if asset!=null:
		_cache[k]=asset
		return asset
	# Internal playable perspective placeholder until original production environment is approved.
	if canonical=="arena" and ResourceLoader.exists("res://assets/art/arena_observatory_temp.svg"):
		var temp=load("res://assets/art/arena_observatory_temp.svg")
		if temp is Texture2D:
			_cache[k]=temp
			return temp
	var i: Image = _img(320,180)
	if key in ["city","hero","town","hub"]:
		_city(i)
	elif key in ["dungeon","forest","goblin","goblin_forest"]:
		_forest(i,key)
	elif key in ["shop","packs","vip","inventory"]:
		_shop(i,key)
	elif key in ["mine","mines","abandoned_mines","golem","miner"]:
		_mine(i,key)
	elif key in ["crypt","grave","undead_crypt","skeleton"]:
		_crypt(i,key)
	elif key in ["fire","volcano","volcanic_fortress"]:
		_volcano(i,key)
	elif key in ["boss","dragon","dragon_lair"]:
		_dragon_lair(i,key)
	elif key=="tower":
		_tower_scene(i,key)
	else:
		_arena(i,key)
	# dimmed frame edges, pixel vignette on the precomputed bitmap (not a translucent UI wash)
	for y in range(180):
		for x in range(320):
			var edge: float = maxf(absf(float(x-160))/160.0,absf(float(y-90))/90.0)
			if edge>.75:
				var p: Color = i.get_pixel(x,y)
				i.set_pixel(x,y,p.darkened((edge-.75)*.6))
	if key in ["city","hero","town","hub"]:
		i=_painterly_city(key)
	elif key=="arena":
		i=_painterly_arena(key)
	elif key in ["forest","dungeon","goblin","goblin_forest"]:
		i=_painterly_forest(key)
	elif key in ["boss","dragon","dragon_lair"]:
		i=_painterly_dragon(key)
	else:
		i=_premium_landscape(i,key)
	var tx: Texture2D = _texture(i,Vector2i(1280,720))
	_cache[k] = tx
	return tx

## Original paired painterly sprites; the exact shared crop keeps the lower
## chest's clasp, straps and grounded base aligned through the lid change.
## The source's only saturated blue regions are jewel facets / inner velvet.
## Tint those pixels with the actual rarity while preserving painterly shading.
static func _painted_chest(rid:int,opened:bool,size:int)->Texture2D:
	var atlas:Texture2D=_asset("chest_painted")
	if atlas==null:return null
	var source:Image=atlas.get_image()
	if source==null or source.get_size()!=Vector2i(1774,887):return null
	if source.is_compressed():source.decompress()
	source.convert(Image.FORMAT_RGBA8)
	var cell_x:int=887 if opened else 0
	var frame:Image=source.get_region(Rect2i(cell_x+76,74,748,742))
	var canvas_size:=Vector2i(size,roundi(size*.75))
	var scale:float=minf(float(canvas_size.x)*.97/frame.get_width(),float(canvas_size.y)*.96/frame.get_height())
	var extent:=Vector2i(maxi(1,roundi(frame.get_width()*scale)),maxi(1,roundi(frame.get_height()*scale)))
	frame.resize(extent.x,extent.y,Image.INTERPOLATE_LANCZOS)
	var gem:Color=rarity_color(rid)
	for y in range(extent.y):
		for x in range(extent.x):
			var c:Color=frame.get_pixel(x,y)
			if c.a<=.01:continue
			var weight:float=smoothstep(.025,.20,c.b-maxf(c.r,c.g))*smoothstep(.10,.34,c.s)
			if weight<=0.0:continue
			var tint:=Color.from_hsv(gem.h,c.s*minf(1.0,gem.s+.14),c.v,c.a)
			frame.set_pixel(x,y,c.lerp(tint,weight))
	var canvas:Image=_img(canvas_size.x,canvas_size.y)
	var origin:=Vector2i((canvas_size.x-extent.x)/2,canvas_size.y-extent.y-1)
	canvas.blend_rect(frame,Rect2i(Vector2i.ZERO,extent),origin)
	return ImageTexture.create_from_image(canvas)

## Painterly coffer with a safe procedural fallback if source art is absent.
static func chest(rarity: Variant="common", opened: bool=false, size: int=240) -> Texture2D:
	var rid: int=rarity_index(rarity)
	var key: String="chest_%d_%s_%d"%[rid,str(opened),size]
	if _cache.has(key):
		return _cache[key]
	var painted:Texture2D=_painted_chest(rid,opened,size)
	if painted!=null:
		_cache[key]=painted
		return painted
	var i: Image=_img(96,72)
	var gem: Color=rarity_color(rid)
	var bright: Color=gem.lightened(.42)
	var deep: Color=gem.darkened(.5)
	var wood: Color=Color("#85553c")
	var face: Color=Color("#a36f45")
	var metal: Color=Color("#b99553")
	_ellipse(i,48,64,43,6,Color(0,0,0,.4))
	# open lid profile exposing magical interior; same chest body throughout.
	if opened:
		_poly(i,[[10,31],[13,7],[20,1],[72,1],[84,10],[86,31]],Color("#603b2e"),EDGE)
		_poly(i,[[13,29],[16,8],[21,4],[73,4],[82,12],[82,29]],Color("#302033"),metal)
		_poly(i,[[18,28],[20,10],[74,10],[78,28]],deep,metal)
		for y in range(12,28,5):
			_line(i,20,y,76,y,deep.darkened(.22),1)
		_poly(i,[[10,32],[85,32],[91,41],[15,43]],deep,EDGE)
		_ellipse(i,49,35,30,4,bright)
		_rect(i,26,34,44,2,Color("#fff6d0"))
	else:
		_poly(i,[[7,27],[11,12],[23,6],[73,6],[85,15],[90,30],[87,40],[11,40]],wood,EDGE)
		_poly(i,[[10,27],[14,15],[24,9],[73,9],[83,17],[85,26]],face,EDGE)
		_rect(i,13,28,74,9,wood.darkened(.2))
		for y in [13,17,21,25]:
			_line(i,15+(y<17 as int)*5,y,82-(y<17 as int)*4,y,wood.darkened(.19),1)
		for x in [20,75]:
			_poly(i,[[x-4,9],[x+5,9],[x+8,26],[x+7,36],[x-3,36],[x-3,24]],metal,EDGE)
			_line(i,x-2,11,x,34,GOLD_LIGHT,2)
	# lower box bevel and metal straps
	_poly(i,[[7,38],[87,38],[92,42],[90,63],[85,67],[11,67],[7,62]],wood.darkened(.12),EDGE)
	_poly(i,[[8,39],[84,39],[85,63],[10,63]],face,EDGE)
	_poly(i,[[85,40],[90,43],[88,62],[85,65]],wood.darkened(.40),EDGE)
	for y in [44,50,56,61]:
		_line(i,10,y,83,y,wood.darkened(.26))
	for x in [20,75]:
		_rect(i,x-3,39,8,24,metal)
		_rect(i,x-2,40,2,22,GOLD_LIGHT)
		_rect(i,x+3,39,2,24,metal.darkened(.36))
		for y in [42,56]:
			_rect(i,x,y,2,2,EDGE)
	_rect(i,9,38,77,4,metal)
	_rect(i,11,39,73,1,GOLD_LIGHT)
	_rect(i,9,63,77,4,metal)
	_rect(i,11,63,73,1,GOLD_LIGHT)
	_poly(i,[[43,39],[53,39],[57,46],[53,56],[43,56],[39,46]],metal,EDGE)
	_poly(i,[[48,40],[53,46],[48,52],[43,46]],gem,EDGE)
	_line(i,45,45,48,41,bright,2)
	_rect(i,47,51,3,3,EDGE)
	# decorative engraved runes and gem rivets
	for x in [31,65]:
		_poly(i,[[x,43],[x+4,48],[x,53],[x-4,48]],gem,deep)
		_px(i,x,45,bright)
		_px(i,x-1,48,bright)
		_line(i,x-5,56,x+5,56,deep)
	if rid>=4:
		for x in [13,82]:
			for y in [40,62]:
				_rect(i,x-1,y-1,4,4,bright)
				_px(i,x,y,Color("#fff9d8"))
	var tx: Texture2D=_texture(i,Vector2i(size,roundi(size*.75)))
	_cache[key]=tx
	return tx

static func _glow(i:Image,cx:int,cy:int,rad:int,col:Color,amount:float) -> void:
	for y in range(maxi(0,cy-rad),mini(i.get_height()-1,cy+rad)+1):
		for x in range(maxi(0,cx-rad),mini(i.get_width()-1,cx+rad)+1):
			var dist:float=Vector2(x-cx,y-cy).length()/maxf(1,rad)
			if dist<1:
				var p:Color=i.get_pixel(x,y)
				i.set_pixel(x,y,p.lerp(col,pow(1-dist,1.8)*amount))

static func _crystal(i:Image,x:int,y:int,w:int,h:int,c:Color) -> void:
	_poly(i,[[x-w,y],[x-w,y-h+7],[x,y-h],[x+w,y-h+7],[x+w+2,y]],c.darkened(.3),Color("#1a2531"))
	_poly(i,[[x-w+2,y-1],[x-w+2,y-h+8],[x,y-h+2],[x,y-1]],c.lightened(.3))
	_poly(i,[[x,y-h+2],[x+w,y-h+8],[x+w,y-1],[x,y-1]],c.darkened(.08))
	_line(i,x-w+3,y-h+9,x-w+3,y-4,c.lightened(.5))

static func _mine(i:Image,key:String) -> void:
	# Cyan crystals and abandoned rail cart inside a deep slate cavern.
	_sky(i,Color("#111827"),Color("#243f4b"),key)
	var r:RandomNumberGenerator=_rng("mine"+key)
	_poly(i,[[0,0],[320,0],[320,38],[276,30],[242,42],[201,25],[167,38],[137,17],[95,40],[57,27],[0,49]],Color("#1b202e"))
	for n in range(18):
		var x:int=r.randi_range(-12,320)
		var y:int=r.randi_range(15,47)
		var w:int=r.randi_range(9,24)
		_poly(i,[[x-w,0],[x+w,0],[x+5,y],[x,y+12],[x-8,y]],Color("#313544").lightened(r.randf_range(-.12,.10)))
		_line(i,x-w+3,0,x,y+8,Color("#4b4d60"))
	# Rock shelves frame a glowing passage.
	_poly(i,[[0,12],[45,3],[93,21],[124,61],[91,82],[87,119],[0,144]],Color("#303645"),Color("#242a37"))
	_poly(i,[[320,0],[272,6],[228,32],[202,70],[227,110],[320,144]],Color("#303645"),Color("#242a37"))
	for n in range(28):
		var x:int=r.randi_range(0,98) if n%2==0 else r.randi_range(221,319)
		var y:int=r.randi_range(30,130)
		var w:int=r.randi_range(8,27)
		var h:int=r.randi_range(4,17)
		_poly(i,[[x-w,y],[x-w/2,y-h],[x+w/2,y-h+2],[x+w,y],[x+3,y+h]],Color("#414a58").lightened(r.randf_range(-.10,.10)),Color("#242936"))
		_line(i,x-w/2,y-h,x+w/2,y-h+2,Color("#586275"))
	# Old mineshaft timbers
	for x in [105,207]:
		_poly(i,[[x-8,43],[x+5,41],[x+6,127],[x-9,127]],Color("#77513d"),Color("#2a282e"))
		_line(i,x-5,46,x-5,124,Color("#c18f59"),2)
		for y in [59,85,110]:
			_line(i,x-7,y,x+4,y-2,Color("#50352c"))
	_poly(i,[[90,39],[225,33],[229,45],[93,54]],Color("#78523e"),Color("#27262b"))
	_line(i,94,42,224,36,Color("#c18d59"),2)
	_line(i,105,58,125,43,Color("#674a3b"),5)
	_line(i,207,54,187,39,Color("#674a3b"),5)
	# Cool center opening
	_poly(i,[[130,122],[128,73],[138,57],[156,51],[181,58],[194,79],[190,124]],Color("#101b26"))
	_glow(i,162,100,35,Color("#5da4bb"),.24)
	# Crystal clusters
	for x in [20,39,75,92,233,253,289,307]:
		var y:int=r.randi_range(105,138)
		var c:Color=Color(["#5597af","#78c1c6","#7277be"][r.randi_range(0,2)])
		_glow(i,x,y-14,24,c,.27)
		_crystal(i,x,y,r.randi_range(4,7),r.randi_range(13,28),c)
		_crystal(i,x-8,y+3,3,r.randi_range(7,14),c.darkened(.13))
		_crystal(i,x+7,y+1,3,r.randi_range(9,17),c)
	_poly(i,[[0,130],[89,120],[232,123],[320,136],[320,180],[0,180]],Color("#423d47"))
	for n in range(440):
		var xx:int=r.randi_range(0,319)
		var yy:int=r.randi_range(132,179)
		_rect(i,xx,yy,r.randi_range(1,5),1,Color("#57515a").lightened(r.randf_range(-.15,.12)))
	_line(i,148,122,91,179,Color("#998675"),2)
	_line(i,170,122,226,179,Color("#998675"),2)
	for y in [127,134,144,157,175]:
		var spread:float=(float(y)-121)*.95+10
		_line(i,roundi(160-spread),y,roundi(160+spread),y,Color("#2b2329"),4)
		_line(i,roundi(160-spread),y-1,roundi(160+spread),y-1,Color("#76533e"))
	# mine cart and ore in right foreground
	_ellipse(i,268,159,20,3,Color("#2a272f"))
	_ellipse(i,257,156,5,5,Color("#23242c"))
	_ellipse(i,281,156,5,5,Color("#23242c"))
	_ellipse(i,257,156,2,2,Color("#8b807a"))
	_ellipse(i,281,156,2,2,Color("#8b807a"))
	_poly(i,[[246,139],[291,139],[285,153],[254,153]],Color("#55555c"),Color("#1c202b"))
	_rect(i,247,139,43,3,Color("#a4988b"))
	for x in [254,268,282]:
		_crystal(i,x,139,4,9,Color("#76b4c6"))
	_rect(i,19,122,2,17,Color("#79553c"))
	_glow(i,20,124,16,Color("#c88e54"),.25)
	_rect(i,17,121,7,8,Color("#d0a365"))
	_rect(i,19,123,3,4,Color("#fde3a1"))

static func _crypt(i:Image,key:String) -> void:
	# Ruined burial vault, dripping masonry and pale-green spectral lights.
	_sky(i,Color("#131b27"),Color("#45635f"),key)
	_brick(i,0,10,320,119,Color("#4b5c5c"),"cryptbase")
	for x in [9,104,219]:
		_poly(i,[[x,119],[x,58],[x+12,39],[x+38,23],[x+64,39],[x+76,58],[x+76,119]],Color("#212d34"),Color("#75857e"))
		_poly(i,[[x+9,118],[x+9,62],[x+22,44],[x+38,32],[x+55,47],[x+65,62],[x+65,118]],Color("#17252e"))
		for j in range(5):
			_line(i,x+13+j*11,66,x+13+j*11,118,Color("#323f40"),3)
		_line(i,x+10,81,x+65,81,Color("#354842"),2)
		_glow(i,x+38,99,24,Color("#578f7d"),.25)
	# Cracked columns and drapery
	for x in [3,88,193,308]:
		_brick(i,x,17,12,111,Color("#687672"),str(x)+"cryptpillar")
		_rect(i,x-3,16,18,4,Color("#9a9e89"))
		_rect(i,x-4,123,20,5,Color("#88958b"))
		_line(i,x+4,41,x+7,46,Color("#2b4543"))
		_line(i,x+7,46,x+2,59,Color("#2b4543"))
		_line(i,x+2,59,x+6,63,Color("#2b4543"))
	for x in [51,267]:
		_poly(i,[[x-14,15],[x+14,15],[x+14,67],[x+4,57],[x-2,73],[x-14,63]],Color("#49565b"),Color("#252c38"))
		_line(i,x-11,19,x+11,19,Color("#b3a17b"))
		_line(i,x,25,x,55,Color("#8a9b91"),2)
		_line(i,x-7,36,x+7,36,Color("#8a9b91"),2)
	# center broken door/tomb
	_poly(i,[[130,125],[130,69],[143,55],[160,47],[177,55],[191,69],[191,125]],Color("#242f38"),Color("#7e8d85"))
	_poly(i,[[138,124],[138,70],[160,56],[183,70],[183,124]],Color("#13232b"),Color("#4f6764"))
	_glow(i,160,91,37,Color("#6fc0aa"),.32)
	_line(i,160,67,160,114,Color("#9bc4af"),1)
	_line(i,149,79,171,79,Color("#7da99a"))
	_ellipse(i,160,94,10,12,Color("#617c71"))
	_ellipse(i,160,94,7,9,Color("#334d4a"))
	_line(i,154,89,166,100,Color("#afd1b7"))
	_rect(i,0,127,320,53,Color("#414c51"))
	var r:RandomNumberGenerator=_rng("crypt"+key)
	for n in range(220):
		var x:int=r.randi_range(0,319)
		var y:int=r.randi_range(129,179)
		_rect(i,x,y,r.randi_range(1,5),1,Color("#586365").lightened(r.randf_range(-.17,.12)))
	for x in range(-100,430,45):
		_line(i,160+(x-160)/5,127,x,179,Color("#2b363f"))
	for y in [134,145,163,179]:
		_line(i,0,y,319,y,Color("#2b363f"))
	# sarcophagi left/right and candles
	for x in [23,248]:
		_poly(i,[[x,145],[x+9,132],[x+48,132],[x+57,145],[x+52,159],[x+7,159]],Color("#65716d"),Color("#23343b"))
		_poly(i,[[x+4,143],[x+12,135],[x+45,135],[x+53,143],[x+46,150],[x+10,150]],Color("#849186"),Color("#344c4c"))
		_line(i,x+28,138,x+28,147,Color("#c0c5a5"),2)
		_line(i,x+23,142,x+33,142,Color("#c0c5a5"),2)
		_rect(i,x+8,154,43,2,Color("#a2aca0"))
	for x in [111,204]:
		_glow(i,x,107,21,Color("#73baa3"),.30)
		_rect(i,x-2,109,4,18,Color("#646f64"))
		_ellipse(i,x,108,4,2,Color("#9ba99a"))
		_poly(i,[[x-3,107],[x,98],[x+3,106],[x+1,110]],Color("#a8e8cb"))
	for n in range(13):
		var x:int=r.randi_range(1,319)
		var y:int=r.randi_range(148,179)
		_line(i,x,y,x+4,y+1,Color("#b3b0a2"))
		_px(i,x,y-1,Color("#c4c3b0"))

static func _volcano(i:Image,key:String) -> void:
	# Basalt canyon and a red-hot magma lake, independent geometry from the PvP arena.
	_sky(i,Color("#1b1729"),Color("#ad5643"),key)
	_mountains(i,"volcanic",112,35,Color("#492c3a"))
	_mountains(i,"volcanic2",132,65,Color("#332934"))
	_poly(i,[[205,107],[234,39],[250,27],[265,39],[293,111]],Color("#3e2e39"))
	_poly(i,[[234,39],[248,32],[261,39],[256,45],[242,46]],Color("#c76c41"))
	_line(i,249,42,253,77,Color("#e47a3c"),3)
	_glow(i,249,45,33,Color("#f18a48"),.32)
	# fortress silhouette above a broken lava bridge
	for x in [15,98,210,293]:
		_brick(i,x,49,22,76,Color("#51404a"),"volcano"+str(x))
		for q in [0,8,16]:
			_rect(i,x+q,42,5,9,Color("#51404a"))
		_window(i,x+8,68,5,10,true)
	_brick(i,0,79,320,44,Color("#4a3b47"),"volcanofortress")
	for x in range(44,280,42):
		_poly(i,[[x,120],[x,96],[x+11,88],[x+23,96],[x+23,120]],Color("#281c2b"),Color("#67505a"))
		_glow(i,x+12,113,15,Color("#d9773e"),.24)
	# lava fissures and raised basalt platforms
	_rect(i,0,127,320,53,Color("#ad4b31"))
	_poly(i,[[0,144],[52,130],[116,136],[145,148],[198,142],[246,135],[320,141],[320,159],[241,154],[198,165],[140,169],[74,151],[0,162]],Color("#e88638"))
	_poly(i,[[0,148],[50,136],[111,141],[147,153],[196,148],[251,141],[320,147],[320,151],[249,148],[198,156],[144,162],[78,146],[0,154]],Color("#ffb74b"))
	_poly(i,[[0,123],[78,120],[119,128],[136,140],[109,156],[36,160],[0,153]],Color("#3f3542"),Color("#241d2c"))
	_poly(i,[[320,122],[246,120],[204,128],[184,142],[211,156],[283,162],[320,153]],Color("#3f3542"),Color("#241d2c"))
	_poly(i,[[0,137],[70,133],[108,138],[117,146],[62,150],[0,145]],Color("#68505a"))
	_poly(i,[[320,136],[258,132],[216,139],[203,146],[262,153],[320,145]],Color("#68505a"))
	# center basalt bridge stones for combat
	for n in range(11):
		var x:int=55+n*21
		_poly(i,[[x,151],[x+9,146],[x+24,148],[x+29,156],[x+22,165],[x+3,165]],Color("#584853"),Color("#302831"))
		_line(i,x+6,150,x+21,150,Color("#87605c"))
	var r:RandomNumberGenerator=_rng("lava"+key)
	for n in range(55):
		_px(i,r.randi_range(0,319),r.randi_range(7,166),Color("#f4a45f").darkened(r.randf_range(.05,.4)))
	for x in [6,313]:
		_glow(i,x,134,36,Color("#ea7e42"),.34)
		_poly(i,[[x-7,135],[x-3,112],[x,121],[x+6,99],[x+10,135]],Color("#ffad51"),Color("#c0633b"))

static func _dragon_lair(i:Image,key:String) -> void:
	# Ancient beast's cavern with teeth of stone, treasure heaps, skulls and dragon altar.
	_sky(i,Color("#13131e"),Color("#75505a"),key)
	_ellipse(i,160,68,63,53,Color("#513a48"))
	_ellipse(i,160,72,48,42,Color("#342a40"))
	_poly(i,[[0,0],[320,0],[320,27],[276,16],[249,41],[207,24],[177,37],[151,16],[107,45],[76,26],[32,50],[0,31]],Color("#282333"))
	var r:RandomNumberGenerator=_rng("dragonroom"+key)
	for n in range(19):
		var x:int=r.randi_range(-6,323)
		var h:int=r.randi_range(16,54)
		_poly(i,[[x-12,0],[x+10,0],[x+3,h],[x-1,h+8]],Color("#433342"),Color("#231e2b"))
		_line(i,x-8,0,x-1,h,Color("#604757"))
	for x in [0,20,43,276,302,320]:
		var h:int=r.randi_range(60,106)
		_poly(i,[[x-20,129],[x-14,129-h/2],[x+4,129-h],[x+14,129-h/2],[x+26,129]],Color("#4a3749"),Color("#241f2d"))
		_line(i,x+4,129-h,x+15,127,Color("#735362"))
	# Ancient runic altar central, backed by ominous horn shapes.
	_poly(i,[[105,126],[113,95],[129,71],[145,76],[160,65],[175,76],[191,71],[207,95],[215,126]],Color("#5a414d"),Color("#291e30"))
	_poly(i,[[122,115],[130,92],[160,83],[190,92],[198,115]],Color("#37273a"),Color("#8b6667"))
	_poly(i,[[128,111],[138,94],[160,88],[182,94],[192,111]],Color("#9f5247"),Color("#dd8a59"))
	_ellipse(i,160,103,17,9,Color("#ffb26d"))
	_ellipse(i,160,103,11,6,Color("#57374b"))
	_ellipse(i,160,103,4,6,Color("#e5c15a"))
	_glow(i,160,103,46,Color("#f39c56"),.31)
	_poly(i,[[121,92],[103,75],[110,56],[114,76],[136,85]],Color("#b3a18a"),Color("#493c41"))
	_poly(i,[[199,92],[217,75],[210,56],[206,76],[184,85]],Color("#b3a18a"),Color("#493c41"))
	_rect(i,0,128,320,52,Color("#473845"))
	for n in range(290):
		var xx:int=r.randi_range(0,319)
		var yy:int=r.randi_range(129,179)
		_rect(i,xx,yy,r.randi_range(1,5),1,Color("#5e4b54").lightened(r.randf_range(-.16,.14)))
	# piles of tarnished gold and old banners create a treasure chamber.
	for cx in [32,286]:
		_ellipse(i,cx,157,34,11,Color("#725037"))
		for n in range(90):
			var x:int=cx+r.randi_range(-29,29)
			var y:int=r.randi_range(148,163)
			_rect(i,x,y,r.randi_range(2,5),2,Color("#bf8c41").lightened(r.randf_range(-.2,.35)))
		for n in range(4):
			_crystal(i,cx+r.randi_range(-22,22),151,3,r.randi_range(6,14),Color("#8eadd4"))
	_glow(i,32,151,35,Color("#b89b56"),.18)
	_glow(i,286,151,35,Color("#b89b56"),.18)
	# bones on the fringes
	for p in [[81,156],[239,166],[101,137],[223,144]]:
		_line(i,p[0]-6,p[1],p[0]+5,p[1]+4,Color("#b3a397"),2)
		_ellipse(i,p[0]-6,p[1],2,2,Color("#b8aa9a"))
		_ellipse(i,p[0]+5,p[1]+4,2,2,Color("#b8aa9a"))

static func _tower_scene(i:Image,key:String) -> void:
	# Moonlit tower crown above layers of clouds, with suspended blue sigils.
	_sky(i,Color("#14182d"),Color("#7d8ba6"),key)
	_ellipse(i,254,36,23,23,Color("#d2d3d9"))
	_ellipse(i,247,32,19,18,Color("#bfc4d2"))
	_mountains(i,"towerclouds",115,83,Color("#68788d"))
	_mountains(i,"towerclouds2",128,104,Color("#8795a7"))
	# far floating silhouettes of ancient fortifications.
	for x in [20,78,246,293]:
		_poly(i,[[x-12,104],[x+13,104],[x+5,122],[x,128],[x-7,119]],Color("#4a5269"))
		_rect(i,x-7,86,14,20,Color("#4a5269"))
		_poly(i,[[x-10,86],[x,74],[x+10,86]],Color("#41475e"))
		_px(i,x,94,Color("#d3c7a6"))
	# raised central octagonal platform with ornamental buttresses.
	_poly(i,[[0,129],[32,118],[288,118],[320,129],[320,180],[0,180]],Color("#5b6478"),Color("#252f42"))
	_poly(i,[[0,129],[42,116],[276,116],[320,129],[288,150],[32,150]],Color("#8894a8"),Color("#4d536b"))
	_brick(i,22,143,276,37,Color("#596579"),"towerplatform")
	for x in [17,290]:
		_brick(i,x,49,15,77,Color("#656f83"),"tower"+str(x))
		_rect(i,x-4,45,23,6,Color("#a4a8b7"))
		_poly(i,[[x-3,45],[x+7,28],[x+18,45]],Color("#4a5672"),Color("#2c3446"))
		_crystal(i,x+8,38,5,13,Color("#89c2f0"))
		_glow(i,x+8,30,27,Color("#aac8ef"),.34)
	_ellipse(i,160,134,58,9,Color("#607eab"))
	_ellipse(i,160,134,54,7,Color("#9caabc"))
	_ellipse(i,160,134,35,5,Color("#6583b2"))
	_ellipse(i,160,134,32,4,Color("#b3bfd4"))
	for x in [106,133,187,214]:
		_poly(i,[[x,134],[x+5,132],[x+9,134],[x+5,136]],Color("#e0e5e8"))
	for j in range(8):
		var x:int=47+j*32
		_line(i,x,150,x,179,Color("#313c54"))
		_rect(i,x+1,151,2,27,Color("#8993ad"))

static func _dragon_sprite(i:Image,key:String) -> void:
	var boss:bool=key!="drake"
	var body:Color=Color("#a45a4c") if boss else Color("#72906e")
	var dark:Color=body.darkened(.42)
	var light:Color=body.lightened(.27)
	var gold:Color=Color("#e6bc74")
	var membrane:Color=Color("#71394f") if boss else Color("#426b6f")
	# sweeping tail and asymmetric webbed wings create a readable dragon silhouette.
	_poly(i,[[39,45],[18,44],[9,51],[4,62],[10,66],[21,61],[22,55],[40,58]],dark,EDGE)
	_poly(i,[[24,42],[7,18],[1,8],[2,35],[11,23],[14,41],[20,30],[26,49]],membrane,EDGE)
	_poly(i,[[32,40],[24,14],[37,2],[38,16],[47,7],[48,23],[58,18],[51,36],[42,50]],membrane,EDGE)
	for p in [[1,8],[11,23],[20,30],[24,14],[37,2],[47,7],[58,18]]:
		_line(i,p[0],p[1],32,44,light,2)
	# body, feet, exposed belly scales.
	_poly(i,[[22,41],[33,33],[47,36],[55,47],[50,59],[35,62],[24,55]],body,EDGE)
	_poly(i,[[36,39],[46,38],[51,46],[48,55],[39,59],[34,52]],Color("#c99b73"),dark)
	for y in [42,47,52,56]:
		_line(i,39,y,48,y-2,Color("#7d594f"))
	for x in [24,43]:
		_poly(i,[[x,53],[x+7,53],[x+10,63],[x+16,64],[x+16,68],[x+1,68],[x-1,61]],dark,EDGE)
		_line(i,x+11,65,x+15,66,gold)
		_px(i,x+8,67,gold)
	# neck angled forward, jaw and two horns.
	_poly(i,[[44,43],[44,27],[47,18],[57,15],[64,22],[60,37],[54,46]],body,EDGE)
	_poly(i,[[48,24],[46,11],[53,15],[56,20]],Color("#c0a184"),EDGE)
	_poly(i,[[58,19],[63,7],[67,10],[65,22]],Color("#c0a184"),EDGE)
	_poly(i,[[50,21],[61,20],[68,25],[70,31],[63,36],[54,35],[49,31]],light,EDGE)
	_poly(i,[[58,30],[69,30],[67,35],[60,39],[53,34]],dark,EDGE)
	_rect(i,57,25,6,3,EDGE)
	_rect(i,59,25,3,2,Color("#ffdc7f"))
	_px(i,67,28,EDGE)
	for p in [[57,33],[63,34],[66,32]]:
		_px(i,p[0],p[1],gold)
	# shoulder scales and back spines.
	for p in [[23,44],[27,39],[32,36],[38,35],[45,42],[45,33],[46,27]]:
		_poly(i,[[p[0],p[1]],[p[0]+3,p[1]-4],[p[0]+5,p[1]+1]],gold.darkened(.12),EDGE)
	for p in [[26,47],[29,51],[31,45],[35,53],[45,38],[49,30],[52,25]]:
		_px(i,p[0],p[1],light)
	if boss:
		_ellipse(i,56,30,3,2,Color("#e47957"))

static func _golem_sprite(i:Image,key:String) -> void:
	var fire:bool=key=="sentinel"
	var rock:Color=Color("#776064") if fire else Color("#667783")
	var crystal:Color=Color("#f19a58") if fire else Color("#73c5df")
	var shade:Color=rock.darkened(.42)
	var glint:Color=rock.lightened(.24)
	for x in [15,42]:
		_poly(i,[[x,46],[x+14,45],[x+17,58],[x+14,67],[x-3,67],[x-5,59]],rock,EDGE)
		_poly(i,[[x-2,58],[x+14,57],[x+12,63],[x-1,64]],glint,shade)
	_poly(i,[[22,20],[32,13],[44,14],[51,23],[49,45],[40,53],[25,49],[19,38]],rock,EDGE)
	_poly(i,[[25,24],[34,20],[42,24],[43,34],[35,42],[27,36]],shade,EDGE)
	_crystal(i,35,37,5,12,crystal)
	for j in 2:
		var x:int=7 if j==0 else 47
		_poly(i,[[x,24],[x+10,18],[x+18,25],[x+16,40],[x+11,47],[x,44],[x-3,32]],rock,EDGE)
		_poly(i,[[x+1,25],[x+10,21],[x+15,25],[x+11,31],[x+1,32]],glint,shade)
		_poly(i,[[x,42],[x+10,41],[x+16,50],[x+12,57],[x,57],[x-3,50]],rock,EDGE)
		_line(i,x+1,47,x+10,46,glint,2)
		_crystal(i,x+8,25,3,10,crystal)
	_poly(i,[[27,5],[34,1],[43,4],[46,15],[42,23],[31,23],[24,16]],rock,EDGE)
	_poly(i,[[27,7],[34,4],[41,7],[43,14],[30,14]],glint,shade)
	_rect(i,29,14,5,3,EDGE)
	_rect(i,38,14,5,3,EDGE)
	_rect(i,30,14,3,2,crystal)
	_rect(i,39,14,3,2,crystal)
	_line(i,33,20,41,20,shade,2)
	for p in [[23,35],[46,32],[20,60],[49,62]]:
		_line(i,p[0],p[1],p[0]+3,p[1]+4,crystal,1)

static func _skeleton_sprite(i:Image) -> void:
	var bone:Color=Color("#d2cbb4")
	var shade:Color=Color("#8b8b82")
	var metal:Color=Color("#655b63")
	for x in [29,41]:
		_line(i,x,40,x-4 if x<35 else x+4,55,EDGE,5)
		_line(i,x,40,x-4 if x<35 else x+4,55,bone,3)
		_line(i,x-4 if x<35 else x+4,55,x-5 if x<35 else x+5,66,EDGE,5)
		_line(i,x-4 if x<35 else x+4,55,x-5 if x<35 else x+5,66,bone,3)
		_rect(i,x-7 if x<35 else x+2,65,8,3,shade)
	_line(i,35,20,35,46,EDGE,6)
	_line(i,35,20,35,46,bone,3)
	for y in [25,30,35]:
		_poly(i,[[26,y],[29,y-2],[40,y-2],[44,y],[41,y+3],[29,y+3]],bone,EDGE)
		_rect(i,33,y,5,2,shade)
	_poly(i,[[26,41],[34,43],[44,41],[41,49],[35,47],[29,49]],bone,EDGE)
	# shoulder, bony arms with sword and battered rusty shield.
	_line(i,27,24,21,34,EDGE,5)
	_line(i,27,24,21,34,bone,3)
	_line(i,21,34,13,42,bone,3)
	_line(i,44,24,52,34,EDGE,5)
	_line(i,44,24,52,34,bone,3)
	_line(i,52,34,56,43,bone,3)
	_poly(i,[[24,10],[29,5],[40,5],[46,11],[44,22],[39,26],[30,25],[25,20]],bone,EDGE)
	_rect(i,28,14,6,4,EDGE)
	_rect(i,37,14,6,4,EDGE)
	_px(i,31,15,Color("#a1c8b3"))
	_px(i,39,15,Color("#a1c8b3"))
	_rect(i,34,19,3,3,EDGE)
	_rect(i,29,23,13,2,shade)
	for x in range(31,42,3):
		_px(i,x,23,bone)
	_poly(i,[[8,28],[15,26],[22,30],[23,42],[16,49],[8,44]],metal,EDGE)
	_line(i,14,30,16,44,Color("#b69463"),2)
	_line(i,10,36,20,36,Color("#b69463"),2)
	_poly(i,[[53,41],[55,20],[62,10],[65,10],[64,25],[58,42]],shade,EDGE)
	_line(i,61,13,57,37,bone,1)
	_line(i,51,42,61,44,Color("#ab8156"),2)

static func _fire_sprite(i:Image,key:String) -> void:
	var boss:bool=key=="fire_boss"
	var hot:Color=Color("#f5a251")
	var core:Color=Color("#ffdf88")
	var base:Color=Color("#c55948")
	var rock:Color=Color("#513b49")
	# Fire wreath and elemental body, legs dissolve into flame.
	for p in [[10,49],[20,28],[27,15],[47,13],[57,28],[64,50],[36,6]]:
		var x:int=p[0]
		var y:int=p[1]
		_poly(i,[[x-7,y+11],[x-5,y],[x+1,y-8],[x+3,y],[x+7,y+11],[x+1,y+16]],base,rock)
		_poly(i,[[x-3,y+10],[x,y-2],[x+3,y+10],[x,y+13]],hot)
	_poly(i,[[23,23],[33,18],[43,19],[51,27],[48,46],[44,51],[50,65],[42,63],[34,69],[26,64],[17,65],[25,49],[21,33]],rock,EDGE)
	_poly(i,[[28,26],[35,22],[44,27],[43,39],[35,48],[27,39]],base,EDGE)
	_poly(i,[[31,29],[35,25],[40,30],[39,39],[35,43],[31,38]],hot,core)
	_poly(i,[[17,28],[24,26],[25,37],[17,46],[11,44],[10,34]],rock,EDGE)
	_poly(i,[[46,27],[55,29],[62,41],[57,46],[49,40]],rock,EDGE)
	_poly(i,[[27,12],[31,7],[41,7],[46,14],[44,23],[37,28],[29,23]],rock,EDGE)
	_poly(i,[[28,13],[24,2],[33,8],[39,8],[48,2],[46,17]],base,EDGE)
	_rect(i,29,15,5,3,core)
	_rect(i,39,15,5,3,core)
	_line(i,33,23,41,23,hot,2)
	if boss:
		_poly(i,[[14,26],[24,20],[31,26],[28,32],[18,34]],Color("#985044"),EDGE)
		_poly(i,[[43,25],[52,19],[61,25],[60,33],[46,34]],Color("#985044"),EDGE)
		_line(i,52,44,60,8,Color("#734b39"),3)
		_poly(i,[[52,11],[59,2],[65,3],[69,12],[63,20],[56,17]],base,EDGE)
		_poly(i,[[57,10],[61,5],[65,11],[62,17]],hot,core)

## Subtle, high-resolution material variation. The final texture itself is still nearest-filtered.
static func _surface_detail(src:Image,w:int,h:int,key:String, land:bool, strength:float) -> Image:
	var i:Image=src.duplicate()
	i.resize(w,h,Image.INTERPOLATE_LANCZOS)
	var noise:=FastNoiseLite.new()
	noise.seed=hash(key)
	noise.frequency=.041 if land else .07
	noise.fractal_octaves=3
	var inv:float=1.0/float(h)
	for y in h:
		for x in w:
			var p:Color=i.get_pixel(x,y)
			if p.a<.02:
				continue
			var n:float=noise.get_noise_2d(float(x),float(y))
			var micro:float=float((x*17+y*41+(x*y)%31)%29)/29.0-.5
			var light:float=n*strength+micro*strength*.48
			if land:
				# a cool atmospheric grade with much warmer highlights; saturation restrained.
				var shade:float=(float(y)*inv-.43)*.05
				var luminance:float=p.get_luminance()
				p=Color(p.r+shade+luminance*.025,p.g+shade*.8,p.b+shade*.4+.018,p.a)
			i.set_pixel(x,y,Color(clampf(p.r+light,0.0,1.0),clampf(p.g+light*.83,0.0,1.0),clampf(p.b+light*.71,0.0,1.0),p.a))
	return i

static func _premium_landscape(base:Image,key:String) -> Image:
	var i:Image=_surface_detail(base,960,540,key,true,.026)
	var r:RandomNumberGenerator=_rng("fine"+key)
	# Real fine-resolution surface details: no huge 4x pixels.
	var scene_light:Color=Color("#e3b486") if key in ["city","hero","town","hub","shop","packs","inventory","vip"] else Color("#91b3c9")
	if key in ["volcano","fire","boss","dragon"]:
		scene_light=Color("#e99965")
	elif key in ["crypt","grave","dungeon","forest"]:
		scene_light=Color("#8daf99")
	# soft height-dependent atmospheric haze, spot pools and bloom at selected actual light sources
	for n in range(135):
		var x:int=r.randi_range(3,956)
		var y:int=r.randi_range(40,500)
		var c:Color=i.get_pixel(x,y)
		var dx: int=r.randi_range(2,7)
		var dy: int=r.randi_range(0,2)
		if c.get_luminance()>.08:
			_line(i,x,y,x+dx,y+dy,c.lightened(.055))
	if key in ["city","hero","town","hub"]:
		# Thin roof ridges, facade texture and warm window bloom emphasize believable architecture.
		for p in [[378,423],[582,423],[480,177],[480,255],[375,243],[583,243],[120,400],[719,400]]:
			_glow(i,p[0],p[1],19,Color("#f5bf79"),.20)
		for p in [[40,390],[163,407],[260,380],[641,386],[772,405],[923,433]]:
			for j in range(7):
				var yy:int=p[1]+j*6
				_line(i,p[0]-14,yy,p[0]+28,yy,Color("#68585d").lightened(.025))
		_glow(i,714,111,135,Color("#e7bd94"),.13)
		for x in [75,199,314,689,797,878]:
			for j in range(5):
				var yy:int=356-j*12
				var xx:int=x+roundi(sin(j*.7)*7.0)
				var c:Color=i.get_pixel(clampi(xx,0,959),yy)
				_rect(i,xx,yy,3+j*3,2,c.lerp(Color("#9b96a5"),.11))
	elif key in ["mine","abandoned_mines","mines"]:
		for x in [60,117,225,276,700,756,867,921]:
			_glow(i,x,330,55,Color("#75bbd0"),.15)
	elif key in ["volcano","fire","volcanic_fortress","boss","dragon","dragon_lair"]:
		_glow(i,480,427,140,scene_light,.13)
		for n in range(70):
			var x:int=r.randi_range(5,954)
			var y:int=r.randi_range(60,504)
			if r.randf()<.17:
				_px(i,x,y,scene_light.lightened(.3))
	elif key in ["forest","dungeon","goblin","goblin_forest"]:
		for x in [160,340,520,738]:
			_glow(i,x,210,90,Color("#94b5a3"),.075)
	# Crisp small sparkles and refined vignette on the high-res texture.
	for n in range(90):
		var x:int=r.randi_range(12,948)
		var y:int=r.randi_range(13,515)
		var c:Color=i.get_pixel(x,y)
		if c.get_luminance()>.10 and c.get_luminance()<.57:
			_px(i,x,y,c.lerp(scene_light,.19))
	return i

## Faceted metal, leather and cloth using gradients and engraving inside true high-resolution silhouettes.
static func _shade_poly(i:Image,pts:Array,base:Color,hi:Color,lo:Color,seed:int=0) -> void:
	var xmin:int=10000
	var xmax:int=-10000
	var ymin:int=10000
	var ymax:int=-10000
	for q in pts:
		xmin=mini(xmin,q[0])
		xmax=maxi(xmax,q[0])
		ymin=mini(ymin,q[1])
		ymax=maxi(ymax,q[1])
	for y in range(maxi(0,ymin),mini(i.get_height()-1,ymax)+1):
		var xs:Array[float]=[]
		for n in pts.size():
			var a:Array=pts[n]
			var b:Array=pts[(n+1)%pts.size()]
			if (a[1]<=y and b[1]>y) or (b[1]<=y and a[1]>y):
				xs.append(float(a[0])+float(y-a[1])*float(b[0]-a[0])/float(b[1]-a[1]))
		xs.sort()
		for q in range(0,xs.size()-1,2):
			for x in range(maxi(0,ceili(xs[q])), mini(i.get_width()-1,floori(xs[q+1]))+1):
				var u:float=float(x-xmin)/maxf(1,xmax-xmin)
				var v:float=float(y-ymin)/maxf(1,ymax-ymin)
				var g:float=clampf((1-u)*.74+(1-v)*.26,0,1)
				var c:Color=base.lerp(hi,clampf((g-.35)*1.15,0,1)).lerp(lo,clampf((.56-g)*1.1,0,1))
				var flake:float=float((x*53+y*29+seed+(x*y)%17)%23)/23.0-.5
				c=Color(c.r+flake*.035,c.g+flake*.032,c.b+flake*.028,c.a)
				i.set_pixel(x,y,c)
	for n in pts.size():
		var a:Array=pts[n]
		var b:Array=pts[(n+1)%pts.size()]
		_line(i,a[0],a[1],b[0],b[1],EDGE,1)
		if b[1]-a[1]>4 and b[0]-a[0]<10:
			_line(i,a[0]+1,a[1]+1,b[0]+1,b[1]-1,base.lerp(hi,.35))

static func _premium_hero(key:String,skin:int) -> Image:
	var i:Image=_img(192,192)
	var r:RandomNumberGenerator=_rng("hero"+key+str(skin))
	var steel:Color=Color("#86949c")
	var shine:Color=Color("#dae1db")
	var steel_dark:Color=Color("#303e4d")
	var brass:Color=Color("#bc955d")
	var gold:Color=Color("#f2d6a0")
	var leather:Color=Color("#72513e")
	var dark:Color=Color("#181d2b")
	var textile:Color=Color(["#6f353c","#384b61","#405746","#66506e"][posmod(skin,4)])
	if key=="mage":
		textile=Color(["#415972","#56496b","#355d63","#554a72"][posmod(skin,4)])
	elif key=="assassin":
		textile=Color(["#333c4c","#3b4a57","#414e4c","#4d3e51"][posmod(skin,4)])
	var flesh:Color=Color(["#bc956e","#a97a58","#d1aa88","#926554"][posmod(skin,4)])
	# Full-height proportion and a readable silhouette. Rear cape frames the armour rather than becoming the entire figure.
	_shade_poly(i,[[76,49],[112,50],[132,102],[139,166],[125,182],[101,169],[74,181],[51,169],[61,99]],textile,textile.lightened(.28),dark,5)
	for pts in [[[76,55],[69,103],[61,163]],[[86,59],[82,118],[72,174]],[[110,55],[118,98],[127,171]],[[101,64],[102,121],[108,170]]]:
		for n in range(pts.size()-1):
			_line(i,pts[n][0],pts[n][1],pts[n+1][0],pts[n+1][1],textile.darkened(.32),3)
	if key!="mage":
		# tapered legs, knee plates and segmented leather greaves
		_shade_poly(i,[[74,105],[96,108],[94,137],[86,169],[70,174],[64,163],[66,133]],steel_dark,steel,Color("#171c2a"),7)
		_shade_poly(i,[[101,107],[118,107],[125,137],[129,164],[125,175],[106,175],[105,153],[99,137]],steel_dark,steel,Color("#171c2a"),8)
		for x in [69,106]:
			_shade_poly(i,[[x,135],[x+17,132],[x+21,145],[x+12,154],[x,147]],steel,shine,steel_dark)
			_line(i,x+3,137,x+12,135,brass,2)
			_shade_poly(i,[[x+2,151],[x+13,152],[x+18,172],[x+21,178],[x+20,184],[x-3,184],[x-5,177]],steel_dark,steel,Color("#111624"))
			_line(i,x,160,x+14,158,brass,2)
			_line(i,x,170,x+16,168,steel,2)
			_line(i,x-3,181,x+17,181,shine.darkened(.26))
	else:
		_shade_poly(i,[[75,101],[116,100],[123,134],[132,177],[118,184],[62,184],[55,175],[67,137]],textile,textile.lightened(.24),dark,8)
		for x in [71,85,101,115]:
			_line(i,x,114,x+(x-93)/3,177,textile.darkened(.45),4)
			_line(i,x+1,116,x+(x-93)/3+2,176,textile.lightened(.14))
		_shade_poly(i,[[84,112],[102,112],[109,178],[77,178]],textile.darkened(.05),textile.lightened(.3),dark)
		_line(i,81,174,105,174,brass,2)
		_line(i,64,179,128,179,brass,2)
	# central body
	if key=="warrior":
		_shade_poly(i,[[74,48],[86,40],[104,40],[119,48],[122,69],[113,96],[109,110],[84,110],[76,93],[68,67]],steel,shine,steel_dark,4)
		_shade_poly(i,[[80,50],[94,45],[110,50],[113,64],[103,75],[89,76],[78,64]],steel,shine,steel_dark,7)
		_line(i,95,48,96,74,brass,2)
		_line(i,82,57,90,66,shine,2)
		_line(i,108,57,100,66,steel_dark,2)
		for y in [78,84,90,96]:
			_shade_poly(i,[[79,y],[110,y],[108,y+6],[84,y+7]],steel.darkened(.13),shine.darkened(.1),steel_dark)
		for x in [70,112]:
			var p:Array=[[x-10,52],[x-1,45],[x+10,47],[x+15,55],[x+10,69],[x-6,68],[x-12,61]]
			_shade_poly(i,p,steel,shine,steel_dark)
			_line(i,x-6,52,x+6,49,brass,3)
			_line(i,x-7,65,x+8,67,brass,2)
			for k in range(4):
				_px(i,x-3+k*3,60+k%2,gold)
	elif key=="assassin":
		_shade_poly(i,[[72,47],[86,40],[106,40],[118,49],[124,66],[114,88],[109,109],[83,109],[75,86],[65,62]],textile,textile.lightened(.38),dark)
		_shade_poly(i,[[77,48],[88,45],[109,74],[105,85],[81,65]],leather,brass,dark)
		_line(i,78,50,106,82,brass,2)
		_shade_poly(i,[[105,47],[113,52],[86,83],[80,77]],textile.darkened(.2),textile.lightened(.2),dark)
		for x in [70,115]:
			_shade_poly(i,[[x-9,51],[x+3,43],[x+12,52],[x+8,64],[x-3,66]],steel_dark,steel,textile.darkened(.4))
			_line(i,x-4,53,x+6,49,brass,2)
		_line(i,86,87,108,85,leather,4)
	else:
		_shade_poly(i,[[75,46],[86,38],[104,38],[117,46],[126,62],[116,87],[111,111],[80,111],[73,86],[65,61]],textile,textile.lightened(.35),dark)
		_shade_poly(i,[[83,44],[96,42],[108,44],[104,96],[88,96]],textile.lightened(.16),textile.lightened(.45),dark)
		_line(i,83,44,89,101,brass,3)
		_line(i,109,45,103,101,brass,3)
		for y in [52,65,78,91]:
			_poly(i,[[95,y-3],[99,y],[95,y+3],[91,y]],brass,EDGE)
	# The belt with brass buckle, layered leather straps.
	_shade_poly(i,[[79,101],[113,100],[115,109],[80,111]],leather,brass,Color("#33232c"))
	_rect(i,94,100,10,9,brass)
	_rect(i,96,102,6,5,dark)
	_rect(i,99,102,2,5,gold)
	for x in [83,108]:
		_px(i,x,105,gold)
	# Sleeves, gauntlets and hands.
	for j in 2:
		var x:int=65 if j==0 else 116
		var m:int=-1 if j==0 else 1
		var arm_c:Color=steel if key=="warrior" else textile
		_shade_poly(i,[[x-8,67],[x+6,63],[x+9*m,83],[x+14*m,99],[x+8*m,109],[x-1*m,106],[x-8*m,87]],arm_c,arm_c.lightened(.32),dark)
		_shade_poly(i,[[x+4*m,87],[x+14*m,84],[x+19*m,98],[x+13*m,108],[x+5*m,102]],steel_dark if key!="mage" else textile,steel if key!="mage" else textile.lightened(.32),dark)
		_line(i,x+4*m,89,x+13*m,86,brass,2)
		_shade_poly(i,[[x+8*m,103],[x+17*m,102],[x+20*m,109],[x+14*m,116],[x+7*m,110]],leather,leather.lightened(.36),dark)
	# Neck and small head, stronger adult proportions.
	_shade_poly(i,[[86,37],[105,37],[106,45],[85,46]],flesh,flesh.lightened(.20),Color("#614137"))
	if key=="warrior":
		_shade_poly(i,[[81,18],[89,11],[103,11],[113,19],[113,36],[107,45],[87,43],[80,34]],steel_dark,steel,Color("#141b29"))
		_shade_poly(i,[[83,22],[89,13],[102,14],[110,22],[109,29],[84,29]],steel,shine,steel_dark)
		_line(i,89,15,102,17,shine,2)
		_line(i,85,23,108,23,brass,2)
		_poly(i,[[82,28],[111,28],[109,35],[101,39],[89,37],[84,34]],dark,EDGE)
		_rect(i,88,30,7,2,Color("#c7c28e"))
		_rect(i,102,30,6,2,Color("#c7c28e"))
		_poly(i,[[97,26],[101,26],[100,39],[98,43],[96,41]],brass,EDGE)
		_poly(i,[[92,11],[96,4],[101,6],[103,12]],textile,EDGE)
		_line(i,98,7,101,11,gold)
	elif key=="assassin":
		_shade_poly(i,[[78,23],[83,13],[92,7],[105,11],[117,24],[112,39],[103,44],[86,42],[76,33]],textile,textile.lightened(.28),Color("#111725"))
		_poly(i,[[83,24],[92,16],[103,18],[110,24],[107,34],[100,37],[87,34]],Color("#141824"),EDGE)
		_shade_poly(i,[[87,25],[96,21],[105,25],[104,31],[90,31]],flesh,flesh.lightened(.18),Color("#614038"))
		_rect(i,90,26,4,2,Color("#b7c8b7"))
		_rect(i,101,26,4,2,Color("#b7c8b7"))
		_px(i,92,26,Color("#142025"))
		_px(i,103,26,Color("#142025"))
		_shade_poly(i,[[85,31],[107,31],[104,41],[96,44],[86,40]],textile.darkened(.16),textile.lightened(.14),dark)
		_line(i,83,20,90,12,textile.lightened(.32),2)
	else:
		_shade_poly(i,[[82,24],[89,16],[103,16],[111,24],[108,37],[100,44],[88,40]],flesh,flesh.lightened(.35),Color("#725044"))
		_line(i,87,25,94,24,Color("#69574d"),2)
		_line(i,101,25,107,26,Color("#69574d"),2)
		_rect(i,89,26,4,2,dark)
		_rect(i,102,26,4,2,dark)
		_poly(i,[[97,25],[100,32],[96,33]],flesh.lightened(.21))
		_shade_poly(i,[[84,32],[89,35],[96,34],[103,35],[109,32],[105,43],[99,49],[90,45]],Color("#9c9b9b"),Color("#dfdfc9"),Color("#514b4c"))
		_line(i,91,36,97,46,Color("#c0c2b9"),2)
		_shade_poly(i,[[73,22],[85,17],[91,7],[99,2],[103,12],[113,17],[123,23],[116,26],[78,26]],textile,textile.lightened(.32),dark)
		_line(i,84,20,112,20,brass,3)
		_rect(i,96,17,4,4,gold)
	# Individually designed silhouettes and weapons.
	if key=="warrior":
		_shade_poly(i,[[40,74],[58,68],[75,75],[80,92],[76,119],[60,137],[42,126],[33,109],[33,89]],steel_dark,steel,Color("#111723"))
		_shade_poly(i,[[40,81],[58,75],[71,82],[74,96],[69,118],[59,128],[46,120],[40,106]],steel,shine,steel_dark)
		_line(i,40,81,58,75,brass,3)
		_line(i,58,75,71,82,brass,3)
		_line(i,40,111,59,129,brass,2)
		_poly(i,[[57,83],[63,93],[67,108],[59,120],[49,110],[52,94]],brass,EDGE)
		_poly(i,[[57,87],[61,102],[58,116],[54,103]],gold,steel_dark)
		for p in [[44,85],[69,85],[42,105],[71,105],[58,124]]:
			_ellipse(i,p[0],p[1],2,2,steel_dark)
			_px(i,p[0]-1,p[1]-1,shine)
		_line(i,132,111,138,129,leather,7)
		_line(i,131,112,143,107,brass,5)
		_shade_poly(i,[[129,108],[137,59],[150,18],[157,10],[159,24],[152,64],[142,109]],steel,shine,steel_dark)
		_line(i,153,23,136,104,shine,2)
		_line(i,149,35,141,83,steel_dark,2)
		_line(i,129,109,145,106,brass,4)
		_ellipse(i,137,129,4,3,brass)
	elif key=="assassin":
		_shade_poly(i,[[51,107],[44,111],[20,139],[22,145],[39,137],[58,116]],steel,shine,steel_dark)
		_line(i,22,141,49,111,shine,1)
		_line(i,48,106,59,117,brass,3)
		_line(i,51,110,58,103,leather,4)
		_shade_poly(i,[[139,106],[144,98],[168,79],[168,88],[157,109],[145,116]],steel,shine,steel_dark)
		_line(i,145,111,165,83,shine,2)
		_line(i,136,106,147,118,brass,3)
		# scarf tails, more motion in the stance.
		_shade_poly(i,[[83,37],[68,38],[49,45],[40,56],[57,53],[70,50],[87,43]],textile,textile.lightened(.25),dark)
	else:
		_line(i,143,180,146,29,EDGE,8)
		_line(i,143,180,146,29,leather,5)
		_line(i,142,172,145,34,brass,2)
		_rect(i,141,108,9,4,brass)
		_rect(i,141,144,9,3,brass)
		_shade_poly(i,[[134,28],[136,13],[146,4],[158,12],[161,27],[151,40],[140,39]],steel_dark,steel,Color("#172538"))
		_shade_poly(i,[[140,20],[146,8],[155,19],[151,32],[143,33]],Color("#78b9d1"),Color("#d8f6f7"),Color("#2b5775"))
		_line(i,146,11,149,28,Color("#d8f6f7"),2)
		_line(i,134,25,141,34,brass,3)
		_line(i,158,24,151,35,brass,3)
		_rect(i,138,38,16,3,brass)
		# embroidered robe trim
		for x in range(69,127,7):
			_poly(i,[[x,178],[x+2,175],[x+4,178],[x+2,181]],gold)
	# Glints and fabric grain on stable materials; no extra silhouette points.
	for n in range(105):
		var x:int=r.randi_range(50,139)
		var y:int=r.randi_range(25,176)
		var c:Color=i.get_pixel(x,y)
		if c.a>.99 and c.get_luminance()>.22:
			_px(i,x,y,c.lightened(.085))
	return i

## High-resolution city and arena: original environment paintings constructed in the runtime at 960 x 540.
static func _painted_sky(i:Image,key:String, hue:Color) -> void:
	var noise:=FastNoiseLite.new()
	noise.seed=hash(key)
	noise.frequency=.012
	noise.fractal_octaves=4
	var star_rng:RandomNumberGenerator=_rng("stars"+key)
	for y in range(540):
		var h:float=float(y)/540.0
		for x in range(960):
			var warm:float=exp(-pow((float(y)-245.0)/130.0,2.0))*exp(-pow((float(x)-610.0)/460.0,2.0))
			var c:Color=Color("#101b32").lerp(Color("#556785"),clampf(h*1.25,0,1))
			c=c.lerp(hue,warm*.54)
			var n:float=noise.get_noise_2d(float(x)*.52,float(y)*2.1)
			var cloud:float=smoothstep(.04,.44,n)*clampf((330.0-y)/275.0,0.0,1.0)
			c=c.lerp(Color("#28334d"),cloud*.54)
			var under:float=smoothstep(.05,.4,n)*warm*.18
			c=c.lerp(hue,under)
			i.set_pixel(x,y,c)
	for n in range(98):
		var x:int=star_rng.randi_range(0,959)
		var y:int=star_rng.randi_range(0,175)
		var col:Color=i.get_pixel(x,y)
		_px(i,x,y,col.lightened(star_rng.randf_range(.11,.35)))
	_glow(i,692,127,99,Color("#d5b9ab"),.18)
	_ellipse(i,692,127,23,23,Color("#e0c3aa"))
	_ellipse(i,686,123,20,20,Color("#e6d1bc"))
	_ellipse(i,701,135,13,13,Color("#d8b7a2"))

static func _fine_mountains(i:Image,key:String,y:int,h:int,c:Color) -> void:
	var r:RandomNumberGenerator=_rng(key)
	var pts:Array=[[0,540]]
	var left:int=0
	while left<990:
		var peak_x:int=left+r.randi_range(13,42)
		var peak_y:int=y-r.randi_range(h/2,h)
		pts.append([left,y+r.randi_range(-15,18)])
		pts.append([peak_x,peak_y])
		pts.append([peak_x+12,peak_y+r.randi_range(11,28)])
		pts.append([peak_x+24,y-r.randi_range(3,h/2)])
		left=peak_x+r.randi_range(35,70)
	pts.append([960,540])
	_poly(i,pts,c)
	for n in range(2,pts.size()-1,4):
		var p:Array=pts[n]
		if p[0]>960:
			break
		_poly(i,[[p[0],p[1]],[p[0]+16,p[1]+24],[p[0]+44,y+8],[p[0]+16,y+11]],c.lightened(.12))
		_line(i,p[0],p[1],p[0]+14,p[1]+23,c.lightened(.24))

static func _facade(i:Image,x:int,y:int,w:int,h:int,c:Color,key:String) -> void:
	_shade_poly(i,[[x,y],[x+w,y],[x+w,y+h],[x,y+h]],c,c.lightened(.18),c.darkened(.22),hash(key))
	var r:RandomNumberGenerator=_rng(key)
	for yy in range(y+5,y+h-2,10):
		_line(i,x,yy,x+w-1,yy,c.darkened(.15))
		var off:int=7 if ((yy-y)/10)%2==0 else 0
		for xx in range(x+off,x+w-3,18):
			_line(i,xx,yy,xx,mini(y+h-1,yy+9),c.darkened(.12))
			_line(i,xx+1,yy+1,xx+1,mini(y+h-1,yy+8),c.lightened(.06))
	for n in range(int(w*h/21)):
		var xx:int=r.randi_range(x,x+w-1)
		var yy:int=r.randi_range(y,y+h-1)
		_rect(i,xx,yy,r.randi_range(1,5),1,c.lightened(r.randf_range(-.08,.1)))
	_rect(i,x,y,3,h,c.darkened(.28))
	_rect(i,x+w-3,y,3,h,c.lightened(.11))

static func _gothic_window(i:Image,x:int,y:int,w:int,h:int,lit:bool,c:Color) -> void:
	var arch:Array=[[x-2,y+5],[x+w/2,y-2],[x+w+2,y+5],[x+w+2,y+h+2],[x-2,y+h+2]]
	_poly(i,arch,c.darkened(.2))
	var inside:Array=[[x,y+6],[x+w/2,y],[x+w,y+6],[x+w,y+h],[x,y+h]]
	_poly(i,inside,Color("#1a2636"),Color("#0d1728"))
	_line(i,x-1,y+5,x+w/2,y-1,c.lightened(.21))
	_line(i,x-1,y+5,x-1,y+h,c.lightened(.05))
	_line(i,x+w,y+h,x,y+h,c.darkened(.35))
	if lit:
		_glow(i,x+w/2,y+h/2,maxi(8,w*2),Color("#edb973"),.26)
		_poly(i,[[x+2,y+7],[x+w/2,y+3],[x+w-2,y+7],[x+w-2,y+h-1],[x+2,y+h-1]],Color("#b98550"))
		_rect(i,x+3,y+8,w-5,h-10,Color("#d99b59"))
		_line(i,x+w/2,y+4,x+w/2,y+h,Color("#68503c"),2)
		_line(i,x+1,y+h/2,x+w,y+h/2,Color("#74533b"),2)
		_px(i,x+3,y+7,Color("#f8d59b"))

static func _spire(i:Image,x:int,y:int,w:int,h:int,c:Color,roof:Color,key:String) -> void:
	# Round/tall fortress tower; asymmetric roof ridges, buttresses and glowing tiers.
	var side:int=maxi(8,w/4)
	_poly(i,[[x+w,y],[x+w+side,y+12],[x+w+side,y+h-4],[x+w,y+h]],c.darkened(.36),Color("#253045"))
	_facade(i,x,y,w,h,c,key)
	for r in range(y+16,y+h-24,33):
		_gothic_window(i,x+w/2-7,r,14,20,(r+y)%3!=0,c)
	for r in [y+3,y+h-17]:
		_rect(i,x-4,r,w+8,5,c.lightened(.2))
		_rect(i,x-4,r+4,w+8,2,c.darkened(.28))
	_shade_poly(i,[[x-9,y],[x+w/2,y-h/2],[x+w+side+6,y+5],[x+w/2,y+10]],roof,roof.lightened(.27),roof.darkened(.28),hash(key))
	# Roof seams form a tiny tiled canopy.
	for p in range(5,w,8):
		var a:Vector2=Vector2(x+w/2,y-h/2)
		var b:Vector2=Vector2(x+p,y)
		_line(i,roundi(a.x),roundi(a.y),roundi(b.x),roundi(b.y),roof.darkened(.30))
	_line(i,x+w/2,y-h/2-12,x+w/2,y-h/2,Color("#c8b089"),2)
	_poly(i,[[x+w/2,y-h/2-11],[x+w/2+13,y-h/2-7],[x+w/2,y-h/2-2]],Color("#ac6655"),Color("#66444c"))

static func _manor(i:Image,x:int,y:int,w:int,h:int,c:Color,roof:Color,key:String, foreground:bool=false) -> void:
	var side:int=maxi(14,w/3)
	# Real front and visible side facades in the same consistent lighting.
	_shade_poly(i,[[x+w,y],[x+w+side,y-11],[x+w+side,y+h-9],[x+w,y+h]],c.darkened(.28),c.darkened(.08),c.darkened(.45),hash(key))
	_facade(i,x,y,w,h,c,key)
	_poly(i,[[x-5,y],[x+w/2,y-h/2],[x+w+side+5,y-11],[x+w,y+1]],roof,Color("#222538"))
	_shade_poly(i,[[x-5,y],[x+w/2,y-h/2],[x+w,y+1]],roof,roof.lightened(.27),roof.darkened(.22))
	_shade_poly(i,[[x+w/2,y-h/2],[x+w/2+side,y-h/2-11],[x+w+side+5,y-11],[x+w,y+1]],roof.darkened(.13),roof.lightened(.10),roof.darkened(.32))
	for yy in range(y-h/2+9,y-2,6):
		var spread:int=roundi(float(yy-(y-h/2))*float(w)/float(h))
		_line(i,x+w/2-spread,yy,x+w/2+spread,yy,roof.darkened(.22))
		_line(i,x+w/2-spread,yy+1,x+w/2+spread,yy+1,roof.lightened(.10))
	_line(i,x+w/2,y-h/2,x+w/2+side,y-h/2-11,roof.lightened(.16),2)
	for xx in range(x+9,x+w-13,23):
		_gothic_window(i,xx,y+12,11,18,true,c)
		if h>77:
			_gothic_window(i,xx,y+44,11,18,(xx/9)%3!=0,c)
	_gothic_window(i,x+w/2-8,y+h-27,16,27,false,c)
	_rect(i,x,y+h-4,w,4,c.darkened(.32))
	# Raking half-timber supports and lintels.
	if foreground:
		_line(i,x+2,y+6,x+w-2,y+6,Color("#51404b"),4)
		_line(i,x+2,y+h/2,x+w-2,y+h/2,Color("#51404b"),3)
		for xx in [x+4,x+w/2,x+w-5]:
			_line(i,xx,y+7,xx,y+h-5,Color("#4a3c48"),4)
			_line(i,xx+2,y+8,xx+2,y+h-5,Color("#8c7064"),1)

static func _painterly_city(key:String) -> Image:
	var i:Image=_img(960,540)
	_painted_sky(i,"city_painted",Color("#b78b85"))
	_fine_mountains(i,"horizon_city1",295,115,Color("#3a4864"))
	_fine_mountains(i,"horizon_city2",334,100,Color("#263b54"))
	var r:RandomNumberGenerator=_rng("citadel-city")
	# Layered valley city and silhouettes in the mist.
	for n in range(40):
		var x:int=n*25-14
		var y:int=r.randi_range(258,336)
		var w:int=r.randi_range(13,28)
		var col:Color=Color("#49556a").lightened(r.randf_range(-.14,.12))
		_rect(i,x,y,w,106,col)
		_poly(i,[[x-3,y],[x+w/2,y-r.randi_range(12,40)],[x+w+3,y]],Color("#293b52"))
		if n%3==0:
			_rect(i,x+w/2-1,y+8,3,6,Color("#c29f78"))
	_glow(i,476,271,141,Color("#8f8eab"),.15)
	# Main fortress with distinct asymmetric layered roofs, buttresses, a central entry and flags.
	_facade(i,315,205,335,132,Color("#626975"),"mainwall")
	_facade(i,409,163,165,155,Color("#7b7f86"),"citadel_core")
	_shade_poly(i,[[401,162],[490,97],[583,162]],Color("#564655"),Color("#8d6670"),Color("#303c52"))
	_line(i,411,163,574,163,Color("#a99b89"),3)
	for x in [423,457,492,525,555]:
		_gothic_window(i,x,186,15,32,true,Color("#827d7b"))
		_gothic_window(i,x,235,15,32,(x/7)%3!=0,Color("#827d7b"))
	_spire(i,350,181,57,147,Color("#69717f"),Color("#5e4657"),"leftcitadel")
	_spire(i,553,167,59,157,Color("#747c86"),Color("#67505e"),"rightcitadel")
	_spire(i,466,110,52,153,Color("#8a8b8b"),Color("#795760"),"mainspire")
	_spire(i,294,247,45,91,Color("#5f6675"),Color("#4c4055"),"lowerleft")
	_spire(i,641,237,45,105,Color("#5f6675"),Color("#50465a"),"lowerright")
	for x in [318,347,376,405,434,463,492,521,550,579,608,637]:
		_rect(i,x,281,18,14,Color("#737781"))
		_rect(i,x,281,18,3,Color("#a69d91"))
	_facade(i,318,294,333,57,Color("#72747f"),"castlerampart")
	_gothic_window(i,468,309,39,42,false,Color("#7c7d80"))
	_gothic_window(i,474,316,27,34,true,Color("#998b80"))
	# Leaning decorative pillars and weathered banners on rampart.
	for x in [450,514]:
		_rect(i,x,304,5,43,Color("#a3a09a"))
		_poly(i,[[x-8,292],[x+14,292],[x+14,323],[x+3,318],[x-8,325]],Color("#955851"),Color("#463644"))
		_line(i,x-7,294,x+13,294,Color("#cb9c63"),2)
		_line(i,x+3,300,x+3,312,Color("#d2ab72"),2)
	# Streets reaching the fortress, with buildings at multiple depths and amber lamps.
	_poly(i,[[0,374],[261,330],[696,330],[960,370],[960,540],[0,540]],Color("#39465b"))
	_shade_poly(i,[[453,343],[514,343],[586,401],[731,540],[155,540],[341,405]],Color("#66616b"),Color("#897a77"),Color("#3d4658"))
	for n in range(1450):
		var yy:int=r.randi_range(348,539)
		var span:int=roundi(float(yy-344)*1.3+32)
		var xx:int=r.randi_range(maxi(0,482-span),mini(959,482+span))
		var c:Color=i.get_pixel(xx,yy)
		if c.get_luminance()>.12:
			_rect(i,xx,yy,r.randi_range(2,6),1,c.lightened(r.randf_range(-.1,.11)))
	# Warm midground city houses, scaled perspective and roof/brick micro-detail.
	_manor(i,232,330,68,65,Color("#777078"),Color("#64485a"),"mid1")
	_manor(i,287,323,65,73,Color("#888073"),Color("#6c4e5e"),"mid2")
	_manor(i,618,322,76,71,Color("#7e756d"),Color("#67495b"),"mid3")
	_manor(i,690,337,69,67,Color("#726d76"),Color("#49465e"),"mid4")
	_manor(i,119,355,113,102,Color("#75645f"),Color("#553e55"),"large1",true)
	_manor(i,224,360,104,101,Color("#786d69"),Color("#694956"),"large2",true)
	_manor(i,635,359,101,105,Color("#816f65"),Color("#60435a"),"large3",true)
	_manor(i,743,351,113,106,Color("#746d7a"),Color("#52465b"),"large4",true)
	# Foreground structures frame perspective and cast deep shade.
	_manor(i,-53,357,145,181,Color("#4f4f60"),Color("#3a354e"),"foreground_left",true)
	_manor(i,876,352,133,187,Color("#484756"),Color("#373247"),"foreground_right",true)
	# Studio-quality lighting accents and signage, not pixel blobs.
	for x in [139,257,653,774]:
		_line(i,x,393,x,424,Color("#292c3b"),3)
		_line(i,x,395,x+19,395,Color("#887151"),2)
		_rect(i,x+7,402,22,15,Color("#41382f"))
		_rect(i,x+9,404,17,11,Color("#af8050"))
		_poly(i,[[x+18,405],[x+22,410],[x+18,414],[x+14,410]],Color("#edd094"),Color("#895c38"))
	for x in [332,617]:
		_line(i,x,397,x,478,Color("#343544"),4)
		_rect(i,x-7,396,14,3,Color("#908274"))
		_poly(i,[[x-7,399],[x+7,399],[x+6,413],[x-6,413]],Color("#c49a5e"),Color("#584336"))
		_rect(i,x-4,401,8,11,Color("#f4bc73"))
		_line(i,x,400,x,414,Color("#7f563a"),2)
		_glow(i,x,404,49,Color("#edb779"),.38)
		_glow(i,x,446,42,Color("#dca468"),.18)
	# small, proportional pedestrians at dusk
	for n in range(15):
		var yy:int=r.randi_range(378,512)
		var span:int=roundi(float(yy-351)*.7+25)
		var xx:int=r.randi_range(482-span,482+span)
		var h:int=6+(yy-370)/15
		var c:Color=Color(["#303b4e","#60464c","#4f5456","#624f4a"][r.randi_range(0,3)])
		_ellipse(i,xx,yy+h,4,1,Color("#3f3c47"))
		_poly(i,[[xx-2,yy+2],[xx+2,yy+2],[xx+3,yy+h],[xx-3,yy+h]],c,Color("#252937"))
		_ellipse(i,xx,yy,2,2,Color("#a68d7e"))
		_line(i,xx-2,yy+h,xx-3,yy+h+2,Color("#252937"))
		_line(i,xx+2,yy+h,xx+2,yy+h+2,Color("#252937"))
	# Market tents and a weathered central fountain flank the path, leaving room for the UI.
	_market_stall(i,188,468,68,31,Color("#834945"),"left")
	_market_stall(i,736,466,67,31,Color("#597675"),"right")
	_ellipse(i,399,460,35,10,Color("#474754"))
	_ellipse(i,399,454,34,10,Color("#a69d91"))
	_ellipse(i,399,454,29,7,Color("#536f7e"))
	_ellipse(i,399,452,11,3,Color("#869ca7"))
	_shade_poly(i,[[391,452],[394,431],[405,431],[407,452]],Color("#85878c"),Color("#c1bab0"),Color("#555866"))
	_ellipse(i,399,431,14,4,Color("#a7a5a0"))
	_line(i,399,426,399,434,Color("#c7dce0"),2)
	for x in [388,394,403,410]:
		_line(i,399,428,x,451,Color("#a5bac4"))
	_glow(i,399,452,24,Color("#83b1c8"),.20)
	# final subtle haze bloom and near/edge framing
	_glow(i,480,250,140,Color("#cdc0bd"),.07)
	for y in range(540):
		for x in range(960):
			var edge:float=maxf(absf(float(x-480))/480.0,absf(float(y-270))/270.0)
			if edge>.75:
				var p:Color=i.get_pixel(x,y)
				i.set_pixel(x,y,p.darkened((edge-.75)*.68))
	return i

static func _painterly_arena(key:String) -> Image:
	var i:Image=_img(960,540)
	_painted_sky(i,"arena_painted",Color("#997687"))
	_fine_mountains(i,"arena_cliffs",280,142,Color("#33425b"))
	_fine_mountains(i,"arena_cliffs2",350,90,Color("#324151"))
	# Dim concentric amphitheater surrounding open center with tall heroic architecture.
	_facade(i,0,231,960,125,Color("#585d6d"),"arena_midwall")
	# Lower colonnade tiled by distinct arches with stone voussoir details.
	for j in range(10):
		var x:int=j*101-15
		var y:int=218+abs(j-4)*4
		var c:Color=Color("#76717b").darkened(float(abs(j-4))*.025)
		_shade_poly(i,[[x+6,357],[x+6,y+34],[x+26,y+7],[x+49,y-3],[x+72,y+7],[x+94,y+34],[x+94,357]],c,c.lightened(.24),c.darkened(.2))
		_poly(i,[[x+15,355],[x+15,y+35],[x+32,y+13],[x+49,y+4],[x+67,y+13],[x+84,y+35],[x+84,355]],Color("#212a3b"),Color("#4e5360"))
		_poly(i,[[x+24,350],[x+24,y+41],[x+38,y+24],[x+49,y+17],[x+62,y+25],[x+75,y+42],[x+75,350]],Color("#172133"))
		for k in range(7):
			var a:float=PI+float(k)*PI/6
			var px: int=x+49+roundi(cos(a)*41)
			var py: int=y+36+roundi(sin(a)*37)
			_line(i,px,py,px+roundi(cos(a)*8),py+roundi(sin(a)*8),c.darkened(.3),2)
		_facade(i,x,y+5,9,147,c.darkened(.12),"col"+str(j))
		_rect(i,x-5,y+1,19,6,c.lightened(.2))
		_rect(i,x-5,350,19,9,c.darkened(.12))
		# glowing torches or banners; bit of asymmetry in the ruin
		if j%3!=1:
			_rect(i,x+2,297,6,16,Color("#39313d"))
			_poly(i,[[x-2,298],[x+4,276],[x+9,293],[x+7,303]],Color("#dfa062"),Color("#87584a"))
			_poly(i,[[x+3,295],[x+5,285],[x+7,296]],Color("#fbe0ad"))
			_glow(i,x+4,293,35,Color("#e0ad75"),.26)
		else:
			_poly(i,[[x+29,y+11],[x+72,y+11],[x+70,y+58],[x+50,y+49],[x+28,y+62]],Color("#6c3e4b"),Color("#362c40"))
			_line(i,x+31,y+16,x+70,y+16,Color("#bd9966"),2)
			_poly(i,[[x+51,y+22],[x+61,y+34],[x+51,y+44],[x+41,y+34]],Color("#b49368"),Color("#4a3543"))
	# Wide duel ground, stone slabs with perspective lines, fine cracks and an engraved crest.
	_shade_poly(i,[[0,357],[960,357],[960,540],[0,540]],Color("#63646e"),Color("#7d7a82"),Color("#454958"))
	var r:RandomNumberGenerator=_rng("arena_paving")
	for x in range(-370,1320,109):
		_line(i,480+(x-480)/7,357,x,539,Color("#404555"),2)
		_line(i,481+(x-480)/7,358,x+2,539,Color("#969096"))
	for yy in [366,380,403,437,485,539]:
		_line(i,0,yy,959,yy,Color("#444754"),2)
		_line(i,0,yy+2,959,yy+2,Color("#888990"))
	for n in range(1450):
		var x:int=r.randi_range(0,959)
		var y:int=r.randi_range(358,539)
		var c:Color=i.get_pixel(x,y)
		_rect(i,x,y,r.randi_range(1,5),1,c.lightened(r.randf_range(-.12,.10)))
	_ellipse(i,480,450,125,25,Color("#a08b71"))
	_ellipse(i,480,450,120,22,Color("#777682"))
	_ellipse(i,480,450,68,13,Color("#a08b71"))
	_ellipse(i,480,450,63,11,Color("#757681"))
	_poly(i,[[480,434],[507,450],[480,466],[453,450]],Color("#ac997c"),Color("#5d5e6d"))
	_poly(i,[[480,437],[500,450],[480,463],[460,450]],Color("#727380"))
	_line(i,480,437,480,463,Color("#b4a387"),2)
	_glow(i,480,445,130,Color("#b9a4a0"),.06)
	return i

static func _market_stall(i:Image,x:int,y:int,w:int,h:int,c:Color,key:String) -> void:
	var r:RandomNumberGenerator=_rng("stall"+key)
	_ellipse(i,x+w/2,y+7,w/2+12,5,Color("#33343f"))
	_rect(i,x,y-h,4,h+10,Color("#554234"))
	_rect(i,x+w-5,y-h,4,h+10,Color("#554234"))
	_rect(i,x-3,y-10,w+5,9,Color("#8d704f"))
	_rect(i,x,y,w,4,Color("#403a38"))
	_shade_poly(i,[[x-7,y-h],[x+10,y-h-23],[x+w-6,y-h-23],[x+w+8,y-h]],c,c.lightened(.32),c.darkened(.22),hash(key))
	for n in range(7):
		var left:int=x-7+n*(w+15)/7
		var right:int=left+(w+15)/7
		if n%2==0:
			_poly(i,[[left,y-h],[left+5,y-h-21],[right-3,y-h-21],[right,y-h]],Color("#d1b498").lerp(c,.29))
		_poly(i,[[left,y-h],[right,y-h],[right-3,y-h+5],[left+3,y-h+6]],c.darkened(.13) if n%2 else Color("#bc9c85"))
	for n in range(8):
		var xx:int=x+5+n*7
		_ellipse(i,xx,y-14,3,4,Color(["#ab945f","#a95f53","#7d9568"][r.randi_range(0,2)]))
		_px(i,xx-1,y-16,Color("#d9c599"))
	_poly(i,[[x+2,y+1],[x+21,y+1],[x+22,y+10],[x+3,y+10]],Color("#5b493d"),Color("#332f33"))
	_line(i,x+3,y+3,x+20,y+4,Color("#a48661"))

static func _tree_trunk(i:Image,x:int,y:int,w:int,height:int,c:Color,key:String) -> void:
	var r:RandomNumberGenerator=_rng(key)
	var lean:int=r.randi_range(-35,35)
	var top:int=y-height
	var p:Array=[[x-w,y],[x-w/2,y-height/3],[x-w/3+lean,top],[x+w/4+lean,top],[x+w/2,y-height/3],[x+w,y]]
	_shade_poly(i,p,c,c.lightened(.23),c.darkened(.35),hash(key))
	for n in range(maxi(5,w/2)):
		var xx:int=x-w/2+r.randi_range(0,w)
		var xx2:int=x+lean+r.randi_range(-maxi(2,w/4),maxi(2,w/4))
		_line(i,xx,y-3,xx2,top+8,c.darkened(r.randf_range(.04,.25)),r.randi_range(1,3))
		if n%3==0:
			_line(i,xx+2,y-2,xx2+1,top+8,c.lightened(.10))
	for sign_dir in [-1,1]:
		var y2:int=y-height/2-r.randi_range(0,100)
		var branch_x:int=x+sign_dir*r.randi_range(45,105)
		_poly(i,[[x,y2+20],[x+sign_dir*12,y2-4],[branch_x,y2-51],[branch_x+sign_dir*4,y2-42],[x+sign_dir*7,y2+25]],c,c.darkened(.34))
		_line(i,x,y2+9,branch_x,y2-46,c.lightened(.14),2)
	# Roots reach into the clearing.
	for sign_dir in [-1,1]:
		_poly(i,[[x,y-9],[x+sign_dir*w/2,y-20],[x+sign_dir*w*2,y+13],[x+sign_dir*w,y+6]],c.darkened(.10),c.darkened(.34))

static func _fern(i:Image,x:int,y:int,h:int,c:Color,key:String) -> void:
	var r:RandomNumberGenerator=_rng(key)
	for j in range(5):
		var dx:int=r.randi_range(-h/2,h/2)
		var top:int=y-h+r.randi_range(0,h/3)
		_line(i,x,y,x+dx,top,c.darkened(.14),1)
		for n in range(3,10):
			var a:float=float(n)/10.0
			var xx:int=roundi(lerpf(x,x+dx,a))
			var yy:int=roundi(lerpf(y,top,a))
			var leaf:int=maxi(2,roundi((1-a)*h*.16))
			_line(i,xx,yy,xx-leaf,yy-3,c.lightened(.08),2)
			_line(i,xx,yy,xx+leaf,yy-2,c.darkened(.07),2)

static func _painterly_forest(key:String) -> Image:
	var i:Image=_img(960,540)
	var n:=FastNoiseLite.new()
	n.seed=hash(key+"forest")
	n.frequency=.012
	n.fractal_octaves=4
	for y in range(540):
		for x in range(960):
			var v:float=float(y)/540.0
			var beam:float=exp(-pow((float(x)-525.0+(float(y)-290.0)*.46)/260.0,2.0))
			var color:Color=Color("#101e2b").lerp(Color("#536f72"),clampf(v*1.14,0,1))
			color=color.lerp(Color("#93a694"),beam*maxf(0.0,1.0-v*.65)*.46)
			color=color.lerp(Color("#233c43"),smoothstep(.0,.5,n.get_noise_2d(x*.7,y*2.7))*.27)
			i.set_pixel(x,y,color)
	# Distant canopy and trees fading in fog.
	var r:RandomNumberGenerator=_rng("forest layers")
	for layer in range(3):
		var col:Color=[Color("#566f71"),Color("#38565a"),Color("#29464b")][layer]
		var count:int=29-layer*6
		for j in count:
			var x:int=r.randi_range(-18,978)
			var start:int=r.randi_range(-60,150)
			var bottom:int=340+layer*11+r.randi_range(-12,10)
			var w:int=r.randi_range(6+layer*5,12+layer*9)
			_poly(i,[[x-w,bottom],[x-w/3,start],[x+w/3,start-30],[x+w,bottom]],col.lightened(r.randf_range(-.10,.08)))
			for y in range(start,bottom-80,55):
				var side:int=-1 if r.randf()<.5 else 1
				_line(i,x,y,x+side*r.randi_range(18,55),y-r.randi_range(30,67),col,3+layer)
			for k in range(5):
				_ellipse(i,x+r.randi_range(-25,25),start+r.randi_range(-20,25),r.randi_range(18,40),r.randi_range(9,24),col)
		_glow(i,503,302,135,Color("#8fa8a1"),.065)
	# The winding trail is a focal route into the woods.
	_poly(i,[[0,355],[167,314],[333,332],[476,329],[618,321],[803,335],[960,355],[960,540],[0,540]],Color("#334d4a"))
	_shade_poly(i,[[488,330],[529,329],[552,356],[522,392],[565,432],[678,540],[237,540],[366,457],[440,406],[478,373]],Color("#6b6458"),Color("#8e8070"),Color("#48574f"))
	# Boulders, old fallen branches and lush undergrowth.
	for j in range(150):
		var xx:int=r.randi_range(1,958)
		var yy:int=r.randi_range(340,539)
		var c:Color=i.get_pixel(xx,yy)
		var w:int=r.randi_range(3,14)
		if c.g>c.r*1.02:
			_ellipse(i,xx,yy,w,r.randi_range(1,5),c.lightened(r.randf_range(-.04,.18)))
		else:
			_rect(i,xx,yy,r.randi_range(2,7),1,c.lightened(r.randf_range(-.12,.10)))
	for p in [[43,408],[202,429],[769,421],[905,470],[121,516],[836,510]]:
		_shade_poly(i,[[p[0]-27,p[1]],[p[0]-23,p[1]-11],[p[0]-3,p[1]-22],[p[0]+22,p[1]-8],[p[0]+28,p[1]+4]],Color("#4c6660"),Color("#809181"),Color("#293d42"))
		_poly(i,[[p[0]-20,p[1]-10],[p[0]-3,p[1]-20],[p[0]+14,p[1]-12],[p[0]+1,p[1]-8]],Color("#627f5f"))
	for p in [[116,352],[238,358],[714,358],[829,361]]:
		_tree_trunk(i,p[0],p[1],20,390,Color("#3d514d"),"tree"+str(p[0]))
	# foreground larger crooked trunks and canopy frame, very dark occlusion.
	for p in [[38,485,41],[187,507,34],[804,500,39],[954,506,46]]:
		_tree_trunk(i,p[0],p[1],p[2],520,Color("#253b3c").lightened(r.randf_range(-.06,.08)),"near"+str(p[0]))
	for j in range(120):
		var x:int=r.randi_range(0,960)
		var y:int=r.randi_range(0,130)
		var w:int=r.randi_range(12,40)
		var col:Color=Color("#233d3d").lightened(r.randf_range(-.07,.10))
		if x<320 or x>683 or y<47:
			_ellipse(i,x,y,w,r.randi_range(7,19),col)
			_ellipse(i,x+2,y-1,w/2,4,col.lightened(.07))
	for j in range(54):
		var x:int=r.randi_range(0,959)
		var y:int=r.randi_range(385,539)
		var p:Color=i.get_pixel(x,y)
		if p.g>p.r*1.05:
			_fern(i,x,y,r.randi_range(15,35),Color("#657f62").lightened(r.randf_range(-.17,.09)),"fern"+str(j))
			if j%4==0:
				_rect(i,x,y-8,2,7,Color("#c4b79c"))
				_ellipse(i,x,y-9,6,3,Color("#b98065"))
				_px(i,x-2,y-10,Color("#e0c8a9"))
	# Fallen log detailed rings, roots, moss and old signpost at the path edge.
	_shade_poly(i,[[68,466],[196,438],[215,446],[215,460],[83,490]],Color("#5b5048"),Color("#8e7c63"),Color("#343b3c"))
	_ellipse(i,211,451,10,12,Color("#9a876e"))
	_ellipse(i,211,451,7,9,Color("#6f6155"))
	_ellipse(i,211,451,4,6,Color("#a18f77"))
	_line(i,82,475,204,448,Color("#433f3e"),2)
	_line(i,80,480,206,454,Color("#584840"),2)
	for j in range(15):
		_ellipse(i,80+j*8,465-j*2,5,3,Color("#66845e"))
	_rect(i,667,393,5,64,Color("#5e5145"))
	_shade_poly(i,[[647,397],[674,391],[699,399],[690,410],[647,414]],Color("#786a56"),Color("#aa9880"),Color("#443c3e"))
	_line(i,651,400,687,398,Color("#c5ad84"))
	# Real soft light pools and drifting luminous motes at the clearing, no loud uniform layer.
	_glow(i,526,318,161,Color("#b4bfa5"),.21)
	_glow(i,500,415,135,Color("#a2b998"),.12)
	for j in range(100):
		var xx:int=r.randi_range(80,880)
		var yy:int=r.randi_range(120,468)
		if r.randf()<.5:
			var c:Color=i.get_pixel(xx,yy)
			var m:Color=c.lerp(Color("#cddf9f"),r.randf_range(.18,.65))
			_px(i,xx,yy,m)
			if j%8==0:
				_glow(i,xx,yy,5,Color("#bdde9c"),.19)
	return i

static func _painterly_dragon(key:String) -> Image:
	var i:Image=_img(960,540)
	var n:=FastNoiseLite.new()
	n.seed=hash("lair"+key)
	n.frequency=.009
	n.fractal_octaves=3
	for y in range(540):
		for x in range(960):
			var radius:float=Vector2(x-490,y-266).length()/600.0
			var c:Color=Color("#3a283c").lerp(Color("#121725"),clampf(radius,0,1))
			var grain:float=n.get_noise_2d(float(x),float(y))*.045
			i.set_pixel(x,y,Color(c.r+grain,c.g+grain*.8,c.b+grain*.65))
	# Stratified cavern: rear chamber, huge pale skeleton and a distant molten fire crack.
	_glow(i,483,260,200,Color("#bc735a"),.29)
	var r:RandomNumberGenerator=_rng("rich-dragon")
	for layer in range(3):
		var col:Color=Color("#614b57").darkened(layer*.12)
		for j in range(20):
			var x:int=r.randi_range(-30,990)
			var y:int=r.randi_range(35,400)
			if layer>0 and x>330 and x<630 and y>125:
				continue
			var w:int=r.randi_range(30,93)
			var h:int=r.randi_range(16,54)
			_shade_poly(i,[[x-w,y],[x-w/2,y-h],[x+w/4,y-h+8],[x+w,y-2],[x+w/2,y+h],[x-w/3,y+h-4]],col,col.lightened(.13),col.darkened(.28),j)
	# Ancient ribs frame a broken vault in the far distance.
	for j in range(6):
		var x:int=343+j*45
		var y:int=310-j*5
		var c:Color=Color("#8e8279").darkened(float(j)*.04)
		_shade_poly(i,[[x-12,y],[x-24,y-62],[x-12,y-104],[x+11,y-120],[x+22,y-114],[x+2,y-95],[x-2,y-48],[x+3,y]],c,c.lightened(.25),Color("#453b47"))
		_line(i,x-19,y-61,x-11,y-96,c.lightened(.21),2)
	# Garnet runes and an old hoard shrine rising above the magma.
	_shade_poly(i,[[387,313],[411,255],[455,226],[512,225],[560,253],[582,313]],Color("#51404c"),Color("#88717a"),Color("#2b2632"))
	_shade_poly(i,[[413,307],[434,266],[480,248],[528,266],[550,306]],Color("#9b584f"),Color("#d18866"),Color("#513042"))
	_poly(i,[[431,302],[451,277],[480,267],[509,277],[530,302]],Color("#221e29"),Color("#e4a775"))
	_ellipse(i,481,290,27,11,Color("#d88055"))
	_ellipse(i,481,290,19,7,Color("#342534"))
	_ellipse(i,481,290,7,8,Color("#f8c46c"))
	_glow(i,481,289,86,Color("#f8ab75"),.35)
	for p in [[388,284],[571,280]]:
		_shade_poly(i,[[p[0]-7,p[1]+4],[p[0]-23,p[1]-39],[p[0]-13,p[1]-69],[p[0]-5,p[1]-44],[p[0]+16,p[1]-10]],Color("#9e8d81"),Color("#c4b5a0"),Color("#4b3b48"))
	# Jagged roof stalactites with material gradients; irregular organic geometry.
	for j in range(26):
		var x:int=j*39+r.randi_range(-25,25)
		var w:int=r.randi_range(19,52)
		var h:int=r.randi_range(30,157)
		var c:Color=Color("#3a3042").lightened(r.randf_range(-.07,.1))
		_shade_poly(i,[[x-w,0],[x+w,0],[x+w/2,h/3],[x+6,h-9],[x-4,h],[x-w/3,h/2]],c,c.lightened(.23),c.darkened(.34))
		_line(i,x-w/2,0,x-3,h-6,c.lightened(.10))
	# Massive black obsidian foreground ledges.
	for x in [0,78,158,790,872,952]:
		var h:int=r.randi_range(125,238)
		var w:int=r.randi_range(37,76)
		_shade_poly(i,[[x-w,425],[x-w/2,425-h/2],[x+4,425-h],[x+w/2,425-h/3],[x+w,425]],Color("#3c3444"),Color("#70545e"),Color("#161d2a"))
		_line(i,x+5,425-h,x+w/2,420,Color("#76515c"),2)
	# Rich floor, molten crack in the background, and glittering hoard on both sides.
	_shade_poly(i,[[0,363],[166,344],[338,356],[572,345],[773,352],[960,367],[960,540],[0,540]],Color("#49404b"),Color("#68606c"),Color("#2a2a3a"))
	_poly(i,[[0,367],[153,356],[252,376],[363,365],[493,378],[615,363],[733,374],[960,358],[960,371],[741,386],[615,375],[492,389],[363,377],[252,386],[153,368],[0,381]],Color("#a65242"))
	_poly(i,[[0,373],[151,363],[252,381],[363,372],[492,384],[615,369],[733,379],[960,366],[960,369],[733,382],[615,373],[492,387],[363,375],[252,384],[151,366],[0,376]],Color("#e68a5b"))
	for j in range(1550):
		var x:int=r.randi_range(0,959)
		var y:int=r.randi_range(390,539)
		var c:Color=i.get_pixel(x,y)
		_rect(i,x,y,r.randi_range(1,5),1,c.lightened(r.randf_range(-.12,.12)))
	for cx in [112,840]:
		_ellipse(i,cx,485,105,28,Color("#69513c"))
		_ellipse(i,cx,473,82,21,Color("#907142"))
		_ellipse(i,cx,462,64,14,Color("#a37b45"))
		for j in range(310):
			var angle:float=r.randf()*TAU
			var rad:float=sqrt(r.randf())
			var x:int=cx+roundi(cos(angle)*rad*103)
			var y:int=483+roundi(sin(angle)*rad*27)
			var c:Color=Color("#b99250").lightened(r.randf_range(-.24,.32))
			_ellipse(i,x,y,r.randi_range(2,5),1,c)
			_px(i,x,y-1,c.lightened(.18))
		_glow(i,cx,474,100,Color("#dfac60"),.16)
		# scattered crystals and tarnished relics
		for j in range(7):
			var x:int=cx+r.randi_range(-65,65)
			var y:int=r.randi_range(460,481)
			_crystal(i,x,y,r.randi_range(3,6),r.randi_range(10,22),Color(["#799cae","#b47a8b","#869b99"][j%3]))
	# Bone fragments and discarded weapons in near floor.
	for p in [[250,476],[711,498],[321,418],[658,434]]:
		_line(i,p[0]-14,p[1],p[0]+13,p[1]+8,Color("#796f6d"),4)
		_ellipse(i,p[0]-14,p[1],4,3,Color("#baafa0"))
		_ellipse(i,p[0]+13,p[1]+8,4,3,Color("#baafa0"))
		_line(i,p[0]-10,p[1],p[0]+10,p[1]+6,Color("#afa194"),1)
	# scattered embers and glowing phosphorescent wall seams.
	for j in range(82):
		var x:int=r.randi_range(10,949)
		var y:int=r.randi_range(90,470)
		var c:Color=i.get_pixel(x,y)
		if c.get_luminance()>.04:
			_px(i,x,y,c.lerp(Color("#f4ac71"),r.randf_range(.1,.45)))
			if j%9==0:
				_glow(i,x,y,9,Color("#ed9c65"),.14)
	return i

## Production bitmap art slots. Generated assets are original and local; no API/network in the game.
## All fallbacks remain playable when an art slot is absent.
static func _asset(key:String)->Texture2D:
	var cache_key:String="bitmap_"+key
	if _cache.has(cache_key):
		return _cache[cache_key]
	if _missing_assets.has(cache_key):return null
	for ext in [".png",".webp"]:
		var path:String=ASSET_DIR+key+ext
		if ResourceLoader.exists(path):
			var t=load(path)
			if t is Texture2D:
				_cache[cache_key]=t
				return t
	_missing_assets[cache_key]=true
	return null

static func _background_asset_key(k:String)->String:
	if k in ["city","hero","town","hub"]:return "city"
	if k in ["dungeon","forest","goblin","goblin_forest"]:return "forest"
	if k in ["shop","packs","vip","inventory"]:return "shop"
	if k in ["mine","mines","abandoned_mines","golem","miner"]:return "mine"
	if k in ["crypt","grave","undead_crypt","skeleton"]:return "crypt"
	if k in ["fire","volcano","volcanic_fortress"]:return "volcano"
	if k in ["boss","dragon","dragon_lair"]:return "dragon"
	return k

static func _unit_family(key:String)->String:
	if key.contains("goblin"):return "goblin"
	if key.contains("rat") or key.contains("hound"):return "beast"
	if key.contains("mine") or key.contains("golem") or key=="sentinel":return "golem"
	if key in ["skeleton","lich","necromancer","ghoul"]:return "undead"
	if key.contains("fire"):return "fire"
	if key.contains("dragon") or key in ["drake","world_boss"]:return "dragon"
	if key=="tower_guard":return "guard"
	return key

## This is the single source of names for the hero raster slots. Keep old 0..2
## filenames unchanged, and let new prestige assets be independent original art.
static func hero_asset_key(class_id:Variant,tier:int)->String:
	var key:String=_class_key(class_id)
	if key not in HERO_CLASSES:return ""
	return "hero_"+key+HERO_TIER_SUFFIXES[clampi(tier,0,HERO_TIER_SUFFIXES.size()-1)]

static func _warn_missing_hero(key:String,tier:int)->void:
	var name:String=hero_asset_key(key,tier)
	if name.is_empty() or _warned_missing_heroes.has(name):return
	_warned_missing_heroes[name]=true
	push_warning("Missing production hero raster: "+ASSET_DIR+name+".png")

static func missing_hero_assets()->PackedStringArray:
	var missing:PackedStringArray=[]
	for cls in HERO_CLASSES:
		for tier in HERO_TIER_SUFFIXES.size():
			var key:String=hero_asset_key(cls,tier)
			var path:String=ASSET_DIR+key+".png"
			if not ResourceLoader.exists(path) or _asset(key)==null:
				missing.append(path)
	return missing

static func _asset_for_pose(prefix:String,skin:int,pose:String)->Texture2D:
	for name in [prefix+"_%d_"%posmod(skin,4)+pose,prefix+"_"+pose]:
		var tex:Texture2D=_asset(name)
		if tex!=null:return tex
	if pose=="idle":
		for name in [prefix+"_%d"%posmod(skin,4),prefix]:
			var tex:Texture2D=_asset(name)
			if tex!=null:return tex
	return null

## Return the actual chosen hero asset name, including authored variants/poses.
static func _hero_source_name(key:String,tier:int,skin:int,pose:String)->String:
	if key not in HERO_CLASSES:return ""
	var prefix:String=hero_asset_key(key,tier)
	var candidates:PackedStringArray=[prefix+"_%d_"%posmod(skin,4)+pose,prefix+"_"+pose]
	if pose=="idle":
		candidates.append(prefix+"_%d"%posmod(skin,4))
		candidates.append(prefix)
	for name in candidates:
		if _asset(name)!=null:return name
	return ""

## Source anchor geometry contract. Empty means the body source is not authored
## yet; a shipping art slot must pass the strict body normalization test.
static func hero_body_anchor(actor:Variant,skin:int=0,pose:String="idle")->Dictionary:
	var cls:String=_class_key(actor)
	var tier:int=_appearance_tier(actor)
	var name:String=_hero_source_name(cls,tier,skin,pose)
	if name.is_empty() and pose!="idle":name=_hero_source_name(cls,tier,skin,"idle")
	var tex:Texture2D=_asset(name) if not name.is_empty() else null
	return _anchor_for_source(name,tex.get_size()) if tex!=null else {}

static func _anchor_for_source(name:String,source_size:Vector2)->Dictionary:
	var data=BodyAnchors.DATA.get(name,[])
	if data.size() not in [10,11] or int(data[0])!=int(source_size.x) or int(data[1])!=int(source_size.y):return {}
	# Wide/crouched authored attack poses calibrate standing-equivalent
	# anatomical height by the same character's measured head proportions.
	# Their visible head-to-foot height is naturally shorter in a lunge.
	var reference:float=float(data[10]) if data.size()==11 else float(data[4])-float(data[3])
	if reference<=0.0:return {}
	return {"source_size":Vector2i(data[0],data[1]),"body_x":float(data[2]),"head_top":float(data[3]),"feet":float(data[4]),"head_x":float(data[5]),
		"crop":Rect2i(int(data[6]),int(data[7]),int(data[8]-data[6]),int(data[9]-data[7])),"reference_height":reference,"authored_pose":data.size()==11}

## Exact shared placement for body sprite and weapon-only mask. Actual
## anatomy, not full wings/weapon extent, governs scale. Recovered poses
## retain the same nominal square character anchor and may expand the atlas
## symmetrically in both axes; a centered Sprite2D stays at the same world
## position and its true feet stay at the same world baseline, no clipping.
static func _hero_layout(name:String,source_size:Vector2,size:int,wardrobe:bool=false)->Dictionary:
	var a:Dictionary=_anchor_for_source(name,source_size)
	if a.is_empty():return {}
	var crop:Rect2i=a.crop
	var body_h:float=float(size)*HERO_BODY_HEIGHT_RATIO
	var reference:float=float(a.reference_height)
	var k:float=body_h/maxf(1.0,reference)
	var wh:=Vector2i(maxi(1,roundi(crop.size.x*k)),maxi(1,roundi(crop.size.y*k)))
	var nominal_baseline:int=size-maxi(2,roundi(float(size)*.025))
	var left:float=(float(a.body_x)-crop.position.x)*k
	var right:float=(crop.end.x-float(a.body_x))*k
	var garment:Rect2i=EarnedOutfit.placement(name)
	var wing:Rect2i=EarnedOutfit.wing_placement(name)
	var expandable:bool=name.begins_with("hero_berserker") or name.begins_with("hero_archer") or garment.has_area() or wing.has_area() or (wardrobe and WardrobeWing.SOURCE_POINTS.has(name))
	var padx:int=0
	var nominal_py:int=roundi(nominal_baseline-(float(a.feet)-crop.position.y)*k)
	var pady:int=0
	if expandable:
		# All possible earned/wardrobe variants share one exact atlas,
		# anatomical ground pivot and weapon-mask scale. Neither the source
		# body nor the mask is cropped to the changing garment/wing width.
		var span:float=maxf(left,right)
		var vpad:float=maxf(-nominal_py,nominal_py+wh.y-size)
		for layer in [garment,wing]:
			var r:Rect2i=layer
			if not r.has_area():continue
			span=maxf(span,maxf(float(a.body_x)-r.position.x,r.end.x-float(a.body_x))*k+1.0)
			var top:float=nominal_py+float(r.position.y-crop.position.y)*k
			var bottom:float=nominal_py+float(r.end.y-crop.position.y)*k
			vpad=maxf(vpad,maxf(-top,bottom-size)+1.0)
		if wardrobe:
			var needs:Vector2=WardrobeWing.required_half_extent(name,source_size,size,k,float(a.body_x),nominal_py,crop)
			span=maxf(span,needs.x)
			vpad=maxf(vpad,needs.y)
		padx=maxi(0,ceili(span-float(size)*.5))
		pady=maxi(0,ceili(vpad))
	var cw:int=size+2*padx
	var px:int=roundi(float(cw)*.5-left)
	if wh.x<=cw:px=clampi(px,0,cw-wh.x)
	var ch:int=size+2*pady
	var py:int=nominal_py+pady
	var baseline:int=nominal_baseline+pady
	var clipped:bool=px<0 or py<0 or px+wh.x>cw or py+wh.y>ch
	for layer in [garment,wing]:
		var r:Rect2i=layer
		if not r.has_area():continue
		var origin:=Vector2i(px,py)+Vector2i((Vector2(r.position-crop.position)*k).round())
		var extent:=Vector2i((Vector2(r.size)*k).round()).max(Vector2i.ONE)
		clipped=clipped or origin.x<0 or origin.y<0 or origin.x+extent.x>cw or origin.y+extent.y>ch
	return {"crop":crop,"wh":wh,"position":Vector2i(px,py),"scale":k,"baseline":baseline,
		"nominal_baseline":nominal_baseline,"canvas_padding":Vector2i(padx,pady),"nominal_size":size,"body_h":body_h,
		"reference_height":reference,"visible_body_h":(float(a.feet)-float(a.head_top))*k,"canvas_size":Vector2i(cw,ch),
		"body_x_canvas":px+left,"head_y":py+(float(a.head_top)-crop.position.y)*k,"feet_y":py+(float(a.feet)-crop.position.y)*k,
		"clips":clipped}

static func hero_render_layout(actor:Variant,size:int=144,skin:int=0,pose:String="idle")->Dictionary:
	var key:String=_class_key(actor)
	var tier:int=_appearance_tier(actor)
	var name:String=_hero_source_name(key,tier,skin,pose)
	if name.is_empty() and pose!="idle":name=_hero_source_name(key,tier,skin,"idle")
	if name.is_empty():return {}
	var source:Texture2D=_asset(name)
	return _hero_layout(name,source.get_size(),size,_wardrobe_wing_active(actor)) if source!=null else {}

# Each of these exact source PNGs has a fully painted silhouette inside
# the measured crop; only disconnected alpha=1/255 edge noise is excluded.
# Preserve authored enemy dimensions in the existing grounded fit without
# altering any hero source, animation anchor, weapon mask or worn atlas.
static func _enemy_source_crop(prefix:String,tex:Texture2D)->Texture2D:
	var crop:=Rect2i()
	var source_size:=Vector2i(tex.get_size())
	match prefix:
		"enemy_goblin_archer":
			if source_size==Vector2i(1145,1374):crop=Rect2i(81,132,1036,1138)
		"enemy_goblin_shaman":
			if source_size==Vector2i(1307,1203):crop=Rect2i(65,72,1121,1080)
		"enemy_dragon_guard":
			if source_size==Vector2i(1281,1228):crop=Rect2i(198,0,928,1205)
		"enemy_dragon_mage":
			if source_size==Vector2i(1199,1312):crop=Rect2i(117,92,879,1145)
	if not crop.has_area() or tex.resource_path!=ASSET_DIR+prefix+".png":return tex
	var key:String="enemy_trimmed_"+prefix
	if _cache.has(key):return _cache[key]
	var source:Image=tex.get_image()
	if source==null:return tex
	if source.is_compressed():source.decompress()
	var trimmed:=ImageTexture.create_from_image(source.get_region(crop))
	_cache[key]=trimmed
	return trimmed

static func _generated_unit(key:String,skin:int,pose:String,tier:int=2)->Texture2D:
	if key in HERO_CLASSES:
		# Never borrow an attack pose (or idle texture) from another outfit.
		return _asset_for_pose(hero_asset_key(key,tier),skin,pose)
	var prefixes:PackedStringArray=[]
	for k in [key,_unit_family(key)]:
		var prefix:String="enemy_"+k
		if prefix not in prefixes:prefixes.append(prefix)
	if key=="tower_guard":prefixes.append("enemy_undead")
	for prefix in prefixes:
		var tex:Texture2D=_asset_for_pose(prefix,skin,pose)
		if tex!=null:return _enemy_source_crop(prefix,tex)
	return null

static func _recolor_avatar(img:Image,skin:int)->void:
	# Character choices remain visually distinct even when only a base full-body bitmap exists.
	# Change saturated cloth/magic hues; preserve warm skin, metal values, and original alpha.
	if posmod(skin,4)==0:return
	var hue_add:float=[0.0,.085,-.075,.16][posmod(skin,4)]
	for y in range(img.get_height()):
		for x in range(img.get_width()):
			var c:Color=img.get_pixel(x,y)
			if c.a>.025 and c.s>.26 and c.h>.38 and c.h<.85:
				img.set_pixel(x,y,Color.from_hsv(fposmod(c.h+hue_add,1.0),c.s,c.v,c.a))

static func _fit_generated(tex:Texture2D,size:int,skin:int,source_name:String="",wing_key:String="",worn:int=0,wardrobe:bool=false)->Texture2D:
	var image:Image=tex.get_image()
	if image==null or image.is_empty():return tex
	if image.is_compressed():image.decompress()
	image=image.duplicate()
	image.convert(Image.FORMAT_RGBA8)
	WornSlotCompositor.apply(image,source_name,worn)
	var layout:Dictionary=_hero_layout(source_name,image.get_size(),size,wardrobe) if not source_name.is_empty() else {}
	var wh:Vector2i
	var pos:Vector2i
	if not layout.is_empty():
		image=image.get_region(layout.crop)
		wh=layout.wh
		pos=layout.position
	else:
		var r:Rect2i=image.get_used_rect()
		if r.has_area():image=image.get_region(r)
		var k:float=minf(float(size)*.96/image.get_width(),float(size)*.97/image.get_height())
		wh=Vector2i(maxi(1,roundi(image.get_width()*k)),maxi(1,roundi(image.get_height()*k)))
		pos=Vector2i((size-wh.x)/2,size-wh.y-2)
	image.resize(wh.x,wh.y,Image.INTERPOLATE_LANCZOS)
	_recolor_avatar(image,skin)
	var canvas:Vector2i=layout.get("canvas_size",Vector2i(size,size))
	var dest:Image=_img(canvas.x,canvas.y)
	# A single earned wing pair sits behind the original garment and body.
	# Actual wardrobe wings are composed by the caller instead, never both.
	if not wing_key.is_empty():EarnedOutfit.draw_layer(dest,_asset(wing_key),EarnedOutfit.wing_placement(source_name),layout)
	var layer_key:String=EarnedOutfit.asset_key(source_name)
	if not layer_key.is_empty():EarnedOutfit.draw_behind(dest,_asset(layer_key),source_name,layout)
	dest.blend_rect(image,Rect2i(Vector2i.ZERO,wh),pos)
	return ImageTexture.create_from_image(dest)

static func _hero_portrait_rect(source:Image,name:String)->Rect2i:
	var a:Dictionary=_anchor_for_source(name,source.get_size())
	if a.is_empty():return Rect2i()
	var h:float=float(a.feet)-float(a.head_top)
	var size:int=mini(mini(source.get_width(),source.get_height()),maxi(1,roundi(h*.47)))
	var x:int=clampi(roundi(float(a.head_x)-size*.48),0,source.get_width()-size)
	var y:int=clampi(roundi(float(a.head_top)-h*.025),0,source.get_height()-size)
	return Rect2i(x,y,size,size)

static func _portrait_generated(tex:Texture2D,size:int,key:String,skin:int,source_name:String="",worn:int=0)->Texture2D:
	var source:Image=tex.get_image()
	if source==null or source.is_empty():return _fit_generated(tex,size,skin,source_name,"",worn)
	if source.is_compressed():source.decompress()
	source=source.duplicate()
	source.convert(Image.FORMAT_RGBA8)
	WornSlotCompositor.apply(source,source_name,worn)
	var crop:Rect2i=_hero_portrait_rect(source,source_name)
	if not crop.has_area():
		var r:Rect2i=source.get_used_rect()
		if r.has_area():source=source.get_region(r)
		var h:int=source.get_height()
		var w:int=source.get_width()
		var crop_size:int=mini(w,maxi(1,roundi(h*.47)))
		var center:float=_portrait_center(key)
		crop=Rect2i(clampi(roundi(w*center-crop_size*.5),0,w-crop_size),0,crop_size,mini(h,crop_size))
	var image:Image=source.get_region(crop)
	image.resize(size,size,Image.INTERPOLATE_LANCZOS)
	_recolor_avatar(image,skin)
	var dst:Image=_img(size,size)
	var bg:Color=Color("#2b4d62") if key=="warrior" else Color("#39415f") if key=="assassin" else Color("#653b33") if key=="berserker" else Color("#40543a") if key=="archer" else Color("#275b67")
	for y in size:
		var color:Color=bg.darkened(float(y)/size*.34)
		_rect(dst,0,y,size,1,color)
	_glow(dst,size/2,size/3,size/2,bg.lightened(.5),.40)
	dst.blend_rect(image,Rect2i(Vector2i.ZERO,Vector2i(size,size)),Vector2i.ZERO)
	return ImageTexture.create_from_image(dst)

## Raw exact-source weapon-only alpha. Use this for static portrait/roster
## compositions before the original source crop; never use a separately cropped mask.
static func weapon_mask_source(actor:Variant,skin:int=0,pose:String="idle")->Texture2D:
	var key:String=_class_key(actor)
	if key not in HERO_CLASSES:return null
	var tier:int=_appearance_tier(actor)
	var visual_pose:String=pose
	var source:Texture2D=_generated_unit(key,skin,visual_pose,tier)
	if source==null and visual_pose!="idle":
		visual_pose="idle"
		source=_generated_unit(key,skin,visual_pose,tier)
	if source==null:return null
	var prefix:String=hero_asset_key(key,tier)
	var candidates:PackedStringArray=[prefix+"_%d_"%posmod(skin,4)+visual_pose,prefix+"_"+visual_pose]
	if visual_pose=="idle":
		candidates.append(prefix+"_%d"%posmod(skin,4))
		candidates.append(prefix)
	for name in candidates:
		if _asset(name)==source:
			var raw:Texture2D=_asset(name+"_weapon_mask")
			if raw!=null and raw.get_size()==source.get_size():return raw
			break
	return null

## Alpha-only weapon emission mask. Authoring follows the exact source outfit
## dimensions and never crops the mask independently from the body. The caller
## applies color/intensity from real equipped weapon_upgrade, not gear visual tier.
static func weapon_mask(actor:Variant,size:int=144,skin:int=0,pose:String="idle")->Texture2D:
	var key:String=_class_key(actor)
	if key not in HERO_CLASSES:return null
	var tier:int=_appearance_tier(actor)
	var visual_pose:String=pose
	var source:Texture2D=_generated_unit(key,skin,visual_pose,tier)
	if source==null and visual_pose!="idle":
		visual_pose="idle"
		source=_generated_unit(key,skin,visual_pose,tier)
	if source==null:return null
	var wardrobe:bool=_wardrobe_wing_active(actor)
	var cache_key:String="weapon_mask_%s_%d_%s_%d_%d_%s"%[key,tier,visual_pose,size,skin,wardrobe]
	if _cache.has(cache_key):return _cache[cache_key]
	var mask:Texture2D=weapon_mask_source(actor,skin,visual_pose)
	if mask==null:return null
	var im:Image=source.get_image()
	var alpha:Image=mask.get_image()
	if im==null or alpha==null or im.is_empty() or alpha.is_empty() or im.get_size()!=alpha.get_size():return null
	if im.is_compressed():im.decompress()
	if alpha.is_compressed():alpha.decompress()
	im.convert(Image.FORMAT_RGBA8)
	alpha.convert(Image.FORMAT_RGBA8)
	var layout:Dictionary=_hero_layout(_hero_source_name(key,tier,skin,visual_pose),im.get_size(),size,wardrobe)
	var wh:Vector2i
	var pos:Vector2i
	if not layout.is_empty():
		alpha=alpha.get_region(layout.crop)
		wh=layout.wh
		pos=layout.position
	else:
		var r:Rect2i=im.get_used_rect()
		if r.has_area():
			im=im.get_region(r)
			alpha=alpha.get_region(r)
		var k:float=minf(float(size)*.96/im.get_width(),float(size)*.97/im.get_height())
		wh=Vector2i(maxi(1,roundi(im.get_width()*k)),maxi(1,roundi(im.get_height()*k)))
		pos=Vector2i((size-wh.x)/2,size-wh.y-2)
	alpha.resize(wh.x,wh.y,Image.INTERPOLATE_LANCZOS)
	var canvas:Vector2i=layout.get("canvas_size",Vector2i(size,size))
	var dest:Image=_img(canvas.x,canvas.y)
	dest.blend_rect(alpha,Rect2i(Vector2i.ZERO,wh),pos)
	var rendered:=ImageTexture.create_from_image(dest)
	_put_dynamic(cache_key,rendered)
	return rendered

static func sprite_pose(class_id:Variant,pose:String,size:int=144,skin:int=0)->Texture2D:
	var key:String=_class_key(class_id)
	var tier:int=_appearance_tier(class_id)
	var source_name:String=_hero_source_name(key,tier,skin,pose)
	var wing:String=_gear_wing_variant(class_id,source_name)
	var worn:int=WornSlotProof.proof(class_id)
	var wardrobe:bool=_wardrobe_wing_active(class_id)
	var k:String="pose_%s_%s_%d_%d_%d_%s_%d_%s"%[key,pose,size,skin,tier,wing,worn,wardrobe]
	if _cache.has(k):return _cache[k]
	var t:Texture2D=_generated_unit(key,skin,pose,tier)
	if t==null:return _base_sprite_render(class_id,size,skin)
	var fitted:Texture2D=_fit_generated(t,size,skin,source_name,wing,worn,wardrobe)
	_put_dynamic(k,fitted)
	return fitted

static func has_pose(class_id:Variant,pose:String,skin:int=0)->bool:
	return _generated_unit(_class_key(class_id),skin,pose,_appearance_tier(class_id))!=null

static func full_hero(class_id:Variant,skin:int=0)->Texture2D:
	if WornSlotProof.proof(class_id)>0 or not _cosmetic_signature(_cosmetic_visuals(class_id)).is_empty():return sprite(class_id,520,skin)
	var key:String=_class_key(class_id)
	var t:Texture2D=_generated_unit(key,skin,"idle",_appearance_tier(class_id))
	if t!=null and posmod(skin,4)==0:return t
	return sprite(class_id,520,skin)

## Use for actual full-body display rather than raw source file dimensions.
## The source-selecting full_hero remains available for exact resource tests.
static func normalized_hero(actor:Variant,size:int=520,skin:int=0)->Texture2D:
	return sprite(actor,size,skin)

static func _portrait_center(key:String)->float:
	# Character art convention: a central torso with the face looking right.
	return .55 if key=="warrior" else .58 if key=="assassin" else .62 if key=="mage" else .55 if key=="archer" else .5

static func roster_portrait(actor:Variant,size:int=420,skin:int=0)->Texture2D:
	var key:String=_class_key(actor)
	var tier:int=_appearance_tier(actor)
	var worn:int=WornSlotProof.proof(actor)
	var ck:String="roster_%s_%d_%d_%d_%d"%[key,size,skin,tier,worn]
	if _cache.has(ck):return _cache[ck]
	var source_tex:Texture2D=_generated_unit(key,skin,"idle",tier)
	if source_tex==null:return portrait(actor,size,skin)
	var source:Image=source_tex.get_image()
	if source==null or source.is_empty():return portrait(actor,size,skin)
	if source.is_compressed():source.decompress()
	source=source.duplicate()
	source.convert(Image.FORMAT_RGBA8)
	WornSlotCompositor.apply(source,_hero_source_name(key,tier,skin,"idle"),worn)
	var region:Rect2i=_hero_portrait_rect(source,_hero_source_name(key,tier,skin,"idle"))
	if not region.has_area():
		var used:Rect2i=source.get_used_rect()
		if used.has_area():source=source.get_region(used)
		var h:int=source.get_height()
		var w:int=source.get_width()
		var region_h:int=mini(h,maxi(1,roundi(h*.47)))
		var region_w:int=mini(w,region_h)
		var center:float=_portrait_center(key)
		var left:int=clampi(roundi(w*center-region_w*.5),0,w-region_w)
		region=Rect2i(left,0,region_w,region_h)
	var crop:Image=source.get_region(region)
	var sc:float=minf(float(size)/crop.get_width(),float(size)/crop.get_height())
	crop.resize(maxi(1,roundi(crop.get_width()*sc)),maxi(1,roundi(crop.get_height()*sc)),Image.INTERPOLATE_LANCZOS)
	_recolor_avatar(crop,skin)
	var dest:Image=_img(size,size)
	dest.blend_rect(crop,Rect2i(Vector2i.ZERO,crop.get_size()),Vector2i((size-crop.get_width())/2,size-crop.get_height()))
	var result:=ImageTexture.create_from_image(dest)
	_put_dynamic(ck,result)
	return result

## Nine-slice metallic control frame, preserving bevels on wide and compact widgets.
static func metallic_box(fill:Color,edge:Color,pad:int=10)->StyleBoxTexture:
	var i:Image=_img(96,64)
	for y in range(64):
		for x in range(96):
			var corner:int=mini(mini(x+y,95-x+y),mini(x+63-y,95-x+63-y))
			if corner<5:continue
			var dist:int=mini(mini(x,95-x),mini(y,63-y))
			var c:Color
			if dist==0 or corner==5:
				c=edge.darkened(.62)
			elif dist<=2 or corner==6:
				c=edge.lerp(edge.lightened(.42),.43 if y<32 else .10)
			elif dist==3 or corner==7:
				c=edge.darkened(.35)
			elif dist<=5:
				c=fill.lightened(.19 if y<32 else .04)
			else:
				var v:float=float(y)/64.0
				c=fill.lightened(.18*(1-v)).darkened(.10*v)
				if y==7 or y==56:c=edge.darkened(.50)
			i.set_pixel(x,y,c)
	for p in [[7,6],[89,6],[7,57],[89,57]]:
		_poly(i,[[p[0]-3,p[1]],[p[0],p[1]-3],[p[0]+3,p[1]],[p[0],p[1]+3]],edge.lightened(.25),edge.darkened(.45))
	var b:=StyleBoxTexture.new()
	b.texture=ImageTexture.create_from_image(i)
	b.texture_margin_left=12
	b.texture_margin_right=12
	b.texture_margin_top=12
	b.texture_margin_bottom=12
	b.content_margin_left=pad
	b.content_margin_top=pad
	b.content_margin_right=pad
	b.content_margin_bottom=pad
	return b

static func _item_back(rid:int)->Image:
	var i:Image=_img(128,128)
	var accent:Color=rarity_color(rid)
	for y in range(128):
		for x in range(128):
			var d:float=Vector2(x-64,y-57).length()/80.0
			var glow:float=pow(maxf(0.0,1.0-d),1.6)
			var c:Color=Color("#142634").lerp(accent.darkened(.58),glow*.74)
			var n:float=float((x*29+y*17+(x*y)%19)%21)/21.0-.5
			i.set_pixel(x,y,Color(c.r+n*.023,c.g+n*.022,c.b+n*.022))
	# metallic ornament, fine rarity light rather than a giant flat color panel.
	for border in range(5):
		var c:Color=accent.darkened(.60) if border in [0,4] else accent.lightened(.30) if border==2 else accent.darkened(.11)
		_line(i,8+border,border,119-border,border,c)
		_line(i,border,8+border,border,119-border,c)
		_line(i,8+border,127-border,119-border,127-border,c)
		_line(i,127-border,8+border,127-border,119-border,c)
		_line(i,8+border,border,border,8+border,c)
		_line(i,119-border,border,127-border,8+border,c)
		_line(i,8+border,127-border,border,119-border,c)
		_line(i,119-border,127-border,127-border,119-border,c)
	for p in [[9,9],[119,9],[9,119],[119,119]]:
		_poly(i,[[p[0]-4,p[1]],[p[0],p[1]-4],[p[0]+4,p[1]],[p[0],p[1]+4]],accent.lightened(.32),accent.darkened(.50))
		_px(i,p[0],p[1]-1,Color("#fff6d8"))
	return i

static func _premium_item(key:String,rid:int)->Image:
	var i:Image=_item_back(rid)
	var gem:Color=rarity_color(rid)
	var light:Color=gem.lightened(.45)
	var dark:Color=gem.darkened(.50)
	var steel:Color=Color("#7895a9")
	var spec:Color=Color("#e4f1ef")
	var shadow:Color=Color("#253a50")
	var brass:Color=Color("#b28a54")
	var gold:Color=Color("#f2d6a0")
	var leather:Color=Color("#805c46")
	_ellipse(i,65,112,38,5,Color("#10212c"))
	# Utility to make class-aligned equipment silhouette choices at proper icon scale.
	if key=="staff" or key.contains("посох") or key.contains("жезл"):
		_shade_poly(i,[[19,112],[13,106],[81,37],[89,45]],leather,brass,shadow,4)
		_line(i,20,105,82,42,gold,2)
		for p in [[34,91],[55,70],[74,51]]:
			_poly(i,[[p[0]-6,p[1]-7],[p[0]+3,p[1]-11],[p[0]+9,p[1]-5],[p[0],p[1]+3]],brass,EDGE)
		_shade_poly(i,[[73,47],[61,34],[66,15],[84,6],[105,14],[115,32],[101,50],[84,58]],steel,spec,shadow,9)
		_glow(i,88,31,34,gem,.40)
		_poly(i,[[89,11],[106,30],[88,50],[72,30]],gem,light)
		_poly(i,[[89,11],[89,32],[72,30]],light)
		_poly(i,[[89,32],[106,30],[88,50]],dark)
		_line(i,90,17,99,29,Color.WHITE,2)
	elif key in ["bow","bow_aimed","bow_volley"]:
		if key!="bow":_glow(i,64,61,44,gem,.37)
		# Sculpted recurved wooden bow, gold end ferrules and slender string.
		_shade_poly(i,[[33,13],[52,10],[65,18],[63,26],[52,26],[68,47],[81,61],[68,82],[52,103],[62,102],[65,111],[47,118],[33,113],[40,102],[52,82],[64,61],[51,42],[39,25]],leather,gold,shadow,5)
		_line(i,35,16,42,61,spec,1)
		_line(i,42,61,35,111,spec,1)
		_line(i,51,25,74,60,gold,2)
		_line(i,74,62,50,103,gold,2)
		_poly(i,[[32,12],[48,9],[60,14],[63,21],[59,26],[49,22],[43,19],[38,27],[33,25]],brass,EDGE)
		_poly(i,[[33,105],[39,103],[48,108],[59,103],[63,110],[55,117],[46,120],[34,115]],brass,EDGE)
		_rect(i,60,54,10,14,leather)
		for y in [55,59,63,67]:_line(i,59,y,69,y+2,brass,1)
		if key!="bow":
			var ys:Array=[61] if key=="bow_aimed" else [43,61,79]
			for y in ys:
				_line(i,19,y,105,y,spec,2)
				_poly(i,[[100,y-7],[119,y],[100,y+7],[104,y]],light,EDGE)
				_poly(i,[[19,y],[8,y-6],[23,y-3],[27,y],[23,y+3],[8,y+6]],brass,EDGE)
			if key=="bow_aimed":
				_line(i,94,43,94,53,gem,2)
				_line(i,94,69,94,79,gem,2)
				_line(i,76,61,86,61,gem,2)
	elif key=="greatsword" or key=="greatsword_cleave":
		# Existing equipment-icon painter: broad, heavy two-handed blade and extended
		# double grip. This is an item/skill symbol, not a substitute hero sprite.
		if key=="greatsword_cleave":
			_glow(i,64,61,46,gem,.45)
			_shade_poly(i,[[8,48],[41,19],[76,12],[113,25],[81,27],[45,39],[16,71]],gem,light,dark,5)
		_shade_poly(i,[[36,75],[50,41],[91,12],[117,7],[110,32],[77,74],[54,94]],steel,spec,shadow,2)
		_poly(i,[[46,77],[76,47],[114,11],[92,47],[61,87]],spec,steel)
		_line(i,46,77,112,12,Color.WHITE,2)
		_line(i,58,87,98,47,shadow,2)
		_shade_poly(i,[[22,65],[41,77],[68,96],[63,108],[47,101],[19,82],[12,73]],brass,gold,shadow)
		_shade_poly(i,[[39,87],[50,96],[22,123],[11,115]],leather,brass,shadow,3)
		for p in [[37,100],[30,107],[23,114]]:
			_line(i,p[0]-4,p[1]-3,p[0]+4,p[1]+4,gold,2)
		_ellipse(i,15,119,6,6,brass)
		_px(i,14,117,gold)
	elif key=="dagger" or key.contains("кинжал") or key.contains("нож"):
		_shade_poly(i,[[32,79],[48,40],[100,15],[116,7],[102,32],[83,60],[55,88]],steel,spec,shadow,2)
		_poly(i,[[43,75],[66,47],[105,18],[88,49],[55,83]],spec,steel)
		_line(i,47,75,105,18,Color("#ffffff"),2)
		_line(i,51,82,94,48,shadow,2)
		_shade_poly(i,[[22,71],[44,82],[64,91],[62,102],[47,97],[22,88],[17,78]],brass,gold,shadow)
		_shade_poly(i,[[31,86],[44,94],[22,115],[13,111]],leather,brass,shadow)
		_line(i,22,101,32,104,gem,3)
		_ellipse(i,14,112,7,5,brass)
		_px(i,12,110,gold)
	elif key=="crown":
		_shade_poly(i,[[15,41],[35,58],[63,19],[91,57],[114,39],[105,95],[23,95]],brass,gold,Color("#624637"))
		_poly(i,[[24,48],[38,69],[63,31],[88,69],[104,48],[98,90],[30,90]],gem,dark)
		_line(i,26,88,101,88,gold,5)
		_line(i,31,95,98,95,brass,4)
		for p in [[37,76],[63,58],[90,76]]:
			_poly(i,[[p[0],p[1]-9],[p[0]+8,p[1]],[p[0],p[1]+9],[p[0]-8,p[1]]],light,dark)
			_px(i,p[0]-2,p[1]-3,Color.WHITE)
	elif key=="relic":
		_shade_poly(i,[[17,40],[28,22],[49,23],[63,36],[79,22],[99,21],[114,40],[108,68],[64,111],[20,68]],dark,gem,shadow)
		_poly(i,[[27,42],[39,31],[54,39],[63,51],[76,37],[91,30],[104,42],[94,65],[64,99],[34,65]],gem,light)
		_line(i,36,43,59,61,light,4)
		_line(i,64,100,95,66,dark,3)
		_glow(i,61,60,29,light,.32)
	elif key.contains("helm") or key.contains("шлем"):
		_shade_poly(i,[[18,46],[29,24],[47,11],[80,11],[101,26],[111,47],[106,87],[88,109],[74,96],[53,96],[41,110],[20,87]],steel,spec,shadow,1)
		_shade_poly(i,[[25,45],[36,27],[51,18],[77,18],[94,28],[103,45],[91,55],[39,55]],steel,spec,shadow,2)
		_line(i,39,29,52,21,spec,3)
		_poly(i,[[24,59],[104,59],[98,74],[78,80],[63,70],[50,80],[29,75]],shadow,EDGE)
		_rect(i,35,62,18,4,light)
		_rect(i,77,62,18,4,light)
		_shade_poly(i,[[60,47],[69,47],[71,88],[65,101],[58,89]],brass,gold,shadow)
		_line(i,28,47,100,47,brass,3)
		for x in [30,94]:
			_line(i,x,78,x+(6 if x<64 else -6),96,spec.darkened(.25),2)
	elif (key.contains("chest") and not key.contains("chest_")) or key.contains("нагруд") or key.contains("armor") or key.contains("брон"):
		_shade_poly(i,[[29,17],[46,26],[64,17],[81,26],[100,17],[116,42],[100,64],[91,59],[96,108],[31,108],[36,59],[28,65],[11,42]],steel,spec,shadow)
		_shade_poly(i,[[31,30],[46,34],[64,27],[82,34],[98,30],[92,57],[76,73],[64,78],[49,72],[35,56]],steel,spec,shadow)
		_line(i,38,36,52,42,spec,3)
		_line(i,91,36,77,42,shadow,3)
		_poly(i,[[64,38],[76,54],[64,69],[52,54]],brass,EDGE)
		_poly(i,[[64,44],[71,54],[64,63],[57,54]],gem,light)
		for y in [78,88,98]:
			_shade_poly(i,[[37,y],[90,y],[88,y+7],[40,y+8]],steel,spec,shadow)
		_line(i,18,41,31,29,brass,4)
		_line(i,110,41,97,29,brass,4)
	elif key.contains("glove") or key.contains("перчат"):
		_shade_poly(i,[[26,82],[28,63],[42,52],[41,30],[47,15],[53,13],[60,23],[65,9],[74,11],[79,25],[88,20],[96,27],[97,43],[104,41],[111,51],[106,73],[91,87],[88,112],[34,112]],steel,spec,shadow)
		_shade_poly(i,[[42,54],[50,33],[78,31],[94,49],[90,70],[70,89],[40,80]],steel,spec,shadow)
		_line(i,50,35,83,36,brass,4)
		for p in [[52,43],[65,42],[78,45],[89,50]]:
			_poly(i,[[p[0],p[1]-5],[p[0]+5,p[1]],[p[0],p[1]+6],[p[0]-5,p[1]]],gem,dark)
		_rect(i,35,99,52,7,brass)
		_line(i,40,101,82,101,gold,2)
	elif key.contains("boot") or key.contains("сапог"):
		for x in [14,68]:
			_shade_poly(i,[[x+3,18],[x+38,18],[x+35,62],[x+42,83],[x+44,103],[x+3,109],[x-3,99],[x+11,79],[x+9,60]],steel,spec,shadow)
			_shade_poly(i,[[x+8,27],[x+29,25],[x+30,52],[x+22,59],[x+10,47]],steel,spec,shadow)
			_line(i,x+8,31,x+32,30,brass,4)
			_line(i,x+9,49,x+30,47,brass,3)
			_line(i,x+11,76,x+37,73,spec,3)
			_poly(i,[[x+16,31],[x+23,37],[x+16,43],[x+9,37]],gem,dark)
			_line(i,x+4,102,x+41,98,brass,3)
	elif key.contains("ring") or key.contains("кольц"):
		_ellipse(i,65,76,38,31,shadow)
		_ellipse(i,65,73,35,29,brass)
		_ellipse(i,62,69,32,26,gold)
		_ellipse(i,65,76,23,17,Color("#1a2934"))
		_ellipse(i,67,75,21,15,Color("#263848"))
		_line(i,29,66,33,83,gold,4)
		_line(i,34,88,48,97,gold,3)
		_shade_poly(i,[[36,48],[40,25],[64,11],[88,26],[94,48],[64,68]],steel,spec,shadow)
		_glow(i,64,38,30,gem,.38)
		_poly(i,[[64,16],[86,33],[81,49],[64,60],[47,48],[42,33]],gem,light)
		_poly(i,[[64,16],[64,36],[42,33]],light)
		_poly(i,[[64,36],[86,33],[64,60]],dark)
		_line(i,62,22,54,30,Color.WHITE,3)
	elif key.contains("amulet") or key.contains("амул") or key.contains("necklace"):
		_line(i,16,16,27,42,brass,6)
		_line(i,112,16,101,42,brass,6)
		_line(i,27,42,64,67,brass,6)
		_line(i,101,42,64,67,brass,6)
		for x in range(22,109,9):
			var y:int=roundi(16+float(64-absi(x-64))*0.82)
			_ellipse(i,x,y,4,3,gold)
			_ellipse(i,x,y+1,2,1,shadow)
		_shade_poly(i,[[64,46],[91,65],[95,83],[64,113],[33,83],[37,65]],brass,gold,shadow)
		_poly(i,[[64,53],[82,66],[84,83],[64,102],[44,83],[46,66]],gem,light)
		_poly(i,[[64,53],[64,77],[46,66]],light)
		_poly(i,[[64,77],[84,83],[64,102]],dark)
		_line(i,62,59,53,66,Color.WHITE,3)
	elif key.contains("pack") or key.contains("сундук") or key.contains("chest_"):
		_shade_poly(i,[[16,47],[28,24],[97,24],[113,48],[109,87],[98,103],[30,103],[16,88]],leather,Color("#b88957"),shadow)
		_shade_poly(i,[[18,48],[111,48],[108,90],[98,96],[28,96],[18,87]],leather,brass,shadow)
		for y in [54,76,92]:
			_line(i,20,y,109,y,brass,5)
		for x in [32,95]:
			_rect(i,x-3,26,7,67,brass)
			_line(i,x-1,28,x-1,91,gold,2)
		_poly(i,[[64,55],[77,64],[76,79],[64,85],[51,78],[52,64]],gem,light)
		_rect(i,61,66,6,9,shadow)
	elif key.contains("key") or key.contains("ключ"):
		_ellipse(i,80,40,27,25,brass)
		_ellipse(i,80,40,16,14,shadow)
		_ellipse(i,77,35,20,17,gold)
		_ellipse(i,80,40,13,12,Color("#203442"))
		_shade_poly(i,[[65,48],[75,58],[30,108],[15,108],[13,97],[25,88],[25,77]],brass,gold,shadow)
		_line(i,67,57,23,100,gold,2)
	elif key.contains("crystal") or key.contains("крист"):
		_glow(i,64,61,42,gem,.40)
		_poly(i,[[64,9],[95,33],[107,66],[84,105],[64,115],[38,101],[21,66],[32,33]],gem,dark)
		_poly(i,[[64,9],[64,113],[38,101],[34,45]],light)
		_poly(i,[[64,10],[95,33],[82,60],[64,75]],gem)
		_poly(i,[[64,75],[107,66],[84,105],[64,113]],dark)
		_line(i,58,18,40,43,Color.WHITE,3)
		_line(i,40,44,40,76,light,3)
	elif key.contains("gold") or key.contains("coin") or key.contains("золот"):
		for p in [[39,85],[54,79],[76,96],[84,64],[49,52],[78,45]]:
			_ellipse(i,p[0],p[1]+3,21,12,Color("#77502c"))
			_ellipse(i,p[0],p[1],20,12,brass)
			_ellipse(i,p[0]-1,p[1]-2,17,9,gold)
			_ellipse(i,p[0],p[1]-1,12,7,brass)
			_line(i,p[0]-5,p[1]-4,p[0]+5,p[1]+1,gold,2)
	else:
		_shade_poly(i,[[29,82],[48,46],[93,13],[113,8],[106,27],[75,69],[51,93]],steel,spec,shadow)
		_poly(i,[[44,83],[65,49],[106,13],[87,49],[51,90]],spec,steel)
		_line(i,49,82,105,15,Color.WHITE,2)
		_line(i,55,88,94,49,shadow,2)
		_shade_poly(i,[[18,72],[41,84],[63,94],[59,104],[42,99],[17,88],[12,79]],brass,gold,shadow)
		_shade_poly(i,[[33,92],[43,98],[22,117],[11,110]],leather,brass,shadow)
		_line(i,23,103,30,109,gem,3)
		_ellipse(i,13,112,6,6,brass)
		_px(i,12,109,gold)
	if rid>=4:
		for p in [[16,13],[111,20],[105,111],[22,112]]:
			_line(i,p[0]-3,p[1],p[0]+3,p[1],light,1)
			_line(i,p[0],p[1]-3,p[0],p[1]+3,light,1)
			_px(i,p[0],p[1],Color.WHITE)
	return i

static func status_icon(status:String,size:int=24)->Texture2D:
	var key:String="status_"+status+str(size)
	if _cache.has(key):return _cache[key]
	var i:Image=_img(48,48)
	_ellipse(i,24,24,22,22,Color("#203747"))
	_ellipse(i,24,24,20,20,Color("#142937"))
	var c:Color=Color("#8fd6e5")
	if status.contains("Уязвимость"):
		c=Color("#f18e6e")
		_poly(i,[[24,5],[40,14],[38,31],[24,43],[10,31],[8,14]],c,c.darkened(.5))
		_poly(i,[[24,12],[17,23],[26,22],[21,36],[34,19],[25,20]],Color("#38222b"))
	elif status.contains("Щит") or status.contains("стойка") or status.contains("кожа"):
		_shade_poly(i,[[24,5],[40,12],[39,27],[32,37],[24,43],[16,37],[9,27],[8,12]],c,c.lightened(.4),Color("#305a75"))
		_poly(i,[[24,11],[24,37],[16,30],[14,15]],c.lightened(.30))
		_line(i,24,10,24,37,Color("#d3fff7"),2)
	elif status.contains("Кров"):
		c=Color("#e67480")
		_poly(i,[[24,5],[39,27],[36,38],[24,43],[12,38],[9,27]],c,c.darkened(.5))
		_glow(i,20,27,10,c.lightened(.4),.45)
		_line(i,18,23,15,29,c.lightened(.4),2)
	elif status.contains("Гор") or status.contains("Ярость"):
		c=Color("#f5a163")
		_poly(i,[[24,4],[33,15],[33,23],[39,18],[42,33],[33,42],[14,42],[6,33],[12,16],[17,22]],Color("#d86c54"),c.darkened(.3))
		_poly(i,[[24,16],[31,27],[35,33],[29,39],[18,39],[13,32],[20,28]],c,Color("#fdd7a1"))
		_glow(i,24,30,9,Color("#ffe6b0"),.4)
	elif status.contains("Тень") or status.contains("Ослаб"):
		c=Color("#c2a1e5")
		_poly(i,[[4,24],[13,13],[24,9],[35,13],[44,24],[35,35],[24,39],[13,35]],c,Color("#55426d"))
		_ellipse(i,24,24,10,10,Color("#222e43"))
		_ellipse(i,24,24,5,5,c.lightened(.3))
		_line(i,10,38,38,10,Color("#e8d8f6"),3)
	else:
		c=Color("#ead28b")
		var points:Array=[]
		for n in 10:
			var a:float=-PI*.5+TAU*n/10
			var rad:float=19.0 if n%2==0 else 8.0
			points.append([24+roundi(cos(a)*rad),24+roundi(sin(a)*rad)])
		_poly(i,points,c,c.darkened(.4))
		_ellipse(i,24,24,5,5,c.lightened(.4))
	i.resize(size,size,Image.INTERPOLATE_LANCZOS)
	var tex:=ImageTexture.create_from_image(i)
	_cache[key]=tex
	return tex

## Cosmetic visual contract: only Economy's validated equipped rows are drawn.
## Battle receives the actual visual snapshot, never appearance guessed from VIP or gear rarity.
static func _cosmetic_visuals(actor:Variant)->Dictionary:
	if not actor is Dictionary:return {}
	# Live selected items always require the actual achievement proof;
	# a cached compact replay visual cannot override real equipped data.
	if actor.has("equipment") or actor.has("equipped") or actor.has("cosmetic_equipped"):
		if not actor.get("cosmetic_equipped",{}) is Dictionary:return {}
		var econ=load("res://scripts/economy.gd")
		if econ!=null and econ.has_method("cosmetic_visuals"):
			var result=econ.cosmetic_visuals(actor)
			if result is Dictionary:return result
		return {}
	if actor.has("cosmetic_visuals") and actor["cosmetic_visuals"] is Dictionary:
		return actor["cosmetic_visuals"]
	return {}

static func _cosmetic_signature(visuals:Dictionary)->String:
	var bits:PackedStringArray=[]
	for slot in ["wing","aura","weapon_skin","frame"]:
		var item=visuals.get(slot,{})
		if item is Dictionary and str(item.get("style","none"))!="none" and not str(item.get("style","")).is_empty():
			bits.append(slot+":"+str(item.get("id",item.get("style",""))))
	return "|".join(bits)

static func _blend_texture(dest:Image,tex:Texture2D)->void:
	var i:Image=tex.get_image()
	if i==null or i.is_empty():return
	if i.is_compressed():i.decompress()
	i.convert(Image.FORMAT_RGBA8)
	if i.get_size()!=dest.get_size():i.resize(dest.get_width(),dest.get_height(),Image.INTERPOLATE_LANCZOS)
	dest.blend_rect(i,Rect2i(Vector2i.ZERO,i.get_size()),Vector2i.ZERO)

## For a wide hero only: no resize, no crop, nominal square overlays are centered.
static func _blend_texture_centered(dest:Image,tex:Texture2D)->void:
	var i:Image=tex.get_image()
	if i==null or i.is_empty():return
	if i.is_compressed():i.decompress()
	i.convert(Image.FORMAT_RGBA8)
	var pos:Vector2i=(dest.get_size()-i.get_size())/2
	dest.blend_rect(i,Rect2i(Vector2i.ZERO,i.get_size()),pos)

static func _blend_texture_at(dest:Image,tex:Texture2D,pos:Vector2)->void:
	var i:Image=tex.get_image()
	if i==null or i.is_empty():return
	if i.is_compressed():i.decompress()
	i.convert(Image.FORMAT_RGBA8)
	dest.blend_rect(i,Rect2i(Vector2i.ZERO,i.get_size()),Vector2i(pos.round()))

## Exact same root/texture in static character pages and animated battle rigs.
## Never return a layer for an unearned/nonselected or baked-in pair.
static func wardrobe_wing_frame(actor:Variant,size:int=144,skin:int=0,pose:String="idle")->Dictionary:
	if not _wardrobe_wing_active(actor):return {}
	var tier:int=_appearance_tier(actor)
	var name:String=_hero_source_name(_class_key(actor),tier,skin,pose)
	if name.is_empty() and pose!="idle":name=_hero_source_name(_class_key(actor),tier,skin,"idle")
	var source:Texture2D=_asset(name) if not name.is_empty() else null
	if source==null:return {}
	var layout:Dictionary=_hero_layout(name,source.get_size(),size,true)
	var root:Vector2=WardrobeWing.canvas_point(name,source.get_size(),layout)
	if root.x<0:return {}
	var visuals:Dictionary=_visible_cosmetics(actor)
	var tex:Texture2D=_cosmetic_layer(visuals,"wing",WardrobeWing.layer_span(size))
	if tex==null:return {}
	return {"texture":tex,"root_canvas":root,"canvas_size":layout.canvas_size,"source":name,"style":str(visuals.wing.get("style",""))}

static func base_sprite(actor:Variant,size:int=144,skin:int=0)->Texture2D:
	return _base_sprite_render(actor,size,skin)

static func cosmetic_layers(actor:Variant,size:int=180)->Dictionary:
	var visuals:Dictionary=_visible_cosmetics(actor)
	var layers:Dictionary={}
	for slot in ["wing","aura","weapon_skin","frame"]:
		var t:Texture2D=_cosmetic_layer(visuals,slot,size)
		if t!=null:layers[slot]=t
	return layers

static func _svg_texture(svg:String,size:int)->Texture2D:
	var img:=Image.new()
	var err:Error=img.load_svg_from_string(svg,float(size)/512.0)
	if err!=OK or img.is_empty():return null
	return ImageTexture.create_from_image(img)

static func _cosmetic_layer(visuals:Dictionary,slot:String,size:int)->Texture2D:
	var item=visuals.get(slot,{})
	if not item is Dictionary:return null
	var style:String=str(item.get("style","none"))
	if style.is_empty() or style=="none":return null
	var key:String="cos_layer_%s_%s_%d"%[slot,str(item.get("id",style)),size]
	if _cache.has(key):return _cache[key]
	var bitmap:Texture2D=_asset("b11_wardrobe_wing_"+style) if slot=="wing" and style in WardrobeWing.STYLES else null
	if bitmap==null:bitmap=_asset("cosmetic_"+slot+"_"+style)
	if bitmap!=null:
		var t:Texture2D=_fit_cosmetic_bitmap(bitmap,size)
		_cache[key]=t
		return t
	var raw:Variant=item.get("color","80aee8")
	var col:Color=raw if raw is Color else Color.html(str(raw))
	if col.a<=0:col=Color("#83dce7")
	var hi:Color=col.lightened(.44)
	var lo:Color=col.darkened(.55)
	var material_key:String="cos_material_"+slot+"_"+str(item.get("id",style))
	if _cache.has(material_key):
		var source:Image=_cache[material_key].duplicate()
		source.resize(size,size,Image.INTERPOLATE_LANCZOS)
		var rendered:Texture2D=ImageTexture.create_from_image(source)
		_cache[key]=rendered
		return rendered
	var svg:String=""
	match slot:
		"wing":svg=_wing_svg(style,col,hi,lo)
		"aura":svg=_aura_svg(style,col,hi,lo)
		"weapon_skin":svg=_weapon_svg(style,col,hi,lo)
		"frame":svg=_frame_svg(style,col,hi,lo)
	if svg.is_empty():return null
	var high:Texture2D=_svg_texture(svg,512)
	if high==null:return null
	var original:Image=high.get_image()
	_cache[material_key]=original
	var source:Image=original.duplicate()
	source.resize(size,size,Image.INTERPOLATE_LANCZOS)
	var tex:Texture2D=ImageTexture.create_from_image(source)
	_cache[key]=tex
	return tex

static func _svg_header(col:Color,hi:Color,lo:Color)->String:
	return '<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512"><defs><linearGradient id="energy" x1="0" x2="1" y1="0" y2="1"><stop stop-color="#%s" stop-opacity=".97"/><stop offset=".35" stop-color="#%s" stop-opacity=".85"/><stop offset=".76" stop-color="#%s" stop-opacity=".83"/><stop offset="1" stop-color="#%s" stop-opacity=".20"/></linearGradient><radialGradient id="glow"><stop stop-color="#%s" stop-opacity=".76"/><stop offset=".35" stop-color="#%s" stop-opacity=".26"/><stop offset="1" stop-color="#%s" stop-opacity="0"/></radialGradient><linearGradient id="shine" x1="0" x2="1"><stop stop-color="#fff5d5" stop-opacity=".2"/><stop offset=".52" stop-color="#%s"/><stop offset="1" stop-color="#fffaff" stop-opacity=".65"/></linearGradient></defs>'%[hi.to_html(false),col.to_html(false),lo.to_html(false),col.to_html(false),hi.to_html(false),col.to_html(false),col.to_html(false),hi.to_html(false)]

static func _wing_svg(style:String,col:Color,hi:Color,lo:Color)->String:
	var s:String=_svg_header(col,hi,lo)
	s+='<ellipse cx="256" cy="205" rx="246" ry="179" fill="url(#glow)" opacity=".55"/>'
	var left:String=""
	if style in ["void","crimson"]:
		# Swept dragon-like membrane; original angular ribbing softened by colored gradients.
		left='<path d="M253 243 Q196 191 152 125 Q107 64 12 38 Q45 111 42 179 L82 147 L64 239 L112 210 L105 312 L152 282 Q164 338 205 354 Q218 292 253 243Z" fill="url(#energy)" stroke="#%s" stroke-width="2.7"/>'%lo.to_html(false)
		left+='<path d="M253 243 Q194 158 12 38 M253 243 Q156 188 42 179 M230 259 Q154 236 64 239 M221 278 Q168 288 105 312" stroke="url(#shine)" stroke-width="4" fill="none" opacity=".8"/>'
		left+='<path d="M250 232 Q214 165 195 140 Q175 68 148 28 Q149 106 174 172 L206 238 L223 291Z" fill="url(#energy)" stroke="#%s" stroke-width="2"/>'%hi.to_html(false)
	else:
		# Celestial / crystalline feathers: layered long curved feathers with luminous spines.
		left='<path d="M254 239 Q223 170 160 110 Q104 63 17 42 Q45 119 92 169 Q48 161 17 138 Q50 219 101 249 Q63 245 37 230 Q82 305 132 324 Q108 324 84 310 Q135 370 196 362 Q228 321 254 239Z" fill="url(#energy)" stroke="#%s" stroke-width="2.3"/>'%lo.to_html(false)
		left+='<path d="M247 231 Q205 164 112 92 Q52 49 17 42 Q63 147 148 197 Q193 232 247 231Z" fill="url(#energy)" stroke="#%s" stroke-width="2"/>'%hi.to_html(false)
		left+='<path d="M247 252 Q191 189 98 155 Q40 126 21 135 Q67 229 168 262 Q208 270 247 252Z" fill="url(#energy)" stroke="#%s" stroke-width="2.2"/>'%hi.to_html(false)
		left+='<path d="M242 277 Q172 245 104 231 Q61 221 38 230 Q91 307 177 306 Q211 303 242 277Z" fill="url(#energy)" stroke="#%s" stroke-width="2"/>'%hi.to_html(false)
		left+='<path d="M228 301 Q166 284 122 292 Q92 296 84 310 Q126 359 184 350 Q217 337 228 301Z" fill="url(#energy)" stroke="#%s" stroke-width="2"/>'%hi.to_html(false)
		left+='<path d="M255 237 Q225 141 192 94 Q168 63 148 58 Q171 138 201 201 Q223 236 255 237Z" fill="url(#energy)" stroke="#%s" stroke-width="2.6"/>'%hi.to_html(false)
		if style in ["frost","storm","astral"]:
			left+='<path d="M40 77 L102 103 L163 180 L84 148Z M60 172 L127 192 L180 244 L96 219Z M101 253 L162 271 L205 310 L145 293Z" fill="#%s" opacity=".56" stroke="#f4ffff" stroke-width="1"/>'%hi.to_html(false)
		if style in ["celestial","sovereign","sunfire"]:
			left+='<path d="M247 250 Q187 158 17 42 M237 268 Q177 216 21 135 M227 294 Q166 263 38 230 M205 322 Q151 315 84 310" fill="none" stroke="#fff4cf" stroke-width="2.5" opacity=".77"/>'
	left+='<path d="M252 245 Q210 215 174 191 Q129 146 72 102 M239 273 Q175 255 112 219 M228 294 Q180 291 139 264" stroke="url(#shine)" stroke-width="2.8" fill="none" opacity=".88"/>'
	# Distinct layered feathers/ribs in mirrored geometry; wings stay behind full-body art.
	s+='<g>'+left+'</g><g transform="translate(512 0) scale(-1 1)">'+left+'</g>'
	for n in range(18):
		var x:float=18.0+fmod(float(n)*37.13,218.0)
		var y:float=35.0+fmod(float(n)*59.71,321.0)
		for xx in [x,512-x]:
			s+='<path d="M%.1f %.1f l3 -5 3 5 -3 5z" fill="#%s" opacity=".75"/>'%[xx,y,hi.to_html(false)]
	s+='<ellipse cx="256" cy="228" rx="70" ry="112" fill="url(#glow)" opacity=".38"/></svg>'
	return s

static func _aura_svg(style:String,col:Color,hi:Color,_lo:Color)->String:
	var s:String=_svg_header(col,hi,_lo)
	s+='<ellipse cx="256" cy="444" rx="207" ry="67" fill="url(#glow)"/>'
	for j in 3:
		s+='<ellipse cx="256" cy="444" rx="%d" ry="%d" fill="none" stroke="#%s" stroke-width="%d" opacity=".72"/>'%[171-j*18,41-j*5,hi.to_html(false),3 if j==0 else 1]
	var count:int=16 if style in ["astral","sovereign","relic"] else 10
	for n in count:
		var a:float=TAU*float(n)/count
		var x:float=256+cos(a)*153
		var y:float=444+sin(a)*36
		s+='<path d="M%.1f %.1f l5 -2 5 2 -5 2z" fill="#%s" opacity=".90"/>'%[x-5,y,hi.to_html(false)]
	s+='<ellipse cx="256" cy="266" rx="106" ry="180" fill="url(#glow)" opacity=".25"/>'
	for n in range(12):
		var x:float=92.0+fmod(n*29.31,328.0)
		var y:float=326.0+fmod(n*37.81,100.0)
		s+='<circle cx="%.1f" cy="%.1f" r="%.1f" fill="#%s" opacity=".6"/>'%[x,y,1.5+float(n%3),hi.to_html(false)]
	return s+'</svg>'

static func _weapon_svg(style:String,col:Color,hi:Color,lo:Color)->String:
	var s:String=_svg_header(col,hi,lo)
	# Flowing magical ribbon beside the wielded weapon; transparent and class-independent.
	var line:String='M351 396 Q403 332 413 266 Q426 195 384 122'
	if style in ["flame","astral"]:
		line='M356 408 Q379 346 411 302 Q435 241 406 178 Q406 141 380 111'
	s+='<path d="%s" stroke="#%s" stroke-width="18" opacity=".20" stroke-linecap="round" fill="none"/>'%[line,col.to_html(false)]
	s+='<path d="%s" stroke="#%s" stroke-width="7" opacity=".82" stroke-linecap="round" fill="none"/>'%[line,hi.to_html(false)]
	s+='<path d="%s" stroke="#f2ffff" stroke-width="2" opacity=".90" stroke-linecap="round" fill="none"/>'%line
	s+='<ellipse cx="405" cy="273" rx="91" ry="160" fill="url(#glow)" opacity=".32"/>'
	for n in range(12):
		var x:float=365.0+fmod(n*19.7,79.0)
		var y:float=130.0+fmod(n*51.7,275.0)
		s+='<path d="M%.1f %.1f l2 -5 2 5 -2 5z" fill="#%s" opacity=".8"/>'%[x,y,hi.to_html(false)]
	return s+'</svg>'

static func _frame_svg(style:String,col:Color,hi:Color,lo:Color)->String:
	var s:String=_svg_header(col,hi,lo)
	s+='<path d="M28 5 H484 L507 28 V484 L484 507 H28 L5 484 V28 Z" fill="none" stroke="#%s" stroke-width="7"/>'%lo.to_html(false)
	s+='<path d="M31 12 H481 L500 31 V481 L481 500 H31 L12 481 V31 Z" fill="none" stroke="url(#shine)" stroke-width="5"/>'
	s+='<path d="M35 21 H477 L491 35 V477 L477 491 H35 L21 477 V35 Z" fill="none" stroke="#%s" stroke-width="2" opacity=".86"/>'%col.to_html(false)
	for p in [[29,29],[483,29],[29,483],[483,483]]:
		s+='<path d="M%d %d l12 -16 16 12 -12 16z" fill="url(#energy)" stroke="#%s" stroke-width="2"/>'%[p[0]-13,p[1]+1,hi.to_html(false)]
	if style in ["sovereign","astral","gold"]:
		s+='<path d="M226 24 L256 6 L286 24 L256 39 Z" fill="url(#energy)" stroke="#fff3c5" stroke-width="2.5"/>'
	return s+'</svg>'

## Cosmetic textures use a consistent full square canvas. Keep their authored anchor
## (wings behind shoulders, aura at feet) rather than cropping and bottom-aligning them.
static func _fit_cosmetic_bitmap(tex:Texture2D,size:int)->Texture2D:
	var i:Image=tex.get_image()
	if i==null or i.is_empty():return tex
	if i.is_compressed():i.decompress()
	i.convert(Image.FORMAT_RGBA8)
	var f:float=minf(float(size)/i.get_width(),float(size)/i.get_height())
	var wh:=Vector2i(maxi(1,roundi(i.get_width()*f)),maxi(1,roundi(i.get_height()*f)))
	i.resize(wh.x,wh.y,Image.INTERPOLATE_LANCZOS)
	var dest:Image=_img(size,size)
	dest.blend_rect(i,Rect2i(Vector2i.ZERO,wh),Vector2i((size-wh.x)/2,(size-wh.y)/2))
	return ImageTexture.create_from_image(dest)

## Cosmetic combinations across 1000 persistent NPCs can otherwise accumulate indefinitely.
## Current scene nodes retain their Texture2D references safely after an old cache entry is evicted.
static func _put_dynamic(key:String,value:Texture2D)->void:
	_cache[key]=value
	if not _dynamic_cache_order.has(key):
		_dynamic_cache_order.append(key)
	while _dynamic_cache_order.size()>DYNAMIC_CACHE_LIMIT:
		var old:String=_dynamic_cache_order.pop_front()
		_cache.erase(old)

## Actual class-action IDs from Combat, not an unlocked-skill list. UI displays only returned legal skills.
static func skill_icon(class_id:String,skill_id:String,size:int=40)->Texture2D:
	var cls:String=_class_key(class_id)
	if cls=="archer":
		match skill_id:
			"basic":return icon("bow",2,size)
			"primary":return icon("bow_aimed",3,size)
			"utility":return icon("bow_volley",4,size)
	if cls=="berserker":
		match skill_id:
			"basic":return icon("greatsword",2,size)
			"primary":return icon("greatsword_cleave",3,size)
			"utility":return status_icon("Ярость",size)
	if skill_id=="basic":
		return icon("staff" if cls=="mage" else "dagger" if cls=="assassin" else "weapon",2,size)
	if skill_id=="primary":
		if cls=="mage":return status_icon("Горение",size)
		if cls=="assassin":return status_icon("Кровотечение",size)
		return status_icon("Оглушение",size)
	if skill_id=="utility":
		if cls=="assassin":return status_icon("Тень",size)
		return status_icon("Щит",size)
	return icon("crystal",2,size)


static func spark_texture()->Texture2D:
	if _cache.has("vfx_soft_spark"):return _cache["vfx_soft_spark"]
	var i:=Image.create_empty(32,32,false,Image.FORMAT_RGBA8)
	for y in range(32):
		for x in range(32):
			var radius:float=Vector2(x-15.5,y-15.5).length()/15.5
			var alpha:float=pow(maxf(0.0,1.0-radius),1.8)
			i.set_pixel(x,y,Color(1,1,1,alpha))
	var tex:=ImageTexture.create_from_image(i)
	_cache["vfx_soft_spark"]=tex
	return tex

static func additive_material()->CanvasItemMaterial:
	if _cache.has("vfx_additive"):return _cache["vfx_additive"]
	var mat:=CanvasItemMaterial.new()
	mat.blend_mode=CanvasItemMaterial.BLEND_MODE_ADD
	_cache["vfx_additive"]=mat
	return mat

static func slash_curve()->Curve:
	if _cache.has("vfx_slash_curve"):return _cache["vfx_slash_curve"]
	var c:=Curve.new()
	c.add_point(Vector2(0,0.12))
	c.add_point(Vector2(.45,1.0))
	c.add_point(Vector2(1,.08))
	_cache["vfx_slash_curve"]=c
	return c
