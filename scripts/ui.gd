extends Control

# Main game shell. All visible game state is pulled from the persistent Game.
# Midnight steel, muted parchment, antique gold. Use saturated colour for
# actual item rarity/status and selection rather than outlining everything.
const GOLD = Color("e4c28a")
const TEAL = Color("7dc5c8")
const BLUE = Color("5d9bb9")
const IVORY = Color("eee9df")
const MUTED = Color("adb8bd")
const GREEN = Color("9cd09b")
const RED = Color("ea9b8a")
const OBSIDIAN = Color("10161d")
const SURFACE = Color("19232c")
const BRONZE = Color("6b5b43")
const Heraldry=preload("res://scripts/ui_heraldry.gd")
const UI_PREFS_PATH = "user://rubezh_ui_layout.cfg"
const RARITY = ["common", "uncommon", "rare", "epic", "legendary", "mythic"]
const SLOT_KEYS = ["weapon", "helmet", "chest", "gloves", "boots", "ring", "amulet"]
const SLOT_NAMES = {"weapon":"Оружие", "helmet":"Шлем", "chest":"Доспех", "gloves":"Перчатки", "boots":"Сапоги", "ring":"Кольцо", "amulet":"Амулет"}
const CLASS_NAMES = {"warrior":"Воин", "assassin":"Убийца", "mage":"Маг", "berserker":"Берсерк"}
const CLASS_DESCRIPTIONS = {"warrior":"Стойкость • оглушение • отражение", "assassin":"Скорость • крит • кровотечение", "mage":"Магия • щиты • массовый урон", "berserker":"Двуручный меч • ярость • без щита"}
# Economy owns the actual wardrobe tier; these names are only for compatibility
# when the base-version scripts are used on their own before integration.
const VISUAL_TIER_NAMES=["Базовый","Усиленный","Элитный","Трофейный","Реликтовый","Легендарный","Астральный"]
const HERO_TIER_SUFFIXES=["_novice","_mid","","_prestige_1","_prestige_2","_prestige_3","_prestige_4"]
const MODE_NAMES = {"f2p":"F2P — без доната", "small":"Малый донатер", "medium":"Средний донатер", "whale":"Кит", "sandbox":"Песочница — безлимит"}
const TAB_DATA = [["city","Город"],["hero","Герой"],["inventory","Инвентарь"],["dungeon","Подземелья"],["tower","Башня"],["arena","Арена"],["boss","Мировой босс"],["packs","Сундуки"],["shop","Магазин"],["vip","VIP"],["ranking","Рейтинг"],["guilds","Гильдии"],["auction","Аукцион"],["seasons","Сезоны"],["party","Группа"],["chat","Чат"]]
var Art
var guild_ui
var arena_ui
var calendar_ui
var auction_ui
var party_ui
var chat_ui
var chronicle_ui
var stats_ui
var stats_actor_id=""
var score_record:Dictionary={}
var score_return="stats"
var Chronicle
var feed_filter="Важное"
var manual_ui
var manual_mode=false
var manual_auto_play=false
var manual_auto_speed=1
var manual_timer:Timer
var manual_snapshot:Dictionary={}
var manual_catchup_before=false
var display_font: Font
var title_font: Font
var frame_cache:Dictionary={}
var Combat
var Economy
var game
var current_tab = "city"
var selected_class = "warrior"
var selected_avatar = 0
var selected_mode = "f2p"
var selected_profile = ""
var profile_return="ranking"
var profile_section="overview"
var history_actor_id=""
var history_filter="all"
var history_page=0
const HISTORY_PAGE_SIZE=20
var ranking_by="rating"
var ranking_page=0
var ranking_portraits=false
var expanded_season=-1
var wardrobe_slot="wing"
const COSMETIC_SLOTS={"wing":"Крылья","aura":"Ауры","weapon_skin":"Внешний вид оружия","frame":"Рамки портрета"}
var ranking_query = ""
const RANK_PAGE_SIZE = 16
var last_view_signature = ""
var last_view_refresh = 0
var selected_item = ""
var selected_dungeon = 0
var selected_difficulty="normal"
var inventory_filter = -1
var inventory_page=0
var inventory_query=""
const INVENTORY_PAGE_SIZE=24
var battle_return = "city"
var shell: VBoxContainer
var shell_top: Control
var shell_nav: Control
var shell_left: Control
var shell_right: Control
var shell_chat: Control
var chat_detail: VBoxContainer
var chat_toggle: Button
var chat_expanded=false
var banner: Label
var center: VBoxContainer
var center_scroll: ScrollContainer
var left: VBoxContainer
var right_feed: RichTextLabel
var right_top: VBoxContainer
var rare_list: VBoxContainer
var chat_text: RichTextLabel
var chat_input: LineEdit
var header_labels: Dictionary = {}
var nav_buttons: Dictionary = {}
var last_side_key = ""
var last_feed_key = ""
var last_top_key = ""
var last_chat_key = ""
var active_battle: Control
var battle_speed = 1
var battle_result: Dictionary = {}
var modal: Control
var notice_generation = 0
var refresh_timer: Timer
var offline_panel: PanelContainer
var offline_text: Label
var offline_close: Button
var offline_market_button:Button
var offline_dismissed = false
var city_donors: HBoxContainer
var city_online: Label
var city_note: Label
var city_daily: Label
var city_chest: Label
var city_boss: Label
var city_crystals: Label
var city_donor_key = ""
var boss_timer: Label
var boss_challenge: Button
var preview_title: Label
var preview_missing: Label
var preview_material: ShaderMaterial
var portrait_preview: TextureRect
var header_portrait:TextureRect
var tier_gallery_view:Control
var class_buttons: Dictionary = {}
var avatar_label: Label
var mode_option: OptionButton
var mode_budget_label:Label
var name_input: LineEdit
var server_input: LineEdit

func _ready() -> void:
	Art = load("res://scripts/art.gd")
	Combat = load("res://scripts/combat.gd")
	Economy = load("res://scripts/economy.gd")
	if ResourceLoader.exists("res://scripts/guilds.gd") and ResourceLoader.exists("res://scripts/ui_guild.gd"):guild_ui=load("res://scripts/ui_guild.gd").new()
	if ResourceLoader.exists("res://scripts/auction.gd") and ResourceLoader.exists("res://scripts/ui_auction.gd"):auction_ui=load("res://scripts/ui_auction.gd").new()
	if ResourceLoader.exists("res://scripts/parties.gd"):party_ui=load("res://scripts/ui_party.gd").new()
	arena_ui=load("res://scripts/ui_arena_team.gd").new()
	calendar_ui=load("res://scripts/ui_calendar.gd").new()
	chat_ui=load("res://scripts/ui_chat.gd").new()
	Chronicle=load("res://scripts/ui_chronicle.gd")
	chronicle_ui=Chronicle.new()
	stats_ui=load("res://scripts/ui_stats.gd").new()
	game = get_node_or_null("/root/Game")
	if Art != null:
		theme = Art.theme().duplicate(true)
	else:
		theme=Theme.new()
	_apply_premium_theme(theme)
	_load_ui_preferences()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	if ResourceLoader.exists("res://assets/fonts/NotoSans-Regular.ttf"):
		theme.default_font=load("res://assets/fonts/NotoSans-Regular.ttf")
	if ResourceLoader.exists("res://assets/fonts/NotoSans-Bold.ttf"):
		display_font=load("res://assets/fonts/NotoSans-Bold.ttf")
	else:
		var fallback=SystemFont.new();fallback.font_names=PackedStringArray(["Segoe UI","Noto Sans","Arial","DejaVu Sans"]);fallback.font_weight=700;fallback.multichannel_signed_distance_field=true
		display_font=fallback
	if ResourceLoader.exists("res://assets/fonts/NotoSerif-Bold.ttf"):
		title_font=load("res://assets/fonts/NotoSerif-Bold.ttf")
	else:
		title_font=display_font
	_build_backdrop()
	if game == null:
		var label = _label("Не удалось загрузить игровой мир", 30, RED)
		add_child(label)
		return
	game.connect("session_created", _session_created)
	game.connect("battle_started", _on_battle)
	game.connect("pack_opened", _on_pack)
	game.connect("notice", _show_notice)
	if game.has_signal("manual_updated"):
		game.connect("manual_updated",_on_manual)
		manual_ui=load("res://scripts/ui_manual.gd").new()
	_refresh_scene()
	if manual_ui!=null and _manual_active():call_deferred("_restore_manual")
	refresh_timer = Timer.new()
	refresh_timer.wait_time = 0.65
	refresh_timer.timeout.connect(_refresh_live)
	add_child(refresh_timer)
	refresh_timer.start()
	manual_timer=Timer.new()
	manual_timer.wait_time=1.0
	manual_timer.timeout.connect(_manual_auto_tick)
	add_child(manual_timer)

func _session_created() -> void:
	current_tab = "city"
	selected_item=""
	inventory_page=0
	inventory_query=""
	selected_profile=""
	selected_dungeon=0
	selected_difficulty="normal"
	offline_dismissed=false
	_refresh_scene()

func _refresh_scene() -> void:
	notice_generation+=1
	if is_instance_valid(shell):
		remove_child(shell)
		shell.queue_free()
	if is_instance_valid(modal):
		remove_child(modal)
		modal.queue_free()
	shell = VBoxContainer.new()
	shell.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shell.offset_left=16
	shell.offset_right=-16
	shell.offset_top=10
	shell.offset_bottom=-10
	shell.add_theme_constant_override("separation", 6)
	add_child(shell)
	if _actor().is_empty():
		_build_creation()
	else:
		_build_shell()

func _actor() -> Dictionary:
	return game.player if is_instance_valid(game) else {}

func _fmt(value) -> String:
	var n = int(value)
	if n < 0: return "∞"
	var s = str(n)
	var result = ""
	for i in range(s.length()):
		if i > 0 and (s.length()-i) % 3 == 0: result += " "
		result += s[i]
	return result

func _calendar() -> float:
	return float(game.calendar_minutes()) if game.has_method("calendar_minutes") else float(game.time_min)

func _display_time() -> float:
	return float(game.display_time_minutes()) if game.has_method("display_time_minutes") else float(game.time_min)

func _energy(a: Dictionary = {}) -> int:
	return int(game.energy_of(a)) if game.has_method("energy_of") else 100

func _catching_up() -> bool:
	return bool(game.get("offline_catchup_active"))

func _time_string(t: float) -> String:
	var m = int(t)
	return "День %d · %02d:%02d" % [m/1440 + 1,(m%1440)/60,m%60]

func _short_time(t: float) -> String:
	var origin = float(game.get("clock_origin_min")) if game.has_method("calendar_minutes") else 0.0
	var m = int(t+origin)
	return "%02d:%02d" % [(m%1440)/60,m%60]

func _rarity(item: Dictionary) -> int:
	return clampi(int(item.get("rarity",0)),0,5)

func _rarity_color(r: int) -> Color:
	if Economy != null: return Economy.rarity_color(r)
	return [Color("b8bbb7"), Color("80d37b"), Color("77adff"), Color("bc8af4"), Color("fbc65b"), Color("ff6964")][clampi(r,0,5)]

func _rarity_name(r: int) -> String:
	return ["Обычная", "Необычная", "Редкая", "Эпическая", "Легендарная", "Мифическая"][clampi(r,0,5)]

func _build_backdrop() -> void:
	var back = ColorRect.new()
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var shader=Shader.new()
	shader.code="""shader_type canvas_item;
render_mode unshaded;
void fragment(){
 vec2 uv=UV;
 float warm=exp(-length((uv-vec2(.16,.06))*vec2(1.0,1.3))*4.2);
 float cool=exp(-length((uv-vec2(.82,.56))*vec2(1.3,1.0))*3.5);
 float vignette=1.0-smoothstep(.22,.82,length(uv-vec2(.5,.46)));
 float grain=fract(sin(dot(FRAGCOORD.xy,vec2(12.9898,78.233)))*43758.5453);
 vec3 col=vec3(.034,.047,.061)+vec3(.047,.031,.013)*warm+vec3(.008,.025,.033)*cool+vec3(.009,.013,.016)*vignette+grain*.003;
 COLOR=vec4(col,1.0);
}"""
	var mat=ShaderMaterial.new()
	mat.shader=shader
	back.material=mat
	add_child(back)

func _style(bg: Color, edge: Color = BRONZE, width_px: int = 1, pad: int = 8) -> StyleBoxFlat:
	var st = StyleBoxFlat.new()
	st.bg_color = bg
	st.border_color = edge
	st.set_border_width_all(width_px)
	st.content_margin_left = pad
	st.content_margin_right = pad
	st.content_margin_top = mini(pad,6)
	st.content_margin_bottom = mini(pad,6)
	st.set_corner_radius_all(3)
	st.anti_aliasing=true
	return st

func _flat_box(bg:Color,edge:Color,pad_x:int=9,pad_y:int=4,bottom_accent:bool=false)->StyleBoxFlat:
	var st=_style(bg,edge,0 if bottom_accent else 1,0)
	st.content_margin_left=pad_x
	st.content_margin_right=pad_x
	st.content_margin_top=pad_y
	st.content_margin_bottom=pad_y
	if bottom_accent:st.border_width_bottom=2
	return st

func _apply_premium_theme(t:Theme)->void:
	t.default_font_size=17
	var panel=_flat_box(SURFACE,Color("3a4146"),10,7)
	var normal=_flat_box(Color("202c35"),Color("43515b"),9,4)
	var hover=_flat_box(Color("34414a"),Color("9b8766"),9,4)
	var selected=_flat_box(Color("39424a"),GOLD,9,4)
	var disabled=_flat_box(Color("172029"),Color("2e3942"),9,4)
	var edit=_flat_box(Color("111a22"),Color("3e4c56"),10,5)
	var focus=_flat_box(Color(0,0,0,0),GOLD,0,0)
	for node_type in ["Panel","PanelContainer","PopupPanel","AcceptDialog","Window","PopupMenu","TabContainer"]:
		t.set_stylebox("panel",node_type,panel)
	for node_type in ["Button","OptionButton","CheckButton","CheckBox","MenuButton"]:
		t.set_stylebox("normal",node_type,normal)
		t.set_stylebox("hover",node_type,hover)
		t.set_stylebox("pressed",node_type,selected)
		t.set_stylebox("disabled",node_type,disabled)
		t.set_stylebox("focus",node_type,focus)
		t.set_color("font_color",node_type,IVORY)
		t.set_color("font_hover_color",node_type,GOLD)
		t.set_color("font_pressed_color",node_type,GOLD)
		t.set_color("font_disabled_color",node_type,Color("7e8d95"))
		t.set_constant("outline_size",node_type,0)
	for node_type in ["LineEdit","TextEdit"]:
		t.set_stylebox("normal",node_type,edit)
		t.set_stylebox("focus",node_type,_flat_box(Color("151f28"),GOLD,10,5))
		t.set_stylebox("read_only",node_type,disabled)
		t.set_color("font_color",node_type,IVORY)
		t.set_color("font_placeholder_color",node_type,MUTED)
		t.set_color("caret_color",node_type,GOLD)
	t.set_color("font_color","Label",IVORY)
	t.set_constant("outline_size","Label",0)
	t.set_color("default_color","RichTextLabel",IVORY)
	t.set_stylebox("normal","RichTextLabel",StyleBoxEmpty.new())
	t.set_stylebox("panel","TooltipPanel",_flat_box(Color("202833"),BRONZE,9,5))
	t.set_color("font_color","TooltipLabel",IVORY)
	t.set_stylebox("background","ProgressBar",_flat_box(Color("0b121a"),Color("414a50"),0,0))
	t.set_stylebox("fill","ProgressBar",_flat_box(Color("937247"),Color("b59768"),0,0))
	t.set_color("font_color","ProgressBar",IVORY)
	for scroll_type in ["HScrollBar","VScrollBar"]:
		t.set_stylebox("scroll",scroll_type,_flat_box(Color("151c23"),Color("20262b"),2,2))
		t.set_stylebox("grabber",scroll_type,_flat_box(Color("58636a"),Color("767b75"),2,2))
		t.set_stylebox("grabber_highlight",scroll_type,hover)
		t.set_stylebox("grabber_pressed",scroll_type,selected)
	t.set_stylebox("hover","PopupMenu",hover)
	t.set_color("font_color","PopupMenu",IVORY)
	t.set_color("font_hover_color","PopupMenu",GOLD)
	t.set_stylebox("panel","ItemList",edit)
	t.set_stylebox("selected","ItemList",selected)
	t.set_stylebox("selected_focus","ItemList",hover)
	t.set_stylebox("tab_selected","TabContainer",selected)
	t.set_stylebox("tab_unselected","TabContainer",normal)
	t.set_color("font_selected_color","TabContainer",GOLD)
	t.set_color("font_unselected_color","TabContainer",MUTED)
	t.set_constant("separation","HBoxContainer",6)
	t.set_constant("separation","VBoxContainer",5)
	t.set_constant("h_separation","GridContainer",7)
	t.set_constant("v_separation","GridContainer",5)

func _load_ui_preferences()->void:
	var cfg=ConfigFile.new()
	if cfg.load(UI_PREFS_PATH)==OK:
		chat_expanded=bool(cfg.get_value("layout","compact_chat",false))

func _save_ui_preferences()->void:
	var cfg=ConfigFile.new()
	cfg.load(UI_PREFS_PATH)
	cfg.set_value("layout","compact_chat",chat_expanded)
	if cfg.save(UI_PREFS_PATH)!=OK:push_warning("Не удалось сохранить настройку интерфейса.")

func _toggle_compact_chat()->void:
	chat_expanded=not chat_expanded
	_save_ui_preferences()
	_sync_compact_chat()
	if current_tab=="guilds":_render_center(true)

func _sync_compact_chat()->void:
	if is_instance_valid(chat_detail):
		chat_detail.visible=chat_expanded and current_tab!="chat" and current_tab not in ["battle","manual"]
	if is_instance_valid(chat_toggle):
		chat_toggle.text="Свернуть чат" if chat_expanded and current_tab!="chat" else "Чат ▾"
		chat_toggle.disabled=current_tab=="chat"

func _metal_frame(bg:Color,edge:Color,pad:int,compact:bool=false)->StyleBox:
	# A single fine boundary instead of three competing metallic frames.
	# Deliberate rarity, selected items and action accents retain their colour.
	var key="%s_%s_%d_%s" % [bg.to_html(),edge.to_html(),pad,compact]
	if frame_cache.has(key):return frame_cache[key]
	var toned=bg
	if maxf(bg.r,maxf(bg.g,bg.b))<.55 and bg.a>0.0:
		toned=bg.lerp(Color(0.081,0.11,0.15,bg.a),.40)
	var border=edge
	if edge.a>.1 and maxf(edge.r,maxf(edge.g,edge.b))<.85:
		border=edge.lerp(Color(0.28,0.31,0.32,edge.a),.60)
	var st=_style(toned,border,1,mini(pad,12))
	st.set_corner_radius_all(3)
	if not compact:st.content_margin_top=mini(pad,8);st.content_margin_bottom=mini(pad,8)
	frame_cache[key]=st
	return st

func _button_skin(b:Button, accent:Color=GOLD, primary:bool=false) -> void:
	var fill=Color("252a2d")
	var edge=Color("665942") if accent==GOLD else Color("4a565d")
	if accent==GREEN:
		fill=Color("22372f");edge=Color("64785a")
	elif accent==RED:
		fill=Color("392a2d");edge=Color("74494b")
	elif accent==TEAL:
		fill=Color("20323c");edge=Color("536f75")
	if primary:
		fill=Color("6f5030");edge=Color("c49b62")
		b.add_theme_color_override("font_color",IVORY)
	var hover=fill.lightened(.11)
	var normal=_flat_box(fill,edge,9,3);normal.set_corner_radius_all(3);normal.shadow_color=Color(0,0,0,.24);normal.shadow_size=1;normal.shadow_offset=Vector2(0,1)
	var hovered=_flat_box(hover,GOLD if primary else edge.lightened(.22),9,3);hovered.shadow_color=Color(0,0,0,.4);hovered.shadow_size=2;hovered.shadow_offset=Vector2(0,1)
	b.add_theme_stylebox_override("normal",normal)
	b.add_theme_stylebox_override("hover",hovered)
	b.add_theme_stylebox_override("pressed",_flat_box(fill.lightened(.08),GOLD,9,3,true))
	b.add_theme_stylebox_override("disabled",_flat_box(Color("18222b"),Color("303a42"),8,3))
	b.add_theme_stylebox_override("focus",_flat_box(Color(0,0,0,0),GOLD,0,0))
	b.add_theme_color_override("font_pressed_color",GOLD)
	b.add_theme_color_override("font_hover_color",IVORY)
	b.add_theme_color_override("font_disabled_color",Color("849198"))
	b.add_theme_constant_override("outline_size",0)

func _nav_skin(b:Button) -> void:
	var idle=_flat_box(Color("151f29"),Color("36434a"),5,2,true);idle.border_width_bottom=1
	var hover=_flat_box(Color("273642"),Color("81918a"),5,2,true)
	var active=_flat_box(Color("34352e"),Color("bc975f"),5,2,true);active.border_width_bottom=2;active.border_width_top=1;active.corner_radius_top_left=5;active.corner_radius_top_right=5
	active.shadow_size=2;active.shadow_color=Color(0,0,0,.34);active.shadow_offset=Vector2(0,1)
	b.add_theme_stylebox_override("normal",idle)
	b.add_theme_stylebox_override("hover",hover)
	b.add_theme_stylebox_override("pressed",active)
	b.add_theme_stylebox_override("focus",_flat_box(Color(0,0,0,0),GOLD,0,0))
	b.add_theme_color_override("font_color",MUTED)
	b.add_theme_color_override("font_hover_color",IVORY)
	b.add_theme_color_override("font_pressed_color",GOLD)
	b.add_theme_font_size_override("font_size",16)
	b.add_theme_font_override("font",display_font)

func _gradient_scrim(parent:Control, full:bool=true) -> void:
	var layer=ColorRect.new()
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var shader=Shader.new()
	shader.code="""shader_type canvas_item;
render_mode unshaded;
uniform float strength=0.76;
void fragment(){
 float g=smoothstep(.22,1.0,UV.y)*strength;
 float side=smoothstep(.0,.42,1.0-UV.x)*.12;
 COLOR=vec4(.014,.047,.064,clamp(g+side,0.0,.94));
}"""
	var mat=ShaderMaterial.new()
	mat.shader=shader
	mat.set_shader_parameter("strength",.82 if full else .65)
	layer.material=mat
	parent.add_child(layer)

func _panel(parent: Control, bg: Color = Color("201d28"), edge: Color = Color("79603b"), pad: int = 10) -> PanelContainer:
	var p = PanelContainer.new()
	p.add_theme_stylebox_override("panel", _metal_frame(bg,edge,pad,pad<8) if pad>=3 else _style(bg,edge,1,pad))
	parent.add_child(p)
	return p

func _v(parent: Control, separation: int = 7) -> VBoxContainer:
	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation",separation)
	parent.add_child(v)
	return v

func _h(parent: Control, separation: int = 8) -> HBoxContainer:
	var h = HBoxContainer.new()
	h.add_theme_constant_override("separation",separation)
	parent.add_child(h)
	return h

func _label(s: String, sz: int = 18, color: Color = IVORY, wrap: bool = false) -> Label:
	var l = Label.new()
	l.text = s
	l.add_theme_font_size_override("font_size",maxi(12,sz))
	if sz>=27 and title_font!=null:l.add_theme_font_override("font",title_font)
	elif sz>=18 and display_font!=null:l.add_theme_font_override("font",display_font)
	if sz>=23:
		l.add_theme_color_override("font_shadow_color",Color("081822"));l.add_theme_constant_override("shadow_offset_x",1);l.add_theme_constant_override("shadow_offset_y",2)
	l.add_theme_color_override("font_color",color)
	if wrap: l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

func _text(parent: Control, s: String, sz: int = 18, color: Color = IVORY, wrap: bool = false) -> Label:
	var l = _label(s,sz,color,wrap)
	parent.add_child(l)
	return l

