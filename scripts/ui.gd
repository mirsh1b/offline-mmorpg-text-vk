extends Control

# Main game shell. All visible game state is pulled from the persistent Game.
# Midnight steel, muted parchment, antique gold. Use saturated colour for
# actual item rarity/status and selection rather than outlining everything.
const GOLD = Color("ddb77c")
const TEAL = Color("77c9cd")
const BLUE = Color("6ca2c0")
const IVORY = Color("eee7d8")
const MUTED = Color("a8b5bc")
const GREEN = Color("98c69c")
const RED = Color("d77772")
const OBSIDIAN = Color("0c1118")
const SURFACE = Color("151f29")
const BRONZE = Color("766044")
const Heraldry=preload("res://scripts/ui_heraldry.gd")
const UIArtwork=preload("res://scripts/ui_artwork.gd")
const PremiumSkin=preload("res://scripts/ui_premium_skin.gd")
const FrontierSkin=preload("res://scripts/frontier_activity_skin.gd")
const PartyRules=preload("res://scripts/parties.gd")
const GuildRules=preload("res://scripts/guilds.gd")
const ActivityUI=preload("res://scripts/ui_activity.gd")
const BattleMetrics=preload("res://scripts/ui_battle_metrics_bridge.gd")
const MassPresentation=preload("res://scripts/mass_actor_presentation.gd")
const BattleReportUI=preload("res://scripts/ui_battle_report.gd")
const UI_PREFS_PATH = "user://rubezh_ui_layout.cfg"
const RARITY = ["common", "uncommon", "rare", "epic", "legendary", "mythic"]
const SLOT_KEYS = ["weapon", "helmet", "chest", "gloves", "boots", "ring", "amulet"]
const SLOT_NAMES = {"weapon":"Оружие", "helmet":"Шлем", "chest":"Доспех", "gloves":"Перчатки", "boots":"Сапоги", "ring":"Кольцо", "amulet":"Амулет"}
const CLASS_NAMES = {"warrior":"Воин", "assassin":"Убийца", "mage":"Маг", "berserker":"Берсерк", "archer":"Лучник"}
const CLASS_DESCRIPTIONS = {"warrior":"Стойкость • оглушение • отражение", "assassin":"Скорость • крит • кровотечение", "mage":"Магия • щиты • массовый урон", "berserker":"Двуручный меч • ярость • без щита", "archer":"Лук • прицел • дальний физ. урон"}
# Economy owns the actual wardrobe tier; these names are only for compatibility
# when the base-version scripts are used on their own before integration.
const VISUAL_TIER_NAMES=["Базовый","Усиленный","Элитный","Трофейный","Реликтовый","Легендарный","Астральный"]
const HERO_TIER_SUFFIXES=["_novice","_mid","","_prestige_1","_prestige_2","_prestige_3","_prestige_4"]
const MODE_NAMES = {"f2p":"F2P — без доната", "small":"Малый донатер", "medium":"Средний донатер", "whale":"Кит", "sandbox":"Песочница — безлимит"}
const TAB_DATA = [["city","Город"],["hero","Герой"],["inventory","Инвентарь"],["dungeon","Подземелья"],["tower","Башня"],["arena","Арена"],["boss","Мировой босс"],["packs","Сундуки"],["shop","Лавка"],["donation","Донат"],["vip","VIP"],["ranking","Рейтинг"],["guilds","Гильдии"],["auction","Аукцион"],["seasons","Сезоны"],["party","Группа"],["chat","Чат"]]
var Art
var guild_ui
var arena_ui
var calendar_ui
var profile_ui
var rankings_ui
var workshop_ui
var commerce_ui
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
var activity_ui:RefCounted
var last_activity_ui_key:String=""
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
var profile_return_state:Dictionary={}
# Present only during a detail view opened from its actor's profile.
var profile_detail_parent:Dictionary={}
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
# Presentation only: one primary anchor survives nested screens and replays.
var nav_context_primary := "city"
var nav_group_labels: Dictionary = {}
var nav_group_by_tab: Dictionary = {}
const NAV_DETAIL_NAMES = {"calendar":"КАЛЕНДАРЬ","chronicle":"ХРОНИКА","collection":"КОЛЛЕКЦИЯ","wardrobe":"ОБЛИК","profile":"ПРОФИЛЬ","history":"ИСТОРИЯ БОЁВ","stats":"СТАТИСТИКА","scoreboard":"ИТОГИ БОЯ","battle_reports":"ОТЧЁТЫ БОЁВ"}
var last_side_key = ""
var last_feed_key = ""
var last_top_key = ""
var last_chat_key = ""
var active_battle: Control
var active_battle_meter:Control
var battle_meter_visible:=true
var battle_nameplates_detailed:=false
var report_return:="hero"
var report_return_detail:Dictionary={}
var report_receipt:=""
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
var city_party_button: Button
var city_guild_button: Button
var city_donor_key = ""
var boss_timer: Label
var boss_challenge: Button
var boss_view_key:String=""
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
	profile_ui=load("res://scripts/ui_profile.gd").new(self)
	rankings_ui=load("res://scripts/ui_rankings.gd").new(self)
	workshop_ui=load("res://scripts/ui_workshop.gd").new(self)
	commerce_ui=load("res://scripts/ui_commerce.gd").new(self)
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
	theme.set_type_variation("PremiumHeading","Label")
	theme.set_font("font","PremiumHeading",title_font)
	theme.set_font_size("font_size","PremiumHeading",26)
	theme.set_color("font_color","PremiumHeading",GOLD)
	child_entered_tree.connect(_style_native_confirmation)
	_build_backdrop()
	if game == null:
		var label = _label("Не удалось загрузить игровой мир", 30, RED)
		add_child(label)
		return
	game.connect("session_created", _session_created)
	game.connect("battle_started", _on_battle)
	game.connect("pack_opened", _on_pack)
	game.connect("notice", _show_notice)
	activity_ui=ActivityUI.new(self)
	if game.has_signal("activity_completed"):game.connect("activity_completed",_on_activity_completed)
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

func _world_speeds()->Array:
	return [0,1,5,20]

func _world_actor_count()->int:
	return game.npcs.size()+1

func _session_created() -> void:
	current_tab = "city"
	nav_context_primary = "city"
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
	if game.has_method("initial_save_pending") and game.initial_save_pending():
		_build_creation_save_pending()
	elif _actor().is_empty():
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
	var back=ColorRect.new()
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.color=OBSIDIAN
	back.mouse_filter=Control.MOUSE_FILTER_IGNORE
	# Quiet, code-native slate grain and vignette. No animated distraction.
	var shader=Shader.new()
	shader.code="""shader_type canvas_item;
render_mode unshaded;
void fragment(){
 float fog=exp(-length((UV-vec2(.48,.16))*vec2(.9,1.35))*2.2);
 float grain=fract(sin(dot(floor(FRAGCOORD.xy),vec2(12.9898,78.233)))*43758.5453)-.5;
 vec3 tone=mix(vec3(.032,.045,.061),vec3(.074,.10,.118),fog);
 COLOR=vec4(tone+grain*.013,1.0);
}"""
	var material=ShaderMaterial.new();material.shader=shader;back.material=material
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
	# One readable hierarchy for all menus. Wrapped descriptive text uses
	# the regular face; only headings and controls use display weight.
	t.default_font_size=16
	var panel=PremiumSkin.plate(SURFACE,Color("3a4549"),10,7,"panel")
	var normal=PremiumSkin.plate(Color("1a2832"),Color("3a4549"),9,4)
	var hover=PremiumSkin.plate(Color("293944"),GOLD,9,4)
	var selected=PremiumSkin.plate(Color("322a20"),GOLD,9,4,"selected")
	var disabled=PremiumSkin.plate(Color("151d26"),Color("2d3740"),9,4,"disabled")
	var edit=_flat_box(Color("111a22"),Color("3e4c56"),10,5)
	var focus=_flat_box(Color(0,0,0,0),GOLD,0,0)
	for node_type in ["Panel","PanelContainer","PopupPanel","AcceptDialog","Window","PopupMenu","TabContainer"]:
		t.set_stylebox("panel",node_type,panel)
	# Window uses embedded_border, not panel, for its engine-drawn title and
	# frame. Retain the native expanded margins and close/resize geometry.
	for key in ["embedded_border","embedded_unfocused_border"]:
		var outer:StyleBoxFlat=ThemeDB.get_default_theme().get_stylebox(key,"Window").duplicate(true)
		outer.bg_color=Color("24333d") if key=="embedded_border" else Color("202b34")
		outer.border_color=Color("bda06b") if key=="embedded_border" else Color("69747a")
		outer.set_border_width_all(2)
		outer.set_corner_radius_all(5)
		outer.shadow_size=10;outer.shadow_color=Color(0,0,0,.62);outer.shadow_offset=Vector2(0,3)
		t.set_stylebox(key,"Window",outer)
	t.set_color("title_color","Window",GOLD)
	t.set_font_size("title_font_size","Window",20)
	if ResourceLoader.exists("res://assets/fonts/NotoSerif-Bold.ttf"):
		t.set_font("title_font","Window",load("res://assets/fonts/NotoSerif-Bold.ttf"))
	var dialog_panel:=_style(Color("18252e"),Color("56656d"),1,0)
	for side in [SIDE_LEFT,SIDE_RIGHT,SIDE_TOP,SIDE_BOTTOM]:dialog_panel.set_content_margin(side,14 if side in [SIDE_LEFT,SIDE_RIGHT] else 11)
	t.set_stylebox("panel","AcceptDialog",dialog_panel)
	t.set_constant("buttons_separation","AcceptDialog",12)
	for node_type in ["Button","OptionButton","CheckButton","CheckBox","MenuButton"]:
		t.set_stylebox("normal",node_type,normal)
		t.set_stylebox("hover",node_type,hover)
		t.set_stylebox("pressed",node_type,selected)
		t.set_stylebox("disabled",node_type,disabled)
		t.set_stylebox("focus",node_type,focus)
		t.set_color("font_color",node_type,IVORY)
		t.set_color("font_hover_color",node_type,GOLD)
		t.set_color("font_pressed_color",node_type,GOLD)
		t.set_color("font_hover_pressed_color",node_type,GOLD)
		t.set_color("font_disabled_color",node_type,Color("a2adb3"))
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
	t.set_constant("line_separation","RichTextLabel",3)
	t.set_stylebox("normal","RichTextLabel",StyleBoxEmpty.new())
	t.set_stylebox("panel","TooltipPanel",PremiumSkin.plate(Color("202833"),Color("a1875e"),10,6,"panel"))
	t.set_color("font_color","TooltipLabel",IVORY)
	t.set_font_size("font_size","TooltipLabel",16)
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
	# A collapsed panel can still hold old private rows. Pending means
	# freeze presentation; redact the ORIGINAL channel/caches before any
	# hidden-to-visible toggle, not after a timer or Guild rerender.
	if ActivityUI.flag(_timing_status().get("pending_save",false)):
		if chat_ui!=null and chat_ui.has_method("redact_private_pending"):chat_ui.redact_private_pending()
		return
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
	# Quiet single borders. Rare item colors survive, while generic panels
	# use one coherent slate surface system instead of metallic textures.
	var key="%s_%s_%d_%s" % [bg.to_html(),edge.to_html(),pad,compact]
	if frame_cache.has(key):return frame_cache[key]
	var toned:=bg
	if maxf(bg.r,maxf(bg.g,bg.b))<.55 and bg.a>.99:
		toned=bg.lerp(SURFACE,.35)
	var border:=edge
	if edge.a>.99 and maxf(edge.r,maxf(edge.g,edge.b))<.75:
		border=edge.lerp(Color("364349"),.62)
	var st:=_style(toned,border,1,mini(pad,14))
	st.set_corner_radius_all(4 if not compact else 2)
	if not compact:
		st.content_margin_top=mini(pad,9)
		st.content_margin_bottom=mini(pad,9)
	frame_cache[key]=st
	return st

func _button_skin(b:Button, accent:Color=GOLD, primary:bool=false) -> void:
	var fill=Color("1a2832")
	var edge=Color("3a4549")
	if accent==GREEN:
		fill=Color("24342e");edge=Color("5a745f")
	elif accent==RED:
		fill=Color("38282c");edge=Color("765050")
	elif accent==TEAL:
		fill=Color("1a3038");edge=Color("42646b")
	if primary:
		fill=GOLD;edge=GOLD.lightened(.14)
	var hover=fill.lightened(.09)
	var normal=PremiumSkin.plate(fill,edge,10,3)
	var hovered=PremiumSkin.plate(hover,accent,10,3)
	var pressed=PremiumSkin.plate(fill.darkened(.11),GOLD,10,3,"selected")
	b.add_theme_stylebox_override("normal",normal)
	b.add_theme_stylebox_override("hover",hovered)
	b.add_theme_stylebox_override("pressed",pressed)
	b.add_theme_stylebox_override("hover_pressed",pressed)
	b.add_theme_stylebox_override("disabled",PremiumSkin.plate(Color("18222b"),Color("333e47"),8,3,"disabled"))
	b.add_theme_stylebox_override("focus",_flat_box(Color(0,0,0,0),GOLD,0,0))
	b.add_theme_color_override("font_color",OBSIDIAN if primary else accent)
	b.add_theme_color_override("font_pressed_color",OBSIDIAN if primary else GOLD)
	b.add_theme_color_override("font_hover_pressed_color",OBSIDIAN if primary else GOLD)
	b.add_theme_color_override("font_hover_color",OBSIDIAN if primary else IVORY)
	b.add_theme_color_override("font_disabled_color",Color("86929b"))
	b.add_theme_constant_override("outline_size",0)

# All existing native confirmations enter through the mounted Main. Only
# presentation changes: no button text, focus, callbacks, or dialog lifecycle.
func _style_native_confirmation(child:Node)->void:
	if not child is ConfirmationDialog:return
	var confirm:Button=child.get_ok_button()
	var cancel:Button=child.get_cancel_button()
	for button in [confirm,cancel]:
		if not is_instance_valid(button):continue
		button.custom_minimum_size=Vector2(maxf(button.custom_minimum_size.x,130),maxf(button.custom_minimum_size.y,36))
		button.add_theme_font_override("font",display_font)
		button.add_theme_font_size_override("font_size",16)
		_button_skin(button,GOLD if button==confirm else TEAL)
		# AcceptDialog recomputes its internal button geometry on popup; pad
		# the native style's measured minimum, not only custom_minimum_size.
		var font:Font=button.get_theme_font("font")
		var width:float=font.get_string_size(button.text,HORIZONTAL_ALIGNMENT_LEFT,-1,button.get_theme_font_size("font_size")).x
		var padding:float=maxf(18.0,ceilf((130.0-width)/2.0))
		for state in ["normal","hover","pressed","hover_pressed","disabled"]:
			var plate:StyleBox=button.get_theme_stylebox(state).duplicate(true)
			plate.content_margin_left=padding;plate.content_margin_right=padding
			plate.content_margin_top=8;plate.content_margin_bottom=8
			button.add_theme_stylebox_override(state,plate)
		button.add_theme_color_override("font_focus_color",GOLD if button==confirm else IVORY)

func _nav_skin(b:Button,primary:bool=false) -> void:
	# Destinations are calm until selected. Cyan is the actual shell context;
	# gold denotes active subnavigation and keyboard focus.
	var idle=_flat_box(Color(0,0,0,0),Color(0,0,0,0),6,3,true);idle.border_width_bottom=0
	var accent:Color=TEAL if primary else GOLD
	var hot=PremiumSkin.plate(Color("202e38"),Color("46585d"),6,3)
	var active=PremiumSkin.plate(Color("20363b") if primary else Color("30291f"),accent,6,3,"selected")
	b.add_theme_stylebox_override("normal",idle)
	b.add_theme_stylebox_override("hover",hot)
	b.add_theme_stylebox_override("pressed",active)
	b.add_theme_stylebox_override("hover_pressed",active)
	b.add_theme_stylebox_override("focus",_style(Color(0,0,0,0),GOLD,2,0))
	b.add_theme_color_override("font_color",MUTED)
	b.add_theme_color_override("font_hover_color",IVORY)
	b.add_theme_color_override("font_pressed_color",IVORY if primary else GOLD)
	b.add_theme_color_override("font_hover_pressed_color",IVORY if primary else GOLD)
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

