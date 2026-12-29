extends RefCounted
## Opt-in skins for the city journal and four adventure pages. Not a global
## theme replacement. The callers own every value, interaction and hit target.
const INK := Color("#121c24")
const LINEN := Color("#eee9da")
const TEAL := Color("#7dcdcc")
const BRASS := Color("#d6b77d")
const LINE := Color("#364650")

static func surface(fill: Color, edge: Color = LINE, pad_x: int = 9, pad_y: int = 6, marked: bool = false) -> StyleBoxFlat:
	var st:=StyleBoxFlat.new()
	st.bg_color=fill
	st.border_color=edge
	st.border_width_bottom=1
	st.border_width_left=3 if marked else 0
	st.content_margin_left=pad_x
	st.content_margin_right=pad_x
	st.content_margin_top=pad_y
	st.content_margin_bottom=pad_y
	st.set_corner_radius_all(2)
	return st

static func navigation(button: Button, selected_ink: Color = TEAL) -> void:
	var idle:=surface(Color(0,0,0,0),Color(0,0,0,0),8,3)
	var hot:=surface(Color("#20313a"),Color("#48636a"),8,3)
	var on:=surface(Color("#23373e"),selected_ink,8,3)
	on.border_width_bottom=2
	button.add_theme_stylebox_override("normal",idle)
	button.add_theme_stylebox_override("hover",hot)
	button.add_theme_stylebox_override("pressed",on)
	button.add_theme_stylebox_override("hover_pressed",on)
	button.add_theme_color_override("font_color",Color("#bcc5c8"))
	button.add_theme_color_override("font_hover_color",LINEN)
	button.add_theme_color_override("font_pressed_color",Color("#eff9ef"))
	button.add_theme_color_override("font_hover_pressed_color",Color("#eff9ef"))

static func small_metric(ui, parent: Control, heading: String, value: String, accent: Color, hint: String = "") -> void:
	var plate:=PanelContainer.new()
	plate.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	plate.add_theme_stylebox_override("panel",surface(INK,LINE,10,5))
	parent.add_child(plate)
	var col: VBoxContainer=ui._v(plate,0)
	ui._text(col,heading,13,ui.MUTED,true)
	ui._text(col,value,20,accent,true)
	if not hint.is_empty(): ui._text(col,hint,13,ui.MUTED,true)

## The first authored stage of the chosen land supplies its environment family,
## also on elite/heroic variations. Unknown future regions retain the original generic dungeon artwork.
static func land_scene(dungeon: Dictionary) -> String:
	var stages: Array=dungeon.get("stages",[])
	if stages.is_empty():return "dungeon"
	var variant:=str(stages[0].get("art_variant",""))
	if variant.begins_with("goblin"):return "forest"
	if variant.begins_with("mine") or variant=="miner":return "mine"
	if variant in ["skeleton","ghoul","lich","necromancer"]:return "crypt"
	if variant.begins_with("fire") or variant=="sentinel":return "volcano"
	if variant in ["drake","world_boss"] or variant.begins_with("dragon"):return "dragon"
	return "dungeon"

static func encounter_art(ui, parent: Control, actor: Dictionary) -> void:
	var stage:=Control.new()
	stage.custom_minimum_size=Vector2(0,200)
	stage.clip_contents=true
	stage.mouse_filter=Control.MOUSE_FILTER_IGNORE
	parent.add_child(stage)
	ui._background(stage,"tower")
	var art:=TextureRect.new()
	if ui.Art!=null:art.texture=ui.Art.sprite(actor,370,0)
	art.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art.offset_top=8;art.offset_bottom=-5
	art.mouse_filter=Control.MOUSE_FILTER_IGNORE
	stage.add_child(art)
	stage.set_meta("tower_encounter_art",str(actor.get("art_variant","")))

static func boss_stat(ui, grid: Control, index: int, title: String, value: String) -> void:
	var mat:=PanelContainer.new()
	mat.add_theme_stylebox_override("panel",surface(Color("#1a2932") if (index/2)%2==0 else Color("#16232c"),Color("#34434a"),8,4))
	mat.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	grid.add_child(mat)
	var row: HBoxContainer=ui._h(mat,10)
	ui._text(row,title,15,ui.MUTED).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ui._text(row,value,16,LINEN)