func _heading(parent: Control, title: String, desc: String = "") -> void:
	if parent is HBoxContainer:
		_text(parent,title,26,GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		if not desc.is_empty():_text(parent,desc,16,MUTED,true)
		return
	var title_row=_h(parent,8)
	_text(title_row,"◆",15,Color("b8a17b"))
	var heading=_text(title_row,title,28,GOLD)
	heading.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if not desc.is_empty():_text(parent,desc,16,MUTED,true)
	_line(parent)

func _line(parent: Control) -> void:
	var line=HSeparator.new()
	line.add_theme_stylebox_override("separator",_flat_box(Color("3c4246"),Color("3c4246"),0,0))
	parent.add_child(line)

func _button(parent: Control, title: String, action: Callable, width_px: int = 0, height_px: int = 42, color: Color = GOLD) -> Button:
	var b = Button.new()
	b.text = title
	# Most controls are dense 31–36px; large, explicitly important CTAs
	# remain comfortably larger. Font size does not shrink with table density.
	var h=height_px if height_px<=34 else (height_px-5 if height_px<48 else height_px-3)
	b.custom_minimum_size = Vector2(width_px,h)
	b.add_theme_font_size_override("font_size",16 if h<=39 else 18)
	if display_font!=null:b.add_theme_font_override("font",display_font)
	b.add_theme_color_override("font_color",color)
	b.add_theme_color_override("font_hover_color",IVORY)
	_button_skin(b,color)
	b.pressed.connect(action)
	parent.add_child(b)
	return b

func _spacer(parent: Control, width_px: int = 0, height_px: int = 0) -> Control:
	var c = Control.new()
	c.custom_minimum_size = Vector2(width_px,height_px)
	parent.add_child(c)
	return c

func _texture(parent: Control, tex: Texture2D, w: int, h: int, fit: int = TextureRect.STRETCH_KEEP_ASPECT_CENTERED) -> TextureRect:
	var t = TextureRect.new()
	t.texture = tex
	t.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	t.custom_minimum_size = Vector2(w,h)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = fit
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(t)
	return t

func _background(parent: Control, scene: String) -> void:
	var t = TextureRect.new()
	if Art != null: t.texture = Art.background(scene)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	t.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	t.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(t)

func _clear(node: Node) -> void:
	for ch in node.get_children():
		node.remove_child(ch)
		ch.queue_free()

func _stat_power(a: Dictionary) -> int:
	return int(Combat.power(a)) if Combat != null and not a.is_empty() else 0

func _has_gear_score()->bool:
	return Economy!=null and Economy.has_method("gear_score")

func _gear_score(a:Dictionary)->int:
	return int(Economy.gear_score(a)) if _has_gear_score() else -1

func _power_line(a:Dictionary)->String:
	var result="Мощь "+_fmt(_stat_power(a))
	if _has_gear_score():result="ГС %s · %s" % [_fmt(_gear_score(a)),result]
	return result

func _nick_color(a: Dictionary) -> Color:
	var vip = int(a.get("vip",0))
	if vip == 0: return IVORY
	return Color(Economy.vip_benefits(vip).get("nick_color","#ddbf78")) if Economy != null else GOLD

func _mythic_equipped(a: Dictionary) -> int:
	var count = 0
	for it in a.get("equipment",{}).values():
		if it is Dictionary and _rarity(it)==5: count += 1
	return count

func _class(a: Dictionary) -> String:
	return CLASS_NAMES.get(str(a.get("class_id","warrior")),"Герой")

func _portrait(parent: Control, actor: Dictionary, size_px: int) -> TextureRect:
	var t=_texture(parent,_portrait_texture(actor,size_px),size_px,size_px)
	t.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	return t

func _portrait_texture(actor:Dictionary,size_px:int)->Texture2D:
	if Art==null or _hero_art_missing(actor):return null
	return Art.portrait(actor,clampi(size_px*2,64,256),int(actor.get("avatar",0)))

func _item_icon(parent: Control, it: Dictionary, size_px: int) -> TextureRect:
	var t=_texture(parent,Art.icon(it,RARITY[_rarity(it)],clampi(size_px*2,64,200)) if Art != null else null,size_px,size_px)
	t.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	return t

func _manual_active()->bool:
	var pending=game.get("manual_pending")
	return pending is Dictionary and not pending.is_empty()

func _set_manual_auto(on:bool)->void:
	manual_auto_play=on
	if is_instance_valid(manual_timer):
		if on:manual_timer.start(1.0/float(maxi(1,manual_auto_speed)))
		else:manual_timer.stop()
	if current_tab=="manual":_render_center(true)

func _set_manual_speed(speed:int)->void:
	manual_auto_speed=clampi(speed,1,4)
	if manual_auto_play and is_instance_valid(manual_timer):manual_timer.start(1.0/float(manual_auto_speed))
	if current_tab=="manual":_render_center(true)

func _manual_auto_tick()->void:
	if not manual_auto_play or not _manual_active() or _catching_up():return
	var state=game.manual_state()
	var choice=state.get("choice",{})
	if not choice.get("waiting",false):return
	var target=int(choice.get("recommended_target",-1))
	var skill=str(choice.get("recommended_skill","basic"))
	if target<0:return
	var result=game.manual_step(target,skill)
	if result is Dictionary and not result.get("ok",false):
		_set_manual_auto(false)
		_show_notice(str(result.get("error","Автоход недоступен")))

func _restore_manual()->void:
	if game.has_method("manual_state"):
		var state=game.manual_state()
		if state is Dictionary and not state.is_empty():_on_manual(state)

func _formation_selector(parent:Control)->void:
	if not game.has_method("set_combat_formation"):return
	var panel=_panel(parent,Color("193948"),Color("498c9e"),6)
	var row=_h(panel,8)
	var text_col=_v(row,2);text_col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_text(text_col,"Ваше место в отряде",20,GOLD)
	_text(text_col,"Передний ряд принимает обычные удары; дальний защищён до падения переднего. Убийца может обходить строй способностью. Автопорядок: Воин → Берсерк → Убийца → Маг; ряд зависит от состава отряда.",15,MUTED,true)
	var choice=OptionButton.new()
	choice.custom_minimum_size=Vector2(210,44)
	var options=["auto","front","back"]
	for item in ["По классу · авто","Авангард","Тыл"]:choice.add_item(item)
	choice.select(maxi(0,options.find(str(_actor().get("combat_formation","auto")))))
	choice.disabled=_manual_active() or _catching_up()
	choice.item_selected.connect(func(index):_action("set_combat_formation",[options[index]],true))
	row.add_child(choice)

func _battle_action(method:String,args:Array=[])->void:
	var params=args.duplicate()
	if manual_ui!=null and game.has_method("manual_state"):params.append(manual_mode)
	if method=="player_dungeon" and Combat!=null and Combat.has_method("mode_unlocked"):
		for info in game.get_method_list():
			if str(info.get("name",""))==method and info.get("args",[]).size()>=4:params.append(selected_difficulty);break
	_action(method,params,false)

func _action(method: String, args: Array = [], refresh: bool = true) -> void:
	if _manual_active() and method not in ["manual_step","manual_auto","manual_forfeit","save_game","chat_send","set_speed"]:
		_show_notice("Сначала завершите текущее пошаговое сражение.")
		return
	if _catching_up() and method not in ["save_game"]:
		_show_notice("Мир восстанавливает события за время вашего отсутствия. Дождитесь окончания.")
		return
	if not game.has_method(method):
		_show_notice("Действие недоступно")
		return
	var result = game.callv(method,args)
	if result is Dictionary and not result.get("ok",true):
		_show_notice(str(result.get("error","Действие невозможно")))
	elif method=="chat_reply" and result is Dictionary and not str(result.get("reply","")).is_empty():
		# Contextual replies are the actual WorldChat response, not UI-written dialogue.
		_show_notice(str(result.get("reply","")))
	_refresh_live()
	if method=="save_game" and result!=false:_show_notice("Мир сохранён.")
	if refresh and current_tab != "battle" and not _actor().is_empty():
		_render_center()

func _show_notice(message: String) -> void:
	if not is_instance_valid(banner): return
	notice_generation += 1
	var gen = notice_generation
	banner.text = message
	banner.tooltip_text=message
	banner.add_theme_color_override("font_color",GOLD)
	await get_tree().create_timer(4.5).timeout
	if notice_generation == gen and is_instance_valid(banner):
		banner.text = "Мир живёт независимо от вас · все события и награды подлинные"
		banner.tooltip_text=banner.text
		banner.add_theme_color_override("font_color",MUTED)

func _go(tab: String) -> void:
	if _manual_active() and tab!="manual":
		_show_notice("Завершите пошаговое сражение или доверьте его автобою.")
		return
	current_tab = tab
	for key in nav_buttons:
		var button = nav_buttons[key]
		if is_instance_valid(button): button.set_pressed_no_signal(key == tab)
	_render_center()

func _class_color(class_id:String)->Color:
	return {"warrior":Color("efb963"),"assassin":Color("cba2f7"),"mage":Color("5de1ef"),"berserker":Color("ef8c79")}.get(class_id,TEAL)

func _has_cosmetics()->bool:
	return Economy!=null and Economy.has_method("cosmetics_catalog") and game.has_method("equip_cosmetic")

# Equipment/proofs are authoritative for live heroes; compact combat snapshots
# lack equipment and already carry their evaluated visual tier.
func _visual_tier(a:Dictionary)->int:
	if a.has("equipment") and Economy!=null and Economy.has_method("gear_visual_tier"):
		return clampi(int(Economy.gear_visual_tier(a)),0,6)
	return clampi(int(a.get("gear_visual_tier",0)),0,6)

func _visual_tier_name(tier:int)->String:
	if Economy!=null and Economy.has_method("gear_visual_name"):return str(Economy.gear_visual_name(tier))
	return VISUAL_TIER_NAMES[clampi(tier,0,6)]

func _hero_art_key(a:Dictionary)->String:
	var variant=str(a.get("art_variant",""))
	return str(a.get("class_id","")) if variant.is_empty() else variant

# Gallery uses the exact authored asset, not a forged live equipment/snapshot
# field, nor the fallback sprite of another class or tier.
func _tier_art(a:Dictionary,tier:int)->Texture2D:
	if Art==null or not CLASS_NAMES.has(_hero_art_key(a)):return null
	if Art.has_method("hero_asset_key"):return Art._asset(Art.hero_asset_key(a,tier))
	return Art._asset("hero_"+_hero_art_key(a)+HERO_TIER_SUFFIXES[clampi(tier,0,6)])

func _hero_art_missing(a:Dictionary)->bool:
	return CLASS_NAMES.has(_hero_art_key(a)) and _tier_art(a,_visual_tier(a))==null

func _missing_art_label(parent:Control,top:float,bottom:float)->Label:
	var label=_label("Графика\nнедоступна",17,MUTED)
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	label.anchor_left=.08;label.anchor_right=.92
	label.anchor_top=top;label.anchor_bottom=bottom
	label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label

func _hero_texture(a:Dictionary)->Texture2D:
	if Art==null or _hero_art_missing(a):return null
	if ResourceLoader.exists("res://scripts/weapon_glow.gd"):
		var glow=load("res://scripts/weapon_glow.gd")
		if glow!=null and glow.has_method("hero"):return glow.hero(a,520,int(a.get("avatar",0)))
	if Art.has_method("normalized_hero"):return Art.normalized_hero(a,520,int(a.get("avatar",0)))
	if Art.has_method("full_hero"):return Art.full_hero(a,int(a.get("avatar",0)))
	return Art.sprite(a,520,int(a.get("avatar",0)))

func _real_visuals(a:Dictionary)->Dictionary:
	if Economy!=null and Economy.has_method("cosmetic_visuals"):return Economy.cosmetic_visuals(a)
	return {}

func _cosmetic_names(a:Dictionary)->String:
	var equipped=_real_visuals(a)
	var words:PackedStringArray=[]
	for slot in equipped:
		var item=equipped[slot]
		if item is Dictionary and not str(item.get("id","none")).ends_with("_none"):words.append(str(item.get("name","")))
	return ", ".join(words)

func _hero_stage(parent:Control,a:Dictionary,w:int,h:int,creation:bool=false)->TextureRect:
	var stage=Control.new()
	stage.custom_minimum_size=Vector2(w,h)
	stage.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	stage.clip_contents=true
	parent.add_child(stage)
	var glow=ColorRect.new()
	glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glow.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var shader=Shader.new()
	shader.code="""shader_type canvas_item;
render_mode unshaded;
uniform vec4 accent:source_color=vec4(.3,.8,1.,1.);
void fragment(){
 vec2 uv=UV;
 vec2 p=(uv-vec2(.5,.52))*vec2(1.0,1.3);
 float g=exp(-length(p)*3.1);
 float ring=exp(-pow((length((uv-vec2(.5,.82))*vec2(1.2,5.0))-.26)*52.0,2.0));
 float ring2=exp(-pow((length((uv-vec2(.5,.82))*vec2(1.2,5.0))-.34)*43.0,2.0));
 float beam=pow(max(0.,cos((uv.x-.5)*10.)),16.)*smoothstep(.15,.83,uv.y)*.04;
 float halo=length((uv-vec2(.5,.42))*vec2(1.,.98));
 float etched=(exp(-pow((halo-.32)*150.,2.))+exp(-pow((halo-.36)*140.,2.)))*.026;
 float angle=atan(uv.y-.42,uv.x-.5);
 float runes=pow(abs(cos(angle*16.)),8.)*exp(-pow((halo-.34)*120.,2.))*.038;
 float light=ring*(.10+.018*sin(TIME*1.1))+ring2*.075+beam+etched+runes;
 vec3 bg=vec3(.025,.037,.051)+vec3(.035,.045,.052)*g;
 vec3 tint=mix(vec3(.48,.39,.27),accent.rgb,.52);
 COLOR=vec4(bg+tint*(g*.12+light),1.0);
}"""
	var mat=ShaderMaterial.new()
	mat.shader=shader
	mat.set_shader_parameter("accent",_class_color(str(a.get("class_id","warrior"))))
	if creation:preview_material=mat
	glow.material=mat
	stage.add_child(glow)
	var frame=Panel.new()
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var box=_style(Color(0,0,0,0),Color("555850"),1,0)
	box.shadow_size=0
	frame.add_theme_stylebox_override("panel",box)
	stage.add_child(frame)
	var hero=TextureRect.new()
	hero.texture=_hero_texture(a)
	hero.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	hero.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hero.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	hero.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hero.offset_top=8
	hero.offset_bottom=-54
	hero.offset_left=8
	hero.offset_right=-8
	hero.mouse_filter=Control.MOUSE_FILTER_IGNORE
	stage.add_child(hero)
	var missing_label=_missing_art_label(stage,.14,.75)
	missing_label.visible=_hero_art_missing(a)
	if creation:preview_missing=missing_label
	var badge=PanelContainer.new()
	badge.add_theme_stylebox_override("panel",_flat_box(Color("1d272e"),Color("776448"),8,4,true))
	badge.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	badge.offset_top=-56
	badge.offset_left=16
	badge.offset_right=-16
	badge.offset_bottom=-8
	badge.mouse_filter=Control.MOUSE_FILTER_IGNORE
	stage.add_child(badge)
	if creation:
		preview_title=_text(badge,_class(a),23,GOLD);preview_title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	else:
		var telemetry=_h(badge,10)
		if _has_gear_score():
			var gs=_text(telemetry,"ГС  "+_fmt(_gear_score(a)),20,TEAL);gs.size_flags_horizontal=Control.SIZE_EXPAND_FILL;gs.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;gs.tooltip_text="Качество всех надетых вещей"
		var power_text=_text(telemetry,"МОЩЬ  "+_fmt(_stat_power(a)),22,GOLD)
		power_text.size_flags_horizontal=Control.SIZE_EXPAND_FILL;power_text.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;power_text.tooltip_text="Итоговая сила героя с характеристиками и бонусами"
	return hero

func _portrait_plate(parent:Control,accent:Color,selected:bool,slanted:bool=true)->ShaderMaterial:
	var plate=ColorRect.new()
	plate.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	plate.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var shader=Shader.new()
	shader.code="""shader_type canvas_item;
render_mode unshaded;
uniform vec4 accent:source_color=vec4(.15,.83,1.,1.);
uniform float selected=0.0;
uniform float hover=0.0;
uniform float slant=.090;
void fragment(){
 vec2 u=UV;
 float x0=mix(.018+slant,.018,u.y);
 float x1=mix(.982,.982-slant,u.y);
 float d=min(min(u.x-x0,x1-u.x),min(u.y-.018,.982-u.y));
 float mask=smoothstep(-.003,.003,d);
 float shine=exp(-length((u-vec2(.52,.27))*vec2(.85,1.25))*3.2);
 float rim=1.-smoothstep(.003,.009,d);
 vec3 dark=vec3(.048,.064,.082);
 vec3 colored=mix(dark,accent.rgb,.02+shine*.105+selected*.035+hover*.055);
 vec3 metal=mix(vec3(.32,.33,.32),accent.rgb,.38+selected*.40);
 vec3 base=mix(colored,metal,rim*(.65+selected*.22+hover*.10));
 COLOR=vec4(base,mask);
}"""
	var mat=ShaderMaterial.new()
	mat.shader=shader
	mat.set_shader_parameter("accent",accent)
	mat.set_shader_parameter("selected",1.0 if selected else 0.0)
	mat.set_shader_parameter("slant",.025 if slanted else .008)
	plate.material=mat
	parent.add_child(plate)
	return mat

func _portrait_footer(parent:Control,accent:Color,top:float,slanted:bool=true)->void:
	var strip=ColorRect.new()
	strip.anchor_left=.02;strip.anchor_right=.98
	strip.anchor_top=top;strip.anchor_bottom=.98
	strip.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var shader=Shader.new()
	shader.code="""shader_type canvas_item;
render_mode unshaded;
uniform vec4 accent:source_color=vec4(.1,.8,1.,1.);
uniform float slant=.06;
void fragment(){
 vec2 u=UV;
 float left=.012+slant*(1.-u.y);
 float right=.975-slant*u.y;
 float d=min(min(u.x-left,right-u.x),min(u.y+.01,.99-u.y));
 float mask=smoothstep(-.003,.003,d);
 float edge=exp(-pow((u.y-.018)*60.,2.0))*.16;
 vec3 base=mix(vec3(.040,.055,.070),vec3(.076,.097,.116),1.-u.y);
 COLOR=vec4(base+accent.rgb*edge,mask*.99);
}"""
	var mat=ShaderMaterial.new();mat.shader=shader
	mat.set_shader_parameter("accent",accent)
	mat.set_shader_parameter("slant",.02 if slanted else .005)
	strip.material=mat
	parent.add_child(strip)

func _portrait_button(parent:Control,actor:Dictionary,height_px:int,selected:bool,slanted:bool)->Button:
	var button=Button.new()
	button.flat=true
	button.custom_minimum_size=Vector2(185,height_px)
	button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	button.clip_contents=true
	for state in ["normal","hover","pressed"]:button.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	button.add_theme_stylebox_override("focus",_style(Color(0,0,0,0),GOLD,2,0))
	parent.add_child(button)
	var accent=_class_color(str(actor.get("class_id","warrior")))
	var mat=_portrait_plate(button,accent,selected,slanted)
	button.set_meta("slant_mat",mat)
	button.mouse_entered.connect(func():mat.set_shader_parameter("hover",1.0))
	button.mouse_exited.connect(func():mat.set_shader_parameter("hover",0.0))
	return button

func _class_role(id:String)->String:
	return {"warrior":"ЗАЩИТНИК","assassin":"ДУЭЛЯНТ","mage":"ЗАКЛИНАТЕЛЬ","berserker":"ТЯЖЁЛЫЙ БЛИЖНИЙ БОЙ"}.get(id,"ГЕРОЙ")

func _class_card(parent:Control,key:String,action:Callable,selected:bool)->Button:
	var actor={"class_id":key,"avatar":0,"equipment":{}}
	var accent=_class_color(key)
	var b=_portrait_button(parent,actor,395,selected,false)
	var tex=TextureRect.new()
	tex.texture=_hero_texture(actor)
	tex.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	tex.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex.anchor_left=.055;tex.anchor_right=.945;tex.anchor_top=.035;tex.anchor_bottom=.77
	tex.mouse_filter=Control.MOUSE_FILTER_IGNORE
	b.add_child(tex)
	if _hero_art_missing(actor):_missing_art_label(b,.17,.60)
	_portrait_footer(b,accent,.69,false)
	var content=MarginContainer.new()
	content.anchor_left=.085;content.anchor_right=.915;content.anchor_top=.704;content.anchor_bottom=.963
	content.mouse_filter=Control.MOUSE_FILTER_IGNORE
	b.add_child(content)
	var v=_v(content,2);v.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var name=_text(v,CLASS_NAMES[key],25,IVORY);name.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;name.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var role=_text(v,_class_role(key),14,accent);role.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;role.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var desc=_text(v,CLASS_DESCRIPTIONS[key],15,IVORY,true);desc.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;desc.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var stamp=PanelContainer.new()
	stamp.add_theme_stylebox_override("panel",_metal_frame(Color("102d3a"),GOLD,3,true))
	stamp.anchor_left=.07;stamp.anchor_right=.30;stamp.anchor_top=.045;stamp.anchor_bottom=.14
	stamp.mouse_filter=Control.MOUSE_FILTER_IGNORE
	b.add_child(stamp)
	var check=_text(stamp,"✓",21,GOLD);check.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;check.mouse_filter=Control.MOUSE_FILTER_IGNORE
	stamp.visible=selected
	b.set_meta("selected_marker",stamp)
	b.tooltip_text="%s · %s" % [CLASS_NAMES[key],CLASS_DESCRIPTIONS[key]]
	b.pressed.connect(action)
	return b

func _roster_card(parent:Control,a:Dictionary,top_text:String,line1:String,line2:String,line3:String,action:Callable,selected:bool=false,height_px:int=228)->Button:
	var accent=_class_color(str(a.get("class_id","warrior")))
	var b=_portrait_button(parent,a,height_px,selected,true)
	var tier=_visual_tier(a)
	var missing=_hero_art_missing(a)
	if not line2.contains(_class(a)):line2=_class(a)+" · "+line2
	b.tooltip_text="%s · %s · %s · %s · Облик %d/6: %s" % [line1,line2,line3,_power_line(a),tier,_visual_tier_name(tier)]
	if missing:b.tooltip_text+=" · Графика недоступна"
	# Only actually equipped cosmetic layers are shown; the art remains behind the portrait.
	if not missing and Art.has_method("cosmetic_layers"):
		var layers=Art.cosmetic_layers(a,420)
		for slot in ["aura","wing"]:
			var tex=layers.get(slot,null)
			if not tex is Texture2D:continue
			var layer=TextureRect.new();layer.texture=tex
			layer.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
			layer.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
			layer.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			layer.anchor_left=.02;layer.anchor_right=.98;layer.anchor_top=.06;layer.anchor_bottom=.69
			layer.mouse_filter=Control.MOUSE_FILTER_IGNORE
			b.add_child(layer)
	var portrait=TextureRect.new()
	if not missing:
		if Art.has_method("roster_portrait"):portrait.texture=Art.roster_portrait(a,420,int(a.get("avatar",0)))
		else:portrait.texture=Art.portrait(a,360,int(a.get("avatar",0)))
	portrait.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	portrait.anchor_left=.09;portrait.anchor_right=.92;portrait.anchor_top=.06;portrait.anchor_bottom=.68
	portrait.mouse_filter=Control.MOUSE_FILTER_IGNORE
	b.add_child(portrait)
	if missing:_missing_art_label(b,.17,.40).add_theme_font_size_override("font_size",13)
	var tier_chip=_label("Облик %d/6" % tier,12,IVORY)
	tier_chip.anchor_left=.13;tier_chip.anchor_right=.70
	tier_chip.anchor_top=.035;tier_chip.anchor_bottom=.135
	tier_chip.add_theme_color_override("font_shadow_color",Color("101b22"))
	tier_chip.add_theme_constant_override("shadow_offset_x",1)
	tier_chip.add_theme_constant_override("shadow_offset_y",1)
	tier_chip.mouse_filter=Control.MOUSE_FILTER_IGNORE
	b.add_child(tier_chip)
	var gs=_has_gear_score()
	_portrait_footer(b,accent,.55 if gs else .61,true)
	var overlay=MarginContainer.new()
	overlay.anchor_left=.09;overlay.anchor_right=.87
	overlay.anchor_top=.575 if gs else .635;overlay.anchor_bottom=.967
	overlay.mouse_filter=Control.MOUSE_FILTER_IGNORE
	b.add_child(overlay)
	var v=_v(overlay,0);v.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var name=_text(v,line1,19,IVORY);name.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;name.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var meta=_text(v,line2,14,accent);meta.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;meta.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var detail=_text(v,line3,14,GOLD);detail.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;detail.mouse_filter=Control.MOUSE_FILTER_IGNORE
	if gs:
		var row=_h(v,4);row.mouse_filter=Control.MOUSE_FILTER_IGNORE
		var gear=_text(row,"ГС "+_fmt(_gear_score(a)),14,TEAL);gear.mouse_filter=Control.MOUSE_FILTER_IGNORE;gear.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		gear.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var power=_text(row,"Мощь "+_fmt(_stat_power(a)),13,GOLD);power.mouse_filter=Control.MOUSE_FILTER_IGNORE;power.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		power.tooltip_text="Мощь героя";power.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	# Rank chip is set apart from the face. Gear rarity sits at the side of the art.
	var rank=PanelContainer.new();rank.add_theme_stylebox_override("panel",_metal_frame(Color("0b2533"),accent,3,true))
	rank.anchor_left=.10;rank.anchor_right=.61;rank.anchor_top=.43;rank.anchor_bottom=.55
	rank.mouse_filter=Control.MOUSE_FILTER_IGNORE;b.add_child(rank)
	var rank_label=_text(rank,top_text,13,GOLD);rank_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;rank_label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;rank_label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var highest=-1
	for item in a.get("equipment",{}).values():
		if item is Dictionary and not item.is_empty():highest=maxi(highest,_rarity(item))
	if highest>=0:
		var mark=PanelContainer.new()
		var rc=_rarity_color(highest)
		mark.add_theme_stylebox_override("panel",_metal_frame(Color("132838"),rc,3,true))
		mark.anchor_left=.72;mark.anchor_right=.91;mark.anchor_top=.40;mark.anchor_bottom=.53
		mark.mouse_filter=Control.MOUSE_FILTER_IGNORE;b.add_child(mark)
		var rarity=_text(mark,["I","II","III","IV","V","VI"][highest],15,rc);rarity.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;rarity.mouse_filter=Control.MOUSE_FILTER_IGNORE
		b.tooltip_text+=" · Высшая редкость: "+_rarity_name(highest)
	var equipped=_real_visuals(a);var prestige=0
	for slot in equipped:
		if equipped[slot] is Dictionary:prestige=maxi(prestige,int(equipped[slot].get("prestige",0)))
	if prestige>0:
		var mark=PanelContainer.new()
		mark.add_theme_stylebox_override("panel",_metal_frame(Color("13364a"),GOLD,3,true))
		mark.anchor_left=.74;mark.anchor_right=.92;mark.anchor_top=.03;mark.anchor_bottom=.13
		mark.mouse_filter=Control.MOUSE_FILTER_IGNORE;b.add_child(mark)
		var label=_text(mark,"✦",15,GOLD);label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;label.mouse_filter=Control.MOUSE_FILTER_IGNORE
		b.tooltip_text+=" · Облик: "+_cosmetic_names(a)
	b.pressed.connect(action)
	return b

# First run ---------------------------------------------------------------
func _build_creation() -> void:
	var stage = Control.new()
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shell.add_child(stage)
	_background(stage,"city")
	_gradient_scrim(stage,true)
	var cent = CenterContainer.new()
	cent.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.add_child(cent)
	var hub = HBoxContainer.new()
	hub.custom_minimum_size=Vector2(1480,780)
	hub.add_theme_constant_override("separation",28)
	cent.add_child(hub)
	var left_plate = _panel(hub,Color(0.035,0.04,0.055,0.82),Color("706046"),18)
	left_plate.custom_minimum_size.x=420
	var intro = _v(left_plate,12)
	var logo = _text(intro,"РУБЕЖ",62,GOLD)
	logo.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var subtitle = _text(intro,"ХРОНИКИ
ЖИВОГО МИРА",24,IVORY)
	subtitle.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	_line(intro)
	portrait_preview = _hero_stage(intro,{"class_id":selected_class,"avatar":selected_avatar},380,430,true)
	var avatars=_h(intro,5)
	_button(avatars,"‹",func():_change_avatar(-1),56,43)
	avatar_label=_text(avatars,"Облик %d" % (selected_avatar+1),19,GOLD)
	avatar_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	avatar_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	_button(avatars,"›",func():_change_avatar(1),56,43)
	var legend=_text(intro,"Один герой.
Тысяча настоящих соперников.
Одна легенда.",25,IVORY,true)
	legend.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	_text(intro,"Мир не ждёт героя — он живёт по собственному времени. Боритесь за место среди легенд.",17,MUTED,true)
	var right_plate=_panel(hub,Color(0.055,0.06,0.082,0.94),Color("9b8258"),24)
	right_plate.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var body=_v(right_plate,9)
	_text(body,"Создание героя",37,GOLD)
	_text(body,"Выберите героя и судьбу своего мира.",18,MUTED,true)
	_line(body)
	var fields=_h(body,13)
	var names=_v(fields,5)
	names.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_text(names,"ИМЯ ГЕРОЯ",15,GOLD)
	name_input=LineEdit.new()
	name_input.placeholder_text="Введите никнейм"
	name_input.text="Странник"
	name_input.max_length=24
	name_input.custom_minimum_size.y=50
	names.add_child(name_input)
	var worlds=_v(fields,5)
	worlds.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_text(worlds,"НАЗВАНИЕ МИРА",15,GOLD)
	server_input=LineEdit.new()
	server_input.text="Теневой Рубеж"
	server_input.max_length=30
	server_input.custom_minimum_size.y=50
	worlds.add_child(server_input)
	_text(body,"Класс персонажа",26,GOLD)
	var classes=_h(body,10)
	class_buttons.clear()
	for key in CLASS_NAMES:
		var card=_class_card(classes,key,func():_choose_class(key),key==selected_class)
		card.toggle_mode=true
		card.set_pressed_no_signal(key==selected_class)
		class_buttons[key]=card

	_text(body,"Режим виртуального бюджета",20,GOLD)
	mode_option=OptionButton.new()
	for k in MODE_NAMES: mode_option.add_item(MODE_NAMES[k])
	mode_option.select(maxi(0,MODE_NAMES.keys().find(selected_mode)))
	mode_option.add_theme_font_size_override("font_size",19)
	mode_option.custom_minimum_size.y=49
	mode_option.item_selected.connect(func(idx):selected_mode=MODE_NAMES.keys()[idx];_refresh_mode_budget())
	body.add_child(mode_option)
	mode_budget_label=_text(body,"",15,TEAL,true)
	_refresh_mode_budget()
	_text(body,"1000 постоянных соперников · настоящий лут · только виртуальные покупки",16,MUTED,true)
	banner=_text(body,"",16,RED,true)
	banner.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var create=_button(body,"ВОЙТИ В МИР",_create_character,0,63,GOLD)
	_button_skin(create,GOLD,true)
	create.add_theme_font_size_override("font_size",25)
	create.add_theme_font_override("font",display_font)
	var load_error=str(game.get("save_load_error")) if game.get("save_load_error")!=null else ""
	if not load_error.is_empty():
		create.disabled=true
		create.text="Сохранение защищено"
		banner.text=load_error
		if not str(game.get("save_path")).is_empty():banner.tooltip_text="Файл: "+ProjectSettings.globalize_path(str(game.get("save_path")))

func _refresh_mode_budget()->void:
	if not is_instance_valid(mode_budget_label):return
	var budget=0
	if Economy!=null:budget=int(Economy.BUDGET_MODES.get(selected_mode,0))
	mode_budget_label.text="Виртуальный бюджет: %s ₽. Настоящие платежи отключены." % _fmt(budget)

func _change_avatar(delta: int) -> void:
	selected_avatar = posmod(selected_avatar+delta,6)
	avatar_label.text = "Облик %d" % (selected_avatar+1)
	_refresh_creation_preview()

func _refresh_creation_preview()->void:
	var actor={"class_id":selected_class,"avatar":selected_avatar,"equipment":{}}
	if is_instance_valid(preview_title):preview_title.text=_class(actor)
	if is_instance_valid(portrait_preview):portrait_preview.texture=_hero_texture(actor)
	if is_instance_valid(preview_missing):preview_missing.visible=_hero_art_missing(actor)
	if is_instance_valid(preview_material):preview_material.set_shader_parameter("accent",_class_color(selected_class))

func _choose_class(key: String) -> void:
	selected_class = key
	for k in class_buttons:
		class_buttons[k].set_pressed_no_signal(k == key)
		if class_buttons[k].has_meta("slant_mat"):class_buttons[k].get_meta("slant_mat").set_shader_parameter("selected",1.0 if k==key else 0.0)
		if class_buttons[k].has_meta("selected_marker"):class_buttons[k].get_meta("selected_marker").visible=k==key
	_refresh_creation_preview()

func _create_character() -> void:
	if game.get("save_load_error")!=null and not str(game.get("save_load_error")).is_empty():return
	var nick = name_input.text.strip_edges()
	var world = server_input.text.strip_edges()
	if nick.is_empty() or world.is_empty():
		banner.text = "Укажите имя героя и название мира."
		return
	game.create_character(nick,selected_avatar,selected_class,world,selected_mode)
	if not _actor().is_empty() and not is_instance_valid(center): _session_created()

# Persistent shell ----------------------------------------------------------
func _build_shell() -> void:
	header_labels.clear()
	nav_buttons.clear()
	last_side_key = ""
	last_feed_key = ""
	last_top_key = ""
	last_chat_key = ""
	var top=_panel(shell,OBSIDIAN,Color("4b493c"),5)
	top.add_theme_stylebox_override("panel",_flat_box(Color("151d26"),Color("665746"),10,5,true))
	shell_top=top
	var head=_h(top,10)
	var brand=_v(head,0)
	brand.custom_minimum_size.x=152
	var logo=_text(brand,"РУБЕЖ",28,GOLD)
	logo.tooltip_text="Одиночная MMORPG · живой локальный мир"
	var server=_text(brand,game.server_name,13,MUTED)
	server.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	server.tooltip_text=game.server_name
	for data in [["hero","ГЕРОЙ"],["gold","ЗОЛОТО"],["crystals","КРИСТАЛЛЫ"],["vip","VIP"],["power","МОЩЬ"],["energy","ЭНЕРГИЯ"],["online","ОНЛАЙН"],["clock","ИГРОВОЕ ВРЕМЯ"]]:
		var header_row=_h(head,6)
		header_row.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		header_row.alignment=BoxContainer.ALIGNMENT_CENTER
		if data[0] in ["gold","crystals"]:
			_texture(header_row,Art.icon("gold" if data[0]=="gold" else "crystal","legendary" if data[0]=="gold" else "rare",48) if Art!=null else null,24,24)
		elif data[0]=="hero":
			header_portrait=_portrait(header_row,_actor(),34)
		elif data[0]=="clock":
			var calendar_button=_button(header_row,"",func():_go("calendar"),30,34,TEAL)
			calendar_button.icon=Heraldry.symbol("clock");calendar_button.expand_icon=true;calendar_button.tooltip_text="Открыть общий игровой календарь"
		else:
			_texture(header_row,Heraldry.symbol(str(data[0])),22,22)
		var col=_v(header_row,0)
		col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var caption=_text(col,data[1],12,Color("aebcc1"))
		if data[0]=="hero":header_labels["hero_caption"]=caption
		if data[0]=="power" and _has_gear_score():header_labels["power_caption"]=caption
		header_labels[data[0]]=_text(col,"",18,IVORY if data[0] in ["hero","clock"] else (TEAL if data[0]=="online" else GOLD))
		header_labels[data[0]].text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		header_labels[data[0]].custom_minimum_size.x={"clock":132,"hero":122,"energy":74,"power":120,"online":85}.get(str(data[0]),51)
		if data[0]=="energy":
			var rest=_button(header_row,"Отдых",func():_action("rest_player",[15]),57,30,GREEN)
			rest.add_theme_font_size_override("font_size",13)
			rest.tooltip_text="Отдых на 15 игровых минут: +до 30 энергии. Мир продолжает симуляцию, без боевых наград герою."
			header_labels["rest_button"]=rest
	var speed=_v(head,1)
	_text(speed,"СКОРОСТЬ МИРА",12,MUTED)
	var speed_h=_h(speed,3)
	for pair in [[0,"Ⅱ"],[1,"×1"],[5,"×5"],[20,"×20"]]:
		var b=_button(speed_h,pair[1],func():_action("set_speed",[pair[0]],false),43,29)
		b.add_theme_font_size_override("font_size",15)
		b.tooltip_text="Пауза: мир остановлен, когда игра открыта" if pair[0]==0 else ("×1: минута мира равна реальной минуте" if pair[0]==1 else "Время мира быстрее реального в %d раз" % pair[0])
		b.toggle_mode=true
		header_labels["speed_%d" % pair[0]]=b
	if manual_ui!=null:
		var toggle=CheckButton.new()
		toggle.text="Ручной"
		toggle.add_theme_font_size_override("font_size",14)
		toggle.button_pressed=manual_mode
		toggle.tooltip_text="Выбирать способность и цель каждого хода героя. NPC действуют автоматически."
		toggle.toggled.connect(func(on):manual_mode=on)
		speed_h.add_child(toggle)
	var tab_panel=_panel(shell,OBSIDIAN,Color("373c40"),1)
	tab_panel.add_theme_stylebox_override("panel",_flat_box(Color("101923"),Color("39444a"),2,1,true))
	shell_nav=tab_panel
	var tabs=_h(tab_panel,4)
	for pair in TAB_DATA:
		if pair[0]=="guilds" and guild_ui==null:continue
		if pair[0]=="auction" and auction_ui==null:continue
		if pair[0]=="party" and (party_ui==null or not game.has_method("party_create")):continue
		var button=_button(tabs,pair[1],func():_go(pair[0]),0,35)
		button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		_nav_skin(button)
		button.toggle_mode=true
		button.set_pressed_no_signal(pair[0]==current_tab)
		nav_buttons[pair[0]]=button
	offline_panel = _panel(shell,Color("252b2a"),Color("a0b391"),5)
	var offline_row = _h(offline_panel,8)
	offline_text = _text(offline_row,"",16,Color("d2e6c6"),true)
	offline_text.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	offline_market_button=_button(offline_row,"Сделки",func():
		if auction_ui!=null:auction_ui.section="history";auction_ui.mine_history=true;_go("auction")
	,99,34,TEAL)
	offline_market_button.hide()
	offline_close = _button(offline_row,"Свернуть",func():offline_dismissed=true;offline_panel.hide(),103,34)
	offline_panel.hide()
	var body = _h(shell,7)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var left_panel=_panel(body,Color("17222b"),Color("3a4247"),8)
	shell_left=left_panel
	left_panel.custom_minimum_size.x=302
	var left_scroll = ScrollContainer.new()
	left_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_panel.add_child(left_scroll)
	left = _v(left_scroll,5)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var center_panel=_panel(body,Color("131e26"),Color("3b4146"),8)
	center_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_scroll = ScrollContainer.new()
	center_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	center_panel.add_child(center_scroll)
	center = _v(center_scroll,7)
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var right_panel=_panel(body,Color("17222b"),Color("3a4247"),8)
	shell_right=right_panel
	right_panel.custom_minimum_size.x=333
	var right_scroll=ScrollContainer.new()
	right_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	right_panel.add_child(right_scroll)
	var right = _v(right_scroll,5)
	right.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	right.size_flags_vertical=Control.SIZE_EXPAND_FILL
	var feed_head=_h(right,5)
	_text(feed_head,"ХРОНИКА",20,GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_button(feed_head,"Все записи",func():_go("chronicle"),106,30,TEAL)
	var filter=OptionButton.new()
	var filters=["Важное","Всё","Лут","Арена","VIP","Гильдии","Торговля","PvE","Сервер","Мир"]
	for k in filters:filter.add_item(k)
	filter.select(maxi(0,filters.find(feed_filter)))
	filter.custom_minimum_size.y=30
	filter.item_selected.connect(func(idx):feed_filter=filters[idx];last_feed_key="";_refresh_live())
	right.add_child(filter)
	right_feed = _rich(right,216,16)
	right_feed.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_line(right)
	var top_header = _h(right,7)
	_text(top_header,"ВЛАСТИТЕЛИ",19,GOLD).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(top_header,"Топ",func():_go("ranking"),62,30)
	right_top = _v(right,3)
	_line(right)
	_text(right,"РЕДКИЕ НАХОДКИ",19,GOLD)
	rare_list=_v(right,4)
	var chat_panel=_panel(shell,Color("151e27"),Color("484b45"),3)
	chat_panel.add_theme_stylebox_override("panel",_flat_box(Color("151e27"),Color("5d5547"),8,4,true))
	shell_chat=chat_panel
	var chat_col=_v(chat_panel,3)
	var chat_head=_h(chat_col,7)
	chat_toggle=_button(chat_head,"Чат ▾",_toggle_compact_chat,128,29,TEAL)
	chat_toggle.tooltip_text="Показать или скрыть компактный чат. Настройка сохраняется."
	_button(chat_head,"Открыть чат",func():_go("chat"),118,29,TEAL)
	banner=_text(chat_head,"Мир живёт независимо от вас · события и награды подлинные",14,MUTED)
	banner.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	banner.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	_button(chat_head,"Сохранить",func():_action("save_game",[],false),113,29)
	chat_detail=_v(chat_col,3)
	chat_ui.build_compact(self,chat_detail)
	_sync_compact_chat()
	_refresh_live()
	_render_center()

func _rich(parent: Control, h: int, sz: int = 16) -> RichTextLabel:
	var r = RichTextLabel.new()
	r.bbcode_enabled = true
	r.custom_minimum_size.y = h
	r.add_theme_font_size_override("normal_font_size",sz)
	r.add_theme_color_override("default_color",IVORY)
	r.scroll_active = true
	parent.add_child(r)
	return r

func _escape(s: String) -> String:
	return s.replace("[","[lb]")

func _refresh_live() -> void:
	var p = _actor()
	if p.is_empty() or not is_instance_valid(left) or not is_instance_valid(right_feed): return
	var xp_need=maxi(1,int(Economy.xp_needed(int(p.get("level",1)))) if Economy!=null else 100)
	var xp_pct=clampi(roundi(100.0*float(p.get("xp",0))/float(xp_need)),0,100)
	var vals = {"hero":str(p.get("nick","Герой")),"hero_caption":"УР. %d · XP %d%%" % [p.get("level",1),xp_pct], "gold":"%s" % _fmt(p.get("gold",0)),"crystals":_fmt(p.get("crystals",0)),"vip":"VIP %s" % p.get("vip",0),"power":_fmt(_stat_power(p)),"energy":"%d/100" % _energy(p),"online":"%d / %d" % [game.online_count(),game.npcs.size()+1],"clock":_time_string(_display_time())}
	for k in vals:
		if header_labels.has(k): header_labels[k].text = vals[k]
	if header_labels.has("power_caption"):
		header_labels.power_caption.text="ГС "+_fmt(_gear_score(p))
		header_labels.power.text="Мощь "+_fmt(_stat_power(p))
		header_labels.power.tooltip_text="ГС = качество надетых вещей. Мощь = итоговая сила героя с уровнем, сборкой и бонусами."
		header_labels.power_caption.tooltip_text=header_labels.power.tooltip_text
	if header_labels.has("energy"):
		header_labels["energy"].add_theme_color_override("font_color",GREEN if _energy(p)>=50 else (GOLD if _energy(p)>=20 else RED))
		header_labels["energy"].tooltip_text="Восстановление 2 энергии за игровую минуту"
	if header_labels.has("rest_button"):header_labels["rest_button"].disabled=_energy(p)>=100 or _catching_up()
	if header_labels.has("hero"):header_labels["hero"].tooltip_text="%s · %s · ур. %d · XP %s / %s" % [p.get("nick","Герой"),_class(p),p.get("level",1),_fmt(p.get("xp",0)),_fmt(xp_need)]
	if header_labels.has("hero_caption"):header_labels["hero_caption"].tooltip_text=header_labels["hero"].tooltip_text
	for speed in [0,1,5,20]:
		var key = "speed_%d" % speed
		if header_labels.has(key): header_labels[key].set_pressed_no_signal(int(game.time_scale)==speed)
	var side_key = str([p.get("level",1),p.get("xp",0),p.get("equipment",{}),p.get("vip",0),p.get("rating",0),p.get("donated",0),p.get("cosmetic_equipped",{}),_energy(p),_catching_up(),_visual_tier(p)])
	if side_key != last_side_key:
		last_side_key = side_key
		if is_instance_valid(header_portrait):header_portrait.texture=_portrait_texture(p,34)
		_render_left(p)
	var feed = game.events
	var feed_key = str([feed.size(),feed.back() if not feed.is_empty() else {},game.rare_drops.size(),game.rare_drops.back() if not game.rare_drops.is_empty() else {}])
	if feed_key != last_feed_key:
		last_feed_key = feed_key
		_refresh_feed(feed)
	var top = game.leaderboard("rating",5)
	var top_key = str(top.map(func(a): return [a.get("id",""),a.get("rating",0),a.get("vip",0),a.get("nick",""),_visual_tier(a),hash(a.get("cosmetic_equipped",{}))]))
	if top_key != last_top_key:
		last_top_key = top_key
		_clear(right_top)
		for idx in range(top.size()):
			var a = top[idx]
			var row = _h(right_top,4)
			var rank = _text(row,"%d." % (idx+1),16,GOLD)
			rank.custom_minimum_size.x = 23
			_portrait(row,a,26)
			var name = _button(row,str(a.get("nick","?")),func():_profile(str(a.get("id",""))),0,30,_nick_color(a))
			name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			name.add_theme_font_size_override("font_size",14)
			name.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
			name.custom_minimum_size.x=90
			name.tooltip_text=str(a.get("nick","?"))
			var stat=_text(row,"%d · V%d" % [a.get("rating",0),a.get("vip",0)],13,GOLD if a.get("vip",0)>0 else MUTED)
			stat.custom_minimum_size.x=78
			stat.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
			stat.tooltip_text="Рейтинг Elo %d · VIP %d" % [a.get("rating",0),a.get("vip",0)]
	if chat_ui!=null:chat_ui.refresh()
	_refresh_offline()
	if current_tab=="manual" and manual_ui!=null:manual_ui.refresh_catchup()
	if current_tab=="manual" and manual_catchup_before!=_catching_up():
		manual_catchup_before=_catching_up()
		_render_center()
	if current_tab == "city": _refresh_city()
	if current_tab == "boss": _refresh_boss()
	_refresh_current_tab()

func _refresh_offline() -> void:
	if not is_instance_valid(offline_panel) or offline_dismissed: return
	if current_tab in ["battle","manual"]:offline_panel.hide();return
	var summary = game.get("offline_summary")
	if not summary is Dictionary or summary.is_empty() or int(summary.get("elapsed_minutes",0))<=0:
		offline_panel.hide()
		return
	var elapsed = int(summary.get("elapsed_minutes",0))
	var elapsed_text = "%d ч %d мин" % [elapsed/60,elapsed%60] if elapsed>=60 else "%d мин" % elapsed
	var running = _catching_up()
	offline_panel.show()
	offline_close.disabled=running
	if is_instance_valid(offline_market_button):offline_market_button.hide()
	if running:
		offline_text.text="Мир жил без вас %s · восстанавливаем настоящие события: %d / %d мин." % [elapsed_text,summary.get("completed_minutes",0),summary.get("simulated_minutes",elapsed)]
	else:
		offline_text.text="Мир жил без вас %s · жители: %s ₽ потрачено, %s паков, %s боевых участий, +%s уровней. Герой не фармил; автоматических боевых наград за отсутствие нет." % [elapsed_text,_fmt(summary.get("npc_spent",0)),_fmt(summary.get("npc_packs",0)),_fmt(summary.get("npc_fights",0)),_fmt(summary.get("npc_levels",0))]
		if bool(summary.get("capped",false)): offline_text.text += " Симуляция ограничена %d мин." % summary.get("simulated_minutes",0)
		var sales=int(summary.get("player_market_sales",0))
		var wins=int(summary.get("player_market_wins",0))
		var returns=int(summary.get("player_market_returns",0))
		var wallet=int(summary.get("player_gold_delta",0))
		if sales+wins+returns>0 or wallet!=0 or not summary.get("player_market_events",[]).is_empty():
			offline_text.text += "\nАукцион: продаж %d · покупок %d · возвращено %d · кошелёк %s%s зол." % [sales,wins,returns,"+" if wallet>=0 else "−",_fmt(absi(wallet))]
			if auction_ui!=null and is_instance_valid(offline_market_button):offline_market_button.show()

func _refresh_feed(feed: Array) -> void:
	var all: PackedStringArray = []
	var filtered=Chronicle.filtered(feed,feed_filter) if Chronicle!=null else feed.duplicate()
	for e in filtered.slice(0,20):
		var category = str(e.get("category","Мир"))
		var words = str(e.get("text",""))
		var color = "#d2b178"
		var low = (category+" "+words).to_lower()
		var mythic = low.contains("мифич") or low.contains("mythic")
		var legendary = low.contains("легендар") or low.contains("legendary")
		if mythic: color = "#ff7b78"
		elif legendary: color = "#efc45d"
		elif low.contains("vip") or low.contains("донат"): color = "#dfadf9"
		elif low.contains("арен") or low.contains("arena"): color = "#85b9e8"
		var line = "[color=#8d857b]%s[/color] [color=%s]%s[/color] %s" % [_short_time(float(e.get("time",game.time_min))),color,"[lb]"+_escape(category)+"]",_escape(words)]
		if all.size()<18: all.append(line)

	right_feed.text = "\n".join(all) if not all.is_empty() else "[color=#9b938a]Хроника начинается…[/color]"
	if is_instance_valid(rare_list):
		_clear(rare_list)
		if game.rare_drops.is_empty():_text(rare_list,"Ещё нет легендарных находок.",15,MUTED,true)
		for idx in range(game.rare_drops.size()-1,maxi(-1,game.rare_drops.size()-4),-1):
			var drop=game.rare_drops[idx]
			var item=drop.get("item",{})
			var color=_rarity_color(int(drop.get("rarity",4)))
			var card=_panel(rare_list,Color("172d3a"),color.darkened(.22),4)
			var row=_h(card,5)
			_item_icon(row,item,34)
			var info=_v(row,0)
			info.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			var title=_text(info,str(item.get("name","Предмет"))+(" +%d" % (int(drop.get("count",1))-1) if int(drop.get("count",1))>1 else ""),14,color)
			title.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
			title.tooltip_text=_item_details(item)
			var who=_text(info,str(drop.get("nick","?"))+" · "+_short_time(float(drop.get("time",0))),12,MUTED)
			who.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
			var id=str(drop.get("actor_id",""))
			if not id.is_empty() and not _find_actor(id).is_empty():_button(row,"›",func():_profile(id),30,30,TEAL)

func _render_left(p: Dictionary) -> void:
	_clear(left)
	var hero = _h(left,9)
	var portrait_frame = _panel(hero,Color("13141b"),_nick_color(p) if int(p.get("vip",0))>0 else Color("b88f43"),5)
	_portrait(portrait_frame,p,90)
	var name_col = _v(hero,3)
	name_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text(name_col,str(p.get("nick","Герой")),21,_nick_color(p),true)
	_text(name_col,"%s · ур. %d" % [_class(p),int(p.get("level",1))],16,IVORY)
	_text(name_col,"Облик %d/6" % _visual_tier(p),14,TEAL)
	_text(name_col,"VIP %d · %s" % [int(p.get("vip",0)),game.league(int(p.get("rating",1000)))],15,MUTED,true)
	var need = maxi(1,int(Economy.xp_needed(int(p.get("level",1)))) if Economy != null else 100)
	var progress = ProgressBar.new()
	progress.max_value = need
	progress.value = p.get("xp",0)
	progress.custom_minimum_size.y = 16
	progress.show_percentage = false
	left.add_child(progress)
	_text(left,"Опыт: %s / %s" % [_fmt(p.get("xp",0)),_fmt(need)],14,MUTED)
	var energy = _energy(p)
	var state = _h(left,5)
	_text(state,"Энергия %d / 100" % energy,15,GREEN if energy>=50 else (GOLD if energy>=20 else RED)).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_text(state,"Усталость %d%%" % (100-energy),14,MUTED)
	var stamina = ProgressBar.new()
	stamina.max_value=100
	stamina.value=energy
	stamina.custom_minimum_size.y=12
	stamina.show_percentage=false
	stamina.add_theme_stylebox_override("fill",_style(Color("477a54") if energy>=20 else Color("865048"),Color("95bf80") if energy>=20 else RED,1,0))
	left.add_child(stamina)
	var rest = _button(left,"Отдохнуть 15 мин. (+до 30 эн.)",func():_action("rest_player",[15]),0,34,GREEN)
	rest.add_theme_font_size_override("font_size",15)
	rest.disabled=energy>=100 or _catching_up() or not game.has_method("rest_player")
	rest.tooltip_text="Герой отдыхает; мир и все 1000 NPC проходят 15 игровых минут. Наград за отдых нет. Энергия также восстанавливается 2/мин."
	_line(left)
	_text(left,"СНАРЯЖЕНИЕ",19,GOLD)
	var gear=GridContainer.new()
	gear.columns=2
	gear.add_theme_constant_override("h_separation",5)
	gear.add_theme_constant_override("v_separation",5)
	left.add_child(gear)
	for slot in SLOT_KEYS:
		var it = p.get("equipment",{}).get(slot,{})
		var card = _panel(gear,Color("161822"),_rarity_color(_rarity(it)).darkened(.35) if not it.is_empty() else Color("534b42"),4)
		card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var row=_h(card,5)
		_item_icon(row,it if not it.is_empty() else {"slot":slot},33)
		var col=_v(row,0)
		col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		_text(col,SLOT_NAMES[slot],12,MUTED)
		var l=_text(col,str(it.get("name","Пусто")),14,_rarity_color(_rarity(it)) if not it.is_empty() else MUTED)
		l.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		l.tooltip_text=_item_details(it) if not it.is_empty() else "Слот: "+SLOT_NAMES[slot]

	_line(left)
	_text(left,"ХАРАКТЕРИСТИКИ",19,GOLD)
	var stats = Combat.stats(p) if Combat != null else {}
	var grid = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation",10)
	grid.add_theme_constant_override("v_separation",3)
	left.add_child(grid)
	for key in ["hp","atk","matk","def","speed","crit","crit_dmg","dodge","lifesteal"]:
		_text(grid,_stat_name(key),14,MUTED).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_text(grid,_stat_value(key,stats.get(key,0)),15,IVORY)
	_button(left,"Снаряжение героя",func():_go("hero"),0,36)

func _stat_name(k: String) -> String:
	if Economy != null: return Economy.stat_name(k)
	return {"hp":"Здоровье","atk":"Атака","matk":"Магия","def":"Защита","speed":"Скорость","crit":"Шанс крита","crit_dmg":"Крит. урон","dodge":"Уклонение","lifesteal":"Вампиризм"}.get(k,k)

func _stat_value(k: String, v) -> String:
	if Economy != null: return Economy.format_stat(k,v)
	return str(snappedf(float(v),0.01))


# Content screens ---------------------------------------------------------
func _view_signature() -> String:
	var p = _actor()
	match current_tab:
		"hero": return str([p.get("equipment",{}),p.get("gold",0),p.get("level",1),p.get("rating",0),p.get("vip",0),_visual_tier(p),hash(p.get("cosmetic_equipped",{}))])
		"inventory": return str([hash(p.get("inventory",[])),hash(p.get("equipment",{})),p.get("gold",0),p.get("level",1),_visual_tier(p)])
		"dungeon": return str([p.get("progress",{}),p.get("level",1),_energy(p)])
		"tower": return str([p.get("tower",0),p.get("level",1),_stat_power(p),_energy(p)])
		"calendar":return str(int(Time.get_ticks_msec()/5000.0))
		"arena":
			if arena_ui!=null and arena_ui.mode in [2,5] and game.has_method("team_arena_state"):return arena_ui.signature()
			return str([p.get("rating",0),p.get("wins",0),p.get("losses",0),_energy(p)])
		"packs": return str([p.get("gold",0),p.get("crystals",0),p.get("keys",{}),p.get("pity",{}),p.get("last_free_chest",-1),p.get("free_chests_used",0),int(_calendar()/1440)])
		"shop": return str([p.get("gold",0),p.get("budget",0),p.get("donated",0),p.get("vip",0),p.get("level",1)])
		"vip": return str([p.get("vip",0),p.get("donated",0),p.get("last_daily",0),int(_calendar()/1440)])
		"collection": return str([hash(p.get("collections",{})),hash(p.get("inventory",[])),hash(p.get("equipment",{})),p.get("titles",[]),p.get("active_title","")])
		"wardrobe": return str([p.get("cosmetic_equipped",{}),p.get("cosmetic_unlocks",{}),p.get("vip",0),p.get("tower",0),p.get("progress",{}),p.get("titles",[]),p.get("cosmetic_achievements",{}),_visual_tier(p)])
		"guilds":
			if guild_ui!=null and not guild_ui.public_guild_id.is_empty():return guild_ui.public_signature()
			if guild_ui!=null and not guild_ui.browse_mode and not str(p.get("guild_id","")).is_empty() and guild_ui.section in ["members","raid","war","log","career","calendar"]:
				var module=load("res://scripts/guilds.gd")
				var guild=module.guild_of(game,p)
				var members=module.members(game,str(guild.get("id","")))
				var live=members.map(func(a):return [a.get("id",""),a.get("guild_rank",""),a.get("online",false),_energy(a),a.get("level",1)])
				return str([guild.get("level",1),guild.get("xp",0),guild.get("treasury",0),guild.get("rating",1000),guild.get("recruit_target",0),hash(guild.get("log",[])),live,int(game.time_min) if guild_ui.section in ["raid","war","calendar"] else -1])
		"profile":
			var a = _find_actor(selected_profile)
			return str([a.get("level",0), a.get("equipment",{}),a.get("cosmetic_equipped",{}), a.get("activity",""), a.get("rating",0),a.get("donated",0),a.get("memory",[]),a.get("metrics",{}),a.get("gold",0),a.get("crystals",0),a.get("online",false),_energy(a),_energy(p),_visual_tier(a)])
	return ""

func _refresh_current_tab() -> void:
	if not is_instance_valid(center) or is_instance_valid(modal): return
	# Avoid replacing live input while the player is editing a search/form or
	# choosing a dropdown. Data refresh resumes as soon as the control closes.
	var focused_control=get_viewport().gui_get_focus_owner()
	if focused_control is LineEdit or focused_control is TextEdit:return
	if focused_control is OptionButton and focused_control.get_popup().visible:return
	var signature = _view_signature()
	if signature.is_empty() or signature==last_view_signature: return
	if Time.get_ticks_msec()-last_view_refresh<1400: return
	_render_center(true)

func _render_center(preserve_scroll: bool = false) -> void:
	if not is_instance_valid(center): return
	center.add_theme_constant_override("separation",6)
	var combat_scene=current_tab in ["battle","manual"]
	for panel in [shell_top,shell_nav]:
		if is_instance_valid(panel):panel.visible=not combat_scene
	if is_instance_valid(shell_chat):shell_chat.visible=not combat_scene
	_sync_compact_chat()
	# The capital is the home dashboard; other destinations are dedicated
	# workspaces with full-width lists and controls, not three competing panes.
	if is_instance_valid(shell_left):shell_left.visible=current_tab=="city"
	if is_instance_valid(shell_right):shell_right.visible=current_tab=="city"
	if combat_scene and is_instance_valid(offline_panel):offline_panel.hide()
	var previous_scroll = center_scroll.scroll_vertical if preserve_scroll and is_instance_valid(center_scroll) else 0
	_clear(center)
	if is_instance_valid(center_scroll): center_scroll.scroll_vertical = 0
	last_view_signature = _view_signature()
	last_view_refresh = Time.get_ticks_msec()
	match current_tab:
		"city": _screen_city()
		"hero": _screen_hero()
		"inventory": _screen_inventory()
		"dungeon": _screen_dungeon()
		"tower": _screen_tower()
		"arena": _screen_arena()
		"calendar":calendar_ui.render(self)
		"boss": _screen_boss()
		"packs": _screen_packs()
		"shop": _screen_shop()
		"vip": _screen_vip()
		"ranking": _screen_rank()
		"guilds":
			if guild_ui!=null:guild_ui.render(self)
		"auction":
			if auction_ui!=null:auction_ui.render(self)
		"party":
			if party_ui!=null:party_ui.render(self)
		"seasons": _screen_seasons()
		"collection": _screen_collection()
		"wardrobe": _screen_wardrobe()
		"chronicle":
			if chronicle_ui!=null:chronicle_ui.render(self)
		"chat":
			if chat_ui!=null:chat_ui.render(self)
		"profile": _screen_profile()
		"history": _screen_history()
		"stats":
			stats_ui.render_actor(self,_find_actor(stats_actor_id))
		"scoreboard":
			stats_ui.render_scoreboard(self,score_record)
		"battle": _screen_battle()
		"manual":
			if manual_ui!=null:manual_ui.render(self,manual_snapshot)
	if previous_scroll>0 and is_instance_valid(center_scroll): center_scroll.set_deferred("scroll_vertical",previous_scroll)

func _scene_banner(scene: String, title: String, sub: String, height_px: int = 170) -> Control:
	# Panoramic art is an atmospheric ribbon, not a 200–300px obstacle
	# between the player and the actions. Keep full art for the capital.
	var frame=_panel(center,Color("111820"),Color("665b48"),1)
	var canvas=Control.new()
	canvas.clip_contents=true
	var requested=clampi(height_px,72,148)
	canvas.custom_minimum_size.y=mini(requested,138 if current_tab=="city" else 105)
	canvas.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	frame.add_child(canvas)
	_background(canvas,scene)
	var shade=ColorRect.new();shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);shade.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var shader=Shader.new()
	shader.code="""shader_type canvas_item;
render_mode unshaded;
void fragment(){
 float base=1.0-smoothstep(.20,.80,UV.x);
 float edge=smoothstep(.58,1.0,UV.y)*.17;
 COLOR=vec4(.044,.064,.082,clamp(.17+base*.75+edge,0.,.95));
}"""
	var fade=ShaderMaterial.new();fade.shader=shader;shade.material=fade;canvas.add_child(shade)
	var inset=MarginContainer.new()
	inset.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inset.add_theme_constant_override("margin_left",18)
	inset.add_theme_constant_override("margin_right",16)
	inset.add_theme_constant_override("margin_top",7)
	inset.add_theme_constant_override("margin_bottom",6)
	inset.mouse_filter=Control.MOUSE_FILTER_IGNORE
	canvas.add_child(inset)
	var v=_v(inset,1);v.alignment=BoxContainer.ALIGNMENT_CENTER;v.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_text(v,title,29,GOLD)
	var description=_text(v,sub,16,IVORY,true)
	description.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return canvas

func _activity_tile(parent: Control, scene: String, title: String, subtitle: String) -> void:
	var plate=_panel(parent,Color("191b25"),Color("706049"),3)
	plate.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var b=Button.new()
	b.custom_minimum_size=Vector2(0,132)
	b.focus_mode=Control.FOCUS_ALL
	b.clip_contents=true
	b.flat=true
	b.tooltip_text=subtitle
	plate.add_child(b)
	_background(b,scene)
	_gradient_scrim(b,true)
	# Foreground iconography distinguishes the treasury and market even when
	# their environment backdrop is the same capital district.
	if Art!=null:
		var feature:Texture2D=null
		match scene:
			"packs":feature=Art.chest("legendary",false,150)
			"shop":feature=Art.icon("gold","legendary",132)
			"boss":
				if Combat!=null:feature=Art.sprite(Combat.world_boss(int(game.boss_status().get("level",5))),230,0)
		if feature!=null:
			var ornament=TextureRect.new();ornament.texture=feature;ornament.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;ornament.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ornament.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE);ornament.offset_left=-132;ornament.offset_right=-12;ornament.offset_top=3;ornament.offset_bottom=-5;ornament.mouse_filter=Control.MOUSE_FILTER_IGNORE
			b.add_child(ornament)
	var tint=ColorRect.new()
	tint.color=Color(0,0,0,0)
	tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tint.mouse_filter=Control.MOUSE_FILTER_IGNORE
	b.add_child(tint)
	var wrap=MarginContainer.new()
	wrap.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	wrap.offset_top=-68
	wrap.add_theme_constant_override("margin_left",13)
	wrap.add_theme_constant_override("margin_bottom",8)
	wrap.mouse_filter=Control.MOUSE_FILTER_IGNORE
	b.add_child(wrap)
	var v=_v(wrap,1)
	v.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var label=_text(v,title,25,GOLD)
	if title_font!=null:label.add_theme_font_override("font",title_font)
	label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var sub=_text(v,subtitle,14,IVORY,true)
	sub.mouse_filter=Control.MOUSE_FILTER_IGNORE
	b.mouse_entered.connect(func():tint.color=Color(.75,.57,.29,.12);label.add_theme_color_override("font_color",Color("fff0cb")))
	b.mouse_exited.connect(func():tint.color=Color(0,0,0,0);label.add_theme_color_override("font_color",GOLD))
	b.pressed.connect(func():_go(scene))

func _screen_city() -> void:
	_scene_banner("city","Столица мира","%s · город авантюристов и забытых клятв" % game.server_name,148)
	var p=_actor()
	var title=_h(center,8)
	_text(title,"Сегодня в Рубеже",27,GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	city_online=_text(title,"%d жителей онлайн"%game.online_count(),17,GREEN)
	_button(title,"Календарь",func():_go("calendar"),126,33,TEAL)
	var tasks=_h(center,8)
	city_daily=_city_metric(tasks,"Подарок дня","", "vip","Посмотреть",Art.icon("gold","legendary",48) if Art!=null else null)
	city_chest=_city_metric(tasks,"Бесплатные сундуки","", "packs","Открыть",Art.icon("pack","rare",48) if Art!=null else null)
	city_boss=_city_metric(tasks,"Мировой босс","", "boss","Событие",Art.icon("amulet","epic",48) if Art!=null else null)
	city_crystals=_city_metric(tasks,"Кристаллы за победы","", "dungeon","Сражаться",Art.icon("crystal","rare",48) if Art!=null else null)
	var city_heading=_h(center,9)
	_text(city_heading,"Пути героя",27,GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if auction_ui!=null:_button(city_heading,"Аукцион",func():_go("auction"),113,33)
	if party_ui!=null and game.has_method("party_create"):_button(city_heading,"Найти отряд",func():_go("party"),128,33)
	if guild_ui!=null:_button(city_heading,"Найти гильдию" if str(p.get("guild_id","")).is_empty() else "Моя гильдия",func():_go("guilds"),153,33)
	var grid=GridContainer.new();grid.columns=3;grid.add_theme_constant_override("h_separation",8);grid.add_theme_constant_override("v_separation",7);center.add_child(grid)
	for data in [["dungeon","Подземелья","Трофеи и опыт"],["arena","Арена","Настоящие соперники"],["tower","Башня испытаний","Этаж за этажом"],["packs","Сокровищница","Судьба снаряжения"],["shop","Торговый квартал","Виртуальный бюджет"],["boss","Мировой босс","Испытание силы"]]:
		_activity_tile(grid,data[0],data[1],data[2])
	_line(center)
	var donor_title=_h(center,10)
	_text(donor_title,"Властители сервера",27,GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_button(donor_title,"Рейтинг доната",func():ranking_by="donated";ranking_page=0;ranking_query="";_go("ranking"),166,32)
	city_donors=_h(center,7)
	city_note=_text(center,"",15,MUTED,true)
	city_donor_key=""
	_refresh_city()

func _city_metric(parent:Control,caption:String,value:String,tab:String,cta:String,tex:Texture2D)->Label:
	var card=_panel(parent,Color("1c2933"),Color("625646"),6);card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var col=_v(card,4)
	var h=_h(col,5);_texture(h,tex,28,28);_text(h,caption,15,GOLD,true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var label=_text(col,value,16,IVORY,true)
	_button(col,cta,func():_go(tab),0,29,TEAL)
	return label

func _refresh_city() -> void:
	if not is_instance_valid(city_donors) or not is_instance_valid(city_online): return
	city_online.text = "%d жителей онлайн" % game.online_count()
	var p = _actor()
	if is_instance_valid(city_daily):city_daily.text="Можно получить" if Economy.daily_available(p,_calendar()) else "Получен"
	if is_instance_valid(city_chest):city_chest.text="Доступно: %d" % Economy.available_pack_count(p,"free",_calendar())
	if is_instance_valid(city_boss):
		var state=game.boss_status()
		city_boss.text=("Активен · %d мин." if state.get("active",false) else "Через %d мин.") % int(state.get("remaining",0))
	if is_instance_valid(city_crystals):
		var state=Economy.activity_crystal_status(p,_calendar()) if Economy.has_method("activity_crystal_status") else {}
		city_crystals.text="%s / %s сегодня" % [_fmt(state.get("earned",0)),_fmt(state.get("cap",20))]
	city_note.text = "Ваш путь: %s · потрачено %s виртуальных ₽." % [MODE_NAMES.get(str(p.get("budget_mode","f2p")),"Герой"),_fmt(p.get("donated",0))]
	var board: Array = []
	for a in game.npcs:
		if a.get("archetype","")=="Кит" or int(a.get("donated",0))>0: board.append(a)
	if int(p.get("donated",0))>0: board.append(p)
	board.sort_custom(func(a,b):
		if int(a.get("donated",0))!=int(b.get("donated",0)): return int(a.get("donated",0))>int(b.get("donated",0))
		return int(a.get("budget",0))>int(b.get("budget",0))
	)
	board=board.slice(0,3)
	var key = str(board.map(func(a):return [a.get("id",""),a.get("donated",0),a.get("budget",0),a.get("vip",0),_mythic_equipped(a),a.get("level",1),_visual_tier(a),hash(a.get("cosmetic_equipped",{}))]))
	if key==city_donor_key: return
	city_donor_key=key
	_clear(city_donors)
	for a in board:
		var card = _panel(city_donors,Color("201927"),_nick_color(a) if int(a.get("vip",0))>0 else Color("a46f9c"),6)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var row = _h(card,6)
		_portrait(row,a,45)
		var col = _v(row,1)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var link = _button(col,str(a.get("nick","?")),func():_profile(str(a.get("id",""))),0,30,_nick_color(a))
		link.add_theme_font_size_override("font_size",15)
		var mythics=_mythic_equipped(a)
		_text(col,"VIP %d · Миф. %d/7" % [a.get("vip",0),mythics],14,Color("e2aef3") if mythics<=0 else RED)
		var wallet=_text(col,"Траты %s ₽ · Бюджет %s ₽" % [_fmt(a.get("donated",0)),_fmt(a.get("budget",0))],13,MUTED);wallet.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;wallet.tooltip_text=wallet.text
		var appearance=_cosmetic_names(a)
		if not appearance.is_empty():link.tooltip_text="Облик: "+appearance

func _equip_error(actor:Dictionary,item:Dictionary)->String:
	if Economy!=null and Economy.has_method("equip_rejection"):return str(Economy.equip_rejection(actor,item))
	if int(item.get("level",1))>int(actor.get("level",1)):return "Требуется уровень %d." % int(item.get("level",1))
	return ""

func _upgrade_rank_cap()->int:
	if Economy==null:return 10
	var constants=Economy.get_script_constant_map()
	return int(constants.get("MAX_UPGRADE",10))

func _upgrade_chance(it:Dictionary)->float:
	if Economy!=null and Economy.has_method("upgrade_chance"):return clampf(float(Economy.upgrade_chance(it)),0.0,1.0)
	return 1.0 if int(it.get("upgrade",0))<_upgrade_rank_cap() else 0.0

func _upgrade_hint(it:Dictionary)->String:
	var rank=int(it.get("upgrade",0))
	if rank>=_upgrade_rank_cap():return "Максимальное улучшение +%d"%rank
	var chance=_upgrade_chance(it)
	var price=int(Economy.upgrade_cost(it)) if Economy!=null else 0
	var text="+%d · %s зол."%[rank+1,_fmt(price)]
	if Economy!=null and Economy.has_method("upgrade_chance"):
		text+=" · шанс "+str(snappedf(chance*100.0,.1))+"%"
		if chance<1.0:text+=". Неудача расходует золото; предмет и прежняя заточка сохраняются."
	return text

func _upgrade_button(parent:Control,it:Dictionary,compact:bool=false)->Button:
	var rank=int(it.get("upgrade",0));var cost=int(Economy.upgrade_cost(it)) if Economy!=null else 0
	var chance=_upgrade_chance(it);var cap=rank>=_upgrade_rank_cap()
	var title="Макс. +%d"%rank if cap else ("+%d · %s"%[rank+1,_fmt(cost)] if compact else "Улучшить до +%d · %s зол."%[rank+1,_fmt(cost)])
	if not cap and Economy!=null and Economy.has_method("upgrade_chance"):title+=" · "+str(snappedf(chance*100.0,.1))+"%"
	var button=_button(parent,title,func():_action("upgrade",[str(it.get("id",""))]),122 if compact else 0,34 if compact else 42,GOLD if chance>=1.0 else Color("e4b780"))
	button.disabled=cap or cost<=0 or int(_actor().get("gold",0))<cost or _catching_up() or _manual_active()
	button.tooltip_text=_upgrade_hint(it);button.set_meta("upgrade_item_id",str(it.get("id","")))
	return button

func _item_details(it: Dictionary) -> String:
	if it.is_empty(): return "Пустой слот"
	var lines: PackedStringArray = []
	lines.append("%s · ур. %s · %s" % [it.get("name","Предмет"),it.get("level",1),_rarity_name(_rarity(it))])
	if str(it.get("slot",""))=="weapon" and str(it.get("weapon_type",""))=="two_handed_sword":
		lines.append("Двуручный меч · класс Берсерк")
	if Economy!=null and Economy.has_method("gear_item_score"):lines.append("ГС предмета: "+_fmt(Economy.gear_item_score(it)))
	if int(it.get("upgrade",0))>0: lines.append("Улучшение +%d" % it.get("upgrade",0))
	if Economy!=null and Economy.has_method("upgrade_chance"):lines.append(_upgrade_hint(it))
	if not str(it.get("set_id","")).is_empty():lines.append("КОМПЛЕКТ: "+str(it.get("set_name",it.get("set_id",""))))
	if not it.get("main_stats",{}).is_empty():
		lines.append("Основные характеристики")
		for k in it.get("main_stats",{}):lines.append("%s: %s" % [_stat_name(k),_stat_value(k,it.get("main_stats",{})[k])])
		if not it.get("bonus_stats",{}).is_empty():
			lines.append("Дополнительные свойства")
			for k in it.get("bonus_stats",{}):lines.append("%s: %s" % [_stat_name(k),_stat_value(k,it.get("bonus_stats",{})[k])])
	else:
		for k in it.get("stats",{}): lines.append("%s: %s" % [_stat_name(k),_stat_value(k,it.stats[k])])
	var affix=it.get("special_affix",{})
	if affix is Dictionary and not affix.is_empty():
		lines.append("ОСОБЫЙ АФФИКС: %s · %s %s" % [affix.get("name",""),_stat_name(str(affix.get("stat",""))),_stat_value(str(affix.get("stat","")),affix.get("bonus",0))])
	var source = str(it.get("source",""))
	if not source.is_empty(): lines.append("Источник: "+source)
	lines.append("Продажа: %s зол." % _fmt(it.get("sell_price",0)))
	return "\n".join(lines)

func _screen_hero() -> void:
	var p=_actor()
	_heading(center,"Герой","%s · %s · уровень %d" % [p.get("nick",""),_class(p),p.get("level",1)])
	var main=_h(center,16)
	var hero_card=_panel(main,Color("1c2931"),Color("806747"),10)
	hero_card.custom_minimum_size.x=430
	var hv=_v(hero_card,4)
	_hero_stage(hv,p,410,402)
	var xp=ProgressBar.new();xp.max_value=maxi(1,int(Economy.xp_needed(int(p.get("level",1)))) if Economy!=null else 100);xp.value=p.get("xp",0);xp.show_percentage=false;xp.custom_minimum_size.y=13;hv.add_child(xp)
	_text(hv,"Опыт: %s / %s" % [_fmt(p.get("xp",0)),_fmt(xp.max_value)],15,MUTED)
	if _has_gear_score():_text(hv,"ГС — надетые вещи · Мощь — итоговая сила",15,TEAL,true)
	_text(hv,"Облик снаряжения %d/6: %s" % [_visual_tier(p),_visual_tier_name(_visual_tier(p))],16,GOLD,true)
	_button(hv,"Сравнить 7 обликов",func():
		if is_instance_valid(tier_gallery_view):center_scroll.ensure_control_visible(tier_gallery_view)
	,0,38,TEAL)
	if str(p.get("class_id",""))=="berserker":_text(hv,"Двуручный меч · без щита",16,_class_color("berserker"),true)
	_text(hv,"Рейтинг %s · %s" % [_fmt(p.get("rating",1000)),game.league(int(p.get("rating",1000)))],18,GOLD,true)
	_text(hv,"Победы / поражения: %d / %d · VIP %d" % [p.get("wins",0),p.get("losses",0),p.get("vip",0)],16,IVORY,true)
	if not str(p.get("active_title","")).is_empty():_text(hv,"Титул: "+str(p.get("active_title","")),17,GOLD,true)
	var controls=GridContainer.new();controls.columns=2;controls.add_theme_constant_override("h_separation",5);controls.add_theme_constant_override("v_separation",4);hv.add_child(controls)
	_button(controls,"Инвентарь",func():_go("inventory"),0,34).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_button(controls,"Лучшая экипировка",func():_action("quick_equip"),0,34).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if Economy!=null and Economy.has_method("collection_catalog"):_button(controls,"Коллекции",func():_go("collection"),0,34,TEAL).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if _has_cosmetics():_button(controls,"Облик и ауры",func():_go("wardrobe"),0,34,TEAL).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_button(hv,"Статистика боёв",func():_show_actor_stats(str(p.get("id","player"))),0,34,TEAL)
	var loadout=_v(main,10)
	loadout.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_text(loadout,"Экипировка и улучшения",27,GOLD)
	var grid=GridContainer.new()
	grid.columns=3
	grid.add_theme_constant_override("h_separation",7)
	grid.add_theme_constant_override("v_separation",7)
	loadout.add_child(grid)
	for slot in SLOT_KEYS:
		var it=p.get("equipment",{}).get(slot,{})
		var card=_panel(grid,Color("202b34").lerp(_rarity_color(_rarity(it)),.045),_rarity_color(_rarity(it)),7)
		card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var row=_h(card,6)
		_item_icon(row,it if not it.is_empty() else {"slot":slot},57)
		var desc=_v(row,2)
		desc.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		_text(desc,SLOT_NAMES[slot],13,MUTED)
		var title=_text(desc,str(it.get("name","Пусто")),18,_rarity_color(_rarity(it)),true)
		title.tooltip_text=_item_details(it)
		if not it.is_empty():
			_text(desc,"Ур. %d · +%d" % [it.get("level",1),it.get("upgrade",0)],14,MUTED)
			if Economy.has_method("gear_item_score"):_text(desc,"ГС "+_fmt(Economy.gear_item_score(it)),14,TEAL)
			var tools=_v(row,2)
			_upgrade_button(tools,it,true)
			if game.has_method("unequip"):_button(tools,"Снять",func():_action("unequip",[slot]),85,31)
	_line(loadout)
	_text(loadout,"Боевые характеристики",27,GOLD)
	var stat_grid=GridContainer.new();stat_grid.columns=3;stat_grid.add_theme_constant_override("h_separation",6);stat_grid.add_theme_constant_override("v_separation",5);loadout.add_child(stat_grid)
	var stats=Combat.stats(p) if Combat!=null else {}
	for key in ["hp","atk","matk","def","speed","crit","crit_dmg","dodge","lifesteal"]:
		var card=_panel(stat_grid,Color("1b2931"),Color("495f65"),4);card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var row=_h(card,7)
		_text(row,_stat_name(key),15,MUTED).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		_text(row,_stat_value(key,stats.get(key,0)),18,TEAL if key in ["hp","def","speed"] else GOLD)
	_line(loadout)
	_text(loadout,"Способности класса",27,GOLD)
	var skills=GridContainer.new();skills.columns=2;skills.add_theme_constant_override("h_separation",7);skills.add_theme_constant_override("v_separation",5);loadout.add_child(skills)
	if Combat!=null:
		for sk in Combat.skills(str(p.get("class_id","warrior"))):
			var sc=_panel(skills,Color("1d2b34"),Color("64716b"),7);sc.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			var skill_row=_h(sc,8)
			if Art!=null and Art.has_method("skill_icon"):_texture(skill_row,Art.skill_icon(str(p.get("class_id","warrior")),str(sk.get("id","")),56),48,48)
			var sv=_v(skill_row,3);sv.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			_text(sv,str(sk.get("name","Способность")),19,GOLD)
			var kind=str(sk.get("type",""))
			_text(sv,{"basic":"Базовая атака","active":"Активная","passive":"Пассивная"}.get(kind,kind),13,TEAL)
			_text(sv,str(sk.get("description","")),16,IVORY,true)

	_formation_selector(center)
	tier_gallery_view=_visual_tier_gallery(center,p)
	if Economy!=null and Economy.has_method("set_status"):
		var sets=Economy.set_status(p)
		for status in sets:
			if int(status.get("count",0))<=0:continue
			var card=_panel(center,Color("1d3948"),Color("5bc7dc"),9)
			var v=_v(card,5)
			_text(v,"КОМПЛЕКТ · %s · %d/%d" % [status.get("name",""),status.get("count",0),status.get("total",6)],21,TEAL)
			for tier in [2,4,6]:
				var active=tier in status.get("active_tiers",[])
				var tier_stats=status.get("tiers",{}).get(tier,status.get("tiers",{}).get(str(tier),{}))
				var words:PackedStringArray=[]
				for key in tier_stats:words.append(_stat_name(str(key))+" "+_stat_value(str(key),tier_stats[key]))
				_text(v,"%d предмета · %s%s" % [tier,"Активно: " if active else "Закрыто: ",", ".join(words)],16,GREEN if active else MUTED,true)

func _visual_tier_gallery(parent:Control,a:Dictionary)->Control:
	var current=_visual_tier(a)
	var box=_panel(parent,Color("132b3a"),Color("438ca3"),10)
	var body=_v(box,7)
	_text(body,"Семь обликов снаряжения · "+_class(a),24,GOLD,true)
	_text(body,"Текущий облик: %d/6 · %s. Меняется только от фактически надетых вещей и подтверждённых достижений; ниже — образцы, не экипировка." % [current,_visual_tier_name(current)],15,MUTED,true)
	var grid=GridContainer.new()
	grid.columns=7
	grid.add_theme_constant_override("h_separation",6)
	grid.add_theme_constant_override("v_separation",6)
	body.add_child(grid)
	for tier in range(7):
		var is_current=tier==current
		var card=_panel(grid,Color("193344"),GOLD if is_current else Color("3b7284"),5)
		card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		card.set_meta("visual_tier",tier)
		card.set_meta("active_visual_tier",is_current)
		var content=_v(card,3)
		var name_label=_text(content,"%d · %s" % [tier,_visual_tier_name(tier)],15,GOLD if is_current else IVORY,true)
		name_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		var tex=_tier_art(a,tier)
		var preview=_texture(content,tex,100,150)
		preview.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		preview.tooltip_text=_visual_tier_name(tier)
		if tex==null:
			# An honest empty state: the slot is not promoted as a finished image.
			preview.custom_minimum_size.y=112
			var missing_label=_text(content,"Графика недоступна",14,MUTED,true)
			missing_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		card.set_meta("visual_art_available",tex!=null)
		var status=_text(content,"ТЕКУЩИЙ" if is_current else "Образец",13,TEAL if is_current else MUTED)
		status.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	return box

func _screen_inventory() -> void:
	var p = _actor()
	_heading(center,"Инвентарь","%d предметов в сумке. Улучшайте экипировку, сравнивайте находки и продавайте лишнее." % p.get("inventory",[]).size())
	var tools = _h(center,6)
	var filter = OptionButton.new()
	filter.add_item("Все редкости")
	for r in range(6): filter.add_item(_rarity_name(r))
	filter.select(inventory_filter+1)
	filter.item_selected.connect(func(idx): inventory_filter=idx-1;inventory_page=0;selected_item="";_render_center())
	tools.add_child(filter)
	_button(tools,"Лучшая экипировка",func():_action("quick_equip"),180,39)
	var search=LineEdit.new()
	search.placeholder_text="Поиск предметов"
	search.text=inventory_query
	search.custom_minimum_size=Vector2(185,38)
	search.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	search.text_submitted.connect(func(value):inventory_query=value.strip_edges();inventory_page=0;selected_item="";_render_center())
	tools.add_child(search)
	_button(tools,"Найти",func():inventory_query=search.text.strip_edges();inventory_page=0;selected_item="";_render_center(),84,39)
	var bulk=_button(tools,"Продать редкость",func():_confirm_bulk_sale(inventory_filter),146,39,RED)
	bulk.disabled=inventory_filter<0
	bulk.tooltip_text="Выберите редкость, чтобы продать только предметы этой редкости в сумке."
	var loot: Array = p.get("inventory",[]).duplicate()
	loot.sort_custom(func(a,b): return int(a.get("rarity",0))*1000+int(a.get("level",1)) > int(b.get("rarity",0))*1000+int(b.get("level",1)))
	var matching:Array=[]
	var found:Dictionary={}
	for it in loot:
		if inventory_filter>=0 and _rarity(it)!=inventory_filter:continue
		if not inventory_query.is_empty() and not (str(it.get("name",""))+" "+str(SLOT_NAMES.get(str(it.get("slot","")),""))).to_lower().contains(inventory_query.to_lower()):continue
		matching.append(it)
		if str(it.get("id",""))==selected_item:found=it
	var pages=maxi(1,ceili(float(matching.size())/INVENTORY_PAGE_SIZE))
	inventory_page=clampi(inventory_page,0,pages-1)
	var pager=_h(center,5)
	var prev=_button(pager,"‹ Назад",func():inventory_page-=1;_render_center(),102,33)
	prev.disabled=inventory_page<=0
	var pinfo=_text(pager,"Страница %d / %d · %d предметов" % [inventory_page+1,pages,matching.size()],16,MUTED)
	pinfo.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	pinfo.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var next=_button(pager,"Далее ›",func():inventory_page+=1;_render_center(),102,33)
	next.disabled=inventory_page>=pages-1
	var body=_h(center,12)
	var grid=GridContainer.new()
	grid.columns=6
	grid.add_theme_constant_override("h_separation",7)
	grid.add_theme_constant_override("v_separation",8)
	grid.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	body.add_child(grid)
	var page_items=matching.slice(inventory_page*INVENTORY_PAGE_SIZE,mini(matching.size(),(inventory_page+1)*INVENTORY_PAGE_SIZE))
	if found.is_empty() and not page_items.is_empty():
		found=page_items.front()
		selected_item=str(found.get("id",""))
	for it in page_items:
		var rarity=_rarity(it)
		var color=_rarity_color(rarity)
		var selected=str(it.get("id",""))==selected_item
		var cell=Button.new()
		cell.custom_minimum_size=Vector2(130,152)
		cell.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		cell.clip_contents=true
		cell.tooltip_text=_item_details(it)
		var rejection=_equip_error(p,it)
		if not rejection.is_empty():cell.tooltip_text+="\nНе подходит: "+rejection
		cell.add_theme_stylebox_override("normal",_metal_frame(Color("152d3c"),GOLD if selected else color,5,true))
		cell.add_theme_stylebox_override("hover",_metal_frame(Color("285169"),color.lightened(.3),5,true))
		cell.add_theme_stylebox_override("pressed",_metal_frame(Color("246178"),GOLD,5,true))
		cell.add_theme_stylebox_override("focus",_style(Color(0,0,0,0),GOLD,2,0))
		grid.add_child(cell)
		var content=MarginContainer.new()
		content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		content.add_theme_constant_override("margin_left",7);content.add_theme_constant_override("margin_right",7)
		content.add_theme_constant_override("margin_top",7);content.add_theme_constant_override("margin_bottom",6)
		content.mouse_filter=Control.MOUSE_FILTER_IGNORE
		cell.add_child(content)
		var col=_v(content,2);col.mouse_filter=Control.MOUSE_FILTER_IGNORE
		var icon_row=_h(col,2);icon_row.alignment=BoxContainer.ALIGNMENT_CENTER;icon_row.mouse_filter=Control.MOUSE_FILTER_IGNORE
		var icon_art=_item_icon(icon_row,it,70);icon_art.mouse_filter=Control.MOUSE_FILTER_IGNORE
		var name=_text(col,str(it.get("name","Предмет")),15,color);name.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;name.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;name.mouse_filter=Control.MOUSE_FILTER_IGNORE
		var meta=_text(col,"Ур. %s · %s" % [it.get("level",1),SLOT_NAMES.get(str(it.get("slot","")),"")],14,MUTED);meta.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;meta.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;meta.mouse_filter=Control.MOUSE_FILTER_IGNORE
		if Economy.has_method("gear_item_score"):
			var gear=_text(col,"ГС "+_fmt(Economy.gear_item_score(it)),15,TEAL);gear.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;gear.mouse_filter=Control.MOUSE_FILTER_IGNORE
		cell.pressed.connect(func():selected_item=str(it.get("id",""));_render_center(true))
	if matching.is_empty():
		grid.columns=1
		var empty=_panel(grid,Color("162b3b"),Color("498c9e"),12)
		empty.custom_minimum_size=Vector2(450,125)
		empty.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var empty_body=_v(empty,8)
		_text(empty_body,"Сумка пуста по этому фильтру",24,GOLD,true)
		_text(empty_body,"Новые предметы ждут в подземельях и сундуках.",18,MUTED,true)
		var links=_h(empty_body,8)
		_button(links,"Подземелья",func():_go("dungeon"),150,44,TEAL)
		_button(links,"Сундуки",func():_go("packs"),130,44,GOLD)
		return
	var sidebar = _panel(body,Color("162b3b"),Color("67aebd"),10)
	sidebar.custom_minimum_size.x = 355
	var detail = _v(sidebar,7)
	_text(detail,"Выбранный предмет",21,GOLD)
	if found.is_empty():
		_text(detail,"Выберите предмет, чтобы сравнить его с экипированным и надеть или продать.",17,MUTED,true)
		return
	_item_icon(detail,found,100)
	var title = _text(detail,str(found.get("name","Предмет")),21,_rarity_color(_rarity(found)),true)
	var id = str(found.get("id",""))
	var rejection=_equip_error(p,found)
	var equip_button=_button(detail,"Надеть" if rejection.is_empty() else "Надеть нельзя",func():selected_item="";_action("equip",[id]),0,43,GREEN)
	equip_button.disabled=not rejection.is_empty()
	if not rejection.is_empty():
		equip_button.tooltip_text=rejection
		_text(detail,rejection,16,RED,true)
	_button(detail,"Продать за %s" % _fmt(found.get("sell_price",0)),func():selected_item="";_action("sell",[id]))
	if Economy != null:
		_upgrade_button(detail,found,false)
		if Economy.has_method("upgrade_chance"):_text(detail,_upgrade_hint(found),15,MUTED,true)

	_text(detail,_item_details(found),16,IVORY,true)
	if Economy != null and rejection.is_empty():
		var cmp = Economy.compare_items(p,found)
		var score = int(cmp.get("score_delta",0))
		_text(detail,"Оценка сборки: %s%d" % ["+" if score>=0 else "",score],17,GREEN if score>0 else RED)
		if _has_gear_score():
			var hypothetical=p.duplicate(false)
			var equipment=p.get("equipment",{}).duplicate(false)
			equipment[str(found.get("slot",""))]=found
			hypothetical["equipment"]=equipment
			var gs_delta=_gear_score(hypothetical)-_gear_score(p)
			var power_delta=_stat_power(hypothetical)-_stat_power(p)
			_text(detail,"ГС после замены: %s (%+d)" % [_fmt(_gear_score(hypothetical)),gs_delta],17,GREEN if gs_delta>0 else RED if gs_delta<0 else MUTED,true)
			_text(detail,"Мощь после замены: %s (%+d)" % [_fmt(_stat_power(hypothetical)),power_delta],17,GREEN if power_delta>0 else RED if power_delta<0 else MUTED,true)
			var next_tier=_visual_tier(hypothetical)
			if next_tier!=_visual_tier(p):_text(detail,"Облик после замены: %d/6 · %s" % [next_tier,_visual_tier_name(next_tier)],16,TEAL,true)
		var delta = cmp.get("delta",{})
		if delta is Dictionary:
			for key in delta:
				if float(delta[key]) != 0.0: _text(detail,"%s: %s" % [_stat_name(key),_stat_value(key,delta[key])],15,GREEN if float(delta[key])>0 else RED)
		var change=cmp.get("set_delta",{})
		if change is Dictionary and not change.is_empty():
			_text(detail,"Изменение бонусов комплекта",16,TEAL)
			for key in change:
				if float(change[key])!=0.0:_text(detail,_stat_name(str(key))+": "+_stat_value(str(key),change[key]),15,GREEN if float(change[key])>0 else RED)

func _confirm_bulk_sale(r:int)->void:
	if r<0:return
	var count=0
	var total=0
	for it in _actor().get("inventory",[]):
		if _rarity(it)==r:count+=1;total+=int(it.get("sell_price",0))
	if count==0:_show_notice("В сумке нет предметов этой редкости.");return
	var d=ConfirmationDialog.new()
	d.title="Массовая продажа"
	d.dialog_text="Продать %d предметов редкости «%s» за %s золота? Экипированные вещи не продаются." % [count,_rarity_name(r),_fmt(total)]
	d.ok_button_text="Продать"
	d.cancel_button_text="Отмена"
	d.confirmed.connect(func():selected_item="";_action("sell_rarity",[r]);d.queue_free())
	d.canceled.connect(d.queue_free)
	add_child(d)
	d.popup_centered(Vector2i(565,200))

func _screen_dungeon() -> void:
	_scene_banner("dungeon","Подземелья","Пять земель. Поднимайтесь от простых чудовищ до древних владык.",165)
	if Combat == null: return
	var p=_actor()
	var unlocked_mode=true
	var key_progress=str(selected_dungeon)
	var ds=Combat.dungeons()
	if Combat.has_method("mode_unlocked"):
		var modes=_h(center,6)
		for pair in [["normal","Обычный"],["elite","Элитный"],["heroic","Героический"]]:
			var opened=bool(Combat.mode_unlocked(p,pair[0]))
			var button=_button(modes,pair[1]+(" · закрыт" if not opened else ""),func():selected_difficulty=pair[0];selected_dungeon=0;_render_center(),0,44,GOLD if opened else MUTED)
			button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			button.toggle_mode=true
			button.set_pressed_no_signal(selected_difficulty==pair[0])
			if not opened:button.tooltip_text=str(Combat.mode_restriction(p,pair[0]))
		ds=Combat.dungeons(selected_difficulty)
		unlocked_mode=Combat.mode_unlocked(p,selected_difficulty)
		key_progress=Combat.progress_key(selected_difficulty,selected_dungeon)
		if not unlocked_mode:_text(center,str(Combat.mode_restriction(p,selected_difficulty)),17,RED,true)
	var tabs = _h(center,5)
	for d in ds:
		var id = int(d.get("id",0))
		var b = _button(tabs,str(d.get("name","Подземелье")),func():selected_dungeon=id;_render_center(),0,47)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size",15)
		b.toggle_mode = true
		b.set_pressed_no_signal(id==selected_dungeon)
		b.tooltip_text = str(d.get("description",""))
	var dungeon: Dictionary = ds[clampi(selected_dungeon,0,ds.size()-1)]
	var cleared = int(p.get("progress",{}).get(key_progress,0))
	_text(center,"%s · этапы %d/%d" % [dungeon.get("name",""),cleared,dungeon.get("stages",[]).size()],24,GOLD)
	_text(center,str(dungeon.get("description","")),17,MUTED,true)
	for i in range(dungeon.get("stages",[]).size()):
		var stage = dungeon.stages[i]
		var stage_num = i+1
		var unlocked = unlocked_mode and stage_num<=cleared+1 and int(p.get("level",1))>=maxi(int(stage.get("min_level",1)),int(dungeon.get("min_level",1)))
		var card = _panel(center,Color("221e2a"),Color("a48146") if unlocked else Color("534b48"),7)
		var row = _h(card,10)
		var enemy = Combat.enemy(selected_dungeon,stage_num,selected_difficulty) if Combat.has_method("mode_unlocked") else Combat.enemy(selected_dungeon,stage_num)
		_portrait(row,enemy,55)
		var col = _v(row,3)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_text(col,"%02d · %s" % [stage_num,stage.get("name","Этап")],20,GOLD if unlocked else MUTED)
		_text(col,"Ур. %s · %s зол. / %s опыта · Мощь %s · Лут %.0f%%" % [stage.get("min_level",1),_fmt(stage.get("gold",0)),_fmt(stage.get("xp",0)),_fmt(_stat_power(enemy)),float(stage.get("loot_chance",0))*100.0],15,MUTED,true)
		if not str(stage.get("trait_description","")).is_empty():_text(col,"Особенность: "+str(stage.get("trait_description","")),14,TEAL,true)
		if stage.has("set_chance") and float(stage.get("set_chance",0))>0:
			var set_label=str(stage.get("set_description",stage.get("set_family","Комплект")))
			if str(p.get("class_id",""))=="berserker" and "berserker" in stage.get("set_families",[]):set_label="Комплект: Клятва сокрушителя"
			_text(col,"%s · %s%% среди редких+" % [set_label,str(snappedf(float(stage.get("set_chance",0))*100.0,.01))],14,GOLD,true)
		if not str(stage.get("unique_item","")).is_empty():
			_text(col,"Именной трофей (1% среди редких+): "+str(stage.get("unique_item","")),14,Color("efc45d"),true)
		if party_ui!=null and game.has_method("party_create"):_button(row,"Группа",func():party_ui.goal_id=selected_dungeon;party_ui.goal_stage=stage_num;party_ui.goal_mode=selected_difficulty;_go("party"),100,39,TEAL)
		var b = _button(row,"Фармить · 12 эн." if stage_num<=cleared else "В бой · 12 эн.",func():_battle_action("player_dungeon",[selected_dungeon,stage_num]),150,43,GREEN if unlocked else MUTED)
		b.disabled = not unlocked or _energy(p)<12 or _catching_up()
		if not unlocked: b.tooltip_text = str(Combat.mode_restriction(p,selected_difficulty)) if not unlocked_mode else "Пройдите предыдущие этапы и достигните %s уровня" % stage.get("min_level",1)
		elif _energy(p)<12: b.tooltip_text="Недостаточно энергии. Отдохните или дождитесь восстановления."
	_text(center,"Пройденные этапы доступны для повторного боя и автоматического фарма. Каждый бой — 12 энергии.",15,MUTED,true)

func _screen_tower() -> void:
	_scene_banner("tower","Башня испытаний","Каждая новая ступень — более сильный противник.",220)
	var p = _actor()
	var reached = int(p.get("tower",0))
	_text(center,"Покорено этажей: %d" % reached,26,GOLD)
	var floor_next = reached+1
	var enemy = Combat.tower_enemy(floor_next) if Combat != null else {}
	var card = _panel(center,Color("27212a"),Color("a68752"),13)
	var row = _h(card,15)
	_portrait(row,enemy,100)
	var v = _v(row,7)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text(v,"Этаж %d · %s" % [floor_next,enemy.get("nick",enemy.get("name","Страж башни"))],23,GOLD)
	_text(v,"Мощь противника %s · ваша мощь %s" % [_fmt(_stat_power(enemy)),_fmt(_stat_power(p))],17,MUTED)
	_text(v,"Победа открывает следующую ступень и приносит награды.",17,IVORY,true)
	var challenge = _button(row,"Испытать силу · 15 эн.",func():_battle_action("player_tower",[floor_next]),210,52,GREEN)
	challenge.disabled=_energy(p)<15 or _catching_up()
	if Economy!=null and Economy.has_method("tower_milestone_catalog"):
		_line(center)
		_text(center,"Награды за этажи Башни",24,GOLD)
		_text(center,"Получаются за первое реальное прохождение. На 100-м этаже — мифический ключ и титул, а не гарантированный мифический предмет.",16,MUTED,true)
		var reward_grid=GridContainer.new();reward_grid.columns=2;reward_grid.add_theme_constant_override("h_separation",7);reward_grid.add_theme_constant_override("v_separation",5);center.add_child(reward_grid)
		for milestone in Economy.tower_milestone_catalog(p):
			var floor=int(milestone.get("floor",10))
			var done=bool(milestone.get("claimed",false))
			var milestone_card=_panel(reward_grid,Color("1b2932"),Color("5d987f") if done else Color("45565b"),6);milestone_card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			var milestone_row=_h(milestone_card,8)
			var milestone_v=_v(milestone_row,3)
			milestone_v.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			_text(milestone_v,"Этаж %d · %s" % [floor,"Награда получена" if done else "%d/%d" % [mini(reached,floor),floor]],19,GREEN if done else GOLD)
			var reward=milestone.get("rewards",{})
			var words:PackedStringArray=[]
			if int(reward.get("gold",0))>0:words.append(_fmt(reward.get("gold",0))+" зол.")
			if int(reward.get("crystals",0))>0:words.append(_fmt(reward.get("crystals",0))+" кр.")
			for id in reward.get("keys",{}):words.append("%s ключей: %d" % [{"normal":"Обычных","elite":"Элитных","legendary":"Легендарных","mythic":"Мифических"}.get(str(id),str(id)),reward.get("keys",{})[id]])
			if not str(reward.get("title","")).is_empty():words.append("Титул «"+str(reward.get("title",""))+"»")
			_text(milestone_v,", ".join(words),15,IVORY,true)
			if game.has_method("claim_tower_milestone") and milestone.get("can_claim",false):_button(milestone_row,"Получить",func():_action("claim_tower_milestone",[floor]),112,37,GREEN)

func _screen_arena() -> void:
	if arena_ui!=null:arena_ui.render(self)
	else:_screen_arena_solo()

func _screen_arena_solo()->void:
	var p = _actor()
	var bar = _h(center,8)
	for data in [["Ваш рейтинг",str(p.get("rating",1000))],["Лига",game.league(int(p.get("rating",1000)))],["Победы",str(p.get("wins",0))],["Поражения",str(p.get("losses",0))]]:
		var card = _panel(bar,Color("231f2b"),Color("776346"),7)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var v = _v(card,1)
		_text(v,data[0],14,MUTED)
		_text(v,data[1],22,GOLD)
	var h = _h(center,10)
	_text(h,"Соперники",22,GOLD).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(h,"Обновить список",_render_center,155,35)
	var opponents = game.arena_opponents()
	var grid=GridContainer.new()
	grid.columns=5
	grid.add_theme_constant_override("h_separation",9)
	grid.add_theme_constant_override("v_separation",8)
	center.add_child(grid)
	for a in opponents:
		var id=str(a.get("id",""))
		if id.is_empty() or id==str(p.get("id","")):continue
		var card=_v(grid,3)
		card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		_roster_card(card,a,"VIP %d" % a.get("vip",0),str(a.get("nick","Воин")),"Ур. %d · %s" % [a.get("level",1),_class(a)],"Elo %d" % a.get("rating",1000),func():_profile(id),false,260)
		var challenge=_button(card,"Вызвать · 10 энергии",func():_battle_action("player_arena",[id]),0,39,GREEN)
		challenge.disabled=_energy(p)<10 or _catching_up()

	_line(center)
	_text(center,"История боёв",22,GOLD)
	_history(center,p,true,8)
	_button(center,"Все сражения арены",func():history_actor_id=str(p.get("id",""));history_filter="arena";history_page=0;_go("history"),0,40,TEAL)

func _screen_boss() -> void:
	_scene_banner("boss","Мировой босс","Редкая охота на Древнего дракона. Одна попытка в каждом цикле мира.",102)
	var p=_actor()
	var status=game.boss_status()
	var enemy=Combat.world_boss(int(status.get("level",5))) if Combat!=null else {}
	var split=_h(center,12)
	var image_card=_panel(split,Color("1b242e"),Color("665746"),6);image_card.size_flags_horizontal=Control.SIZE_EXPAND_FILL;image_card.size_flags_stretch_ratio=1.35
	var stage=Control.new();stage.custom_minimum_size=Vector2(470,486);stage.clip_contents=true;image_card.add_child(stage)
	_background(stage,"boss");_gradient_scrim(stage,false)
	var art=TextureRect.new();art.texture=Art.sprite(enemy,780,0) if Art!=null else null;art.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;art.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED;art.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR;art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);art.offset_left=25;art.offset_right=-25;art.offset_top=22;art.offset_bottom=-54;art.mouse_filter=Control.MOUSE_FILTER_IGNORE;stage.add_child(art)
	var namebar=PanelContainer.new();namebar.add_theme_stylebox_override("panel",_flat_box(Color("1d272e"),Color("806747"),12,4,true));namebar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE);namebar.offset_top=-46;namebar.offset_left=12;namebar.offset_right=-12;namebar.offset_bottom=-7;stage.add_child(namebar)
	_text(namebar,str(enemy.get("nick","Древний дракон")),23,GOLD).horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var info_card=_panel(split,Color("1b2832"),Color("4e5755"),9);info_card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var v=_v(info_card,8)
	_text(v,"Охота на древнего владыку",25,GOLD,true)
	boss_timer=_text(v,"",20,GOLD,true)
	var power=_h(v,7)
	for item in [["МОЩЬ БОССА",_fmt(_stat_power(enemy))],["ВАША МОЩЬ",_fmt(_stat_power(p))],["УРОВЕНЬ БОССА",str(enemy.get("level",5))]]:
		var stat=_panel(power,Color("14202a"),Color("3c4c54"),6);stat.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var col=_v(stat,1);_text(col,item[0],13,MUTED);_text(col,item[1],22,GOLD)
	_line(v)
	_text(v,"Характеристики противника",20,GOLD)
	var stat_grid=GridContainer.new();stat_grid.columns=2;stat_grid.add_theme_constant_override("h_separation",15);stat_grid.add_theme_constant_override("v_separation",4);v.add_child(stat_grid)
	var stats=Combat.stats(enemy)
	for key in ["hp","atk","matk","def","speed","crit","crit_dmg","dodge","lifesteal"]:
		var row=_h(stat_grid,6);row.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		_text(row,_stat_name(key),15,MUTED).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		_text(row,_stat_value(key,stats.get(key,0)),16,IVORY)
	_line(v)
	_text(v,"Условия охоты",20,GOLD)
	_text(v,"Герой 3+ уровня · 20 энергии · одна попытка на цикл. Дракон доступен 25 минут каждые два игровых часа.",16,IVORY,true)
	_text(v,"За победу: 500 базового золота, 140 базового опыта и гарантированный трофей (с учётом обычных игровых бонусов).",16,TEAL,true)
	boss_challenge=_button(v,"Бросить вызов мировому боссу",func():_battle_action("player_boss",[]),0,49,GREEN)
	_refresh_boss()

func _refresh_boss() -> void:
	if not is_instance_valid(boss_timer) or not is_instance_valid(boss_challenge):return
	var status = game.boss_status()
	var p = _actor()
	var active = bool(status.get("active",false))
	var attempted = int(p.get("boss_cycle_attempted",-1))==int(status.get("cycle",0))
	var level_ok = int(p.get("level",1))>=3
	boss_timer.text = ("Босс активен · осталось %d мин." if active else "Следующее пробуждение через %d мин.") % int(status.get("remaining",0))
	boss_timer.add_theme_color_override("font_color",GREEN if active else MUTED)
	boss_challenge.disabled = not active or attempted or not level_ok or _energy(p)<20 or _catching_up()
	boss_challenge.text = "Охота уже завершена в этом цикле" if attempted else ("Требуется 3 уровень" if not level_ok else (("Вызов · 20 энергии" if _energy(p)>=20 else "Недостаточно энергии") if active else "Мировой босс спит"))

func _show_actor_stats(id:String)->void:
	stats_actor_id=id
	stats_ui.actor_page=0
	stats_ui.actor_expanded=""
	_go("stats")

func _has_scoreboard(record:Dictionary)->bool:
	var rows=record.get("scoreboard",record.get("rows",[]))
	if rows is Array and not rows.is_empty():return true
	var contributions=record.get("contributions",{})
	if contributions is Dictionary:
		for key in contributions:
			var row=contributions[key]
			if row is Dictionary and row.has("damage"):return true
	return false

func _show_scoreboard(record:Dictionary)->void:
	score_record=record.duplicate(true)
	score_return=current_tab if current_tab!="scoreboard" else score_return
	stats_ui.page=0
	stats_ui.side_filter=-1
	stats_ui.expanded=""
	_go("scoreboard")

func _profile(id: String) -> void:
	if current_tab not in ["profile","battle","manual"]:profile_return=current_tab
	if id==str(_actor().get("id","")):
		_go("hero")
		return
	if selected_profile!=id:profile_section="overview"
	selected_profile=id
	_go("profile")

func _find_actor(id: String) -> Dictionary:
	if str(_actor().get("id",""))==id: return _actor()
	for a in game.npcs:
		if str(a.get("id",""))==id: return a
	return {}

func _history(parent: Control, a: Dictionary, revenge: bool = false, limit: int = 10) -> void:
	var arr: Array = a.get("history",[])
	if revenge:arr=arr.filter(func(e):return e is Dictionary and (e.has("rating_delta") or e.has("delta") or e.has("opponent_id")))
	if arr.is_empty():
		_text(parent,"Ещё нет записей о сражениях.",16,MUTED)
		return
	for idx in range(arr.size()-1,maxi(-1,arr.size()-limit-1),-1):
		var event = arr[idx]
		if not event is Dictionary: continue
		var arena_event = event.has("rating_delta") or event.has("delta") or event.has("opponent_id")
		if revenge and not arena_event: continue
		var won = bool(event.get("won",event.get("winner",false)))
		var row = _h(parent,8)
		_text(row,_short_time(float(event.get("time",event.get("time_min",0)))),14,MUTED)
		_text(row,"ПОБЕДА" if won else "ПОРАЖЕНИЕ",15,GREEN if won else RED)
		var name = _text(row,str(event.get("opponent_nick",event.get("opponent","Противник"))),16,IVORY,true)
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var delta = int(event.get("rating_delta",event.get("delta",0)))
		if arena_event: _text(row,"%s%d Elo" % ["+" if delta>=0 else "",delta],15,GREEN if delta>=0 else RED)
		else: _text(row,"PvE",15,MUTED)
		var id = str(event.get("opponent_id",""))
		if revenge and not id.is_empty() and not _find_actor(id).is_empty():
			var rematch=_button(row,"Реванш",func():_battle_action("player_arena",[id]),90,30)
			rematch.disabled=_energy(_actor())<10 or _catching_up()
			rematch.tooltip_text="10 энергии за бой на арене"

func _screen_profile() -> void:
	var a=_find_actor(selected_profile)
	var head=_h(center,8)
	var origin=profile_return if profile_return!="profile" else "ranking"
	var origin_label=str({"ranking":"Рейтинг","guilds":"Гильдии","arena":"Арена","city":"Город","party":"Группа","chat":"Чат","auction":"Аукцион","stats":"Статистика","history":"История"}.get(origin,"Назад"))
	_button(head,"‹ "+origin_label,func():_go(origin),135,35)
	if a.is_empty():
		_text(head,"Игрок не найден.",23,RED);return
	_text(head,"Профиль · "+str(a.get("nick","?")),27,_nick_color(a),true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_button(head,"Статистика боёв",func():_show_actor_stats(str(a.get("id",""))),165,35,TEAL)
	var challenge=_button(head,"Арена · 10 эн.",func():_battle_action("player_arena",[selected_profile]),160,38,GREEN)
	challenge.disabled=_energy(_actor())<10 or _catching_up()
	var strip=_panel(center,Color("1c2a33"),Color("5c6155"),5)
	var metrics=_h(strip,7)
	for pair in [["КЛАСС",_class(a)],["УРОВЕНЬ",str(a.get("level",1))],["ГС",_fmt(_gear_score(a))],["МОЩЬ",_fmt(_stat_power(a))],["ELO",_fmt(a.get("rating",1000))],["VIP",str(a.get("vip",0))],["ЭНЕРГИЯ","%d/100"%_energy(a)],["СВЯЗЬ","В сети" if a.get("online",false) else "Офлайн"]]:
		var info=_v(metrics,1);info.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		_text(info,pair[0],13,MUTED)
		_text(info,pair[1],19,TEAL if pair[0]=="ГС" else (GREEN if pair[0]=="СВЯЗЬ" and a.get("online",false) else GOLD if pair[0] in ["МОЩЬ","ELO","VIP"] else IVORY))
	var nav=_h(center,5)
	for pair in [["overview","Обзор"],["gear","Экипировка и сравнение"],["career","Карьера и бюджет"],["identity","Личность и активность"],["history","История боёв"]]:
		var button=_button(nav,pair[1],func():profile_section=pair[0];_render_center(),0,38)
		_nav_skin(button);button.toggle_mode=true;button.set_pressed_no_signal(profile_section==pair[0]);button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	match profile_section:
		"gear":_profile_gear(a)
		"career":_profile_career(a)
		"identity":_profile_identity(a)
		"history":
			_heading(center,"История сражений")
			_history(center,a,false,14)
			_button(center,"Вся история игрока",func():history_actor_id=str(a.get("id",""));history_filter="all";history_page=0;_go("history"),0,35,TEAL)
		_:_profile_overview(a)

func _profile_overview(a:Dictionary)->void:
	var split=_h(center,10)
	var portrait_card=_panel(split,Color("19262f"),Color("6d5f48"),7);portrait_card.custom_minimum_size.x=455
	var art=_v(portrait_card,6);_hero_stage(art,a,438,415)
	_text(art,"Облик %d/6 · %s" % [_visual_tier(a),_visual_tier_name(_visual_tier(a))],17,GOLD,true)
	var names=_cosmetic_names(a)
	if not names.is_empty():_text(art,"Надето: "+names,15,TEAL,true)
	var right=_v(split,7);right.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var identity_card=_panel(right,Color("1c2933"),Color("475650"),7)
	var info=_v(identity_card,4)
	_text(info,"%s · %s" % [_class(a),a.get("archetype","Житель")],23,GOLD,true)
	_text(info,"Активность: "+str(a.get("activity","Отдых")),17,GREEN if a.get("online",false) else MUTED,true)
	if not str(a.get("active_title","")).is_empty():_text(info,"Титул: "+str(a.get("active_title","")),17,GOLD,true)
	if party_ui!=null and not str(a.get("party_id","")).is_empty():
		var module=load("res://scripts/parties.gd");var party=module.party_of(game,a)
		if not party.is_empty():_text(info,"Группа: %s · %d/%d" % [party.get("name","Отряд"),party.get("members",[]).size(),party.get("target_size",3)],16,TEAL,true)
	if guild_ui!=null and not str(a.get("guild_id","")).is_empty():
		var module=load("res://scripts/guilds.gd");var guild=module.guild_of(game,a)
		if not guild.is_empty():
			var guild_line=_h(info,6)
			_text(guild_line,"Гильдия · "+module.rank_name(str(a.get("guild_rank","member"))),16,TEAL).size_flags_horizontal=Control.SIZE_EXPAND_FILL
			_button(guild_line,str(guild.get("name","Гильдия")),func():_go("guilds");guild_ui._open_public(str(guild.get("id",""))),0,31,GOLD)
	_text(info,"Баланс: %s зол. · %s кр. · башня %d" % [_fmt(a.get("gold",0)),_fmt(a.get("crystals",0)),a.get("tower",0)],16,IVORY,true)
	_text(info,"Победы / поражения арены: %d / %d · Миф. экипировано %d/7" % [a.get("wins",0),a.get("losses",0),_mythic_equipped(a)],16,IVORY,true)
	_line(info)
	_text(info,"Экипировка",20,GOLD)
	var gear=GridContainer.new();gear.columns=2;gear.add_theme_constant_override("h_separation",7);gear.add_theme_constant_override("v_separation",4);info.add_child(gear)
	for slot in SLOT_KEYS:
		var item=a.get("equipment",{}).get(slot,{})
		var row=_h(gear,6);row.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		_item_icon(row,item if not item.is_empty() else {"slot":slot},31)
		var col=_v(row,0);col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		_text(col,SLOT_NAMES[slot],13,MUTED)
		var label=_text(col,str(item.get("name","Пусто")),15,_rarity_color(_rarity(item)));label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;label.tooltip_text=_item_details(item)
	_button(info,"Подробная экипировка и сравнение",func():profile_section="gear";_render_center(),0,34,TEAL)
	var recent=_panel(right,Color("192630"),Color("4b524f"),6);var chron=_v(recent,3)
	_text(chron,"Последняя активность",20,GOLD)
	var memory:Array=a.get("memory",[])
	if memory.is_empty():_text(chron,"В хронике этого игрока ещё нет событий.",16,MUTED)
	else:
		for idx in range(memory.size()-1,maxi(-1,memory.size()-4),-1):
			var e=memory[idx]
			if e is Dictionary:_text(chron,"%s · %s" % [_short_time(float(e.get("time",e.get("time_min",0)))),e.get("text","")],15,IVORY,true)

func _profile_gear(a:Dictionary)->void:
	var split=_h(center,10)
	var eq=_panel(split,Color("1c2933"),Color("5b6052"),7);eq.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var eqv=_v(eq,5);_text(eqv,"Экипировка · семь слотов",22,GOLD)
	for slot in SLOT_KEYS:
		var item=a.get("equipment",{}).get(slot,{})
		var row=_h(eqv,6);_item_icon(row,item if not item.is_empty() else {"slot":slot},43)
		var info=_v(row,2);info.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		_text(info,SLOT_NAMES[slot],13,MUTED)
		var label=_text(info,str(item.get("name","Пусто")),17,_rarity_color(_rarity(item)),true);label.tooltip_text=_item_details(item)
		if not item.is_empty():
			_text(row,"Ур. %d · +%d · ГС %s" % [item.get("level",1),item.get("upgrade",0),_fmt(Economy.gear_item_score(item))],15,TEAL)
	var compare=_panel(split,Color("192732"),Color("4b605f"),7);compare.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var cv=_v(compare,4)
	_text(cv,"Сравнение с вашим героем",22,GOLD)
	_text(cv,"Вы: %s · Соперник: %s" % [_power_line(_actor()),_power_line(a)],16,TEAL,true)
	_text(cv,"ГС — качество вещей. Мощь — сила с уровнем и бонусами.",15,MUTED,true)
	if Combat!=null:
		var own=Combat.stats(_actor());var their=Combat.stats(a)
		for key in ["hp","atk","matk","def","speed","crit","crit_dmg","dodge","lifesteal"]:
			var row=_h(cv,7)
			_text(row,_stat_name(key),16,MUTED).size_flags_horizontal=Control.SIZE_EXPAND_FILL
			var mine=_text(row,"Вы: "+_stat_value(key,own.get(key,0)),16,TEAL);mine.custom_minimum_size.x=130
			var other=_text(row,"Он: "+_stat_value(key,their.get(key,0)),16,RED if float(their.get(key,0))>float(own.get(key,0)) else IVORY);other.custom_minimum_size.x=130
	if Economy!=null and Economy.has_method("set_status"):
		for set_info in Economy.set_status(a):
			if int(set_info.get("count",0))>0:_text(cv,"%s · %d/%d частей" % [set_info.get("name","Комплект"),set_info.get("count",0),set_info.get("total",6)],16,TEAL,true)

func _profile_career(a:Dictionary)->void:
	var split=_h(center,9)
	var wallet=_panel(split,Color("1c2933"),Color("615b4b"),7);wallet.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var info=_v(wallet,5);_text(info,"Виртуальный бюджет",23,GOLD)
	_text(info,"Траты: %s ₽ · остаток: %s ₽" % [_fmt(a.get("donated",0)),_fmt(a.get("budget",0))],20,GOLD,true)
	_text(info,"Стратегия: %s · начальный бюджет %s ₽" % [a.get("spend_style","Без доната"),_fmt(a.get("initial_budget",a.get("budget",0)))],16,MUTED,true)
	if int(a.get("vip_goal",0))>int(a.get("vip",0)):_text(info,"Личная цель этого NPC: VIP %d" % a.get("vip_goal",0),16,TEAL)
	if a.has("weekly_income"):
		_text(info,"Регулярный виртуальный доход: %s ₽/нед. · получено %s ₽ · лимит кошелька %s ₽" % [_fmt(a.get("weekly_income",0)),_fmt(a.get("budget_income",0)),_fmt(a.get("wallet_cap",0))],16,TEAL,true)
		if float(a.get("next_income_min",0))>game.time_min and int(a.get("weekly_income",0))>0:_text(info,"Следующее начисление: "+_time_string(float(game.get("clock_origin_min"))+float(a.get("next_income_min",0))),15,MUTED,true)
	var career=_panel(split,Color("1b2932"),Color("4d5b5e"),7);career.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var cv=_v(career,5);_text(cv,"Карьерные достижения",23,GOLD)
	var metrics=a.get("metrics",{})
	_text(cv,"Бои арены: %d · победы %d · поражения %d" % [metrics.get("pvp_matches",a.get("wins",0)+a.get("losses",0)),a.get("wins",0),a.get("losses",0)],17,IVORY,true)
	_text(cv,"Мифические предметы: %d/7 · башня %d" % [_mythic_equipped(a),a.get("tower",0)],16,GOLD,true)
	_text(cv,"Открыто паков %d · редких выпадений %d · покупок валюты %d" % [metrics.get("pack_opened",0),metrics.get("rare_drops",0),metrics.get("recharges",0)],16,IVORY,true)
	var goals:Array=a.get("goals",[])
	for g in goals.slice(0,4):_text(cv,"Цель: "+str(g),15,MUTED,true)
	if a.has("goal") and goals.is_empty():_text(cv,"Цель: "+str(a.get("goal","")),15,MUTED,true)
	var Guild=load("res://scripts/guilds.gd")
	if Guild!=null:
		var guild=Guild.guild_of(game,a)
		if not guild.is_empty():
			var line=_h(cv,6)
			_text(line,"Братство · "+Guild.rank_name(str(a.get("guild_rank","member"))),16,TEAL).size_flags_horizontal=Control.SIZE_EXPAND_FILL
			_button(line,str(guild.get("name","Гильдия")),func():_go("guilds");guild_ui._open_public(str(guild.get("id",""))),0,31,GOLD)
	var season=a.get("season",{})
	if not season.is_empty():
		_heading(center,"Сезоны игрока")
		_text(center,"Сезон %d · Elo %d · %d побед / %d поражений" % [int(season.get("index",0))+1,season.get("rating",1000),season.get("wins",0),season.get("losses",0)],20,GOLD)
		_text(center,"Текущий фокус: %s. %s" % [season.get("focus",""),season.get("note","")],16,MUTED,true)
		for old in a.get("season_history",[]).slice(maxi(0,a.get("season_history",[]).size()-3)):
			_text(center,"Сезон %d · Elo %d · потрачено %s ₽ · +%d уровней" % [int(old.get("index",0))+1,old.get("rating",1000),_fmt(old.get("spent",0)),old.get("level_gain",0)],16,IVORY,true)
	var income=a.get("wallet_income_ledger",[])
	if not income.is_empty():
		_heading(center,"История виртуальных начислений")
		for entry in income.slice(maxi(0,income.size()-5)):
			_text(center,"%s · +%s ₽ · %s" % [_time_string(float(game.get("clock_origin_min"))+float(entry.get("time_min",entry.get("time",0)))),_fmt(entry.get("amount",0)),entry.get("reason","Еженедельный доход")],16,IVORY,true)

func _profile_identity(a:Dictionary)->void:
	var split=_h(center,9)
	var life=_panel(split,Color("1c2933"),Color("4c5c58"),7);life.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var lv=_v(life,5);_text(lv,"Активность и расписание",23,GOLD)
	_text(lv,"%s · %s" % ["В сети" if a.get("online",false) else "Не в сети",a.get("activity","Отдых")],17,GREEN if a.get("online",false) else MUTED,true)
	_text(lv,"Энергия %d/100 · усталость игровой сессии %d%% · %s" % [_energy(a),roundi(float(a.get("fatigue",0))*100),a.get("schedule",{}).get("chronotype","Свой график")],16,MUTED,true)
	if a.has("burnout"):
		_text(lv,"Длительная нагрузка %d%% · восстановление %d%% · перерывов %d" % [roundi(float(a.get("burnout",0))*100),roundi(float(a.get("resilience",0))*100),a.get("burnout_breaks",0)],16,RED if float(a.get("burnout",0))>.7 else MUTED,true)
		if not str(a.get("burnout_reason","")).is_empty():_text(lv,str(a.get("burnout_reason","")),15,MUTED,true)
	if a.get("schedule",{}).has("active_days"):_text(lv,"Играет %d из 7 дней · по своему расписанию" % int(a.get("schedule",{}).get("active_days",7)),16,TEAL,true)
	if float(a.get("break_until",0))>float(game.time_min):_text(lv,"Длительный перерыв до "+_time_string(float(game.get("clock_origin_min"))+float(a.get("break_until",0))),16,GOLD,true)
	elif not a.get("online",false) and float(a.get("next_action",0))>game.time_min:_text(lv,"Следующая проверка входа: "+_time_string(float(game.get("clock_origin_min"))+float(a.get("next_action",0))),15,MUTED,true)
	var character=_panel(split,Color("1c2933"),Color("4c5c58"),7);character.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var cv=_v(character,5);_text(cv,"Личность и игровой стиль",23,GOLD)
	var identity=a.get("identity",{})
	if not identity.is_empty():
		_text(cv,"Приоритет: %s · любимое подземелье: %s" % [identity.get("preferred_activity",""),identity.get("favorite_dungeon_name","—")],17,IVORY,true)
		_text(cv,"Сборка: %s · манера общения: %s · любимый слот: %s" % [identity.get("build_focus",""),identity.get("chat_style",""),SLOT_NAMES.get(str(identity.get("favorite_slot","")),identity.get("favorite_slot","—"))],16,MUTED,true)
		_text(cv,"Постоянство %d%% · амбициозность %d%%" % [roundi(float(identity.get("stability",0.5))*100),roundi(float(identity.get("ambition",0.5))*100)],16,TEAL,true)
	var relation=a.get("relations",{}).get(str(_actor().get("id","")),{})
	if not relation.is_empty():
		_line(cv)
		_text(cv,"Отношения с вами: %s · доверие %s · соперничество %s · общих боёв %s" % [relation.get("kind","Знакомство"),str(snappedf(float(relation.get("trust",0)),.01)),str(snappedf(float(relation.get("rivalry",0)),.01)),relation.get("matches",0)],16,TEAL,true)
		_text(cv,"Разговоров %d · общие победы %d · помощь вам %d / от вас %d" % [relation.get("conversations",0),relation.get("shared_wins",0),relation.get("help_given",0),relation.get("help_received",0)],15,MUTED,true)
	var relations=load("res://scripts/world_relations.gd")
	if relations!=null and relations.has_method("journey"):
		var journey=relations.journey(_actor(),a)
		if int(journey.get("shared_receipts",0))>0:
			_line(cv)
			_text(cv,"Общий путь",21,GOLD)
			var levels=journey.get("first_levels",[])
			if levels is Array and levels.size()==2:_text(cv,"Первый совместный бой: вы ур. %d · %s ур. %d"%[levels[0],a.get("nick","Соратник"),levels[1]],16,IVORY,true)
			_text(cv,"Совместных завершённых боёв: %d"%journey.get("shared_receipts",0),16,TEAL,true)
			var milestones=journey.get("milestones",[])
			if milestones is Array and not milestones.is_empty():
				var tags=_h(cv,5)
				_text(tags,"Общие вехи",15,MUTED)
				for level in milestones:
					var tag=_panel(tags,Color("26343a"),Color("776448"),4)
					_text(tag,"Ур. %d"%level,15,GOLD)
	if relations!=null and relations.has_method("loot_grievance"):
		var grievance=float(relations.guild_grievance(a,_actor()) if relations.has_method("guild_grievance") else relations.loot_grievance(a,_actor()))
		var yours=float(relations.guild_grievance(_actor(),a) if relations.has_method("guild_grievance") else relations.loot_grievance(_actor(),a))
		if maxf(grievance,yours)>0.0:
			_line(cv)
			_text(cv,"Нерешённый спор в братстве",20,GOLD)
			if grievance>0:_text(cv,"Недовольство собеседника: %d%%"%roundi(grievance*100),16,RED,true)
			if yours>0:_text(cv,"Ваше недовольство: %d%%"%roundi(yours*100),16,RED,true)
			if game.has_method("chat_replies"):
				var chat_channel="Гильдия" if not str(_actor().get("guild_id","")).is_empty() and str(_actor().get("guild_id",""))==str(a.get("guild_id","")) else "Мир"
				var replies=game.chat_replies(chat_channel,str(a.get("id","")),{})
				for option in replies:
					if str(option.get("id","")) !="loot_reconcile":continue
					var reply=_button(cv,str(option.get("label","Обсудить спор")),func():_action("chat_reply",[str(option.get("id","")),str(option.get("target_id","")),str(option.get("channel",chat_channel)),option.get("context",{})]),0,35,TEAL)
					reply.disabled=not bool(option.get("enabled",false)) or _catching_up()
	_heading(center,"Последние события")
	var memory:Array=a.get("memory",[])
	if memory.is_empty():_text(center,"В хронике этого игрока ещё нет событий.",16,MUTED)
	else:
		for idx in range(memory.size()-1,maxi(-1,memory.size()-10),-1):
			var e=memory[idx]
			if e is Dictionary:_text(center,"%s · %s" % [_short_time(float(e.get("time",e.get("time_min",0)))),e.get("text","")],16,IVORY,true)

func _screen_history()->void:
	var a=_find_actor(history_actor_id)
	if a.is_empty():_text(center,"Игрок не найден.",18,RED);return
	_heading(center,"История сражений · "+str(a.get("nick","?")),"Все сохранённые результаты принадлежат именно этому герою.")
	var tabs=_h(center,6)
	for pair in [["all","Все"],["arena","Арена"],["pve","PvE"],["guild","Гильдии"]]:
		var b=_button(tabs,pair[1],func():history_filter=pair[0];history_page=0;_render_center(),0,40)
		b.size_flags_horizontal=Control.SIZE_EXPAND_FILL;b.toggle_mode=true;b.set_pressed_no_signal(history_filter==pair[0])
	_button(tabs,"Профиль",func():_profile(history_actor_id),120,40)
	var logs:Array=[]
	var source=a.get("history",[])
	for idx in range(source.size()-1,-1,-1):
		var event=source[idx]
		if not event is Dictionary:continue
		var kind=str(event.get("kind","arena" if event.has("rating_delta") or event.has("opponent_id") else "pve"))
		if history_filter=="arena" and kind!="arena" and not kind.begins_with("team_arena_"):continue
		if history_filter=="pve" and (kind=="arena" or kind.begins_with("team_arena_") or kind.begins_with("guild")):continue
		if history_filter=="guild" and not kind.begins_with("guild"):continue
		logs.append(event)
	var pages=maxi(1,ceili(float(logs.size())/HISTORY_PAGE_SIZE));history_page=clampi(history_page,0,pages-1)
	var pager=_h(center,6)
	var prev=_button(pager,"‹ Назад",func():history_page-=1;_render_center(),98,35);prev.disabled=history_page==0
	var page_label=_text(pager,"Страница %d / %d · %d боёв" % [history_page+1,pages,logs.size()],16,MUTED);page_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL;page_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var next=_button(pager,"Далее ›",func():history_page+=1;_render_center(),98,35);next.disabled=history_page>=pages-1
	if logs.is_empty():_text(center,"Нет записей этой категории.",18,MUTED)
	for event in logs.slice(history_page*HISTORY_PAGE_SIZE,mini(logs.size(),(history_page+1)*HISTORY_PAGE_SIZE)):
		var kind=str(event.get("kind","arena" if event.has("rating_delta") or event.has("opponent_id") else "pve"))
		var won=bool(event.get("won",false))
		var card=_panel(center,Color("172e3b"),Color("5d987f") if won else Color("7a5056"),5)
		var row=_h(card,9)
		_text(row,_short_time(float(event.get("time",event.get("time_min",0)))),15,MUTED)
		_text(row,{"arena":"Арена","dungeon":"Подземелье","tower":"Башня","boss":"Босс","guild_raid":"Рейд","guild_war":"Война","guild_mass_war":"30×30","party_dungeon":"Группа"}.get(kind,"PvE"),16,GOLD)
		_text(row,"ПОБЕДА" if won else "ПОРАЖЕНИЕ",16,GREEN if won else RED)
		_text(row,str(event.get("opponent_nick",event.get("opponent","Противник"))),17,IVORY,true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		if kind=="arena":
			var delta=int(event.get("rating_delta",event.get("delta",0)))
			_text(row,"%s%d Elo" % ["+" if delta>=0 else "",delta],16,GREEN if delta>=0 else RED)
			var id=str(event.get("opponent_id",""))
			if not id.is_empty() and not _find_actor(id).is_empty():
				_button(row,"Профиль",func():_profile(id),96,33)
				if history_actor_id==str(_actor().get("id","")):
					var rev=_button(row,"Реванш",func():_battle_action("player_arena",[id]),101,33,TEAL);rev.disabled=_energy(_actor())<10

func _screen_rank() -> void:
	_heading(center,"Зал славы","Рейтинги всех %d жителей, вычисленные по их настоящим достижениям." % (game.npcs.size()+1))
	var tabs = _h(center,5)
	var rank_tabs=[["rating","Арена"],["season_rating","Сезон"],["power","Мощь"],["level","Уровень"],["donated","Донат"],["vip","VIP"],["wins","Победы"]]
	if _has_gear_score():rank_tabs.insert(3,["gear_score","ГС"])
	for pair in rank_tabs:
		var b = _button(tabs,pair[1],func():ranking_by=pair[0];ranking_page=0;_render_center(),0,44)
		_nav_skin(b)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.toggle_mode = true
		b.set_pressed_no_signal(ranking_by==pair[0])
	_button(tabs,"Обновить",_render_center,114,44)
	var board = game.leaderboard(ranking_by,game.npcs.size()+1)
	var player_id = str(_actor().get("id",""))
	var your_rank = 0
	var matching: Array = []
	for i in range(board.size()):
		var a = board[i]
		if str(a.get("id",""))==player_id: your_rank=i+1
		if ranking_query.is_empty() or str(a.get("nick","")).to_lower().contains(ranking_query.to_lower()): matching.append(i)
	var pages = maxi(1,ceili(float(matching.size())/RANK_PAGE_SIZE))
	ranking_page=clampi(ranking_page,0,pages-1)
	var search = _h(center,6)
	_text(search,"Ваше место: #%d из %d" % [your_rank,board.size()],21,GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var input = LineEdit.new()
	input.placeholder_text = "Поиск по нику"
	input.text = ranking_query
	input.custom_minimum_size = Vector2(220,36)
	input.text_submitted.connect(func(value):ranking_query=value.strip_edges();ranking_page=0;_render_center())
	search.add_child(input)
	_button(search,"Найти",func():ranking_query=input.text.strip_edges();ranking_page=0;_render_center(),83,36)
	_button(search,"Моё место",func():ranking_query="";ranking_page=maxi(0,your_rank-1)/RANK_PAGE_SIZE;_render_center(),118,36)
	if not ranking_query.is_empty(): _button(search,"Сброс",func():ranking_query="";ranking_page=0;_render_center(),87,36)
	_button(search,"Таблица" if ranking_portraits else "Портреты",func():ranking_portraits=not ranking_portraits;_render_center(),118,34,TEAL)
	if not ranking_portraits:
		_rank_table(board,matching,player_id)
		_rank_pager(center,pages,matching.size())
		return
	_rank_pager(center,pages,matching.size())
	var grid=GridContainer.new()
	grid.columns=8
	grid.add_theme_constant_override("h_separation",8)
	grid.add_theme_constant_override("v_separation",8)
	center.add_child(grid)
	if matching.is_empty():_text(center,"По этому нику никого не найдено.",19,MUTED)
	for index in matching.slice(ranking_page*RANK_PAGE_SIZE,mini(matching.size(),(ranking_page+1)*RANK_PAGE_SIZE)):
		var a=board[index]
		var id=str(a.get("id",""))
		var value="Elo %d" % a.get("rating",1000)
		if ranking_by=="donated":value="Донат %s ₽" % _fmt(a.get("donated",0))
		elif ranking_by=="vip":value="Траты %s ₽" % _fmt(a.get("donated",0))
		elif ranking_by=="wins":value="Побед %d · Elo %d" % [a.get("wins",0),a.get("rating",1000)]
		elif ranking_by=="gear_score":value="Elo %d" % a.get("rating",1000)
		elif ranking_by=="season_rating":value="Сезон Elo %d · побед %d" % [a.get("season",{}).get("rating",1000),a.get("season",{}).get("wins",0)]
		_roster_card(grid,a,"#%d · VIP %d" % [index+1,a.get("vip",0)],str(a.get("nick","?"))+(" (вы)" if id==player_id else ""),"Ур. %d · %s" % [a.get("level",1),_class(a)],value,func():_profile(id),id==player_id,245)

	_rank_pager(center,pages,matching.size())

func _rank_table(board:Array,matching:Array,player_id:String)->void:
	var surface=_panel(center,Color("18232c"),Color("414a4d"),0);var table=_v(surface,0)
	var header=PanelContainer.new();header.add_theme_stylebox_override("panel",_flat_box(Color("29343a"),Color("6e614e"),6,2,true));table.add_child(header)
	var h=_h(header,8)
	_rank_cell(h,"#",48,13,MUTED,true)
	_rank_cell(h,"ГЕРОЙ",255,13,MUTED,false,true)
	for pair in [["КЛАСС",120],["УР.",60],["ELO",108],["СЕЗОН",108],["ГС",108],["МОЩЬ",112],["ПОБЕДЫ",95],["VIP",64],["ДОНАТ ₽",126]]:_rank_cell(h,pair[0],pair[1],13,MUTED,true)
	_rank_cell(h,"ПРОФИЛЬ",92,13,MUTED,true)
	for index in matching.slice(ranking_page*RANK_PAGE_SIZE,mini(matching.size(),(ranking_page+1)*RANK_PAGE_SIZE)):
		var a=board[index];var id=str(a.get("id",""));var own=id==player_id
		var card=PanelContainer.new();card.custom_minimum_size.y=37
		var award=GOLD if index==0 else (Color("c2d2db") if index==1 else (Color("caa17b") if index==2 else Color("39454a")))
		var tone=Color("373a32") if own else (Color("1d2931") if index%2==0 else Color("18232c"))
		if index<3:tone=tone.lerp(award,.08)
		var style=_flat_box(tone,GOLD if own else award,6,2,true);style.border_width_bottom=1;style.border_width_left=3 if index<3 or own else 0
		card.add_theme_stylebox_override("panel",style)
		table.add_child(card);card.set_meta("rank_actor_id",id)
		var row=_h(card,8)
		if index<3:_rank_chip(row,str(index+1),48,award)
		else:_rank_cell(row,str(index+1),48,15,GOLD,true)
		var who=_h(row,6);who.custom_minimum_size.x=255;who.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		_portrait(who,a,30)
		_rank_cell(who,str(a.get("nick","?"))+(" · вы" if own else ""),205,16,_nick_color(a),false,true)
		_rank_cell(row,_class(a),120,15,_class_color(str(a.get("class_id","warrior"))),true)
		for pair in [["level",str(a.get("level",1)),60],["rating",str(a.get("rating",1000)),108],["season_rating",str(a.get("season",{}).get("rating",1000)),108],["gear_score",_fmt(_gear_score(a)),108],["power",_fmt(_stat_power(a)),112],["wins",_fmt(a.get("wins",0)),95],["vip",str(a.get("vip",0)),64],["donated",_fmt(a.get("donated",0)),126]]:
			if ranking_by==pair[0]:_rank_chip(row,pair[1],pair[2],GOLD)
			else:_rank_cell(row,pair[1],pair[2],16,IVORY,true)
		_button(row,"Профиль",func():_profile(id),92,29,TEAL)
	if matching.is_empty():_text(table,"По этому нику никого не найдено.",17,MUTED,true)

func _rank_chip(parent:Control,value:String,width:int,accent:Color)->void:
	var plate=PanelContainer.new();plate.custom_minimum_size=Vector2(width,25);plate.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	plate.add_theme_stylebox_override("panel",_flat_box(Color("18222b").lerp(accent,.08),accent.darkened(.55),3,0))
	parent.add_child(plate)
	var label=_text(plate,value,15,accent);label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER;label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS

func _rank_cell(parent:Control,value:String,width:int,sz:int,color:Color,centered:bool=false,expand:bool=false)->Label:
	var label=_text(parent,value,sz,color);label.custom_minimum_size.x=width
	label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;label.tooltip_text=value;label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	if centered:label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	if expand:label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	return label

func _rank_pager(parent:Control,pages:int,count:int)->void:
	var bar = _h(parent,6)
	var prev = _button(bar,"‹ Назад",func():ranking_page=maxi(0,ranking_page-1);_render_center(),115,33)
	prev.disabled=ranking_page==0
	var label = _text(bar,"Страница %d / %d · игроков: %d" % [ranking_page+1,pages,count],16,MUTED)
	label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var next = _button(bar,"Далее ›",func():ranking_page=mini(pages-1,ranking_page+1);_render_center(),115,33)
	next.disabled=ranking_page>=pages-1

func _screen_seasons()->void:
	_scene_banner("arena","Сезоны мира","У каждого сезона отдельный рейтинг, но герой, имущество, бюджеты и карьерный Elo сохраняются.",190)
	var state=game.get("season_state")
	if not state is Dictionary or state.is_empty():
		_text(center,"Сезон только начинается. Рейтинг будет сформирован реальными матчами.",18,MUTED,true)
		return
	var p=_actor()
	var own=p.get("season",{})
	var left=maxi(0,ceili(float(state.get("end",0))-float(game.time_min)))
	var card=_panel(center,Color("183342"),Color("438da0"),11)
	var v=_v(card,6)
	_text(v,"СЕЗОН %d" % (int(state.get("index",0))+1),30,GOLD)
	_text(v,"До конца: %d д. %d ч. %d мин. · длительность %d д." % [left/1440,(left%1440)/60,left%60,state.get("days",7)],18,TEAL,true)
	_text(v,"Ваш сезонный Elo %d · побед %d · поражений %d · карьерный Elo %d" % [own.get("rating",1000),own.get("wins",0),own.get("losses",0),p.get("rating",1000)],18,IVORY,true)
	_text(v,"Добыто мифических: %d · открыто паков %d · PvE боёв %d · траты %s виртуальных ₽" % [own.get("mythic_drops",0),own.get("pack_opened",0),own.get("pve_attempts",0),_fmt(maxi(0,int(p.get("donated",0))-int(own.get("spent_start",0))))],16,MUTED,true)
	_button(v,"Рейтинг текущего сезона",func():ranking_by="season_rating";ranking_page=0;ranking_query="";_go("ranking"),0,42,TEAL)
	_text(center,"Лидеры сезона",23,GOLD)
	var grid=GridContainer.new()
	grid.columns=4
	grid.add_theme_constant_override("h_separation",7)
	center.add_child(grid)
	var board=game.leaderboard("season_rating",4)
	for i in range(board.size()):
		var a=board[i]
		_roster_card(grid,a,"#%d" % (i+1),str(a.get("nick","?")),"Ур. %d · VIP %d" % [a.get("level",1),a.get("vip",0)],"Elo %d · %d побед" % [a.get("season",{}).get("rating",1000),a.get("season",{}).get("wins",0)],func():_profile(str(a.get("id",""))),false,210)
	_text(center,"Архив завершённых сезонов",23,GOLD)
	var history: Array=state.get("history",[])
	if history.is_empty():_text(center,"Первый сезон ещё не завершён. Архив появится после настоящих результатов.",17,MUTED,true)
	for i in range(history.size()-1,-1,-1):
		var season=history[i]
		var idx=int(season.get("index",i))
		var box=_panel(center,Color("142c39"),Color("36768a"),8)
		var content=_v(box,5)
		var row=_h(content,8)
		var info=_v(row,2)
		info.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		_text(info,"Сезон %d · %d матчей арены" % [idx+1,season.get("matches",0)],21,GOLD)
		_text(info,"Траты %s ₽ · PvE %d · мифических %d" % [_fmt(season.get("spent",0)),season.get("pve_attempts",0),season.get("mythic_drops",0)],16,MUTED,true)
		_button(row,"Скрыть" if expanded_season==idx else "Топ 20",func():expanded_season=-1 if expanded_season==idx else idx;_render_center(true),105,36)
		if expanded_season==idx:
			var leaders=season.get("leaders",[])
			for n in range(leaders.size()):
				var old=leaders[n]
				var r=_h(content,6)
				_text(r,"#%d" % (n+1),16,GOLD)
				var label=_text(r,str(old.get("nick","?")),17,IVORY)
				label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
				_text(r,"Elo %d · Побед %d · %s ₽" % [old.get("rating",1000),old.get("wins",0),_fmt(old.get("spent",0))],16,MUTED)
				if not _find_actor(str(old.get("id",""))).is_empty():_button(r,"Профиль",func():_profile(str(old.get("id",""))),95,31)

func _screen_collection()->void:
	_heading(center,"Коллекции и комплекты","Настоящие трофеи пополняют коллекции. Собранные одновременно части комплектов усиливают героя на 2, 4 и 6 предметах.")
	if Economy==null or not Economy.has_method("collection_catalog"):return
	var p=_actor()
	var title=str(p.get("active_title",""))
	if not title.is_empty():_text(center,"Ваш титул: "+title,22,GOLD,true)
	_text(center,"Коллекционные достижения",24,GOLD)
	var achievement_grid=GridContainer.new();achievement_grid.columns=2;achievement_grid.add_theme_constant_override("h_separation",7);achievement_grid.add_theme_constant_override("v_separation",6);center.add_child(achievement_grid)
	for achievement in Economy.collection_catalog(p):
		var card=_panel(achievement_grid,Color("1b2933"),Color("5a6157"),6);card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var v=_v(card,5)
		var row=_h(v,6)
		_text(row,str(achievement.get("name","Коллекция")),21,GOLD,true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var claimed=bool(achievement.get("claimed",false))
		var can=bool(achievement.get("can_claim",false))
		var claim=_button(row,"Получено" if claimed else "Получить награду",func():_action("claim_collection",[str(achievement.get("id",""))]),162,38,GREEN)
		claim.disabled=claimed or not can or not game.has_method("claim_collection")
		_text(v,str(achievement.get("description","")),16,MUTED,true)
		var progress=ProgressBar.new();progress.max_value=maxi(1,int(achievement.get("total",1)));progress.value=achievement.get("progress",0);progress.show_percentage=false;progress.custom_minimum_size.y=13;v.add_child(progress)
		var reward=achievement.get("rewards",{})
		var words:PackedStringArray=[]
		if int(reward.get("gold",0))>0:words.append(_fmt(reward.get("gold",0))+" зол.")
		if int(reward.get("crystals",0))>0:words.append(_fmt(reward.get("crystals",0))+" кр.")
		for key in reward.get("keys",{}):words.append("%s ключей: %d" % [{"normal":"Обычных","elite":"Элитных","legendary":"Легендарных","mythic":"Мифических"}.get(str(key),str(key)),reward.get("keys",{})[key]])
		if not str(reward.get("title","")).is_empty():words.append("Титул «"+str(reward.get("title",""))+"»")
		_text(v,"%d / %d · %s" % [achievement.get("progress",0),achievement.get("total",1),", ".join(words)],16,IVORY,true)
	_line(center)
	_text(center,"Легендарные боевые комплекты",24,GOLD)
	var set_grid=GridContainer.new();set_grid.columns=2;set_grid.add_theme_constant_override("h_separation",7);set_grid.add_theme_constant_override("v_separation",6);center.add_child(set_grid)
	for status in Economy.set_status(p):
		var card=_panel(set_grid,Color("1c2a33"),Color("527076"),6);card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var v=_v(card,4)
		_text(v,"%s · %d/%d экипировано" % [status.get("name","Комплект"),status.get("count",0),status.get("total",6)],20,TEAL,true)
		_text(v,str(status.get("description","")),15,IVORY,true)
		for tier in [2,4,6]:
			var stats=status.get("tiers",{}).get(tier,status.get("tiers",{}).get(str(tier),{}))
			var words:PackedStringArray=[]
			for key in stats:words.append(_stat_name(str(key))+" "+_stat_value(str(key),stats[key]))
			var active=tier in status.get("active_tiers",[])
			_text(v,"%d части · %s%s" % [tier,"Активно: " if active else "",", ".join(words)],15,GREEN if active else MUTED,true)

func _screen_wardrobe()->void:
	_heading(center,"Облик героя","Крылья, ауры, оружие и рамки заслужены настоящими достижениями или виртуальным VIP. Косметика не изменяет характеристики.")
	if not _has_cosmetics():return
	var p=_actor()
	var body=_h(center,10)
	var left_card=_panel(body,Color("132b3a"),Color("4caec3"),10)
	left_card.custom_minimum_size.x=465
	var showcase=_v(left_card,7)
	_hero_stage(showcase,p,440,510)
	_text(showcase,str(p.get("nick","Герой")),25,_nick_color(p),true)
	_text(showcase,"%s · VIP %d" % [_power_line(p),p.get("vip",0)],18,GOLD,true)
	_text(showcase,"Облик снаряжения %d/6 · %s" % [_visual_tier(p),_visual_tier_name(_visual_tier(p))],16,TEAL,true)
	var names=_cosmetic_names(p)
	_text(showcase,"Надето: "+(names if not names.is_empty() else "Без особых обликов"),16,TEAL,true)
	if game.has_method("select_title"):
		var titles:Array=[""]+p.get("titles",[])
		var choose_title=OptionButton.new()
		for title in titles:choose_title.add_item("Без титула" if str(title).is_empty() else str(title))
		choose_title.select(maxi(0,titles.find(str(p.get("active_title","")))))
		showcase.add_child(choose_title)
		_button(showcase,"Выбрать титул",func():_action("select_title",[str(titles[choose_title.selected])]),0,39,TEAL)
	_text(showcase,"Эти эффекты видят другие игроки в профиле и бою. Выбор облика не даёт боевого преимущества.",15,MUTED,true)
	var controls=_v(body,7)
	controls.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var tabs=_h(controls,4)
	for slot in COSMETIC_SLOTS:
		var b=_button(tabs,str(COSMETIC_SLOTS[slot]),func():wardrobe_slot=slot;_render_center(true),0,41,TEAL)
		b.add_theme_font_size_override("font_size",15)
		b.size_flags_horizontal=Control.SIZE_EXPAND_FILL;b.toggle_mode=true;b.set_pressed_no_signal(slot==wardrobe_slot)
	var grid=GridContainer.new();grid.columns=3;grid.add_theme_constant_override("h_separation",7);grid.add_theme_constant_override("v_separation",7);controls.add_child(grid)
	var catalog=Economy.cosmetics_catalog(p)
	for item in catalog:
		if str(item.get("slot",""))!=wardrobe_slot:continue
		var unlocked=bool(item.get("unlocked",false))
		var equipped=bool(item.get("equipped",false))
		var color=Color.from_string(str(item.get("color","#5ce4ed")),TEAL)
		var card=_panel(grid,Color("193241"),color if unlocked else Color("3b5660"),8)
		card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var v=_v(card,5)
		_text(v,str(item.get("name","Облик")),20,color if unlocked else MUTED,true)
		_text(v,str(item.get("description","")),15,IVORY,true)
		_text(v,str(item.get("requirement","")),14,GREEN if unlocked else MUTED,true)
		if int(item.get("prestige",0))>0:_text(v,"Престиж: %d" % item.get("prestige",0),15,GOLD)
		var select=_button(v,"Надето" if equipped else ("Надеть" if unlocked else "Не получено"),func():_action("equip_cosmetic",[str(item.get("slot","")),str(item.get("id",""))]),0,38,TEAL)
		select.disabled=not unlocked or equipped

# Economy and pack openings ------------------------------------------------
func _free_crystal_note(p:Dictionary)->String:
	if Economy!=null and Economy.has_method("activity_crystal_status"):
		var status=Economy.activity_crystal_status(p,_calendar())
		var text="Кристаллы за реальные победы сегодня: %s / %s · осталось %s. Ежедневный подарок и награды уровней отдельно." % [_fmt(status.get("earned",0)),_fmt(status.get("cap",0)),_fmt(status.get("remaining",0))]
		var rates=status.get("rates",{})
		var words:PackedStringArray=[]
		for key in ["dungeon","tower","boss","arena","raid","war","party_dungeon"]:
			if rates.has(key):words.append({"dungeon":"Подземелье","tower":"Башня","boss":"Босс","arena":"Арена","raid":"Рейд","war":"Война","party_dungeon":"Группа"}[key]+" +"+str(rates[key]))
		if not words.is_empty():text+="\n"+" · ".join(words)+" кр. за победу."
		return text
	return "Кристаллы можно получить из ежедневных наград и достижений."

func _screen_packs() -> void:
	_scene_banner("packs","Сокровищница","Каждый предмет генерируется по общим правилам мира. Вероятности открыты, гарант виден.",155)
	var p = _actor()
	if Economy == null: return
	for pack in Economy.pack_catalog():
		var id = str(pack.get("id","free"))
		var pity_r = int(pack.get("pity_rarity",2))
		var card = _panel(center,Color("231e2a"),_rarity_color(pity_r),8)
		var row = _h(card,11)
		_texture(row,Art.icon("pack",RARITY[pity_r],66) if Art != null else null,66,66)
		var col = _v(row,2)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_text(col,str(pack.get("name","Пак")),21,_rarity_color(pity_r))
		_text(col,str(pack.get("description","")),15,IVORY,true)
		var weights = Economy.effective_pack_weights(p,id)
		var odds = _h(col,6)
		for idx in range(weights.size()):
			if float(weights[idx])<=0: continue
			var chip = _text(odds,"%s%%" % str(snappedf(float(weights[idx]),0.001)),14,_rarity_color(idx))
			chip.tooltip_text = _rarity_name(idx)+" — вероятность следующего открытия"
		var counter = int(p.get("pity",{}).get(id,0))
		_text(col,"Гарант %d/%d · %s или выше" % [counter,pack.get("pity_threshold",1),_rarity_name(pity_r)],15,MUTED,true)
		var commands = _v(row,3)
		commands.custom_minimum_size.x = 267
		var count = int(Economy.available_pack_count(p,id,_calendar()))
		var currency = str(pack.get("currency","free"))
		var price = int(pack.get("price",0))
		_text(commands,"%s: %d" % ["Доступно сегодня" if id=="free" else "Ключей",count],16,GOLD)
		if id!="free":
			var buyrow = _h(commands,4)
			var unit = "зол." if currency=="gold" else "кр."
			var buy = _button(buyrow,"Ключ · %s %s" % [_fmt(price),unit],func():_action("buy_pack",[id,1]),0,34)
			buy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			buy.add_theme_font_size_override("font_size",15)
			buy.disabled = int(p.get(currency,0))<price
			var buy10 = _button(buyrow,"×10",func():_action("buy_pack",[id,10]),60,34)
			buy10.disabled = int(p.get(currency,0))<price*10
			buy10.tooltip_text = "Купить 10 ключей за %s %s" % [_fmt(price*10),unit]
			var maximum=mini(1000,int(p.get(currency,0))/maxi(1,price))
			var buyall=_button(buyrow,"Все",func():_action("buy_pack",[id,-1]),56,34)
			buyall.disabled=maximum<=0
			buyall.tooltip_text="Купить до %d ключей за %s %s (ограничено наличной валютой и лимитом ключей)" % [maximum,_fmt(maximum*price),unit]
		var openrow = _h(commands,3)
		for item in [[1,"×1"],[10,"×10"],[-1,"Все"]]:
			var btn = _button(openrow,item[1],func():_action("open_pack",[id,item[0]]),0,35,GREEN)
			btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			btn.disabled = count<(item[0] if item[0]>0 else 1)
			btn.tooltip_text = "Открыть сундук" if item[0]==1 else "Открыть %d доступных ключей" % (count if item[0]==-1 else item[0])
	_text(center,"Для F2P: используйте ежедневный сундук и покупайте обычные ключи за золото, добытое в боях.\n"+_free_crystal_note(p),16,MUTED,true)

func _screen_shop() -> void:
	_scene_banner("shop","Торговый квартал","Только виртуальные средства. Настоящие деньги никогда не списываются.",155)
	var p = _actor()
	var wallet = _panel(center,Color("211a2d"),Color("a46f9c"),9)
	var w = _h(wallet,16)
	var info = _v(w,2)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text(info,"%s" % MODE_NAMES.get(str(p.get("budget_mode","f2p")),"Герой"),22,GOLD)
	_text(info,"Виртуальный бюджет: %s ₽ · потрачено: %s ₽ · VIP %s" % [_fmt(p.get("budget",0)),_fmt(p.get("donated",0)),p.get("vip",0)],19,Color("e0a4f5"),true)
	_button(w,"Зал VIP",func():_go("vip"),125,43)
	if Economy == null: return
	_text(center,"Кристаллы за виртуальные рубли",22,GOLD)
	var offers = GridContainer.new()
	offers.columns = 3
	offers.add_theme_constant_override("h_separation",8)
	offers.add_theme_constant_override("v_separation",8)
	center.add_child(offers)
	for offer in Economy.crystal_offers():
		var row_card = _panel(offers,Color("221a30"),Color("966bb1"),8)
		row_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var row = _h(row_card,8)
		_texture(row,Art.icon("crystal","epic",55) if Art != null else null,55,55)
		var col = _v(row,2)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_text(col,str(offer.get("name","Кристаллы")),17,GOLD,true)
		_text(col,"%s кристаллов" % _fmt(offer.get("crystals",0)),19,Color("cba9f1"))
		if float(offer.get("bonus_percent",0))>0:_text(col,"+%.1f%% к базовому курсу" % float(offer.get("bonus_percent",0)),14,GREEN)
		var price = int(offer.get("price",0))
		var purchase = _button(row,"%s ₽" % _fmt(price),func():_action("buy_crystals",[str(offer.get("id",""))]),110,46)
		purchase.disabled = int(p.get("budget",0))>=0 and int(p.get("budget",0))<price
		purchase.tooltip_text = "Списание только виртуального бюджета; увеличивает реальный в игре счётчик доната и VIP"
		var ten=_button(row,"×10",func():_action("buy_crystals",[str(offer.get("id","")),10]),56,46)
		ten.disabled=int(p.get("budget",0))>=0 and int(p.get("budget",0))<price*10
		ten.tooltip_text="10 наборов: %s виртуальных ₽ · %s кристаллов" % [_fmt(price*10),_fmt(int(offer.get("crystals",0))*10)]
	if int(p.get("budget",0))==0:
		_text(center,"F2P: "+_free_crystal_note(p)+" Игра остаётся полностью доступной.",16,MUTED,true)
	if auction_ui!=null:_button(center,"Торговать с другими игроками · Аукцион",func():_go("auction"),0,44)
	_text(center,"Оружейная лавка за золото",22,GOLD)
	var gear = GridContainer.new()
	gear.columns = 4
	gear.add_theme_constant_override("h_separation",6)
	gear.add_theme_constant_override("v_separation",6)
	center.add_child(gear)
	for product in Economy.shop_catalog(p):
		var slot = str(product.get("slot","weapon"))
		var c = _panel(gear,Color("211e2a"),Color("746e46"),5)
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var row = _h(c,5)
		var label=str(SLOT_NAMES.get(slot,slot))
		var icon_item={"slot":slot,"rarity":1}
		if slot=="weapon" and str(p.get("class_id",""))=="berserker":
			label="Двуручный меч"
			icon_item.merge({"name":label,"affinity":"berserker","weapon_type":"two_handed_sword"})
		_item_icon(row,icon_item,43)
		var col = _v(row,2)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_text(col,label,16,IVORY,true)
		var b = _button(col,"%s зол." % _fmt(product.get("price",0)),func():_action("buy_gear",[slot]),0,34)
		b.disabled = p.get("gold",0)<product.get("price",0)
		b.tooltip_text = "70% необычный, 27% редкий, 3% эпический предмет"

func _screen_vip() -> void:
	_scene_banner("shop","Зал привилегий","VIP — следствие виртуальных трат, не чит-код победы.",155)
	var p = _actor()
	var vip = int(p.get("vip",0))
	if Economy == null: return
	var benefit = Economy.vip_benefits(vip)
	var current = _panel(center,Color("2a1c2a"),Color("c4975a"),11)
	var v=_v(current,5)
	var current_head=_h(v,12)
	_text(current_head,"VIP %d · %s виртуальных ₽" % [vip,_fmt(p.get("donated",0))],26,GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_text(current_head,"Бонус золота +%d%% · бонус опыта +%.1f%%" % [roundi(float(benefit.get("gold_bonus",0))*100),float(benefit.get("xp_bonus",0))*100],18,IVORY)
	if vip<10:
		var next = int(benefit.get("next_threshold",1))
		var prog = ProgressBar.new()
		prog.max_value = maxi(1,next)
		prog.value = p.get("donated",0)
		prog.custom_minimum_size.y = 10
		prog.show_percentage = false
		v.add_child(prog)
		_text(v,"До VIP %d: %s виртуальных ₽" % [vip+1,_fmt(maxi(0,next-int(p.get("donated",0))))],17,MUTED)
	var vip_actions=_h(v,7)
	var daily=_button(vip_actions,"Получить ежедневный подарок · %s зол. + %s кр." % [_fmt(benefit.get("daily_gold",0)),_fmt(benefit.get("daily_crystals",0))],func():_action("claim_daily"),0,39,GREEN)
	daily.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	daily.disabled=not Economy.daily_available(p,_calendar())
	if daily.disabled:daily.text="Ежедневный подарок уже получен"
	_button(vip_actions,"Пополнить кристаллы виртуально",func():_go("shop"),0,39).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if _has_cosmetics():_button(vip_actions,"Косметические награды",func():_go("wardrobe"),0,39,TEAL).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_text(center,"Привилегии уровня",22,GOLD)
	var header = _h(center,8)
	for col in [["VIP",85],["Порог ₽",155],["Золото",115],["Опыт",115],["Подарок: зол. / кр.",250],["Сундуки",95]]:
		var lbl = _text(header,col[0],14,MUTED)
		lbl.custom_minimum_size.x=col[1];lbl.size_flags_horizontal=Control.SIZE_EXPAND_FILL;lbl.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	for b in Economy.vip_catalog():
		var level = int(b.get("level",0))
		var card = _panel(center,Color("342c29") if level==vip else Color("201c27"),Color("c29d50") if level==vip else Color("61503b"),4)
		var row = _h(card,8)
		for col in [["VIP %d" % level,85],[_fmt(b.get("threshold",0)),155],["+%d%%" % roundi(float(b.get("gold_bonus",0))*100),115],["+%.1f%%" % (float(b.get("xp_bonus",0))*100),115],["%s / %s" % [_fmt(b.get("daily_gold",0)),_fmt(b.get("daily_crystals",0))],250],["%d" % b.get("free_chests",1),95]]:
			var l = _text(row,col[0],16,GOLD if level==vip else IVORY)
			l.custom_minimum_size.x=col[1];l.size_flags_horizontal=Control.SIZE_EXPAND_FILL;l.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER

func _on_pack(items: Array) -> void:
	if items.is_empty(): return
	_show_pack_reveal(items.duplicate(true))

func _close_modal() -> void:
	if is_instance_valid(modal):
		remove_child(modal)
		modal.queue_free()
		modal=null
	_refresh_live()
	if current_tab != "battle" and not _actor().is_empty(): _render_center()

func _show_pack_reveal(items: Array) -> void:
	if is_instance_valid(modal): _close_modal()
	var highest = 0
	for it in items: highest=maxi(highest,_rarity(it))
	var glow = _rarity_color(highest)
	modal = Control.new()
	modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal.z_index = 9
	add_child(modal)
	var fade = ColorRect.new()
	fade.color = Color(0.01,0.008,0.025,0.93)
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal.add_child(fade)
	var cent = CenterContainer.new()
	cent.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal.add_child(cent)
	var card = _panel(cent,Color("1e1928"),glow,16)
	card.custom_minimum_size = Vector2(980,620)
	var content = _v(card,10)
	var reveal = load("res://scripts/pack_reveal.gd").new()
	reveal.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	reveal.size_flags_vertical=Control.SIZE_EXPAND_FILL
	content.add_child(reveal)
	var commands = _h(content,8)
	var close = _button(commands,"В инвентарь",func():inventory_filter=-1;inventory_query="";inventory_page=0;selected_item="";_close_modal();_go("inventory"),0,43)
	close.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	close.disabled=true
	var keep = _button(commands,"Продолжить",_close_modal,0,43)
	keep.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	keep.disabled=true
	reveal.finished.connect(func():
		if is_instance_valid(close): close.disabled=false
		if is_instance_valid(keep): keep.disabled=false
	)
	reveal.play(items)

# Battle visualization uses the already resolved, common combat result. ---
func _on_manual(snapshot:Dictionary)->void:
	if snapshot.is_empty():return
	if current_tab!="manual" and current_tab!="battle":
		battle_return=current_tab
		manual_auto_play=false
		if is_instance_valid(manual_timer):manual_timer.stop()
	manual_snapshot=snapshot.duplicate(true)
	manual_catchup_before=_catching_up()
	current_tab="manual"
	_render_center()
	_refresh_live()

func _on_battle(result: Dictionary) -> void:
	if current_tab not in ["battle","manual"]: battle_return=current_tab
	manual_snapshot.clear()
	manual_auto_play=false
	if is_instance_valid(manual_timer):manual_timer.stop()
	battle_result = result.duplicate(true)
	current_tab="battle"
	if is_instance_valid(modal): _close_modal()
	_render_center()
	_refresh_live()

func _screen_battle() -> void:
	if battle_result.is_empty():
		_go(battle_return)
		return
	_text(center,str(battle_result.get("title","Сражение")),27,GOLD,true)
	var commands = _h(center,5)
	var speed_buttons: Dictionary = {}
	for speed in [1,2,4]:
		var b = _button(commands,"×%d" % speed,func():
			battle_speed=speed
			if is_instance_valid(active_battle) and active_battle.has_method("set_speed"): active_battle.set_speed(float(speed))
			for key in speed_buttons: speed_buttons[key].set_pressed_no_signal(key==speed)
		,65,37)
		b.toggle_mode=true
		b.set_pressed_no_signal(battle_speed==speed)
		speed_buttons[speed]=b
	var skip = _button(commands,"Пропустить",func():
		if is_instance_valid(active_battle) and active_battle.has_method("skip"): active_battle.skip()
		else: _render_battle_result()
	,140,37)
	var rep = _button(commands,"Повторить",func():_action("repeat_battle",[],false),123,37)
	rep.disabled=true
	var auto = CheckButton.new()
	auto.text = "Автофарм"
	auto.set_pressed_no_signal(game.farm_enabled)
	auto.toggled.connect(func(on):_action("set_auto_farm",[on],false))
	if str(battle_result.get("kind",""))=="dungeon":commands.add_child(auto)
	else:auto.queue_free()
	_spacer(commands).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var back = _button(commands,"‹ Вернуться",func():_go(battle_return),128,37)
	var sc = load("res://scripts/battle_view.gd") if ResourceLoader.exists("res://scripts/battle_view.gd") else null
	if battle_result.get("manual_completed",false) or battle_result.get("ui_replay_complete",false):
		_scene_banner("arena","Сражение завершено","Результат боя уже применён в мире.",250)
		rep.disabled=false
		skip.disabled=true
		_render_battle_result()
	elif sc!=null:
		active_battle=sc.new()
		active_battle.custom_minimum_size.y=680
		active_battle.size_flags_vertical=Control.SIZE_EXPAND_FILL
		center.add_child(active_battle)
		active_battle.set_speed(float(battle_speed))
		var instance=active_battle
		active_battle.finished.connect(func():
			if not is_instance_valid(instance) or instance!=active_battle or current_tab!="battle": return
			rep.disabled=false
			skip.disabled=true
			_render_battle_result()
		)
		active_battle.play(battle_result)
	else:
		_scene_banner("arena","Сражение завершено","Результат рассчитан единым боевым движком.",280)
		rep.disabled=false
		skip.disabled=true
		_render_battle_result()

func _render_battle_result() -> void:
	if current_tab!="battle" or not is_instance_valid(center): return
	if center.get_node_or_null("ResultPanel")!=null: return
	battle_result["ui_replay_complete"]=true
	var win = int(battle_result.get("winner",1))==0
	var card = _panel(center,Color("293025") if win else Color("302129"),GREEN if win else RED,10)
	card.name="ResultPanel"
	var v = _v(card,4)
	_text(v,"ПОБЕДА!" if win else "ПОРАЖЕНИЕ",29,GREEN if win else RED)
	var reward = battle_result.get("reward",{})
	if reward is Dictionary and not reward.is_empty():
		var words:PackedStringArray=[_fmt(reward.get("gold",0))+" золота",_fmt(reward.get("xp",0))+" опыта"]
		if int(reward.get("crystals",0))>0:words.append(_fmt(reward.get("crystals",0))+" кристаллов")
		for key in reward.get("keys",{}):words.append("%s ключей: %d" % [{"normal":"Обычных","elite":"Элитных","legendary":"Легендарных","mythic":"Мифических"}.get(str(key),str(key)),reward.get("keys",{})[key]])
		_text(v,"Награда: "+" · ".join(words),19,GOLD)
		if reward.has("milestone"):_text(v,"Достигнута веха Башни!",18,TEAL)
		if not str(reward.get("title","")).is_empty():_text(v,"Получен титул «"+str(reward.get("title",""))+"»",17,GOLD)
		for it in reward.get("items",[]):
			if it is Dictionary:
				var row = _h(v,6)
				_item_icon(row,it,31)
				var l = _text(row,str(it.get("name","Предмет")),17,_rarity_color(_rarity(it)),true)
				l.tooltip_text=_item_details(it)
	if battle_result.has("summary"):_text(v,str(battle_result.get("summary","")),17,IVORY,true)
	if _has_scoreboard(battle_result):
		_button(v,"ИТОГОВАЯ ТАБЛИЦА · урон, щиты, лечение, контроль и MVP",func():_show_scoreboard(battle_result),0,45,TEAL)
	var individual=battle_result.get("individual_rewards",battle_result.get("fighter_rewards",{}))
	if individual is Dictionary and not individual.is_empty():
		_text(v,"Награды реальных участников",20,GOLD)
		var contributions=battle_result.get("contributions",{})
		for id in individual:
			var actor=_find_actor(str(id));var own_reward=individual[id]
			if actor.is_empty() or not own_reward is Dictionary:continue
			var group_row=_h(v,7)
			_portrait(group_row,actor,35)
			_text(group_row,str(actor.get("nick","?")),16,_nick_color(actor)).size_flags_horizontal=Control.SIZE_EXPAND_FILL
			_text(group_row,"%s зол. · %s XP · %s кр." % [_fmt(own_reward.get("gold",0)),_fmt(own_reward.get("xp",0)),_fmt(own_reward.get("crystals",0))],15,IVORY)
			var contribution=contributions.get(str(id),{})
			if contribution is Dictionary:_text(group_row,"Урон %s" % _fmt(contribution.get("damage",0)),14,MUTED)
			for item in own_reward.get("items",[]).slice(0,3):
				var icon=_item_icon(group_row,item,28);icon.tooltip_text=_item_details(item)
	var delta = battle_result.get("rating_delta",0)
	if int(delta)!=0: _text(v,"Рейтинг: %s%s" % ["+" if int(delta)>0 else "",str(delta)],18,GREEN if int(delta)>0 else RED)
	_button(v,"Просмотреть инвентарь",func():_go("inventory"),0,36)