func _panel(parent: Control, bg: Color = SURFACE, edge: Color = Color("45515a"), pad: int = 10) -> PanelContainer:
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
	var l=Label.new()
	l.text=s
	l.add_theme_font_size_override("font_size",maxi(13,sz))
	if sz>=26 and title_font!=null:
		l.theme_type_variation="PremiumHeading"
		l.add_theme_font_override("font",title_font)
	elif not wrap and sz>=18 and display_font!=null:l.add_theme_font_override("font",display_font)
	elif wrap and sz>=22 and display_font!=null:l.add_theme_font_override("font",display_font)
	l.add_theme_color_override("font_color",color)
	if wrap:
		l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		l.add_theme_constant_override("line_spacing",2)
	return l

func _text(parent: Control, s: String, sz: int = 18, color: Color = IVORY, wrap: bool = false) -> Label:
	var l = _label(s,sz,color,wrap)
	parent.add_child(l)
	return l

func _heading(parent: Control, title: String, desc: String = "") -> void:
	if parent is HBoxContainer:
		_text(parent,title,26,GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		if not desc.is_empty():_text(parent,desc,15,MUTED,true)
		return
	var title_row=_h(parent,9)
	var marker=ColorRect.new()
	marker.color=GOLD
	marker.custom_minimum_size=Vector2(3,24)
	marker.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	marker.mouse_filter=Control.MOUSE_FILTER_IGNORE
	title_row.add_child(marker)
	var heading=_text(title_row,title,28,GOLD)
	heading.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if not desc.is_empty():_text(parent,desc,15,MUTED,true)
	_line(parent)

func _metric_panel(parent:Control,caption:String,value:String,accent:Color=GOLD,hint:String="")->Label:
	var card=_panel(parent,Color("1d2a36"),Color("40515c"),7)
	card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var col=_v(card,1)
	var cap=_text(col,caption,14,Color("c2cbd0"),true)
	cap.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var number=_text(col,value,23,accent,true)
	number.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	if not hint.is_empty():
		var note=_text(col,hint,14,MUTED,true)
		note.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	return number

func _action_state(parent:Control,caption:String,accent:Color)->void:
	var tag=PanelContainer.new()
	tag.add_theme_stylebox_override("panel",_flat_box(Color("18232c").lerp(accent,.09),accent.darkened(.43),7,3))
	parent.add_child(tag)
	var label=_text(tag,caption,14,accent)
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	# A status pill cannot ellipsize without its own reserved text width.
	# Its parent's expanding sibling uses the remaining row space.
	label.set_meta("action_state_caption",true)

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

## Timed action metadata is independent of the existing button skin and tab.
## Initial requirements (level, funds, etc.) remain authoritative; a live busy
## lock cannot accidentally re-enable an otherwise unavailable action.
func _timed_button(method:String,parent:Control,title:String,action:Callable,width_px:int=0,height_px:int=42,color:Color=GOLD)->Button:
	var b:=_button(parent,title,action,width_px,height_px,color)
	b.set_meta("timed_action",method)
	return b

func _timing_enabled()->bool:return ActivityUI.enabled(game)
func _timing_status()->Dictionary:return ActivityUI.current(game)
func _timing_blocked(method:String,args:Array=[])->bool:return ActivityUI.blocked(game,method,args)
func _timing_control_refresh(node:Node)->void:
	if node is BaseButton and node.has_meta("contextual_dialogue") and game.has_method("contextual_dialogue_preview"):
		# Special sourced action: refresh actual context/cooldown rather than
		# pinning an initially disabled state forever. No auto-reservation.
		var request:Dictionary=node.get_meta("contextual_dialogue")
		var blocked:bool=_timing_blocked("chat_reply")
		var preview:Dictionary={} if blocked else game.contextual_dialogue_preview(request["target"],request["intent"],request["source"],request["scope"])
		node.disabled=blocked or not preview.get("ok",false)
		request["expected"]=preview.get("context",{}) if not node.disabled else {}
		var wait_ms:int=int(preview.get("cooldown_remaining_ms",0))
		node.tooltip_text=ActivityUI.reason(game) if blocked else (str(preview.get("label","Контекстная реплика")) if not node.disabled else str(preview.get("error","Реплика недоступна.")))
		if wait_ms>0:node.tooltip_text+=" Осталось %d игровых сек."%ceili(float(wait_ms)/1000.0)
	elif node is BaseButton and node.has_meta("timed_action"):
		if not node.has_meta("timing_base_disabled"):
			node.set_meta("timing_base_disabled",node.disabled)
		if not node.has_meta("timing_base_tooltip"):node.set_meta("timing_base_tooltip",node.tooltip_text)
		var blocked:=_timing_blocked(str(node.get_meta("timed_action")))
		node.disabled=bool(node.get_meta("timing_base_disabled")) or blocked
		node.tooltip_text=ActivityUI.reason(game) if blocked else str(node.get_meta("timing_base_tooltip"))
	for child in node.get_children():_timing_control_refresh(child)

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
	var special=PremiumSkin.environment(scene)
	if special!=null:t.texture=special
	elif Art != null:t.texture=Art.background(scene)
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

func _rating_hint(kind:String)->String:
	if kind=="gs":return "ГС — сумма оценок уникальных надетых вещей: уровень предмета, редкость, заточка и свойства. Вещи в сумке не учитываются."
	return "Мощь — приблизительная боевая оценка ожидаемого урона в секунду и эффективного здоровья, с поправками на вампиризм и боевые свойства. Учитывает класс, уровень, характеристики и бонусы комплектов. Не гарантия победы."

func _attach_rating_hint(control:Control,kind:String)->void:
	control.tooltip_text=_rating_hint(kind)
	control.mouse_filter=Control.MOUSE_FILTER_PASS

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

func _available_classes()->Array[String]:
	# Expose only classes supported by both actual Game creation and Combat.
	# In particular, adding visual metadata cannot create another playable class.
	var result:Array[String]=[]
	if game==null or Combat==null:return result
	var game_classes=game.get_script().get_script_constant_map().get("CLASSES",[])
	var class_data=Combat.get_script_constant_map().get("CLASS_DATA",{})
	for key in CLASS_NAMES:
		if key in game_classes and class_data is Dictionary and class_data.has(key):result.append(key)
	return result

func _class(a: Dictionary) -> String:
	return CLASS_NAMES.get(str(a.get("class_id","warrior")),"Герой")

func _portrait(parent: Control, actor: Dictionary, size_px: int) -> TextureRect:
	var t=_texture(parent,_portrait_texture(actor,size_px),size_px,size_px)
	t.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	return t

func _portrait_texture(actor:Dictionary,size_px:int)->Texture2D:
	if Art==null or _hero_art_missing(actor):return null
	return Art.portrait(actor,clampi(size_px*2,64,256),int(actor.get("avatar",0)))

# Use the actual portrait renderer inputs, not only the broad outfit tier.
# Only the already visible top five / donor three actors are inspected.
func _portrait_render_signature(actor:Dictionary)->Array:
	var worn:int=Art.WornSlotProof.proof(actor) if Art!=null else 0
	var cosmetics:String=Art._cosmetic_signature(_real_visuals(actor)) if Art!=null else ""
	return [_hero_art_key(actor),int(actor.get("avatar",0)),_visual_tier(actor),worn,cosmetics]

func _item_icon(parent: Control, it: Dictionary, size_px: int) -> TextureRect:
	var icon:Texture2D=preload("res://scripts/ui_commerce_item_art.gd").weapon_icon(it)
	if icon==null:icon=UIArtwork.equipment_icon(it,_rarity(it))
	var illustrated=icon!=null
	if icon==null and Art!=null:icon=Art.icon(it,RARITY[_rarity(it)],clampi(size_px*2,64,200))
	var t=_texture(parent,icon,size_px,size_px)
	t.set_meta("equipment_art_cell",UIArtwork.equipment_cell(it,_rarity(it)))
	t.set_meta("equipment_illustrated",illustrated)
	t.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	return t

func _manual_active()->bool:
	if _timing_enabled() and ActivityUI.manual_locked(_timing_status()):return true
	var pending=game.get("manual_pending")
	return pending is Dictionary and not pending.is_empty()

func _set_manual_auto(on:bool)->void:
	manual_auto_play=on
	if is_instance_valid(manual_timer):
		if on:manual_timer.start(1.0/float(maxi(1,manual_auto_speed)))
		else:manual_timer.stop()
	if current_tab=="manual":_render_center(true)

func _set_manual_speed(speed:int)->void:
	manual_auto_speed=1 if _timing_enabled() else clampi(speed,1,4)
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
	_text(text_col,"Личное предпочтение строя",20,GOLD)
	_text(text_col,"На командной арене согласованный строй важнее личного. Измените его в разделе «Расписание и защита» команды.",15,MUTED,true)
	var formation_help="Передний ряд принимает обычные удары; дальний защищён до падения переднего. Убийца может обходить строй способностью. Автопорядок: Воин → Берсерк → Убийца → Маг; ряд зависит от состава отряда."
	if "archer" in _available_classes():
		formation_help="Передний ряд прикрывает тыл. Обычные стрелы и град стрел достигают переднего и соседнего рядов; прицельный выстрел — любой живой цели. Убийца обходит строй активным навыком, маг атакует дальние цели. Автопорядок: Воин → Берсерк → Убийца → Маг → Лучник."
	_text(text_col,formation_help,15,MUTED,true)
	var choice=OptionButton.new()
	choice.custom_minimum_size=Vector2(210,44)
	var options=["auto","front","back"]
	for item in ["По классу · авто","Авангард","Тыл"]:choice.add_item(item)
	choice.select(maxi(0,options.find(str(_actor().get("combat_formation","auto")))))
	choice.disabled=_manual_active() or _catching_up() or _timing_blocked("set_combat_formation")
	choice.item_selected.connect(func(index):_action("set_combat_formation",[options[index]],true))
	row.add_child(choice)

func _battle_action(method:String,args:Array=[])->void:
	var params=args.duplicate()
	if manual_ui!=null and game.has_method("manual_state"):params.append(manual_mode)
	if method=="player_dungeon" and Combat!=null and Combat.has_method("mode_unlocked"):
		for info in game.get_method_list():
			if str(info.get("name",""))==method and info.get("args",[]).size()>=4:params.append(selected_difficulty);break
	_action(method,params,false)

func _action(method:String,args:Array=[],refresh:bool=true)->Variant:
	# All timed mutations pass this single guard. Pending is an accepted
	# reservation, not a result, and does not allow a second action.
	if _timing_blocked(method,args):
		var info:=ActivityUI.reason(game);_show_notice(info)
		return {"ok":false,"error":info}
	if _manual_active() and method not in ["manual_step","manual_auto","manual_forfeit","save_game","chat_send","set_speed"]:
		var info="Сначала завершите текущее пошаговое сражение.";_show_notice(info);return {"ok":false,"error":info}
	if _catching_up() and method not in ["save_game","activity_cancel_fast_forward"]:
		var info="Мир восстанавливает события за время вашего отсутствия. Дождитесь окончания.";_show_notice(info);return {"ok":false,"error":info}
	if not game.has_method(method):
		_show_notice("Действие недоступно");return {"ok":false,"error":"Действие недоступно"}
	var result=game.callv(method,args)
	if result is Dictionary and not result.get("ok",true):
		_show_notice(str(result.get("error","Действие невозможно")))
	elif result is Dictionary and result.get("pending",false):
		var job:=ActivityUI.active_state(_timing_status())
		if method=="activity_advance_until_wake":_show_notice("Мир продвигается до пробуждения. Можно остановить перемотку.")
		elif not job.is_empty():_show_notice("Действие начато: "+ActivityUI.kind_name(str(job.get("kind","")))+" · "+ActivityUI.time_text(int(job.get("remaining_ms",0)))+" игрового времени. Результат после завершения.")
		else:_show_notice("Действие принято. Результат после завершения и сохранения.")
	elif method=="chat_reply" and result is Dictionary and not str(result.get("reply","" )).is_empty():
		_show_notice(str(result.get("reply","")))
	_refresh_live()
	if method=="save_game" and result==true and not ActivityUI.flag(_timing_status().get("pending_save",false)):_show_notice("Мир сохранён.")
	if refresh and current_tab not in ["battle","manual"] and not _actor().is_empty() and not ActivityUI.flag(_timing_status().get("pending_save",false)):
		_render_center()
	return result

func _on_activity_completed(outcome:Dictionary)->void:
	# Never infer completion merely because a lock disappeared. Game emits
	# this envelope only after real settlement and durable save. No-save QA
	# explicitly marks receipts non-durable; do not congratulate the player.
	if not bool(outcome.get("durable",false)) or str(outcome.get("actor_id",""))!="player":return
	if party_ui!=null and party_ui.has_method("on_activity_completed"):party_ui.on_activity_completed(outcome)
	last_view_signature="";last_view_refresh=0;last_side_key=""
	_refresh_live()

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

# The screen is authoritative, never a toggle's optimistic local state.
func _sync_shell_navigation() -> void:
	if nav_buttons.is_empty():return
	if nav_buttons.has(current_tab):nav_context_primary=current_tab
	var direct_parent: String=str({"calendar":"city","chronicle":"city","collection":"hero","wardrobe":"hero"}.get(current_tab,""))
	if not direct_parent.is_empty():nav_context_primary=direct_parent
	if current_tab=="history" and profile_detail_parent.get("route_back","")=="arena":nav_context_primary="arena"
	if not nav_buttons.has(nav_context_primary):nav_context_primary="city"
	for key in nav_buttons:
		var button:Button=nav_buttons[key]
		if is_instance_valid(button):button.set_pressed_no_signal(key==nav_context_primary)
	var active_group:String=str(nav_group_by_tab.get(nav_context_primary,""))
	var detail:String=str(NAV_DETAIL_NAMES.get(current_tab,""))
	for group in nav_group_labels:
		var caption:Label=nav_group_labels[group]
		if not is_instance_valid(caption):continue
		var active:bool=group==active_group
		caption.text=str(group)+( "  /  "+detail if active and not detail.is_empty() else "")
		caption.add_theme_color_override("font_color",TEAL if active else Color("abbabf"))

func _go(tab: String, detail_parent:Dictionary={}) -> void:
	if ActivityUI.flag(_timing_status().get("pending_save",false)):
		_sync_shell_navigation()
		_show_notice("Действие ожидает подтверждения записи. Можно повторить сохранение.");return
	if _manual_active() and tab!="manual":
		_sync_shell_navigation()
		_show_notice("Завершите пошаговое сражение или доверьте его автобою.")
		return
	# Ordinary navigation must not accidentally revive a previous profile.
	# Remember the primary scope of this real route, including nested details
	# opened from other details. No change to a screen's existing return state.
	profile_detail_parent=detail_parent
	current_tab = tab
	_sync_shell_navigation()
	_render_center()

func _class_color(class_id:String)->Color:
	return {"warrior":Color("efb963"),"assassin":Color("cba2f7"),"mage":Color("5de1ef"),"berserker":Color("ef8c79"),"archer":Color("a7ca83")}.get(class_id,TEAL)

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

# Art may expose more specific presentation captions without altering the
# actor, its real equipment, or the progression rules.
func _outfit_caption(a:Dictionary)->String:
	return str(Art.outfit_caption(a)) if Art!=null and Art.has_method("outfit_caption") else ""

func _enchant_caption(a:Dictionary)->String:
	return str(Art.enchant_caption(a)) if Art!=null and Art.has_method("enchant_caption") else ""

func _wing_caption(a:Dictionary)->String:
	return str(Art.wing_caption(a)) if Art!=null and Art.has_method("wing_caption") else ""

func _weapon_skin_caption(a:Dictionary)->String:
	return str(Art.weapon_skin_caption(a)) if Art!=null and Art.has_method("weapon_skin_caption") else ""

func _hero_art_key(a:Dictionary)->String:
	var variant=str(a.get("art_variant",""))
	return str(a.get("class_id","")) if variant.is_empty() else variant

# Gallery uses the exact authored asset, not a forged live equipment/snapshot
# field, nor the fallback sprite of another class or tier.
func _tier_art(a:Dictionary,tier:int)->Texture2D:
	if Art==null or not CLASS_NAMES.has(_hero_art_key(a)):return null
	var expected="hero_"+_hero_art_key(a)+HERO_TIER_SUFFIXES[clampi(tier,0,6)]
	if Art.has_method("hero_asset_key"):
		var actual=str(Art.hero_asset_key(a,tier))
		if actual!=expected:return null
		return Art._asset(actual)
	return Art._asset(expected)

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

func _layout_normalized_hero_preview(hero:TextureRect)->void:
	var stage:Control=hero.get_parent()
	if not is_instance_valid(stage):return
	var nominal:Vector2=hero.get_meta("hero_preview_nominal",Vector2(380,430))
	var target_h:float=maxf(1,nominal.y-62.0)
	var canvas:Vector2=hero.texture.get_size() if hero.texture!=null else Vector2(520,520)
	# Art builds a 520px nominal world slot and may symmetrically pad both
	# axes for wide feathers or a bow. Keep the same nominal 520px scale.
	var display:Vector2=canvas*(target_h/520.0)
	stage.custom_minimum_size=Vector2(maxf(nominal.x,ceilf(display.x)+16),maxf(nominal.y,ceilf(display.y)+62))
	hero.set_anchors_preset(Control.PRESET_CENTER)
	hero.offset_left=-display.x*.5;hero.offset_right=display.x*.5
	hero.offset_top=-display.y*.5-23;hero.offset_bottom=display.y*.5-23
	hero.set_meta("hero_body_nominal_display_height",target_h)

func _hero_stage(parent:Control,a:Dictionary,w:int,h:int,creation:bool=false)->TextureRect:
	var stage=Control.new()
	stage.custom_minimum_size=Vector2(w,h)
	stage.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	stage.clip_contents=true
	parent.add_child(stage)
	_background(stage,"oath_hall")
	var glow=ColorRect.new()
	glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glow.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var shader=Shader.new()
	shader.code="""shader_type canvas_item;
render_mode unshaded;
uniform vec4 accent:source_color=vec4(.3,.8,1.,1.);
void fragment(){
 vec2 uv=UV;
 float vignette=smoothstep(.22,.74,length((uv-vec2(.5,.46))*vec2(1.0,1.05)));
 float halo=exp(-length((uv-vec2(.5,.38))*vec2(1.3,1.0))*4.2);
 float bottom=smoothstep(.79,1.0,uv.y);
 vec3 tint=mix(vec3(.055,.075,.095),accent.rgb,.20*halo);
 COLOR=vec4(tint,clamp(.19+vignette*.28+bottom*.40,.0,.82));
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
	var box=_style(Color(0,0,0,0),Color("766044"),1,0)
	box.shadow_size=0
	frame.add_theme_stylebox_override("panel",box)
	stage.add_child(frame)
	if not creation:
		var class_id=str(a.get("class_id","warrior"))
		var seal=TextureRect.new()
		seal.texture=UIArtwork.class_seal(class_id,_class_color(class_id))
		seal.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		seal.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		seal.position=Vector2(12,12);seal.size=Vector2(52,52)
		seal.mouse_filter=Control.MOUSE_FILTER_IGNORE
		seal.set_meta("hero_class_seal",class_id)
		stage.add_child(seal)
	var hero=TextureRect.new()
	hero.texture=_hero_texture(a)
	hero.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	hero.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hero.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	hero.mouse_filter=Control.MOUSE_FILTER_IGNORE
	hero.set_meta("hero_preview_nominal",Vector2(w,h))
	stage.add_child(hero)
	_layout_normalized_hero_preview(hero)
	var missing_label=_missing_art_label(stage,.14,.75)
	missing_label.visible=_hero_art_missing(a)
	if creation:preview_missing=missing_label
	var badge=PanelContainer.new()
	badge.add_theme_stylebox_override("panel",_flat_box(Color("101923"),Color("766044"),8,4,true))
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
			var gs=_text(telemetry,"ГС  "+_fmt(_gear_score(a)),20,TEAL);gs.size_flags_horizontal=Control.SIZE_EXPAND_FILL;gs.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;_attach_rating_hint(gs,"gs")
		var power_text=_text(telemetry,"МОЩЬ  "+_fmt(_stat_power(a)),22,GOLD)
		power_text.size_flags_horizontal=Control.SIZE_EXPAND_FILL;power_text.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;_attach_rating_hint(power_text,"power")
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
	return {"warrior":"ЗАЩИТНИК","assassin":"ДУЭЛЯНТ","mage":"ЗАКЛИНАТЕЛЬ","berserker":"ТЯЖЁЛЫЙ БЛИЖНИЙ БОЙ","archer":"ДАЛЬНИЙ ФИЗ. УРОН"}.get(id,"ГЕРОЙ")

func _class_card(parent:Control,key:String,action:Callable,selected:bool)->Button:
	var actor={"class_id":key,"avatar":0,"equipment":{}}
	var accent=_class_color(key)
	var b=_portrait_button(parent,actor,306,selected,false)
	b.custom_minimum_size.x=168
	var tex=TextureRect.new()
	tex.texture=_hero_texture(actor)
	tex.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	tex.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex.anchor_left=.055;tex.anchor_right=.945;tex.anchor_top=.032;tex.anchor_bottom=.685
	tex.mouse_filter=Control.MOUSE_FILTER_IGNORE
	b.add_child(tex)
	if _hero_art_missing(actor):_missing_art_label(b,.17,.60)
	_portrait_footer(b,accent,.62,false)
	var content=MarginContainer.new()
	content.anchor_left=.062;content.anchor_right=.938;content.anchor_top=.64;content.anchor_bottom=.982
	content.mouse_filter=Control.MOUSE_FILTER_IGNORE
	b.add_child(content)
	var v=_v(content,2);v.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var name=_text(v,CLASS_NAMES[key],23,IVORY);name.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;name.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var role=_text(v,_class_role(key),13,accent);role.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;role.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var desc=_text(v,CLASS_DESCRIPTIONS[key],14,IVORY,true);desc.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;desc.mouse_filter=Control.MOUSE_FILTER_IGNORE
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
	var playable=_available_classes()
	if not playable.is_empty() and selected_class not in playable:selected_class=playable.front()
	var stage=Control.new()
	stage.size_flags_vertical=Control.SIZE_EXPAND_FILL
	stage.clip_contents=true
	shell.add_child(stage)
	_background(stage,"city")
	var shade=ColorRect.new()
	shade.color=Color(0.028,0.043,0.06,0.48)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter=Control.MOUSE_FILTER_IGNORE
	stage.add_child(shade)
	# Expanding logical viewport at desktop sizes; vertical scroll remains
	# available if a smaller window or accessibility scale needs it.
	var scroll=ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_AUTO
	stage.add_child(scroll)
	var cent=CenterContainer.new()
	cent.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	cent.size_flags_vertical=Control.SIZE_EXPAND_FILL
	scroll.add_child(cent)
	var hub=HBoxContainer.new()
	hub.custom_minimum_size=Vector2(1448 if playable.size()>4 else 1300,0)
	hub.add_theme_constant_override("separation",14)
	cent.add_child(hub)
	var left_plate=_panel(hub,Color(0.045,0.063,0.082,0.96),Color("766044"),14)
	left_plate.custom_minimum_size.x=410
	var intro=_v(left_plate,9)
	var brand=_h(intro,12)
	var sigil=PremiumSkin.sigil()
	if sigil!=null:_texture(brand,sigil,68,68)
	var words=_v(brand,1);words.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_text(words,"РУБЕЖ",42,GOLD)
	_text(words,"ХРОНИКИ ЖИВОГО МИРА",15,IVORY)
	_line(intro)
	portrait_preview=_hero_stage(intro,{"class_id":selected_class,"avatar":selected_avatar},386,423,true)
	var avatars=_h(intro,7)
	_button(avatars,"‹",func():_change_avatar(-1),49,34)
	avatar_label=_text(avatars,"Облик %d" % (selected_avatar+1),17,IVORY)
	avatar_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	avatar_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	_button(avatars,"›",func():_change_avatar(1),49,34)
	_text(intro,"Один герой. Одна легенда.",24,GOLD,true)
	_text(intro,"Мир живёт по собственному времени. Боритесь за место среди тысячи соперников.",15,MUTED,true)
	var right_plate=_panel(hub,Color("17222d"),Color("766044"),14)
	right_plate.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var body=_v(right_plate,9)
	_text(body,"Создание героя",38,GOLD)
	_text(body,"Имя, класс и путь в живом мире.",17,MUTED,true)
	_line(body)
	var fields=_h(body,12)
	var names=_v(fields,5)
	names.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_text(names,"ИМЯ ГЕРОЯ",14,MUTED)
	name_input=LineEdit.new()
	name_input.placeholder_text="Введите никнейм"
	name_input.text="Странник"
	name_input.max_length=24
	name_input.custom_minimum_size.y=41
	names.add_child(name_input)
	var worlds=_v(fields,5)
	worlds.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_text(worlds,"НАЗВАНИЕ МИРА",14,MUTED)
	server_input=LineEdit.new()
	server_input.text="Теневой Рубеж"
	server_input.max_length=30
	server_input.custom_minimum_size.y=41
	worlds.add_child(server_input)
	_text(body,"Класс персонажа",26,GOLD)
	var classes=_h(body,7)
	class_buttons.clear()
	for key in playable:
		var card=_class_card(classes,key,func():_choose_class(key),key==selected_class)
		card.toggle_mode=true
		card.set_pressed_no_signal(key==selected_class)
		class_buttons[key]=card
	_text(body,"Режим виртуального бюджета",19,GOLD)
	mode_option=OptionButton.new()
	for k in MODE_NAMES:mode_option.add_item(MODE_NAMES[k])
	mode_option.select(maxi(0,MODE_NAMES.keys().find(selected_mode)))
	mode_option.add_theme_font_size_override("font_size",18)
	mode_option.custom_minimum_size.y=42
	mode_option.item_selected.connect(func(idx):selected_mode=MODE_NAMES.keys()[idx];_refresh_mode_budget())
	body.add_child(mode_option)
	mode_budget_label=_text(body,"",15,TEAL,true)
	_refresh_mode_budget()
	_text(body,"1000 постоянных соперников · настоящий лут · только виртуальные покупки",15,MUTED,true)
	banner=_text(body,"",16,RED,true)
	banner.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var create=_button(body,"ВОЙТИ В МИР",_create_character,0,55,GOLD)
	_button_skin(create,GOLD,true)
	create.add_theme_font_size_override("font_size",22)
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
	if is_instance_valid(portrait_preview):
		portrait_preview.texture=_hero_texture(actor)
		_layout_normalized_hero_preview(portrait_preview)
	if is_instance_valid(preview_missing):preview_missing.visible=_hero_art_missing(actor)
	if is_instance_valid(preview_material):preview_material.set_shader_parameter("accent",_class_color(selected_class))

func _choose_class(key: String) -> void:
	if key not in _available_classes():return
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
	var result:Dictionary=game.create_character(nick,selected_avatar,selected_class,world,selected_mode)
	if bool(result.get("pending",false)):
		_refresh_scene()
		return
	if not bool(result.get("ok",false)):
		banner.text=str(result.get("error","Не удалось создать мир."))
		return
	if not _actor().is_empty() and not is_instance_valid(center): _session_created()

func _build_creation_save_pending()->void:
	var stage:=Control.new()
	stage.size_flags_vertical=Control.SIZE_EXPAND_FILL
	shell.add_child(stage)
	_background(stage,"city")
	_gradient_scrim(stage,true)
	var cent:=CenterContainer.new()
	cent.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.add_child(cent)
	var plate=_panel(cent,Color(0.055,0.06,0.082,0.97),Color("9b8258"),30)
	plate.custom_minimum_size.x=700
	var body=_v(plate,16)
	_text(body,"МИР СОЗДАН · СОХРАНЕНИЕ НЕ ГОТОВО",30,GOLD,true)
	_text(body,"%s  ·  %s" % [game.server_name,str(_actor().get("nick","Герой"))],21,IVORY,true)
	_line(body)
	banner=_text(body,game.initial_save_message(),18,RED,true)
	_text(body,"Время и действия остановлены. Повторная запись сохранит этого же героя и мир, без новой генерации. До успешной записи не закрывайте игру: этот мир пока не записан на диск.",17,MUTED,true)
	var path_label=_text(body,"Файл: "+ProjectSettings.globalize_path(str(game.get("save_path"))),15,TEAL,true)
	path_label.tooltip_text=path_label.text
	var retry_button=_button(body,"ПОВТОРИТЬ СОХРАНЕНИЕ",_retry_creation_save,0,58,GOLD)
	_button_skin(retry_button,GOLD,true)

func _retry_creation_save()->void:
	var result:Dictionary=game.retry_initial_save()
	if not bool(result.get("ok",false)) and is_instance_valid(banner):
		banner.text=str(result.get("error",game.initial_save_message()))

# Persistent shell ----------------------------------------------------------
func _build_shell() -> void:
	header_labels.clear()
	nav_buttons.clear()
	nav_group_labels.clear()
	nav_group_by_tab.clear()
	last_side_key = ""
	last_feed_key = ""
	last_top_key = ""
	last_chat_key = ""
	var top=_panel(shell,OBSIDIAN,Color("4b493c"),5)
	top.add_theme_stylebox_override("panel",PremiumSkin.plate(Color("151f29"),Color("756447"),11,6,"panel"))
	PremiumSkin.decorate_header(top)
	shell_top=top
	var head=_h(top,9)
	var brand_row=_h(head,4)
	var seal=PremiumSkin.sigil()
	if seal!=null:
		var badge=_texture(brand_row,seal,39,39);badge.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		badge.set_meta("premium_frontier_sigil",true)
	var brand=_v(brand_row,0)
	brand.custom_minimum_size.x=125 if seal!=null else 145
	var logo=_text(brand,"РУБЕЖ",30,GOLD)
	logo.tooltip_text="Одиночная MMORPG · живой локальный мир"
	var server=_text(brand,game.server_name,14,MUTED)
	server.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	server.tooltip_text=game.server_name
	for data in [["hero","ГЕРОЙ"],["gold","ЗОЛОТО"],["crystals","КРИСТАЛЛЫ"],["vip","VIP"],["power","МОЩЬ"],["energy","ЭНЕРГИЯ"],["online","ОНЛАЙН"],["clock","ИГРОВОЕ ВРЕМЯ"]]:
		var header_row=_h(head,6)
		header_row.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		# Header groups are not equal-width: the player's identity and actual
		# figures matter more than unused space around a short VIP badge.
		header_row.size_flags_stretch_ratio=float({"hero":1.8,"gold":1.0,"crystals":.95,"vip":.55,"power":1.2,"energy":1.1,"online":.9,"clock":1.18}.get(str(data[0]),1.0))
		header_row.alignment=BoxContainer.ALIGNMENT_CENTER
		if data[0] in ["gold","crystals"]:
			_texture(header_row,Art.icon("gold" if data[0]=="gold" else "crystal","legendary" if data[0]=="gold" else "rare",48) if Art!=null else null,24,24)
		elif data[0]=="hero":
			header_portrait=_portrait(header_row,_actor(),34)
		elif data[0]=="clock":
			var calendar_button=_button(header_row,"",func():_go("calendar"),30,34,TEAL)
			calendar_button.icon=Heraldry.symbol("clock");calendar_button.expand_icon=true;calendar_button.tooltip_text="Открыть общий игровой календарь"
			calendar_button.size_flags_vertical=Control.SIZE_SHRINK_CENTER
			for state in ["normal","hover","pressed"]:
				var clock_skin=_flat_box(Color("1d3039") if state=="normal" else Color("2c4048"),Color("576d70") if state=="normal" else GOLD,2,2)
				calendar_button.add_theme_stylebox_override(state,clock_skin)
		else:
			_texture(header_row,Heraldry.symbol(str(data[0])),22,22)
		var col=_v(header_row,0)
		col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var caption=_text(col,data[1],13,MUTED)
		if data[0]=="hero":header_labels["hero_caption"]=caption
		if data[0]=="power" and _has_gear_score():header_labels["power_caption"]=caption
		header_labels[data[0]]=_text(col,"",18,IVORY if data[0] in ["hero","clock"] else (TEAL if data[0]=="online" else GOLD))
		header_labels[data[0]].text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		header_labels[data[0]].custom_minimum_size.x={"clock":132,"hero":164,"gold":88,"crystals":91,"energy":74,"power":128,"online":85}.get(str(data[0]),51)
		# Labels that might be ellipsized retain the exact full current value.
		header_labels[data[0]].mouse_filter=Control.MOUSE_FILTER_PASS
		if data[0]=="energy":
			var rest=_button(header_row,"Отдых",func():activity_ui.rest_menu(),57,30,GREEN)
			rest.add_theme_font_size_override("font_size",14)
			rest.size_flags_vertical=Control.SIZE_SHRINK_CENTER
			rest.tooltip_text="Короткий отдых 5–15 мин. или сон 6–8 игровых часов." if _timing_enabled() else "Отдых на 15 игровых минут: +до 30 энергии. Мир продолжает симуляцию, без боевых наград герою."
			header_labels["rest_button"]=rest
	var speed=_v(head,1)
	_text(speed,"СКОРОСТЬ МИРА",14,Color("c1cbd0"))
	var speed_h=_h(speed,3)
	var speeds:Array=_world_speeds()
	for value in speeds:
		var mult:int=int(value)
		var b=_button(speed_h,"Ⅱ" if mult==0 else "×%d"%mult,func():_action("set_speed",[mult],false),36 if speeds.size()>4 else 43,29)
		b.add_theme_font_size_override("font_size",15)
		b.tooltip_text="Пауза: мир остановлен, когда игра открыта" if mult==0 else ("×1: минута мира равна реальной минуте" if mult==1 else "Время мира быстрее реального в %d раз" % mult)
		b.toggle_mode=true
		header_labels["speed_%d" % mult]=b
	if manual_ui!=null:
		var toggle=CheckButton.new()
		toggle.text="Ручной"
		toggle.add_theme_font_size_override("font_size",14)
		toggle.button_pressed=manual_mode
		toggle.tooltip_text="Выбирать способность и цель каждого хода героя. NPC действуют автоматически."
		toggle.toggled.connect(func(on):manual_mode=on)
		speed_h.add_child(toggle)
		header_labels["manual_toggle"]=toggle
	var tab_panel=_panel(shell,OBSIDIAN,Color("373c40"),1)
	tab_panel.add_theme_stylebox_override("panel",PremiumSkin.plate(Color("101923"),Color("3a4549"),10,4,"panel"))
	shell_nav=tab_panel
	var tabs=_h(tab_panel,8)
	var groups=[["МИР",["city","hero","inventory"]],["СРАЖЕНИЯ",["dungeon","tower","arena","boss"]],["ТОРГОВЛЯ",["shop","auction","packs"]],["ПРИВИЛЕГИИ",["donation","vip"]],["СООБЩЕСТВО",["ranking","guilds","seasons","party","chat"]]]
	var names:Dictionary={}
	for pair in TAB_DATA:names[pair[0]]=pair[1]
	for group in groups:
		if tabs.get_child_count()>0:
			var divider:=ColorRect.new();divider.color=Color("564b3d");divider.custom_minimum_size=Vector2(1,29)
			divider.size_flags_vertical=Control.SIZE_SHRINK_CENTER;divider.mouse_filter=Control.MOUSE_FILTER_IGNORE;tabs.add_child(divider)
		var group_col=_v(tabs,1)
		group_col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var group_label:=_text(group_col,group[0],14,MUTED)
		group_label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		group_label.add_theme_font_override("font",display_font)
		nav_group_labels[group[0]]=group_label
		var group_tabs=_h(group_col,2)
		for key in group[1]:
			var pair=[key,names[key]]
			if pair[0]=="guilds" and guild_ui==null:continue
			if pair[0]=="auction" and auction_ui==null:continue
			if pair[0]=="party" and (party_ui==null or not game.has_method("party_create")):continue
			var button=_button(group_tabs,pair[1],func():_go(pair[0]),0,35)
			button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			_nav_skin(button,true) # Actual primary shell context only.
			button.tooltip_text=str({"shop":"Лавка снаряжения за игровое золото","donation":"Наборы кристаллов за виртуальные рубли · без реальных платежей","vip":"Привилегии и ежедневный подарок","auction":"Торги между игроками мира за игровое золото"}.get(key,pair[1]))
			button.toggle_mode=true
			# Visible double-purpose distinction: teal selection, gold keyboard
			# focus. Two pixels provide a readable ring at the smaller canvas.
			button.add_theme_stylebox_override("focus",_style(Color(0,0,0,0),GOLD,2,0))
			nav_buttons[pair[0]]=button
			nav_group_by_tab[pair[0]]=group[0]
	# Directional navigation follows the visual order, crossing group dividers.
	var ordered:Array=nav_buttons.values()
	for i in ordered.size():
		var button:Button=ordered[i]
		button.focus_neighbor_left=button.get_path_to(ordered[posmod(i-1,ordered.size())])
		button.focus_neighbor_right=button.get_path_to(ordered[(i+1)%ordered.size()])
	_sync_shell_navigation()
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
	if activity_ui!=null:activity_ui.build(shell)
	var body = _h(shell,7)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var left_panel=_panel(body,Color("17222b"),Color("3a4247"),8)
	left_panel.add_theme_stylebox_override("panel",PremiumSkin.plate(Color("151f29"),Color("3a4549"),9,8,"panel"))
	shell_left=left_panel
	left_panel.custom_minimum_size.x=284
	var left_scroll = ScrollContainer.new()
	left_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_panel.add_child(left_scroll)
	left = _v(left_scroll,5)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var center_panel=_panel(body,Color("131e26"),Color("3b4146"),8)
	center_panel.add_theme_stylebox_override("panel",PremiumSkin.plate(Color("0e161e"),Color("303c43"),8,6,"panel"))
	center_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_scroll = ScrollContainer.new()
	center_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	center_panel.add_child(center_scroll)
	center = _v(center_scroll,7)
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var right_panel=_panel(body,Color("17222b"),Color("3a4247"),8)
	right_panel.add_theme_stylebox_override("panel",PremiumSkin.plate(Color("151f29"),Color("3a4549"),9,8,"panel"))
	shell_right=right_panel
	right_panel.custom_minimum_size.x=320
	var right_scroll=ScrollContainer.new()
	right_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	right_panel.add_child(right_scroll)
	var right = _v(right_scroll,5)
	right.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	right.size_flags_vertical=Control.SIZE_EXPAND_FILL
	var feed_head=_h(right,5)
	var feed_title=_text(feed_head,"ХРОНИКА",20,GOLD);feed_title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	feed_title.add_theme_font_override("font",title_font)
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
	var leaders_title=_text(top_header,"ВЛАСТИТЕЛИ",19,GOLD);leaders_title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	leaders_title.add_theme_font_override("font",title_font)
	_button(top_header,"Топ",func():_open_ranking_metric("rating"),62,30)
	right_top = _v(right,3)
	_line(right)
	_text(right,"РЕДКИЕ НАХОДКИ",19,GOLD).add_theme_font_override("font",title_font)
	rare_list=_v(right,4)
	var chat_panel=_panel(shell,Color("151e27"),Color("484b45"),3)
	chat_panel.add_theme_stylebox_override("panel",PremiumSkin.plate(Color("151f29"),Color("5b5140"),8,4,"panel"))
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
	r.add_theme_font_size_override("normal_font_size",maxi(14,sz))
	r.add_theme_constant_override("line_separation",3)
	r.add_theme_color_override("default_color",IVORY)
	r.scroll_active = true
	parent.add_child(r)
	return r

func _escape(s: String) -> String:
	return s.replace("[","[lb]")

func _refresh_live() -> void:
	var p = _actor()
	if p.is_empty() or not is_instance_valid(left) or not is_instance_valid(right_feed): return
	if activity_ui!=null:activity_ui.refresh()
	var timing:=_timing_status()
	if _timing_enabled() and is_instance_valid(center):_timing_control_refresh(center)
	if ActivityUI.flag(timing.get("pending_save",false)):
		if current_tab=="manual" and manual_ui!=null and manual_ui.has_method("refresh_timing"):manual_ui.refresh_timing()
		if chat_ui!=null and chat_ui.has_method("redact_private_pending"):chat_ui.redact_private_pending()
		return # Keep the last confirmed presentation until Game confirms persistence.
	var xp_need=maxi(1,int(Economy.xp_needed(int(p.get("level",1)))) if Economy!=null else 100)
	var xp_pct=clampi(roundi(100.0*float(p.get("xp",0))/float(xp_need)),0,100)
	var vals = {"hero":str(p.get("nick","Герой")),"hero_caption":"УР. %d · XP %d%%" % [p.get("level",1),xp_pct], "gold":"%s" % _fmt(p.get("gold",0)),"crystals":_fmt(p.get("crystals",0)),"vip":"VIP %s" % p.get("vip",0),"power":_fmt(_stat_power(p)),"energy":"%d/100" % _energy(p),"online":"%d / %d" % [game.online_count(),_world_actor_count()],"clock":_time_string(_display_time())}
	for k in vals:
		if header_labels.has(k): header_labels[k].text = vals[k]
	for data in [["gold","Золото"],["crystals","Кристаллы"],["vip",""],["online","Героев в сети"],["clock","Игровое время"]]:
		var key:String=str(data[0])
		if header_labels.has(key):header_labels[key].tooltip_text=(str(data[1])+": " if not str(data[1]).is_empty() else "")+str(vals[key])
	if header_labels.has("power_caption"):
		header_labels.power_caption.text="ГС "+_fmt(_gear_score(p))
		header_labels.power.text="Мощь "+_fmt(_stat_power(p))
		_attach_rating_hint(header_labels.power,"power")
		_attach_rating_hint(header_labels.power_caption,"gs")
		header_labels.power.tooltip_text=header_labels.power.text+"\n"+header_labels.power.tooltip_text
		header_labels.power_caption.tooltip_text=header_labels.power_caption.text+"\n"+header_labels.power_caption.tooltip_text
	if header_labels.has("energy"):
		header_labels["energy"].add_theme_color_override("font_color",GREEN if _energy(p)>=50 else (GOLD if _energy(p)>=20 else RED))
		header_labels["energy"].tooltip_text="Энергия: "+str(vals["energy"])+"\nВосстановление 2 энергии за игровую минуту"
	if header_labels.has("rest_button"):header_labels["rest_button"].disabled=_catching_up() or (_timing_blocked("rest_player") if _timing_enabled() else _energy(p)>=100)
	if header_labels.has("hero"):header_labels["hero"].tooltip_text="%s · %s · ур. %d · XP %s / %s" % [p.get("nick","Герой"),_class(p),p.get("level",1),_fmt(p.get("xp",0)),_fmt(xp_need)]
	if header_labels.has("hero_caption"):header_labels["hero_caption"].tooltip_text=header_labels["hero"].tooltip_text
	for speed in _world_speeds():
		var key = "speed_%d" % speed
		if header_labels.has(key):
			header_labels[key].set_pressed_no_signal(int(game.time_scale)==speed)
			header_labels[key].disabled=_catching_up() or _timing_blocked("set_speed",[speed])
	if header_labels.has("manual_toggle"):header_labels.manual_toggle.disabled=_manual_active() or _catching_up()
	var side_key = str([p.get("level",1),p.get("xp",0),p.get("equipment",{}),p.get("vip",0),p.get("rating",0),p.get("donated",0),p.get("cosmetic_equipped",{}),_energy(p),_catching_up(),_visual_tier(p),_activity_render_signature()])
	# A world tick must not remove a pressed city loadout shortcut before release.
	if side_key != last_side_key and not (current_tab=="city" and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)):
		last_side_key = side_key
		if is_instance_valid(header_portrait):header_portrait.texture=_portrait_texture(p,34)
		_render_left(p)
	var feed = game.events
	var feed_key = str([feed.size(),feed.back() if not feed.is_empty() else {},game.rare_drops.size(),game.rare_drops.back() if not game.rare_drops.is_empty() else {}])
	if feed_key != last_feed_key:
		last_feed_key = feed_key
		_refresh_feed(feed)
	var top = game.leaderboard("rating",5)
	var top_key = str(top.map(func(a): return [a.get("id",""),a.get("rating",0),a.get("vip",0),a.get("nick",""),_portrait_render_signature(a)]))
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
			name.flat=true;name.alignment=HORIZONTAL_ALIGNMENT_LEFT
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
	if current_tab=="manual" and manual_ui!=null:
		manual_ui.refresh_catchup()
		if manual_ui.has_method("refresh_timing"):manual_ui.refresh_timing()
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
	var focused=get_viewport().gui_get_focus_owner()
	var focused_slot:String=str(focused.get_meta("city_worn_slot","")) if is_instance_valid(focused) and left.is_ancestor_of(focused) else ""
	_clear(left)
	var hero = _h(left,9)
	var portrait_frame = _panel(hero,Color("13141b"),_nick_color(p) if int(p.get("vip",0))>0 else Color("b88f43"),5)
	_portrait(portrait_frame,p,90)
	var name_col = _v(hero,3)
	name_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text(name_col,str(p.get("nick","Герой")),21,_nick_color(p),true)
	_text(name_col,"%s · ур. %d" % [_class(p),int(p.get("level",1))],16,_class_color(str(p.get("class_id","warrior"))))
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
	var fatigue_text="Усталость %d%%" % (100-energy)
	if _timing_enabled() and game.has_method("activity_physiology_view"):
		var phys:Dictionary=game.activity_physiology_view("player")
		if phys.get("ok",false):fatigue_text="Нагрузка %d%%"%clampi(roundi(float(phys.get("fatigue_percent",0))),0,100)
	_text(state,fatigue_text,14,MUTED)
	var stamina = ProgressBar.new()
	stamina.max_value=100
	stamina.value=energy
	stamina.custom_minimum_size.y=12
	stamina.show_percentage=false
	stamina.add_theme_stylebox_override("fill",_style(Color("477a54") if energy>=20 else Color("865048"),Color("95bf80") if energy>=20 else RED,1,0))
	left.add_child(stamina)
	var rest = _button(left,"Отдых и сон" if _timing_enabled() else "Отдохнуть 15 мин. (+до 30 эн.)",func():activity_ui.rest_menu(),0,34,GREEN)
	rest.add_theme_font_size_override("font_size",15)
	rest.disabled=(_timing_blocked("rest_player") if _timing_enabled() else energy>=100) or _catching_up() or not game.has_method("rest_player")
	rest.tooltip_text="Усталость бодрствования отдельно от боевой энергии. Выберите длительность реального игрового отдыха." if _timing_enabled() else "Герой отдыхает; мир и все 1000 NPC проходят 15 игровых минут. Наград за отдых нет. Энергия также восстанавливается 2/мин."
	_line(left)
	var gear_heading=_h(left,4)
	# Promote the same existing Hero action beside its slots; no duplicate
	# footer CTA is clipped below the stats.
	var gear_open=_button(gear_heading,"Снаряжение героя",func():_go("hero"),0,29,GOLD)
	gear_open.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	gear_open.tooltip_text="Открыть все надетые предметы и характеристики героя"
	var count:=0
	for slot in SLOT_KEYS:
		if not p.get("equipment",{}).get(slot,{}).is_empty():count+=1
	_text(gear_heading,"%d/%d"%[count,SLOT_KEYS.size()],14,TEAL)
	var gear=_v(left,2)
	for slot in SLOT_KEYS:
		var it:Dictionary=p.get("equipment",{}).get(slot,{})
		var occupied:bool=not it.is_empty()
		var accent:Color=_rarity_color(_rarity(it)) if occupied else MUTED
		var item_name:String=str(it.get("name","Пустой слот"))
		var detail:String=SLOT_NAMES[slot]+(" · "+_rarity_name(_rarity(it))+" · +%d"%int(it.get("upgrade",0)) if occupied else "")
		# One full-width, compact hit target. The actual worn item remains
		# authoritative; the card only opens the existing Hero equipment page.
		var card:=Button.new()
		gear.add_child(card)
		card.custom_minimum_size.y=38
		card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		card.set_meta("city_worn_slot",slot)
		card.set_meta("city_worn_id",str(it.get("id","")))
		card.tooltip_text=(_item_details(it) if occupied else "Пустой слот: "+SLOT_NAMES[slot])+"\nОткрыть экипировку героя"
		card.accessibility_name=item_name+" · "+detail+". Открыть экипировку героя"
		card.pressed.connect(func():_go("hero"))
		var edge:Color=accent.darkened(.5) if occupied else Color("534b42")
		var fill:Color=Color("16232c").lerp(accent,.045)
		var idle:=_style(fill,edge.darkened(.20),0,0);idle.border_width_left=2;idle.border_width_bottom=1
		var hot:=_style(fill.lightened(.12),accent,1,0);hot.border_width_left=3
		card.add_theme_stylebox_override("normal",idle)
		card.add_theme_stylebox_override("hover",hot)
		card.add_theme_stylebox_override("pressed",hot)
		card.add_theme_stylebox_override("focus",_style(Color(0,0,0,0),GOLD,2,0))
		var row=_h(card,6)
		row.mouse_filter=Control.MOUSE_FILTER_IGNORE
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.offset_left=5;row.offset_right=-5
		var icon=_item_icon(row,it if occupied else {"slot":slot},29)
		icon.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		if not occupied:icon.modulate.a=.45
		var col=_v(row,0)
		col.mouse_filter=Control.MOUSE_FILTER_IGNORE
		col.size_flags_vertical=Control.SIZE_SHRINK_CENTER;col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var name_label=_text(col,item_name,14,accent)
		name_label.add_theme_font_override("font",display_font)
		name_label.set_meta("city_worn_name",slot)
		name_label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		name_label.mouse_filter=Control.MOUSE_FILTER_IGNORE
		var grade=_text(col,detail,13,MUTED)
		grade.set_meta("city_worn_grade",slot)
		grade.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		grade.mouse_filter=Control.MOUSE_FILTER_IGNORE
		var arrow=_text(row,"›",18,TEAL)
		arrow.mouse_filter=Control.MOUSE_FILTER_IGNORE;arrow.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		if current_tab=="city" and slot==focused_slot and card.is_visible_in_tree():card.grab_focus()

	_line(left)
	_text(left,"ХАРАКТЕРИСТИКИ",19,GOLD).add_theme_font_override("font",title_font)
	var stats = Combat.stats(p) if Combat != null else {}
	var grid = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation",10)
	grid.add_theme_constant_override("v_separation",3)
	left.add_child(grid)
	for key in ["hp","atk","matk","def","speed","crit","crit_dmg","dodge","lifesteal"]:
		_text(grid,_stat_name(key),14,MUTED).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_text(grid,_stat_value(key,stats.get(key,0)),15,IVORY)

func _stat_name(k: String) -> String:
	if Economy != null: return Economy.stat_name(k)
	return {"hp":"Здоровье","atk":"Атака","matk":"Магия","def":"Защита","speed":"Скорость","crit":"Шанс крита","crit_dmg":"Крит. урон","dodge":"Уклонение","lifesteal":"Вампиризм"}.get(k,k)

func _stat_value(k: String, v) -> String:
	if Economy != null: return Economy.format_stat(k,v)
	return str(snappedf(float(v),0.01))


# Content screens ---------------------------------------------------------
func _activity_render_signature()->String:
	if not _timing_enabled():return ""
	var s:=_timing_status();var a:=ActivityUI.active_state(s);var d:Dictionary=s.get("defense",{})
	return str([a.get("job_id",""),a.get("status",""),d.get("job_id",""),s.get("pending_save",false),s.get("fast_forward",false)])

func _base_view_signature() -> String:
	var p = _actor()
	match current_tab:
		"hero": return str([p.get("equipment",{}),p.get("gold",0),p.get("level",1),p.get("xp",0),p.get("rating",0),p.get("wins",0),p.get("losses",0),p.get("vip",0),p.get("active_title",""),_visual_tier(p),hash(p.get("cosmetic_equipped",{}))])
		"inventory": return str([hash(p.get("inventory",[])),hash(p.get("equipment",{})),p.get("gold",0),p.get("level",1),_visual_tier(p)])
		"dungeon": return str([p.get("progress",{}),p.get("level",1),_energy(p),p.get("party_id",""),PartyRules.party_of(game,p).get("leader_id","") if party_ui!=null else ""])
		"tower": return str([p.get("tower",0),p.get("level",1),_stat_power(p),_energy(p)])
		"calendar":return str(int(Time.get_ticks_msec()/5000.0))
		"seasons":return str([int(game.time_min),game.season_state.get("index",-1),p.get("guild_id",""),p.get("guild_rank",""),p.get("season",{}).get("rating",1000),game.activity_data.get("last_completed_ms",-1)])
		"arena":
			if arena_ui!=null and arena_ui.mode in [2,5] and game.has_method("team_arena_state"):return arena_ui.signature()
			return str([p.get("rating",0),p.get("wins",0),p.get("losses",0),_energy(p)])
		"packs": return str([p.get("gold",0),p.get("crystals",0),p.get("keys",{}),p.get("pity",{}),p.get("vip",0),p.get("last_free_chest",-1),p.get("free_chests_used",0),int(_calendar()/1440)])
		"shop": return str([p.get("gold",0),p.get("level",1),p.get("class_id","")])
		"donation": return str([p.get("budget_mode","f2p"),p.get("budget",0),p.get("donated",0),p.get("vip",0),p.get("crystals",0),Economy.activity_crystal_status(p,_calendar()) if Economy!=null and Economy.has_method("activity_crystal_status") else {}])
		"vip": return str([p.get("vip",0),p.get("donated",0),p.get("last_daily",0),int(_calendar()/1440)])
		"collection": return str([hash(p.get("collections",{})),hash(p.get("inventory",[])),hash(p.get("equipment",{})),p.get("titles",[]),p.get("active_title","")])
		"wardrobe":
			# Actual stage/telemetry and the same achievement proofs used by the
			# catalogue, even before a derived unlock cache is refreshed by Game.
			return str([_portrait_render_signature(p),Art.EnchantStyle.level(p),_gear_score(p),_stat_power(p),p.get("nick",""),p.get("level",1),p.get("active_title",""),p.get("cosmetic_equipped",{}),p.get("cosmetic_unlocks",{}),p.get("vip",0),p.get("donated",0),p.get("tower",0),p.get("progress",{}),p.get("titles",[]),p.get("cosmetic_achievements",{}),p.get("collection_claimed",{}),hash(p.get("collections",{})),p.get("metrics",{}).get("raid_wins",0),hash(p.get("season_history",[]))])
		"guilds":
			if guild_ui!=null and not guild_ui.public_guild_id.is_empty():return guild_ui.public_signature()
			if guild_ui!=null and not guild_ui.browse_mode and not str(p.get("guild_id","")).is_empty() and guild_ui.section in ["members","raid","war","log","career","calendar","tactics","recruit","treasury"]:
				var module=load("res://scripts/guilds.gd")
				var guild=module.guild_of(game,p)
				var members=module.members(game,str(guild.get("id","")))
				var live=members.map(func(a):return [a.get("id",""),a.get("guild_rank",""),a.get("online",false),_energy(a),a.get("level",1),a.get("rating",1000),a.get("guild_contrib",0),hash(a.get("equipment",{}))])
				var title_offer:Dictionary=module.deputy_offer_status(game,p) if module.has_method("deputy_offer_status") else {}
				var tactic_status:Dictionary=module.tactics_status(game,p) if module.has_method("tactics_status") else {}
				return str([guild.get("level",1),guild.get("xp",0),guild.get("treasury",0),guild.get("rating",1000),guild.get("recruit_target",0),hash(guild.get("log",[])),guild.get("deputy_revision",0),hash(title_offer),hash(tactic_status),live,int(game.time_min) if guild_ui.section in ["raid","war","calendar"] else -1])
		"party":
			if party_ui!=null and party_ui.has_method("signature"):return str(party_ui.signature())
			return str([p.get("party_id",""),hash(game.parties)])
		"profile":
			var a = _find_actor(selected_profile)
			var schedule_signature:Array=profile_ui.identity_schedule_signature(a) if profile_section=="identity" and profile_ui!=null and not a.is_empty() else []
			return str([a.get("level",0), a.get("equipment",{}),a.get("cosmetic_equipped",{}), a.get("activity",""), a.get("rating",0),a.get("donated",0),a.get("memory",[]),a.get("metrics",{}),a.get("gold",0),a.get("crystals",0),a.get("online",false),_energy(a),_energy(p),_visual_tier(a),schedule_signature])
	return ""

func _view_signature()->String:
	# Do not tear down the replay scrubber/search field on world ticks.
	if current_tab=="battle_reports":return "battle_reports"
	var base:=_base_view_signature()
	if _timing_enabled() and current_tab not in ["manual","battle"]:
		var group_signature=""
		if current_tab=="guilds" and guild_ui!=null and guild_ui.has_method("timing_signature"):group_signature=str(guild_ui.timing_signature())
		return base+_activity_render_signature()+group_signature
	return base

func _refresh_current_tab() -> void:
	if not is_instance_valid(center) or is_instance_valid(modal) or ActivityUI.flag(_timing_status().get("pending_save",false)): return
	# Avoid replacing live input while the player is editing a search/form or
	# choosing a dropdown. Data refresh resumes as soon as the control closes.
	var focused_control=get_viewport().gui_get_focus_owner()
	if focused_control is LineEdit or focused_control is TextEdit:return
	if focused_control is OptionButton and focused_control.get_popup().visible:return
	# A world tick must not remove a pressed row/button just before release.
	# Backend validators still reject a choice which became unavailable.
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):return
	var signature = _view_signature()
	if signature.is_empty() or signature==last_view_signature: return
	if Time.get_ticks_msec()-last_view_refresh<1400: return
	_render_center(true)

func _render_center(preserve_scroll: bool = false) -> void:
	if not is_instance_valid(center): return
	if ActivityUI.flag(_timing_status().get("pending_save",false)) and center.get_child_count()>0:return
	center.add_theme_constant_override("separation",6)
	var combat_scene=current_tab in ["battle","manual"]
	# Solo's existing full-screen compact battle layout.
	if is_instance_valid(shell_top):shell_top.visible=not combat_scene
	if is_instance_valid(shell_nav):shell_nav.visible=not combat_scene
	if not combat_scene:_sync_shell_navigation()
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
		"donation": _screen_donation()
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
		"battle_reports":_screen_battle_reports()
		"battle": _screen_battle()
		"manual":
			if manual_ui!=null:manual_ui.render(self,manual_snapshot)
	if _timing_enabled():_timing_control_refresh(center)
	if activity_ui!=null:activity_ui.refresh()
	if previous_scroll>0 and is_instance_valid(center_scroll): center_scroll.set_deferred("scroll_vertical",previous_scroll)

func _scene_banner(scene: String, title: String, sub: String, height_px: int = 170) -> Control:
	# Panoramic art is an atmospheric ribbon, not a 200–300px obstacle
	# between the player and the actions. Keep full art for the capital.
	var frame=_panel(center,Color("111820"),Color("665b48"),1)
	var canvas=Control.new()
	canvas.clip_contents=true
	var requested=clampi(height_px,72,148)
	canvas.custom_minimum_size.y=228 if current_tab=="city" else mini(requested,105)
	canvas.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	frame.add_child(canvas)
	_background(canvas,scene)
	var shade=ColorRect.new();shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);shade.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var shader=Shader.new()
	shader.code="""shader_type canvas_item;
render_mode unshaded;
void fragment(){
 float base=1.0-smoothstep(.12,.60,UV.x);
 float edge=smoothstep(.70,1.0,UV.y)*.15;
 COLOR=vec4(.025,.045,.068,clamp(.05+base*.64+edge,0.,.85));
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
	_text(v,title,36 if current_tab=="city" else 29,GOLD)
	var description=_text(v,sub,17 if current_tab=="city" else 16,IVORY,true)
	description.mouse_filter=Control.MOUSE_FILTER_IGNORE
	if current_tab=="city":PremiumSkin.decorate_art(canvas)
	return canvas

func _activity_tile(parent: Control, scene: String, title: String, subtitle: String) -> void:
	var plate=_panel(parent,Color("151f29"),Color("665842"),1)
	plate.add_theme_stylebox_override("panel",PremiumSkin.plate(Color("101a23"),Color("675642"),3,3,"panel"))
	plate.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var b=Button.new()
	b.custom_minimum_size=Vector2(0,142)
	b.focus_mode=Control.FOCUS_ALL
	b.clip_contents=true
	b.flat=true
	b.tooltip_text=title+" · "+subtitle
	plate.add_child(b)
	# The treasury's dedicated artwork is the actual approved closed-chest
	# source composition, not a different kind of reward or extra chance.
	var treasury:Texture2D=PremiumSkin.decoration("res://assets/art/generated/b12_city_treasury_card.webp") if scene=="packs" else null
	if treasury!=null:
		var art=TextureRect.new();art.texture=treasury;art.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED;art.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
		art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);art.mouse_filter=Control.MOUSE_FILTER_IGNORE
		art.set_meta("premium_city_treasury_art",true);b.add_child(art)
	else:_background(b,scene)
	_gradient_scrim(b,true)
	# Only the fallback needs the small chest; the dedicated composition
	# already contains the original closed chest at the appropriate scale.
	if Art!=null:
		var feature:Texture2D=null
		match scene:
			"packs":
				if treasury==null:feature=Art.chest("legendary",false,150)
			"shop":feature=Art.icon("gold","legendary",132)
			"boss":
				if Combat!=null:feature=Art.sprite(Combat.world_boss(int(game.boss_status().get("level",5))),230,0)
		if feature!=null:
			var ornament=TextureRect.new();ornament.texture=feature;ornament.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;ornament.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ornament.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
			# Inventory symbols are small crafted accents, not enlarged pixel
			# cards which cover the illustration. The boss uses full sprite art.
			var ornament_size=110 if scene=="boss" else 70
			ornament.offset_left=-ornament_size-12;ornament.offset_right=-12;ornament.offset_top=9;ornament.offset_bottom=ornament_size+9
			ornament.mouse_filter=Control.MOUSE_FILTER_IGNORE
			b.add_child(ornament)
	var tint=ColorRect.new()
	tint.color=Color(0,0,0,0)
	tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tint.mouse_filter=Control.MOUSE_FILTER_IGNORE
	b.add_child(tint)
	var wrap=MarginContainer.new()
	wrap.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	wrap.offset_top=-62
	wrap.add_theme_constant_override("margin_left",12)
	wrap.add_theme_constant_override("margin_right",11)
	wrap.add_theme_constant_override("margin_bottom",8)
	wrap.mouse_filter=Control.MOUSE_FILTER_IGNORE
	b.add_child(wrap)
	var v=_v(wrap,1)
	v.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var label_row=_h(v,4);label_row.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var label=_text(label_row,title,22,IVORY);label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if title_font!=null:label.add_theme_font_override("font",title_font)
	label.mouse_filter=Control.MOUSE_FILTER_IGNORE;label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	label.set_meta("premium_tile_title",scene);label.tooltip_text=title
	var arrow=_text(label_row,"›",22,GOLD);arrow.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var sub=_text(v,subtitle,14,MUTED,true)
	sub.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var ring=Panel.new();ring.mouse_filter=Control.MOUSE_FILTER_IGNORE;ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ring.add_theme_stylebox_override("panel",_style(Color(0,0,0,0),GOLD,2,0));ring.visible=false;b.add_child(ring)
	b.focus_entered.connect(func():ring.show());b.focus_exited.connect(func():ring.hide())
	b.mouse_entered.connect(func():tint.color=Color(.75,.57,.29,.12);label.add_theme_color_override("font_color",Color("fff0cb")))
	b.mouse_exited.connect(func():tint.color=Color(0,0,0,0);label.add_theme_color_override("font_color",IVORY))
	b.set_meta("city_activity_route",scene)
	b.pressed.connect(func():_go(scene))

func _screen_city() -> void:
	_scene_banner("city","Столица мира","%s · город авантюристов и забытых клятв" % game.server_name,220)
	var p=_actor()
	var dashboard=_h(center,10)
	var routes=_v(dashboard,7)
	routes.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	routes.size_flags_stretch_ratio=2.25
	var city_heading=_h(routes,7)
	_text(city_heading,"Пути героя",27,GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	city_online=_text(city_heading,"%d жителей онлайн"%game.online_count(),15,GREEN)
	var grid=GridContainer.new()
	grid.columns=3
	grid.add_theme_constant_override("h_separation",7)
	grid.add_theme_constant_override("v_separation",7)
	routes.add_child(grid)
	for data in [["dungeon","Подземелья","Трофеи и опыт"],["arena","Арена","Настоящие соперники"],["tower","Башня испытаний","Этаж за этажом"],["packs","Сокровищница","Судьба снаряжения"],["shop","Лавка снаряжения","За игровое золото"],["boss","Мировой босс","Испытание силы"]]:
		_activity_tile(grid,data[0],data[1],data[2])
	var social=_h(routes,6)
	if auction_ui!=null:_button(social,"Аукцион",func():_go("auction"),0,35).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if party_ui!=null and game.has_method("party_create"):
		city_party_button=_button(social,"Найти отряд",func():_go("party"),0,35);city_party_button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if guild_ui!=null:
		city_guild_button=_button(social,"Найти гильдию",_open_city_guild,0,35);city_guild_button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var journal=_panel(dashboard,SURFACE,Color("4a5355"),8)
	journal.custom_minimum_size.x=300
	journal.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	journal.add_theme_stylebox_override("panel",PremiumSkin.plate(Color("17232c"),Color("62553f"),11,8,"panel"))
	var tasks=_v(journal,6)
	_text(tasks,"ГОРОДСКАЯ СВОДКА",13,MUTED)
	_text(tasks,"Сегодня в Рубеже",24,IVORY).add_theme_font_override("font",title_font)
	_button(tasks,"Календарь",func():_go("calendar"),0,33,TEAL)
	city_daily=_city_metric(tasks,"Подарок дня","", "vip","Посмотреть",Art.icon("gold","legendary",48) if Art!=null else null)
	city_chest=_city_metric(tasks,"Бесплатные сундуки","", "packs","Открыть",Art.icon("pack","rare",48) if Art!=null else null)
	city_boss=_city_metric(tasks,"Мировой босс","", "boss","Событие",null)
	city_crystals=_city_metric(tasks,"Кристаллы за победы","", "dungeon","Сражаться",Art.icon("crystal","rare",48) if Art!=null else null)
	if not PremiumSkin.section_rule(center):_line(center)
	var donor_title=_h(center,10)
	_text(donor_title,"Лидеры виртуального доната",26,GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_button(donor_title,"Рейтинг доната",func():_open_ranking_metric("donated"),166,32)
	city_donors=_h(center,7)
	city_note=_text(center,"",15,MUTED,true)
	city_donor_key=""
	_refresh_city()

func _open_ranking_metric(metric:String)->void:
	ranking_by=metric;ranking_page=0;ranking_query="";_go("ranking")

func _open_city_guild()->void:
	if guild_ui==null:return
	# A shortcut labelled as my guild must not resurrect the last public
	# directory/roster inspected. Ordinary nav still preserves its workspace.
	guild_ui.public_guild_id=""
	guild_ui.browse_mode=false
	_go("guilds")

func _city_metric(parent:Control,caption:String,value:String,tab:String,cta:String,tex:Texture2D)->Label:
	var card=_panel(parent,Color("1d2a36"),Color("3e4c55"),7)
	card.add_theme_stylebox_override("panel",FrontierSkin.surface(Color("17232c"),Color("36434a"),5,6))
	card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var row=_h(card,7)
	var icon:=_texture(row,tex,32,32)
	var col=_v(row,2)
	col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_text(col,caption,15,MUTED,true)
	var label=_text(col,value,16,IVORY,true)
	if tab=="boss":label.set_meta("cycle_image",icon)
	var action=_button(row,cta,func():_go(tab),0,29,TEAL)
	action.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	action.add_theme_font_size_override("font_size",14)
	return label

func _refresh_city() -> void:
	if not is_instance_valid(city_donors) or not is_instance_valid(city_online): return
	city_online.text = "%d жителей онлайн" % game.online_count()
	var p = _actor()
	if is_instance_valid(city_party_button):city_party_button.text="Найти отряд" if PartyRules.party_of(game,p).is_empty() else "Мой отряд"
	if is_instance_valid(city_guild_button):city_guild_button.text="Найти гильдию" if GuildRules.guild_of(game,p).is_empty() else "Моя гильдия"
	if is_instance_valid(city_daily):city_daily.text="Можно получить" if Economy.daily_available(p,_calendar()) else "Получен"
	if is_instance_valid(city_chest):city_chest.text="Доступно: %d" % Economy.available_pack_count(p,"free",_calendar())
	if is_instance_valid(city_boss):
		var state=game.boss_status()
		var shown_level:int=int(state.get("level" if state.get("active",false) else "next_level",0))
		var icon:TextureRect=city_boss.get_meta("cycle_image",null)
		if is_instance_valid(icon) and int(icon.get_meta("level",-1))!=shown_level:
			icon.set_meta("level",shown_level)
			icon.texture=Art.sprite(Combat.world_boss(shown_level),100,0) if shown_level>0 and Art!=null and Combat!=null else null
		city_boss.text=("Активен · ур. %s · %d мин." if state.get("active",false) else "Следующий ур. %s · %d мин.") % [str(state.get("level" if state.get("active",false) else "next_level","—")),int(state.get("remaining",0))]
	if is_instance_valid(city_crystals):
		var state=Economy.activity_crystal_status(p,_calendar()) if Economy.has_method("activity_crystal_status") else {}
		city_crystals.text="%s / %s сегодня" % [_fmt(state.get("earned",0)),_fmt(state.get("cap",20))]
	city_note.text = "Ваш путь: %s · потрачено %s виртуальных ₽." % [MODE_NAMES.get(str(p.get("budget_mode","f2p")),"Герой"),_fmt(p.get("donated",0))]
	# A donor leaderboard reports actual spent virtual rubles, not a wealthy
	# archetype or the unspent potential wallet. Same tie order as the existing
	# world ranking (level, then stable actor ID); never change its rules.
	var board: Array = []
	for a in game.npcs:
		if int(a.get("donated",0))>0:board.append(a)
	if int(p.get("donated",0))>0:board.append(p)
	board.sort_custom(func(a,b):
		if int(a.get("donated",0))!=int(b.get("donated",0)):return int(a.get("donated",0))>int(b.get("donated",0))
		if int(a.get("level",1))!=int(b.get("level",1)):return int(a.get("level",1))>int(b.get("level",1))
		return str(a.get("id",""))<str(b.get("id",""))
	)
	board=board.slice(0,3)
	var key = str(board.map(func(a):return [a.get("id",""),a.get("nick",""),a.get("donated",0),a.get("vip",0),_mythic_equipped(a),a.get("level",1),_portrait_render_signature(a)]))
	if key==city_donor_key:return
	city_donor_key=key
	_clear(city_donors)
	if board.is_empty():
		var empty=_text(city_donors,"Пока никто не потратил виртуальные рубли. Здесь появятся лидеры по фактическим покупкам.",16,MUTED,true)
		empty.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		empty.set_meta("city_donor_empty",true)
		return
	for a in board:
		var card = _panel(city_donors,Color("1d2a36"),Color("43515b"),6)
		card.set_meta("city_donor_actor",str(a.get("id","")))
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var row = _h(card,6)
		_portrait(row,a,45)
		var col = _v(row,1)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var link = _button(col,str(a.get("nick","?")),func():_profile(str(a.get("id",""))),0,30,_nick_color(a))
		link.add_theme_font_size_override("font_size",15)
		var mythics=_mythic_equipped(a)
		_text(col,"VIP %d · Миф. %d/7" % [a.get("vip",0),mythics],14,Color("e2aef3") if mythics<=0 else RED)
		var wallet=_text(col,"Потрачено %s виртуальных ₽" % _fmt(a.get("donated",0)),13,MUTED);wallet.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;wallet.tooltip_text=wallet.text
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
		if Economy.has_method("upgrade_preview"):
			var preview:Dictionary=Economy.upgrade_preview(it)
			if not preview.is_empty():
				text+=" · ГС предмета +%s при успехе"%_fmt(preview["gear_score_gain"])
				if chance<1.0:text+=" · в среднем %s зол. до этого ранга (не гарантия)"%_fmt(preview["expected_gold"])
		if chance<1.0:text+=". Неудача расходует золото; предмет и прежняя заточка сохраняются."
	return text

func _upgrade_button(parent:Control,it:Dictionary,compact:bool=false)->Button:
	var rank=int(it.get("upgrade",0));var cost=int(Economy.upgrade_cost(it)) if Economy!=null else 0
	var chance=_upgrade_chance(it);var cap=rank>=_upgrade_rank_cap()
	var title="Макс. +%d"%rank if cap else ("+%d · %s"%[rank+1,_fmt(cost)] if compact else "Улучшить до +%d · %s зол."%[rank+1,_fmt(cost)])
	if not cap and Economy!=null and Economy.has_method("upgrade_chance"):title+=" · "+str(snappedf(chance*100.0,.1))+"%"
	var button=_timed_button("upgrade",parent,title,func():_action("upgrade",[str(it.get("id",""))]),122 if compact else 0,34 if compact else 42,GOLD if chance>=1.0 else Color("e4b780"))
	button.disabled=cap or cost<=0 or int(_actor().get("gold",0))<cost or _catching_up() or _manual_active()
	button.tooltip_text=_upgrade_hint(it);button.set_meta("upgrade_item_id",str(it.get("id","")))
	return button

func _item_details(it: Dictionary) -> String:
	if it.is_empty(): return "Пустой слот"
	var lines: PackedStringArray = []
	lines.append("%s · ур. %s · %s" % [it.get("name","Предмет"),it.get("level",1),_rarity_name(_rarity(it))])
	if str(it.get("slot",""))=="weapon":
		match str(it.get("weapon_type","")):
			"two_handed_sword":lines.append("Двуручный меч · класс Берсерк")
			"bow":lines.append("Лук · класс Лучник")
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

# Equipment and inventory presentation live in the workshop controller.
func _screen_hero() -> void:
	workshop_ui._screen_hero()

func _visual_tier_gallery(parent:Control,a:Dictionary)->Control:
	return workshop_ui._visual_tier_gallery(parent,a)

func _screen_inventory() -> void:
	workshop_ui._screen_inventory()

func _confirm_bulk_sale(r:int)->void:
	workshop_ui._confirm_bulk_sale(r)

# The existing stage tables supply the exact base tier, drop chance and
# normalized rarity weights. This is a per-victory/drop explanation, never
# a future reward or an estimated win rate.
func _dungeon_loot_hint(stage:Dictionary)->String:
	var weights:Array=stage.get("loot_weights",[])
	var total:float=0.0
	for rarity in range(mini(6,weights.size())):total+=maxf(0.0,float(weights[rarity]))
	var lines:PackedStringArray=["Шанс трофея при победе: %.3f%%"%(float(stage.get("loot_chance",0.0))*100.0),"Уровень трофея: %d"%int(stage.get("loot_tier",1))]
	if total>0:
		lines.append("Редкость, если трофей выпал:")
		for rarity in range(mini(6,weights.size())):
			if float(weights[rarity])>0:lines.append("%s: %s%%"%[_rarity_name(rarity),str(snappedf(100.0*float(weights[rarity])/total,0.000001))])
	lines.append("Золото и опыт на карточке базовые; фактическая награда зависит от игровых бонусов.")
	return "\n".join(lines)

func _screen_dungeon() -> void:
	if Combat == null: return
	var p=_actor()
	var unlocked_mode=true
	var key_progress=str(selected_dungeon)
	var has_modes:bool=Combat.has_method("mode_unlocked")
	var ds=Combat.dungeons(selected_difficulty) if has_modes else Combat.dungeons()
	if ds.is_empty():return
	var dungeon:Dictionary=ds[clampi(selected_dungeon,0,ds.size()-1)]
	var land:=FrontierSkin.land_scene(dungeon)
	var header:=_scene_banner(land,str(dungeon.get("name","Подземелья")),str(dungeon.get("description","")),132)
	header.set_meta("dungeon_region",land)
	if has_modes:
		var modes=_h(center,6)
		for pair in [["normal","Обычный"],["elite","Элитный"],["heroic","Героический"]]:
			var opened=bool(Combat.mode_unlocked(p,pair[0]))
			var button=_button(modes,pair[1]+(" · закрыт" if not opened else ""),func():selected_difficulty=pair[0];selected_dungeon=0;_render_center(),0,44,GOLD if opened else MUTED)
			button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			button.toggle_mode=true
			button.set_pressed_no_signal(selected_difficulty==pair[0])
			if not opened:button.tooltip_text=str(Combat.mode_restriction(p,pair[0]))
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
	var cleared = int(p.get("progress",{}).get(key_progress,0))
	var overview=_h(center,12)
	var info=_v(overview,0);info.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_text(info,"Маршрут подземелья",24,IVORY)
	_text(info,"Доступность этапов зависит от уровня и пройденного пути.",14,MUTED,true)
	var progress_card=_panel(overview,Color("192a32"),Color("4e6669"),6)
	progress_card.custom_minimum_size.x=300
	var progress_col=_v(progress_card,2)
	var total_stages:int=dungeon.get("stages",[]).size()
	_text(progress_col,"ПРОЙДЕНО · %d / %d" % [cleared,total_stages],15,TEAL)
	var party:Dictionary=PartyRules.party_of(game,p) if party_ui!=null else {}
	var party_leader:bool=not party.is_empty() and str(party.get("leader_id",""))==str(p.get("id",""))
	var campaign_progress=ProgressBar.new()
	campaign_progress.max_value=maxi(1,total_stages);campaign_progress.value=cleared;campaign_progress.show_percentage=false;campaign_progress.custom_minimum_size.y=12
	progress_col.add_child(campaign_progress)
	for i in range(dungeon.get("stages",[]).size()):
		var stage = dungeon.stages[i]
		var stage_num = i+1
		var unlocked = unlocked_mode and stage_num<=cleared+1 and int(p.get("level",1))>=maxi(int(stage.get("min_level",1)),int(dungeon.get("min_level",1)))
		var completed=unlocked and stage_num<=cleared
		var stage_color=TEAL if unlocked and not completed else (GREEN if completed else MUTED)
		var card = _panel(center,Color("192931") if unlocked and not completed else Color("1c252c"),stage_color.darkened(.42),7)
		card.add_theme_stylebox_override("panel",FrontierSkin.surface(Color("1d333b") if unlocked and not completed else Color("17242c"),stage_color if unlocked and not completed else Color("34444d"),10,7,unlocked and not completed))
		card.set_meta("campaign_stage",stage_num)
		var row = _h(card,10)
		var enemy = Combat.enemy(selected_dungeon,stage_num,selected_difficulty) if Combat.has_method("mode_unlocked") else Combat.enemy(selected_dungeon,stage_num)
		_portrait(row,enemy,50)
		var col = _v(row,2)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var stage_head=_h(col,8)
		_text(stage_head,"%02d · %s" % [stage_num,stage.get("name","Этап")],19,GOLD if unlocked else MUTED,true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		_text(stage_head,"Пройден" if completed else ("Следующий бой" if unlocked else "Закрыт"),15,stage_color)
		_text(col,"Требуется ур. %s · мощь врага %s" % [maxi(int(stage.get("min_level",1)),int(dungeon.get("min_level",1))),_fmt(_stat_power(enemy))],15,MUTED,true)
		var loot_label=_text(col,"%s зол. · %s опыта · трофей %.0f%% · ур. вещи %d · инфо" % [_fmt(stage.get("gold",0)),_fmt(stage.get("xp",0)),float(stage.get("loot_chance",0))*100.0,int(stage.get("loot_tier",1))],15,IVORY,true)
		loot_label.tooltip_text=_dungeon_loot_hint(stage)
		loot_label.mouse_filter=Control.MOUSE_FILTER_PASS
		loot_label.set_meta("dungeon_loot_hint",stage_num)
		if not str(stage.get("trait_description","")).is_empty():_text(col,"Особенность: "+str(stage.get("trait_description","")),14,TEAL,true)
		if stage.has("set_chance") and float(stage.get("set_chance",0))>0:
			var set_label=str(stage.get("set_description",stage.get("set_family","Комплект")))
			if Economy!=null and Economy.has_method("set_catalog"):
				for family in Economy.set_catalog():
					if str(family.get("class",""))==str(p.get("class_id","")) and str(family.get("id","")) in stage.get("set_families",[]):
						set_label="Комплект: "+str(family.get("name","Комплект"));break
			_text(col,"%s · %s%% среди редких+" % [set_label,str(snappedf(float(stage.get("set_chance",0))*100.0,.01))],14,GOLD,true)
		if not str(stage.get("unique_item","")).is_empty():
			_text(col,"Именная реликвия (1% среди редких+): "+str(stage.get("unique_item","")),14,Color("efc45d"),true)
		if party_ui!=null and game.has_method("party_create"):
			var group_reason:String=PartyRules._gate(p,selected_difficulty,selected_dungeon,stage_num)
			var group_caption:String="Группа" if party.is_empty() else ("Цель группы" if party_leader else "Мой отряд")
			var group_button:=_button(row,group_caption,func():_open_dungeon_party(selected_dungeon,stage_num,selected_difficulty),125,39,TEAL)
			group_button.set_meta("dungeon_party_stage",stage_num)
			group_button.disabled=not group_reason.is_empty()
			group_button.tooltip_text=group_reason if group_button.disabled else ("Открыть выбор отряда с этим этапом" if party.is_empty() else ("Подготовить цель. Подтверждение в отряде" if party_leader else "Открыть свой отряд. Цель назначает лидер."))
		var b = _timed_button("player_dungeon",row,"Фармить · 12 эн." if stage_num<=cleared else "В бой · 12 эн.",func():_battle_action("player_dungeon",[selected_dungeon,stage_num]),150,43,GREEN if unlocked else MUTED)
		b.disabled = not unlocked or _energy(p)<12 or _catching_up()
		if not unlocked: b.tooltip_text = str(Combat.mode_restriction(p,selected_difficulty)) if not unlocked_mode else "Пройдите предыдущие этапы и достигните %s уровня" % stage.get("min_level",1)
		elif _energy(p)<12: b.tooltip_text="Недостаточно энергии. Отдохните или дождитесь восстановления."
	_text(center,"Пройденные этапы доступны для повторного боя и автоматического фарма. Каждый бой — 12 энергии.",15,MUTED,true)

func _open_dungeon_party(dungeon_id:int,stage:int,difficulty:String)->void:
	if party_ui==null:return
	var p:=_actor()
	var reason:String=PartyRules._gate(p,difficulty,dungeon_id,stage)
	if not reason.is_empty():_show_notice(reason);return
	var party:=PartyRules.party_of(game,p)
	# Enter once to initialize any new-world UI drafts. Only then populate
	# the real create/edit selection; a route can never submit a party job.
	_go("party")
	if current_tab!="party":return
	var goal:Array=[dungeon_id,stage,difficulty]
	if party.is_empty():
		party_ui.create_goal=goal
		_render_center()
	elif str(party.get("leader_id",""))==str(p.get("id","")):
		var actual:Array=[int(party.get("dungeon_id",0)),int(party.get("stage",1)),str(party.get("difficulty","normal")),int(party.get("target_size",3)),bool(party.get("open",true))]
		# A newly chosen route supersedes only an unsubmitted UI draft for this same party.
		if party_ui.draft_party_id==str(party.get("id","")):party_ui.draft_goal.clear();party_ui.draft_party_id=""
		party_ui.edit_party_id=str(party.get("id",""))
		party_ui.edit_goal=goal+actual.slice(3)
		party_ui.edit_dirty=party_ui.edit_goal!=actual
		_render_center()
	else:
		_show_notice("Вы уже в отряде. Цель группы назначает её лидер.")

func _screen_tower() -> void:
	var p = _actor()
	var reached = int(p.get("tower",0))
	var floor_next = reached+1
	var enemy = Combat.tower_enemy(floor_next) if Combat != null else {}
	_heading(center,"Башня испытаний","Каждая новая ступень открывается победой над её стражем.")
	var split:=_h(center,16)
	var now:=_panel(split,SURFACE,BRONZE,9)
	now.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	now.size_flags_stretch_ratio=0.85
	now.size_flags_vertical=Control.SIZE_SHRINK_BEGIN
	var hunt:=_v(now,7)
	_text(hunt,"СЛЕДУЮЩЕЕ ИСПЫТАНИЕ",13,TEAL)
	_text(hunt,"Этаж %d · %s"%[floor_next,enemy.get("nick",enemy.get("name","Страж башни"))],23,IVORY,true)
	FrontierSkin.encounter_art(self,hunt,enemy)
	var stats:=_h(hunt,5)
	FrontierSkin.small_metric(self,stats,"ПОКОРЕНО",str(reached),IVORY,"Этажей")
	FrontierSkin.small_metric(self,stats,"ВАША МОЩЬ",_fmt(_stat_power(p)),TEAL)
	FrontierSkin.small_metric(self,stats,"МОЩЬ ПРОТИВНИКА",_fmt(_stat_power(enemy)),GOLD)
	_text(hunt,"Энергия %d / 100 · требуется 15"%_energy(p),15,GREEN if _energy(p)>=15 else RED)
	var challenge=_timed_button("player_tower",hunt,"Испытать силу · 15 эн.",func():_battle_action("player_tower",[floor_next]),0,45,GREEN)
	challenge.disabled=_energy(p)<15 or _catching_up()
	var ledger:=_v(split,7);ledger.size_flags_horizontal=Control.SIZE_EXPAND_FILL;ledger.size_flags_stretch_ratio=1.5
	if Economy!=null and Economy.has_method("tower_milestone_catalog"):
		_text(ledger,"Награды за этажи Башни",24,IVORY)
		_text(ledger,"Получаются за первое реальное прохождение. На 100-м этаже — мифический ключ и титул, а не гарантированный мифический предмет.",16,MUTED,true)
		var reward_grid=GridContainer.new();reward_grid.columns=2;reward_grid.add_theme_constant_override("h_separation",7);reward_grid.add_theme_constant_override("v_separation",5);ledger.add_child(reward_grid)
		var milestones:Array=Economy.tower_milestone_catalog(p)
		var next_mark: int=0
		for candidate in milestones:
			var threshold:int=int(candidate.get("floor",0))
			if threshold>reached and (next_mark==0 or threshold<next_mark):next_mark=threshold
		for milestone in milestones:
			var floor=int(milestone.get("floor",10))
			var done=bool(milestone.get("claimed",false))
			var milestone_card=_panel(reward_grid,Color("1b2932"),Color("5d987f") if done else Color("45565b"),6);milestone_card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			var available:bool=bool(milestone.get("can_claim",false))
			var highlighted:bool=available or floor==next_mark
			milestone_card.add_theme_stylebox_override("panel",FrontierSkin.surface(Color("22333a") if highlighted else Color("17242d"),TEAL if highlighted else Color("38464e"),9,6,highlighted))
			var milestone_row=_h(milestone_card,8)
			var milestone_v=_v(milestone_row,3)
			milestone_v.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			_text(milestone_v,"Этаж %d · %s" % [floor,"Награда получена" if done else "%d/%d" % [mini(reached,floor),floor]],18,GREEN if done else (GOLD if highlighted else IVORY))
			var reward=milestone.get("rewards",{})
			var words:PackedStringArray=[]
			if int(reward.get("gold",0))>0:words.append(_fmt(reward.get("gold",0))+" зол.")
			if int(reward.get("crystals",0))>0:words.append(_fmt(reward.get("crystals",0))+" кр.")
			for id in reward.get("keys",{}):words.append("%s ключей: %d" % [{"normal":"Обычных","elite":"Элитных","legendary":"Легендарных","mythic":"Мифических"}.get(str(id),str(id)),reward.get("keys",{})[id]])
			if not str(reward.get("title","")).is_empty():words.append("Титул «"+str(reward.get("title",""))+"»")
			_text(milestone_v,", ".join(words),15,IVORY,true)
			if game.has_method("claim_tower_milestone") and milestone.get("can_claim",false):_timed_button("claim_tower_milestone",milestone_row,"Получить",func():_action("claim_tower_milestone",[floor]),112,37,GREEN)

func _screen_arena() -> void:
	if arena_ui!=null:arena_ui.render(self)
	else:_screen_arena_solo()

func _screen_arena_solo()->void:
	var p = _actor()
	var bar = _h(center,8)
	_metric_panel(bar,"ВАШ ELO",_fmt(p.get("rating",1000)),GOLD,game.league(int(p.get("rating",1000))))
	_metric_panel(bar,"Победы / поражения","%d / %d" % [p.get("wins",0),p.get("losses",0)],TEAL)
	_metric_panel(bar,"ЭНЕРГИЯ","%d / 100" % _energy(p),GREEN if _energy(p)>=10 else RED,"10 за вызов")
	var h = _h(center,10)
	_text(h,"Соперники",22,GOLD).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(h,"Рейтинг Elo",func():_open_ranking_metric("rating"),128,35,TEAL)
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
		var delta:int=int(a.get("rating",1000))-int(p.get("rating",1000))
		var elo_line:String="Elo %d · %+d к вашему"%[a.get("rating",1000),delta]
		_roster_card(card,a,"VIP %d" % a.get("vip",0),str(a.get("nick","Воин")),"Ур. %d · %s" % [a.get("level",1),_class(a)],elo_line,func():_profile(id),false,260)
		var challenge=_timed_button("player_arena",card,"Вызвать · 10 энергии",func():_battle_action("player_arena",[id]),0,39,GREEN)
		challenge.disabled=_energy(p)<10 or _catching_up()
		challenge.tooltip_text="Недостаточно энергии для вызова" if _energy(p)<10 else "Рейтинговый бой против настоящего жителя мира"

	_line(center)
	_text(center,"История боёв",22,GOLD)
	_history(center,p,true,8)
	_button(center,"Все сражения арены",func():history_actor_id=str(p.get("id",""));history_filter="arena";history_page=0;_go("history",{"route_back":"arena"}),0,40,TEAL)

func _boss_display_key(status:Dictionary)->String:
	return str([status.get("cycle",-1),status.get("active",false),status.get("level",0),status.get("next_cycle",-1),status.get("next_level",0)])

func _screen_boss() -> void:
	_scene_banner("boss","Мировой босс","Редкая общая охота. Одна попытка в каждом цикле мира.",102)
	var p=_actor()
	var status:Dictionary=game.boss_status()
	boss_view_key=_boss_display_key(status)
	var active:bool=bool(status.get("active",false))
	var display_level:int=int(status.get("level" if active else "next_level",status.get("level",5)))
	var min_level:int=int(status.get("min_level" if active else "next_min_level",0))
	var enemy=Combat.world_boss(display_level) if Combat!=null else {}
	var split=_h(center,12)
	var image_card=_panel(split,Color("1b242e"),Color("665746"),6);image_card.size_flags_horizontal=Control.SIZE_EXPAND_FILL;image_card.size_flags_stretch_ratio=1.35
	var stage=Control.new();stage.custom_minimum_size=Vector2(470,486);stage.clip_contents=true;image_card.add_child(stage)
	_background(stage,"boss");_gradient_scrim(stage,false)
	var art=TextureRect.new();art.texture=Art.sprite(enemy,780,0) if Art!=null else null;art.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;art.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED;art.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR;art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);art.offset_left=25;art.offset_right=-25;art.offset_top=22;art.offset_bottom=-54;art.mouse_filter=Control.MOUSE_FILTER_IGNORE;stage.add_child(art)
	var namebar=PanelContainer.new();namebar.add_theme_stylebox_override("panel",_flat_box(Color("1d272e"),Color("806747"),12,4,true));namebar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE);namebar.offset_top=-46;namebar.offset_left=12;namebar.offset_right=-12;namebar.offset_bottom=-7;stage.add_child(namebar)
	_text(namebar,str(enemy.get("nick","Древний дракон")),23,GOLD).horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var info_card=_panel(split,Color("1b2832"),Color("4e5755"),9);info_card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var v=_v(info_card,8)
	_text(v,str(status.get("tier_name" if active else "next_tier_name","Мировой босс"))+(" · активный цикл" if active else " · следующий цикл"),25,GOLD,true)
	boss_timer=_text(v,"",20,GOLD,true)
	var power=_h(v,7)
	for item in [["МОЩЬ БОССА",_fmt(_stat_power(enemy))],["ВАША МОЩЬ",_fmt(_stat_power(p))],["УРОВЕНЬ БОССА",str(enemy.get("level",5))]]:
		var stat=_panel(power,Color("14202a"),Color("3c4c54"),6);stat.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var col=_v(stat,1);_text(col,item[0],13,MUTED);_text(col,item[1],22,GOLD)
	_line(v)
	_text(v,"Характеристики противника",20,GOLD)
	var stat_grid=GridContainer.new();stat_grid.columns=2;stat_grid.add_theme_constant_override("h_separation",15);stat_grid.add_theme_constant_override("v_separation",4);v.add_child(stat_grid)
	var stats=Combat.stats(enemy)
	var keys:=["hp","atk","matk","def","speed","crit","crit_dmg","dodge","lifesteal"]
	for index in keys.size():
		var key:String=keys[index]
		FrontierSkin.boss_stat(self,stat_grid,index,_stat_name(key),_stat_value(key,stats.get(key,0)))
	_line(v)
	_text(v,"Условия охоты",20,GOLD)
	_text(v,"Герой ур. %d+ · 20 энергии · одна попытка на цикл."%min_level if min_level>0 else "Требование уровня недоступно · 20 энергии · одна попытка на цикл.",16,IVORY,true)
	if active and status.has("next_level") and status.has("next_min_level") and status.has("next_at"):
		_text(v,"Следующий: %s · ур. %d · вступление ур. %d+ · %s"%[str(status.get("next_tier_name","Мировой босс")),int(status["next_level"]),int(status["next_min_level"]),_time_string(float(game.calendar_minutes())+float(status["next_at"])-float(game.time_min))],15,MUTED,true)
	_text(v,"За победу: 500 базового золота, 140 базового опыта и гарантированный трофей (с учётом обычных игровых бонусов).",16,TEAL,true)
	boss_challenge=_button(v,"Бросить вызов мировому боссу",func():_battle_action("player_boss",[]),0,49,GREEN)
	_refresh_boss()

func _refresh_boss() -> void:
	if not is_instance_valid(boss_timer) or not is_instance_valid(boss_challenge):return
	var status:Dictionary=game.boss_status()
	if boss_view_key!=_boss_display_key(status):
		_render_center();return
	var p = _actor()
	var active = bool(status.get("active",false))
	var attempted = int(p.get("boss_cycle_attempted",-1))==int(status.get("cycle",0))
	var min_level:int=int(status.get("min_level",0))
	var level_ok:bool=min_level>0 and int(p.get("level",1))>=min_level
	boss_timer.text = ("Босс активен · осталось %d мин." if active else "Следующее пробуждение через %d мин.") % int(status.get("remaining",0))
	boss_timer.add_theme_color_override("font_color",GREEN if active else MUTED)
	boss_challenge.disabled = not active or attempted or not level_ok or _energy(p)<20 or _catching_up() or _timing_blocked("player_boss")
	if str(ActivityUI.active_state(_timing_status()).get("kind",""))=="boss":boss_challenge.text="Вызов ожидает завершения"
	elif not active:boss_challenge.text="До следующего пробуждения"
	elif attempted:boss_challenge.text="Охота уже завершена в этом цикле"
	elif not level_ok:boss_challenge.text="Требуется ур. %d"%min_level if min_level>0 else "Условия недоступны"
	else:boss_challenge.text="Вызов · 20 энергии" if _energy(p)>=20 else "Недостаточно энергии"

func _profile_context(id:String)->Dictionary:
	if current_tab!="profile" or selected_profile!=id:return {}
	return {"actor":selected_profile,"section":profile_section,"return_tab":profile_return,"return_state":profile_return_state}

func _show_actor_history(id:String)->void:
	history_actor_id=id
	history_filter="all"
	history_page=0
	_go("history",_profile_context(id))

func _show_actor_stats(id:String)->void:
	stats_actor_id=id
	stats_ui.actor_page=0
	stats_ui.actor_expanded=""
	_go("stats",_profile_context(id))

func _has_scoreboard(record:Dictionary)->bool:
	var rows=record.get("scoreboard",record.get("rows",[]))
	if rows is Array and not rows.is_empty():return true
	var contributions=record.get("contributions",{})
	if contributions is Dictionary:
		for key in contributions:
			var row=contributions[key]
			if row is Dictionary and row.has("damage"):return true
	return false

func _open_battle_reports(preferred_receipt:String="")->void:
	if _manual_active() or ActivityUI.flag(_timing_status().get("pending_save",false)):
		_show_notice("Отчёт доступен после подтверждённого завершения действия.");return
	if current_tab!="battle_reports":
		report_return=current_tab;report_return_detail=profile_detail_parent.duplicate(true)
	report_receipt=preferred_receipt
	_go("battle_reports")

func _screen_battle_reports()->void:
	var nav=_h(center,8)
	_button(nav,"‹ Назад",func():_go(report_return,report_return_detail),118,37,TEAL)
	_button(nav,"Обновить отчёты",func():_render_center(true),166,37)
	if not game.has_method("battle_report_archive"):
		_text(center,"Архив не поддерживается этой версией.",18,MUTED);return
	var view=BattleReportUI.new()
	view.custom_minimum_size.y=maxf(560,center_scroll.size.y-53)
	view.size_flags_vertical=Control.SIZE_EXPAND_FILL
	center.add_child(view)
	view.close_requested.connect(func():_go(report_return,report_return_detail))
	view.configure(game.battle_report_archive(),"player",report_receipt)

func _show_scoreboard(record:Dictionary)->void:
	score_record=record.duplicate(true)
	score_return=current_tab if current_tab!="scoreboard" else score_return
	stats_ui.page=0
	stats_ui.side_filter=-1
	stats_ui.expanded=""
	_go("scoreboard")

func _profile(id: String, return_from_detail:bool=false) -> void:
	# The owner link in History/Stats is a return, not a new profile entry.
	# Links to other actors still use the current screen as their origin.
	var restoring:bool=return_from_detail and current_tab in ["history","stats"] and profile_detail_parent.get("actor","")==id
	if restoring:
		profile_return=profile_detail_parent["return_tab"]
		profile_return_state=profile_detail_parent["return_state"]
		profile_section=profile_detail_parent["section"]
	elif current_tab not in ["profile","battle","manual"]:
		profile_return=current_tab
		profile_return_state={}
		match current_tab:
			"history":
				profile_return_state={"actor":history_actor_id,"filter":history_filter,"page":history_page,"parent":profile_detail_parent}
			"stats":
				profile_return_state={"actor":stats_actor_id,"page":stats_ui.actor_page,"expanded":stats_ui.actor_expanded,"parent":profile_detail_parent}
	if id==str(_actor().get("id","")):
		_go("hero")
		return
	if not restoring and selected_profile!=id:profile_section="overview"
	selected_profile=id
	_go("profile")

func _back_from_profile()->void:
	var origin=profile_return if profile_return!="profile" else "ranking"
	# Another actor's profile may itself open History/Stats. Restore the
	# original detail actor and filters, including its own parent profile.
	var state=profile_return_state
	if not state.is_empty():
		match origin:
			"history":
				history_actor_id=state["actor"]
				history_filter=state["filter"]
				history_page=state["page"]
			"stats":
				stats_actor_id=state["actor"]
				stats_ui.actor_page=state["page"]
				stats_ui.actor_expanded=state["expanded"]
	_go(origin,state.get("parent",{}))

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
			var rematch=_timed_button("player_arena",row,"Реванш",func():_battle_action("player_arena",[id]),90,30)
			rematch.disabled=_energy(_actor())<10 or _catching_up()
			rematch.tooltip_text="10 энергии за бой на арене"

# Screen implementation is isolated in ui_profile.gd; owner wrappers keep
# navigation and existing callers stable.
func _screen_profile() -> void:
	profile_ui._screen_profile()

func _profile_overview(a:Dictionary)->void:
	profile_ui._profile_overview(a)

func _profile_gear(a:Dictionary)->void:
	profile_ui._profile_gear(a)

func _profile_career(a:Dictionary)->void:
	profile_ui._profile_career(a)

func _profile_identity(a:Dictionary)->void:
	profile_ui._profile_identity(a)

func _screen_history()->void:
	if profile_detail_parent.get("route_back","")=="arena":
		_button(center,"‹ К арене",func():_go("arena"),120,34,TEAL).size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
	profile_ui._screen_history()

# Leaderboard and season screens retain their original shell entry points.
func _screen_rank() -> void:
	rankings_ui._screen_rank()

func _rank_table(board:Array,matching:Array,player_id:String)->void:
	rankings_ui._rank_table(board,matching,player_id)

func _rank_chip(parent:Control,value:String,width:int,accent:Color)->void:
	rankings_ui._rank_chip(parent,value,width,accent)

func _rank_cell(parent:Control,value:String,width:int,sz:int,color:Color,centered:bool=false,expand:bool=false)->Label:
	return rankings_ui._rank_cell(parent,value,width,sz,color,centered,expand)

func _rank_pager(parent:Control,pages:int,count:int)->void:
	rankings_ui._rank_pager(parent,pages,count)

func _screen_seasons()->void:
	rankings_ui._screen_seasons()

func _screen_collection()->void:
	commerce_ui._screen_collection()

# A catalog sample / saved cosmetic selection is not always visible on
# the actual rendered body. Respect exactly Art's existing precedence.
func _wardrobe_hidden_reason(actor:Dictionary,item:Dictionary)->String:
	if str(item.get("style","none"))=="none":return ""
	match str(item.get("slot","")):
		"weapon_skin":return "Только сохранённый образец: свет настоящего оружия определяется заточкой."
		"wing":
			if Art!=null and Art._baked_wings(actor):return "У этого комплекта встроенные крылья. Дополнительные крылья сохраняются, но не рисуются."
	return ""

func _screen_wardrobe()->void:
	_heading(center,"Облик героя","Крылья, ауры, оружие и рамки заслужены настоящими достижениями или виртуальным VIP. Косметика не изменяет характеристики.")
	if not _has_cosmetics():return
	var p=_actor()
	var body=_h(center,10)
	var left_card=_panel(body,Color("17222d"),Color("766044"),10)
	left_card.custom_minimum_size.x=489
	var showcase=_v(left_card,6)
	_text(showcase,"Текущий облик",24,GOLD)
	_hero_stage(showcase,p,466,480)
	_text(showcase,str(p.get("nick","Герой")),25,_nick_color(p),true)
	_text(showcase,"%s · VIP %d" % [_power_line(p),p.get("vip",0)],18,GOLD,true)
	_text(showcase,"Облик снаряжения %d/6 · %s" % [_visual_tier(p),_visual_tier_name(_visual_tier(p))],16,TEAL,true)
	var outfit_caption=_outfit_caption(p)
	if not outfit_caption.is_empty():_text(showcase,outfit_caption,17,GOLD,true)
	var enchant_caption=_enchant_caption(p)
	if not enchant_caption.is_empty():_text(showcase,enchant_caption,15,TEAL,true)
	var names=_cosmetic_names(p)
	_text(showcase,"Выбрано: "+(names if not names.is_empty() else "Без особых обликов"),16,TEAL,true)
	for caption in [_wing_caption(p),_weapon_skin_caption(p)]:
		if not caption.is_empty():_text(showcase,caption,14,MUTED,true)
	if game.has_method("select_title"):
		var titles:Array=[""]+p.get("titles",[])
		var choose_title=OptionButton.new()
		for title in titles:choose_title.add_item("Без титула" if str(title).is_empty() else str(title))
		choose_title.select(maxi(0,titles.find(str(p.get("active_title","")))))
		showcase.add_child(choose_title)
		_timed_button("select_title",showcase,"Выбрать титул",func():_action("select_title",[str(titles[choose_title.selected])]),0,39,TEAL)
	_text(showcase,"Эти эффекты видят другие игроки в профиле и бою. Выбор облика не даёт боевого преимущества.",15,MUTED,true)
	var controls=_v(body,7)
	controls.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_text(controls,"Каталог обликов",27,GOLD)
	var tab_bar=_panel(controls,OBSIDIAN,Color("3b4851"),5)
	var tabs=_h(tab_bar,6)
	for slot in COSMETIC_SLOTS:
		var b=_button(tabs,str(COSMETIC_SLOTS[slot]),func():wardrobe_slot=slot;_render_center(true),0,41,TEAL)
		_nav_skin(b)
		b.add_theme_font_size_override("font_size",15)
		b.size_flags_horizontal=Control.SIZE_EXPAND_FILL;b.toggle_mode=true;b.set_pressed_no_signal(slot==wardrobe_slot)
	var grid=GridContainer.new();grid.columns=3;grid.add_theme_constant_override("h_separation",7);grid.add_theme_constant_override("v_separation",7);controls.add_child(grid)
	# The catalogue hydrates an unlock cache and legacy defaults. View it on
	# a deep copy; the canonical equip action still checks and saves itself.
	var catalog=Economy.cosmetics_catalog(p.duplicate(true))
	if wardrobe_slot=="weapon_skin":_text(controls,"Образцы эффектов. Свет реального оружия определяется заточкой; второй клинок не добавляется.",14,MUTED,true)
	for item in catalog:
		if str(item.get("slot",""))!=wardrobe_slot:continue
		var unlocked=bool(item.get("unlocked",false))
		var equipped=bool(item.get("equipped",false))
		var hidden_reason:String=_wardrobe_hidden_reason(p,item)
		var hidden:bool=not hidden_reason.is_empty()
		var color=Color.from_string(str(item.get("color","#5ce4ed")),TEAL)
		# Neutral «Без …» catalog entries have a transparent/black accent; the
		# native UI title must remain legible on its dark backing.
		if color.a<.5 or color.get_luminance()<.16:color=TEAL
		var card=_panel(grid,Color("26343d") if equipped else Color("1d2a36"),GOLD if equipped else Color("40505a"),8)
		card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		card.set_meta("wardrobe_catalog_id",str(item.get("id","")))
		var v=_v(card,5)
		var row=_h(v,8)
		var sample=_panel(row,Color("10151d"),Color("40505a"),4)
		sample.custom_minimum_size.x=108
		var art=_v(sample,2)
		var layer:Texture2D=null
		if str(item.get("style","none"))!="none" and Art!=null:
			# Direct render of the real catalog sample, not a fictional
			# equipped actor. Weapon artwork is an independent specimen.
			var catalog_visuals:Dictionary={}
			catalog_visuals[wardrobe_slot]=item
			layer=Art._cosmetic_layer(catalog_visuals,wardrobe_slot,192)
		var thumb=_texture(art,layer,100,86)
		thumb.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		thumb.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
		thumb.set_meta("wardrobe_sample",str(item.get("id","")))
		thumb.set_meta("wardrobe_sample_asset",layer!=null)
		if layer==null:
			var neutral=_label("—" if str(item.get("style","none"))=="none" else "Нет изображения",15,MUTED,true)
			neutral.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			neutral.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;neutral.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
			neutral.mouse_filter=Control.MOUSE_FILTER_IGNORE
			thumb.add_child(neutral)
		var sample_caption=_text(art,"ОБРАЗЕЦ",13,MUTED);sample_caption.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		var info=_v(row,4);info.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var display_name:String=str(item.get("name","Облик"))
		var builtin_neutral:bool=wardrobe_slot=="wing" and str(item.get("style","none"))=="none" and Art!=null and Art._baked_wings(p)
		if builtin_neutral:display_name="Без дополнительных крыльев"
		var cosmetic_title=_text(info,display_name,18,color if unlocked else IVORY,true)
		cosmetic_title.set_meta("wardrobe_title",str(item.get("id","")))
		var actual_status:String="ВЫБРАНО" if equipped else "ДОСТУПНО" if unlocked else "НЕ ОТКРЫТО"
		if hidden and unlocked:actual_status="ВЫБРАНО · НЕ ОТОБРАЖАЕТСЯ" if equipped else "ДОСТУПНО · НЕ ОТОБРАЖАЕТСЯ"
		var state=_text(info,actual_status,13,TEAL if equipped else GREEN if unlocked and not hidden else MUTED,true)
		state.set_meta("wardrobe_actual_status",str(item.get("id","")))
		if int(item.get("prestige",0))>0:_text(info,"Престиж: %d" % item.get("prestige",0),15,GOLD)
		_text(v,str(item.get("requirement","")),14,GREEN if unlocked else MUTED,true)
		if hidden:
			_text(v,hidden_reason,13,MUTED,true).set_meta("wardrobe_hidden_reason",str(item.get("id","")))
		elif builtin_neutral:
			_text(v,"Встроенные крылья комплекта остаются.",13,MUTED,true)
		var select_title:String="Выбрано" if equipped else ("Сохранить выбор" if hidden else "Надеть") if unlocked else "Не получено"
		var select=_timed_button("equip_cosmetic",v,select_title,func():_action("equip_cosmetic",[str(item.get("slot","")),str(item.get("id",""))]),0,38,TEAL)
		select.set_meta("wardrobe_select_id",str(item.get("id","")))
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
	commerce_ui._screen_packs()

func _screen_shop() -> void:
	commerce_ui._screen_shop()

func _screen_donation() -> void:
	commerce_ui._screen_donation()

func _screen_vip() -> void:
	commerce_ui._screen_vip()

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
	active_battle_meter=null
	_text(center,str(battle_result.get("title","Сражение")),27,GOLD,true)
	var commands = _h(center,5)
	var speed_buttons: Dictionary = {}
	# Completed, non-interactive replay only; never change the world clock.
	for speed in [1,2,4,8,16]:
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
	if bool(battle_result.get("mass_mode",false)):
		var plates=_button(commands,"Имена +" if not battle_nameplates_detailed else "Имена −",func():
			battle_nameplates_detailed=not battle_nameplates_detailed
			if is_instance_valid(active_battle):active_battle.set_mass_nameplates_detailed(battle_nameplates_detailed)
		,104,37,TEAL)
		plates.toggle_mode=true;plates.set_pressed_no_signal(battle_nameplates_detailed)
		plates.toggled.connect(func(on):plates.text="Имена −" if on else "Имена +")
		plates.tooltip_text="Компактные или подробные подписи. Наведите на бойца для всех сведений."
	var meter_toggle = _button(commands,"Показатели",func():
		battle_meter_visible=not battle_meter_visible
		if is_instance_valid(active_battle_meter):active_battle_meter.visible=battle_meter_visible
	,135,37,TEAL)
	var back = _button(commands,"‹ Вернуться",func():_go(battle_return),128,37)
	var sc = load("res://scripts/battle_view.gd") if ResourceLoader.exists("res://scripts/battle_view.gd") else null
	if battle_result.get("manual_completed",false) or battle_result.get("ui_replay_complete",false):
		_scene_banner("arena","Сражение завершено","Результат боя уже применён в мире.",250)
		rep.disabled=_timing_blocked("repeat_battle")
		skip.disabled=true
		active_battle_meter=BattleMetrics.make(center,battle_result,not battle_result.get("events",[]).is_empty())
		if is_instance_valid(active_battle_meter):
			active_battle_meter.visible=battle_meter_visible
			BattleMetrics.displayed(active_battle_meter,battle_result,battle_result.get("events",[]).size(),true)
		else:meter_toggle.disabled=true
		_render_battle_result()
	elif sc!=null:
		active_battle=sc.new()
		active_battle.custom_minimum_size.y=680
		active_battle.size_flags_vertical=Control.SIZE_EXPAND_FILL
		active_battle.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var replay_row=_h(center,7)
		replay_row.size_flags_vertical=Control.SIZE_EXPAND_FILL
		replay_row.add_child(active_battle)
		active_battle_meter=BattleMetrics.make_dock(replay_row,center,battle_result,not battle_result.get("events",[]).is_empty())
		if is_instance_valid(active_battle_meter):
			active_battle_meter.visible=battle_meter_visible
			var bound_meter=active_battle_meter
			var bound_result=battle_result
			active_battle.visible_events_changed.connect(func(count:int,terminal:bool):
				if is_instance_valid(bound_meter) and bound_meter==active_battle_meter:BattleMetrics.displayed(bound_meter,bound_result,count,terminal)
			)
		else:meter_toggle.disabled=true
		if bool(battle_result.get("mass_mode",false)):
			active_battle.set_actor_presentation(MassPresentation.build(game,battle_result.get("initial_units",[])))
			active_battle.set_mass_nameplates_detailed(battle_nameplates_detailed)
			if is_instance_valid(active_battle_meter):active_battle_meter.set_mass_compact(true)
		active_battle.set_speed(float(battle_speed))
		var instance=active_battle
		active_battle.finished.connect(func():
			if not is_instance_valid(instance) or instance!=active_battle or current_tab!="battle": return
			rep.disabled=_timing_blocked("repeat_battle")
			skip.disabled=true
			_render_battle_result()
		)
		active_battle.play(battle_result)
	else:
		_scene_banner("arena","Сражение завершено","Результат рассчитан единым боевым движком.",280)
		rep.disabled=_timing_blocked("repeat_battle")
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
				l.size_flags_horizontal=Control.SIZE_EXPAND_FILL
				l.tooltip_text=_item_details(it)
	if battle_result.has("summary"):_text(v,str(battle_result.get("summary","")),17,IVORY,true)
	if _has_scoreboard(battle_result):
		_button(v,"ИТОГОВАЯ ТАБЛИЦА · урон, щиты, лечение, контроль и MVP",func():_show_scoreboard(battle_result),0,45,TEAL)
	if game.has_method("battle_report_archive"):_button(v,"Подробный архив боя",func():_open_battle_reports(str(battle_result.get("canonical_job_id",""))),0,39,TEAL)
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
