extends PanelContainer
## Optional standalone report browser. No Game, live actors, reward or save
## access. Caller supplies an authorized archive/viewer from the same world.
## UI never synthesizes missing stats or reruns a battle.
signal close_requested
const Report=preload("res://scripts/battle_report.gd")
const Present=preload("res://scripts/battle_stats_presenter.gd")
const GOLD=Color("d8ac69")
const TITLE_FONT:Font=preload("res://assets/fonts/NotoSerif-Bold.ttf")
const IVORY=Color("e6e0d0")
const MUTED=Color("9baab5")
const TEAL=Color("69bfc4")
const GREEN=Color("9cd09b")
const RED=Color("d77772")
const BACK=Color("10151d")
const PANEL=Color("17222d")
const INNER=Color("1d2a36")
const EDGE=Color("52606b")
const BRONZE=Color("766044")
const CLASS_NAMES={"warrior":"Воин","assassin":"Убийца","mage":"Маг","berserker":"Берсерк","archer":"Лучник"}
const MODE_NAMES={"dungeon":"Подземелье","tower":"Башня","boss":"Мировой босс","arena":"Арена 1×1","party_dungeon":"Групповое подземелье","team_arena_2v2":"Арена 2×2","team_arena_5v5":"Арена 5×5","guild_raid":"Гильдейский рейд","guild_war":"Война гильдий","guild_mass_war":"Война 30×30"}
const ROLE_NAMES={"active":"Активно","passive":"Защита","encounter":"Противник"}
const STATUS_NAMES={"recorded":"Подробная запись","silent":"Без записи событий","unavailable":"События недоступны","not_retained":"Запись не сохранялась","storage_limit":"Запись превышала лимит","archive_retention":"Сохранена только сводка"}
const METRIC_NAMES={"damage":"Урон по HP","damage_taken":"Получено урона","shield_absorbed":"Поглощено щитом","shield_damage":"Урон по щиту","shield_granted":"Создано щитов","armor_prevented":"Предотвращено бронёй","overkill":"Избыточный урон","healing":"Восстановлено HP","lifesteal_healed":"Вампиризм","heals":"Восстановлений","attacks":"Попыток атак","hits":"Попаданий","misses":"Промахов","dodges":"Уклонений","crits":"Критических атак","crit_damage":"Критический урон","cc_applied":"Контроль наложен","cc_turns":"Ходов контроля","cc_received":"Получено контроля","bleeds":"Кровотечений","burns":"Горений","withers":"Ослаблений","turns":"Ходов","turns_skipped":"Пропущено ходов","actions":"Действий","kills":"Добиваний","deaths":"Смертей","rage_gained":"Ярость накоплена","rage_spent":"Ярость потрачена","cleave_hits":"Попаданий рассечения","cleave_damage":"Урон рассечения","marks_applied":"Прицелов установлено","marks_consumed":"Прицелов израсходовано","volley_hits":"Попаданий града стрел","volley_damage":"Урон града стрел"}
const METRIC_SECTIONS=[["НАНЕСЕНИЕ УРОНА",["damage","shield_damage","attacks","hits","misses","crits","crit_damage","overkill","kills"]],["ЗАЩИТА И ВОССТАНОВЛЕНИЕ",["damage_taken","shield_absorbed","shield_granted","armor_prevented","healing","lifesteal_healed","heals","dodges","deaths"]],["КОНТРОЛЬ И ТЕМП",["cc_applied","cc_turns","cc_received","turns","turns_skipped","actions","bleeds","burns","withers"]],["КЛАССОВЫЕ ДЕЙСТВИЯ",["rage_gained","rage_spent","cleave_hits","cleave_damage","marks_applied","marks_consumed","volley_hits","volley_damage"]]]
const EXTRA_NAMES={"dps":"DPS по HP","tanking":"Принято HP + щит","share":"Доля урона стороны","gear_score":"GS в начале","level":"Уровень в начале"}
const SORT_KEYS=["damage","dps","tanking","shield_absorbed","damage_taken","armor_prevented","lifesteal_healed","cc_turns","turns","kills","hits","crit_damage","share"]
const TABLE_METRICS=["damage","dps","tanking","shield_absorbed","cc_turns","share"]
const SHORT_NAMES={"damage":"Урон HP","dps":"DPS","tanking":"Принято","shield_absorbed":"Щит","cc_turns":"Контр.","share":"Доля","damage_taken":"Урон получ.","armor_prevented":"Броня","lifesteal_healed":"Вамп.","turns":"Ходы","kills":"Добив.","hits":"Попад.","crit_damage":"Крит. урон"}
const ROLE_KEYS=["all","active","passive"]

var _archive:Dictionary={}
var _actor_id:String=""
var _all_history:Array=[]
var _visible_history:Array=[]
var _mode_keys:Array=["all"]
var _role_filter:String="all"
var _mode_filter:String="all"
var _report:Dictionary={}
var _selected_id:String=""
var _side_filter:int=-1
var _sort_key:String="damage"
var _query:String=""
var _visible_roster:Array=[]
var _selected_actor:Dictionary={}
var _compare_id:String=""
var _compare_ids:Array=[]
var _last_replay:Dictionary={}
var _replay_index:int=-1
var _slider_dragging:bool=false
var _seek_generation:int=0
var _suppress:bool=false
var _built:bool=false

var top_bar:HBoxContainer
var body:HBoxContainer
var history_card:PanelContainer
var history_list:ItemList
var history_count:Label
var role_option:OptionButton
var mode_option:OptionButton
var archive_note:Label
var main_card:PanelContainer
var result_title:Label
var result_meta:Label
var result_badge:Label
var result_stamp:Label
var detail_tabs:TabContainer
var team_cards:Array=[]
var team_texts:Array=[]
var team_health:Array=[]
var team_labels:Array=[]
var side_option:OptionButton
var sort_option:OptionButton
var search_box:LineEdit
var inspector_button:Button
var roster_tree:Tree
var roster_count:Label
var detail_title:Label
var detail_meta:Label
var detail_sections:VBoxContainer
var detail_scroll:ScrollContainer
var compare_option:OptionButton
var only_actor_events:CheckButton
var replay_notice:Label
var replay_nav:HBoxContainer
var seek_slider:HSlider
var previous_button:Button
var next_button:Button
var first_button:Button
var final_button:Button
var event_label:Label
var event_text:Label
var event_evidence:Label
var replay_team:Label
var replay_tree:Tree
var replay_observation:Label

func _ready()->void:
	_build()
func _box(bg:Color,edge:Color=EDGE,padding:int=7)->StyleBoxFlat:
	var st:=StyleBoxFlat.new();st.bg_color=bg;st.border_color=edge
	st.set_border_width_all(1);st.set_corner_radius_all(4)
	st.content_margin_left=padding;st.content_margin_right=padding;st.content_margin_top=padding;st.content_margin_bottom=padding
	return st
func _scheme()->Theme:
	var t:=Theme.new();t.default_font_size=15
	for cls in ["Button","OptionButton"]:
		t.set_color("font_color",cls,IVORY);t.set_color("font_hover_color",cls,IVORY);t.set_color("font_pressed_color",cls,GOLD);t.set_color("font_disabled_color",cls,MUTED.darkened(0.35))
		t.set_stylebox("normal",cls,_box(Color("202e38"),EDGE,7));t.set_stylebox("hover",cls,_box(Color("2a3b46"),TEAL,7));t.set_stylebox("pressed",cls,_box(Color("2a3940"),GOLD,7));t.set_stylebox("disabled",cls,_box(INNER,Color("26343b"),7))
		var focus:=_box(Color.TRANSPARENT,GOLD,7);focus.draw_center=false;t.set_stylebox("focus",cls,focus)
	for cls in ["Tree","ItemList"]:
		t.set_color("font_color",cls,IVORY);t.set_color("font_selected_color",cls,IVORY)
		t.set_stylebox("panel",cls,_box(INNER,Color("34454e"),3));t.set_stylebox("selected",cls,_box(Color("2a3e48"),TEAL,2));t.set_stylebox("selected_focus",cls,_box(Color("304650"),TEAL,2))
		t.set_constant("v_separation",cls,5)
	t.set_stylebox("title_button_normal","Tree",_box(Color("283742"),Color("43545a"),3))
	t.set_color("title_button_color","Tree",GOLD);t.set_font_size("title_button_font_size","Tree",14)
	t.set_stylebox("panel","TabContainer",_box(INNER,Color("33464f"),10))
	t.set_stylebox("tab_selected","TabContainer",_box(Color("293b43"),GOLD,8))
	t.set_stylebox("tab_unselected","TabContainer",_box(PANEL,Color("33444c"),8))
	t.set_color("font_selected_color","TabContainer",GOLD);t.set_color("font_unselected_color","TabContainer",MUTED)
	t.set_stylebox("normal","LineEdit",_box(INNER,EDGE,6));t.set_color("font_color","LineEdit",IVORY);t.set_color("font_placeholder_color","LineEdit",MUTED)
	return t
func _v(parent:Node,gap:int=8)->VBoxContainer:
	var v:=VBoxContainer.new();v.add_theme_constant_override("separation",gap);parent.add_child(v)
	v.size_flags_horizontal=Control.SIZE_EXPAND_FILL;v.size_flags_vertical=Control.SIZE_EXPAND_FILL;return v
func _h(parent:Node,gap:int=8)->HBoxContainer:
	var h:=HBoxContainer.new();h.add_theme_constant_override("separation",gap);parent.add_child(h)
	h.size_flags_horizontal=Control.SIZE_EXPAND_FILL;return h
func _label(parent:Node,text:String="",sz:int=15,color:Color=IVORY,wrap:bool=false)->Label:
	var l:=Label.new();l.text=text;l.add_theme_font_size_override("font_size",sz);l.add_theme_color_override("font_color",color);parent.add_child(l)
	l.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if wrap:l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	else:l.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;l.clip_text=true
	return l
func _button(parent:Node,text:String,fn:Callable,min_width:int=0)->Button:
	var b:=Button.new();b.text=text;b.custom_minimum_size=Vector2(min_width,36);parent.add_child(b);b.pressed.connect(fn);return b
func _option(parent:Node,min_width:int=0)->OptionButton:
	var b:=OptionButton.new();b.custom_minimum_size=Vector2(min_width,36);parent.add_child(b);return b
func _card(parent:Node,bg:Color=PANEL,edge:Color=EDGE,pad:int=10)->PanelContainer:
	var p:=PanelContainer.new();p.add_theme_stylebox_override("panel",_box(bg,edge,pad));parent.add_child(p);p.size_flags_horizontal=Control.SIZE_EXPAND_FILL;return p
func _clear(node:Node)->void:
	for child in node.get_children():node.remove_child(child);child.queue_free()
func _tree(parent:Node,titles:Array,widths:Array,expand_columns:Array)->Tree:
	var t:=Tree.new();t.columns=titles.size();t.column_titles_visible=true;t.hide_root=true;t.select_mode=Tree.SELECT_ROW
	t.size_flags_horizontal=Control.SIZE_EXPAND_FILL;t.size_flags_vertical=Control.SIZE_EXPAND_FILL;t.custom_minimum_size.y=120
	for i in titles.size():
		t.set_column_title(i,titles[i]);t.set_column_custom_minimum_width(i,int(widths[i]));t.set_column_expand(i,i in expand_columns)
	parent.add_child(t);return t
func _build()->void:
	if _built:return
	_built=true;theme=_scheme();add_theme_stylebox_override("panel",_box(BACK,Color("46535a"),12))
	custom_minimum_size=Vector2(890,510)
	var outer:=_v(self,8)
	top_bar=_h(outer,10);top_bar.name="ReportHeader"
	var title_col:=_v(top_bar,1)
	_label(title_col,"БОЕВОЙ АРХИВ  ·  РУБЕЖ",13,GOLD)
	_label(title_col,"Отчёты и повторы боёв",26,IVORY).add_theme_font_override("font",TITLE_FONT)
	var close:Button=_button(top_bar,"Закрыть  ×",func():close_requested.emit(),118);close.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	body=_h(outer,10);body.name="ReportBody";body.size_flags_vertical=Control.SIZE_EXPAND_FILL
	history_card=_card(body,PANEL,EDGE,9);history_card.name="HistoryCard";history_card.custom_minimum_size.x=238;history_card.size_flags_horizontal=Control.SIZE_FILL;history_card.size_flags_vertical=Control.SIZE_EXPAND_FILL
	resized.connect(_responsive_history)
	var history_v:=_v(history_card,7)
	_label(history_v,"История",20,GOLD).add_theme_font_override("font",TITLE_FONT)
	history_count=_label(history_v,"",14,MUTED)
	role_option=_option(history_v);role_option.name="RoleFilter"
	for name_text in ["Все участия","Активные бои","Пассивная защита"]:role_option.add_item(name_text)
	role_option.item_selected.connect(func(i):set_role_filter(ROLE_KEYS[i]))
	mode_option=_option(history_v);mode_option.name="ModeFilter"
	mode_option.item_selected.connect(func(i):
		if i in range(_mode_keys.size()):set_mode_filter(str(_mode_keys[i])))
	history_list=ItemList.new();history_list.name="HistoryList";history_list.size_flags_horizontal=Control.SIZE_EXPAND_FILL;history_list.size_flags_vertical=Control.SIZE_EXPAND_FILL
	history_list.custom_minimum_size.y=110;history_list.auto_height=false;history_v.add_child(history_list)
	history_list.item_selected.connect(func(i):
		if not _suppress and i in range(_visible_history.size()):select_receipt(str(_visible_history[i]["receipt"])))
	archive_note=_label(history_v,"Только сохранённые состоявшиеся бои.",13,MUTED,true)
	main_card=_card(body,PANEL,BRONZE,10);main_card.name="ReportContent";main_card.size_flags_vertical=Control.SIZE_EXPAND_FILL
	var content:=_v(main_card,7);var head:=_h(content,8);head.name="SelectionHeader"
	var hleft:=_v(head,1)
	result_title=_label(hleft,"Нет выбранного боя",22,IVORY)
	result_title.add_theme_font_override("font",TITLE_FONT)
	result_meta=_label(hleft,"",14,MUTED)
	var hright:=_v(head,1);hright.size_flags_horizontal=Control.SIZE_SHRINK_END;hright.custom_minimum_size.x=190
	result_badge=_label(hright,"",20,GOLD);result_badge.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	result_stamp=_label(hright,"",13,MUTED);result_stamp.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	detail_tabs=TabContainer.new();detail_tabs.name="ReportTabs";detail_tabs.size_flags_horizontal=Control.SIZE_EXPAND_FILL;detail_tabs.size_flags_vertical=Control.SIZE_EXPAND_FILL;content.add_child(detail_tabs)
	var summary:=VBoxContainer.new();summary.name="Сводка и состав";summary.add_theme_constant_override("separation",7);detail_tabs.add_child(summary)
	var cards:=_h(summary,8);cards.name="TeamCards"
	for side in 2:
		var team:=_card(cards,INNER,TEAL.darkened(0.45) if side==0 else RED.darkened(0.45),9);team_cards.append(team)
		var tv:=_v(team,2)
		team_labels.append(_label(tv,"Сторона I" if side==0 else "Сторона II",17,TEAL if side==0 else RED))
		team_texts.append(_label(tv,"",14,IVORY,true))
		var gauge:=ProgressBar.new();gauge.max_value=1.0;gauge.show_percentage=false;gauge.custom_minimum_size.y=5;gauge.mouse_filter=Control.MOUSE_FILTER_IGNORE
		gauge.add_theme_stylebox_override("background",_box(Color("10151d"),Color.TRANSPARENT,0))
		gauge.add_theme_stylebox_override("fill",_box(TEAL if side==0 else RED,Color.TRANSPARENT,0));tv.add_child(gauge);team_health.append(gauge)
	var filters:=_h(summary,6);filters.name="RosterFilters"
	side_option=_option(filters,114);side_option.name="SideFilter"
	for name_text in ["Все стороны","Сторона I","Сторона II"]:side_option.add_item(name_text)
	side_option.item_selected.connect(func(i):set_side_filter(i-1))
	sort_option=_option(filters,153);sort_option.name="MetricFilter"
	for k in SORT_KEYS:sort_option.add_item(_metric_name(k))
	sort_option.item_selected.connect(func(i):
		if i in range(SORT_KEYS.size()):set_sort_metric(str(SORT_KEYS[i])))
	search_box=LineEdit.new();search_box.name="ActorSearch";search_box.placeholder_text="Поиск бойца";search_box.custom_minimum_size=Vector2(90,36);search_box.size_flags_horizontal=Control.SIZE_EXPAND_FILL;filters.add_child(search_box)
	search_box.text_changed.connect(func(value):set_query(value))
	inspector_button=_button(filters,"Показатели ›",func():detail_tabs.current_tab=1,130)
	roster_count=_label(summary,"",13,MUTED)
	roster_tree=_tree(summary,["Боец","Стор.","Роль","Урон HP","DPS","Принято","Щит","Контр.","Доля"],[150,43,70,78,67,78,70,62,66],[0,3,4,5,6,7,8]);roster_tree.name="RosterTable"
	roster_tree.item_selected.connect(func():
		if _suppress:return
		var item:=roster_tree.get_selected()
		if item!=null:_select_actor(str(item.get_metadata(0))))
	roster_tree.item_activated.connect(func():
		if not _selected_actor.is_empty():detail_tabs.current_tab=1)
	var detail:=VBoxContainer.new();detail.name="Показатели бойца";detail.add_theme_constant_override("separation",7);detail_tabs.add_child(detail)
	detail_title=_label(detail,"Выберите бойца в составе.",22,GOLD)
	detail_meta=_label(detail,"",15,MUTED,true)
	var choice:=_h(detail,7)
	_label(choice,"Сравнить с бойцом из этого боя",14,TEAL)
	compare_option=_option(choice,200);compare_option.name="CompareFighter";compare_option.size_flags_horizontal=Control.SIZE_EXPAND_FILL;compare_option.clip_text=true
	compare_option.item_selected.connect(func(i):
		if i in range(_compare_ids.size()):set_comparison(str(_compare_ids[i])))
	detail_scroll=ScrollContainer.new();detail_scroll.name="DetailScroll";detail_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;detail_scroll.size_flags_horizontal=Control.SIZE_EXPAND_FILL;detail_scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL;detail.add_child(detail_scroll)
	detail_sections=_v(detail_scroll,8)
	var replay:=VBoxContainer.new();replay.name="Повтор боя";replay.add_theme_constant_override("separation",7);detail_tabs.add_child(replay)
	replay_notice=_label(replay,"Подробная запись недоступна.",15,MUTED,true)
	replay_nav=_h(replay,5);replay_nav.name="ReplaySeek"
	first_button=_button(replay_nav,"Начало",func():seek_event(-1),75)
	previous_button=_button(replay_nav,"‹",func():_step_replay(-1),40)
	seek_slider=HSlider.new();seek_slider.name="TimelineSlider";seek_slider.min_value=-1;seek_slider.max_value=0;seek_slider.step=1;seek_slider.custom_minimum_size=Vector2(120,35);seek_slider.size_flags_horizontal=Control.SIZE_EXPAND_FILL;seek_slider.size_flags_vertical=Control.SIZE_SHRINK_CENTER;replay_nav.add_child(seek_slider)
	seek_slider.drag_started.connect(func():_slider_dragging=true)
	seek_slider.drag_ended.connect(func(changed):
		_slider_dragging=false
		if changed:seek_event(roundi(seek_slider.value)))
	seek_slider.value_changed.connect(func(value):
		if _suppress or _slider_dragging:return
		_seek_generation+=1;_deferred_seek.call_deferred(roundi(value),_seek_generation))
	next_button=_button(replay_nav,"›",func():_step_replay(1),40)
	final_button=_button(replay_nav,"Итог",func():seek_event(_event_count()),75)
	only_actor_events=CheckButton.new();only_actor_events.name="ActorEventFilter";only_actor_events.text="Листать события выбранного бойца";replay.add_child(only_actor_events)
	event_label=_label(replay,"",17,GOLD)
	event_text=_label(replay,"",16,IVORY,true)
	event_evidence=_label(replay,"",14,GOLD,true)
	replay_team=_label(replay,"",14,TEAL,true)
	replay_observation=_label(replay,"",13,MUTED,true)
	replay_tree=_tree(replay,["Боец","Стор.","HP","Щит","Эффекты","Наблюдение"],[150,45,105,68,170,135],[0,2,4,5]);replay_tree.name="ReplayRoster"
	_render_empty("Выберите сохранённый бой.")

# Externally authorized archive and actor only. No NPC lookup or implicit
# access to other participant histories. The selected receipt must occur
# in this actor's actual Report.history, not simply exist in the archive.
func _responsive_history()->void:
	if is_instance_valid(history_card):history_card.custom_minimum_size.x=clampf(size.x*0.16,238.0,320.0)

func configure(archive:Dictionary,actor_id:String,preferred_receipt:String="")->bool:
	_build()
	var history:Dictionary=Report.history(archive,actor_id)
	if not history.get("ok",false):
		_archive={};_actor_id="";_all_history=[];_visible_history=[];history_list.clear()
		_render_empty("Архив отчётов недоступен или повреждён.")
		return false
	_archive=archive.duplicate(true);_actor_id=actor_id;_all_history=[]
	_all_history.append_array(history["active"]);_all_history.append_array(history["passive"])
	_all_history.sort_custom(func(a,b):
		if a["end_ms"]!=b["end_ms"]:return int(a["end_ms"])>int(b["end_ms"])
		return _receipt_seq(str(a["receipt"]))>_receipt_seq(str(b["receipt"])))
	_role_filter="all";_mode_filter="all";_mode_keys=["all"]
	for row in _all_history:
		if not row["kind"] in _mode_keys:_mode_keys.append(row["kind"])
	_suppress=true;role_option.select(0);mode_option.clear();mode_option.add_item("Все режимы")
	for kind in _mode_keys.slice(1):mode_option.add_item(_mode_name(str(kind)))
	mode_option.select(0);_suppress=false
	var evicted:int=int(history["evicted_reports"])
	archive_note.text="Сохранённые записи, не вся карьера. %d старых отчётов удалено."%evicted if evicted>0 else "Только сохранённые состоявшиеся бои. Нет новых наград за просмотр."
	_selected_id=""
	_refilter(preferred_receipt,not preferred_receipt.is_empty())
	return true
func _receipt_seq(id:String)->int:return Report._receipt_id(id)
func _mode_name(k:String)->String:return str(MODE_NAMES.get(k,k))
func _role_name(k:String)->String:return str(ROLE_NAMES.get(k,"—"))
func _metric_name(key:String)->String:return str(EXTRA_NAMES.get(key,METRIC_NAMES.get(key,key)))
func _value(row:Dictionary,key:String)->Variant:
	var total:Variant=null
	if _report.has("aggregate") and row.get("side") in [0,1]:total=Present.counter(_report["aggregate"]["teams"][int(row["side"])],"damage")
	return Present.metric(row,key,int(_report.get("duration_ms",-1)),total)
func _metric(metrics:Dictionary,key:String)->String:return Present.formatted(Present.metric(metrics,key),key)
func _display_metric(row:Dictionary,key:String)->String:return Present.formatted(_value(row,key),key)
func _fmt(n:int)->String:
	var s:String=str(n);var out:String=""
	for i in s.length():
		if i>0 and (s.length()-i)%3==0:out+=" "
		out+=s[i]
	return out
func _seconds(ms:int)->String:return ("%.3f с"% (float(ms)/1000.0)).replace(".",",")
func _clock(ms:int)->String:
	var total:int=floori(float(ms)/60000.0);return "Мир +%d:%02d"%[floori(float(total)/60.0),total%60]
func _can_select(id:String)->bool:
	for row in _visible_history:
		if str(row["receipt"])==id:return true
	return false
func set_role_filter(role:String)->bool:
	if not role in ROLE_KEYS:return false
	_role_filter=role;_suppress=true;role_option.select(ROLE_KEYS.find(role));_suppress=false;_refilter(_selected_id);return true
func set_mode_filter(mode:String)->bool:
	if not mode in _mode_keys:return false
	_mode_filter=mode;_suppress=true;mode_option.select(_mode_keys.find(mode));_suppress=false;_refilter(_selected_id);return true
func _refilter(preferred:String="",strict_preferred:bool=false)->void:
	_visible_history=[]
	for row in _all_history:
		if _role_filter!="all" and row["role"]!=_role_filter:continue
		if _mode_filter!="all" and row["kind"]!=_mode_filter:continue
		_visible_history.append(row)
	_suppress=true;history_list.clear()
	for i in _visible_history.size():
		var row:Dictionary=_visible_history[i]
		var prefix:String="Победа" if row["won"] else "Поражение"
		var index:int=history_list.add_item("%s · %s · %s"%[prefix,_mode_name(str(row["kind"])),_role_name(str(row["role"]))])
		history_list.set_item_custom_fg_color(index,GREEN if row["won"] else RED)
		history_list.set_item_tooltip(index,"%s · %s\n%s · %s\n%s"%[_mode_name(str(row["kind"])),_role_name(str(row["role"])),_clock(int(row["end_ms"])),_seconds(int(row["duration_ms"])),STATUS_NAMES.get(row["replay_status"],"Запись недоступна")])
		history_list.set_item_metadata(index,row["receipt"])
	history_count.text="%d из %d отчётов"%[_visible_history.size(),_all_history.size()];_suppress=false
	if strict_preferred and not _can_select(preferred):
		_render_empty("Запрошенный бой не сохранён. Выберите другой доступный отчёт.");return
	if _visible_history.is_empty():_render_empty("Нет сохранённых боёв по этому фильтру.");return
	var id:String=preferred if _can_select(preferred) else str(_visible_history[0]["receipt"])
	select_receipt(id)
func select_receipt(id:String)->bool:
	if not _can_select(id):return false
	var result:Dictionary=Report.report_for_receipt(_archive,id)
	if not result.get("ok",false):_render_empty("Этот отчёт недоступен.");return false
	_report=result["report"];_selected_id=id;_selected_actor={};_compare_id=""
	_suppress=true
	for i in _visible_history.size():
		if _visible_history[i]["receipt"]==id:history_list.select(i);break
	_suppress=false
	_render_selection()
	return true
func _render_empty(message:String)->void:
	_report={};_selected_id="";_selected_actor={};_visible_roster=[];_last_replay={};_replay_index=-1
	if not _built:return
	result_title.text="Нет выбранного боя";result_meta.text=message;result_badge.text="";result_stamp.text=""
	for i in team_texts.size():
		team_texts[i].text="Нет данных."
		team_health[i].hide()
	roster_tree.clear();roster_count.text=message;inspector_button.disabled=true
	detail_title.text="Нет данных бойца";detail_meta.text=message;compare_option.clear();compare_option.disabled=true;_compare_ids=[];_compare_id="";_clear(detail_sections)
	detail_tabs.current_tab=0;_reset_replay("Ни одного сохранённого события.",false)
func _viewer_row()->Dictionary:
	for row in _report.get("aggregate",{}).get("actors",[]):
		if str(row["id"])==_actor_id:return row
	return {}
func _render_selection()->void:
	var a:Dictionary=_report["aggregate"];var viewer:Dictionary=_viewer_row()
	result_title.text=_mode_name(str(_report["kind"]))+"  ·  "+_role_name(str(viewer.get("role","")))
	result_meta.text="%d ходов · бой %s · ожидание решения %s"%[a["rounds"],_seconds(int(_report["duration_ms"])),_seconds(int(_report["manual_wait_ms"]))]
	result_meta.tooltip_text="Инициатива движка: %.6f. Приведено фактическое боевое время и отдельно ожидание решения."%float(a["initiative_duration"])
	result_badge.text="ПОБЕДА" if viewer.get("won",false) else "ПОРАЖЕНИЕ"
	result_badge.add_theme_color_override("font_color",GREEN if viewer.get("won",false) else RED)
	result_stamp.text=_clock(int(_report["end_ms"]))+(" · сдача" if a["forfeit"] else "")
	for i in 2:
		var team:Dictionary=a["teams"][i];var m:Dictionary=team["metrics"];var hp:Dictionary=team["final"]
		team_labels[i].text=("Сторона I" if i==0 else "Сторона II")+("  ·  победа" if team["won"] else "  ·  поражение")
		team_health[i].visible=hp["max_hp"]>0
		team_health[i].value=clampf(float(hp["hp"])/maxf(1.0,float(hp["max_hp"])),0.0,1.0)
		team_texts[i].text="%d бойцов  ·  HP %s / %s  ·  щит %s\nУрон HP %s  ·  DPS %s  ·  принято %s\nВампиризм %s  ·  контроль (ходы) %s"%[team["units"],_fmt(hp["hp"]),_fmt(hp["max_hp"]),_fmt(hp["shield"]),_metric(m,"damage"),_display_metric(team,"dps"),_display_metric(team,"tanking"),_metric(m,"lifesteal_healed"),_metric(m,"cc_turns")]
		team_texts[i].tooltip_text="DPS = урон по HP за каноническую секунду. Принято = урон по HP + поглощение щитом; броня отдельно."
	_side_filter=-1;_sort_key="damage";_query="";_suppress=true;side_option.select(0);sort_option.select(0);search_box.text="";_suppress=false
	_select_actor(_actor_id);_render_roster()
	detail_tabs.current_tab=0
	_reset_replay("",_report["timeline"]["status"]=="recorded")
	if _report["timeline"]["status"]=="recorded":seek_event(-1)

func set_side_filter(side:int)->bool:
	if not side in [-1,0,1]:return false
	_side_filter=side;_suppress=true;side_option.select(side+1);_suppress=false;_render_roster();return true
func set_sort_metric(key:String)->bool:
	if not key in SORT_KEYS:return false
	_sort_key=key;_suppress=true;sort_option.select(SORT_KEYS.find(key));_suppress=false;_render_roster();return true
func set_query(value:String)->void:
	_query=value.strip_edges().to_lower()
	if search_box.text!=value:_suppress=true;search_box.text=value;_suppress=false
	_render_roster()
func _render_roster()->void:
	_visible_roster=[];_suppress=true;roster_tree.clear();var parent:=roster_tree.create_item()
	for row in _report.get("aggregate",{}).get("actors",[]):
		if _side_filter>=0 and int(row["side"])!=_side_filter:continue
		var name_text:String=str(row.get("nick",row["id"]));var cls:String=str(CLASS_NAMES.get(row.get("class_id",""),""))
		if not _query.is_empty() and not _query in (name_text+" "+str(row["id"])+" "+cls).to_lower():continue
		_visible_roster.append(row)
	_visible_roster.sort_custom(func(a,b):
		var av:Variant=_value(a,_sort_key);var bv:Variant=_value(b,_sort_key)
		if (av==null)!=(bv==null):return av!=null
		if av!=null and bv!=null and av!=bv:return av>bv
		return int(a["index"])<int(b["index"]))
	var columns:Array=TABLE_METRICS.duplicate()
	if not _sort_key in columns:columns[-1]=_sort_key
	for j in columns.size():roster_tree.set_column_title(j+3,str(SHORT_NAMES.get(columns[j],columns[j])))
	var selected_visible:bool=false
	for row in _visible_roster:
		if row["id"]==_selected_actor.get("id",""):selected_visible=true;break
	if not selected_visible:_select_actor(str(_visible_roster[0]["id"]) if not _visible_roster.is_empty() else "")
	for row in _visible_roster:
		var item:=roster_tree.create_item(parent);var display:String=str(row.get("nick",row["id"]))
		var cls:String=str(CLASS_NAMES.get(row.get("class_id",""),row.get("class_id","")))
		item.set_text(0,display+" · "+cls);item.set_tooltip_text(0,display+" · "+cls+" · "+str(row["id"])+" · GS "+_display_metric(row,"gear_score"))
		if row["id"]==_actor_id:item.set_custom_color(0,GOLD)
		item.set_metadata(0,row["id"]);item.set_text(1,"I" if row["side"]==0 else "II");item.set_text(2,_role_name(str(row["role"])))
		item.set_custom_color(1,TEAL if row["side"]==0 else RED)
		for j in columns.size():
			var key:String=columns[j];item.set_text(j+3,_display_metric(row,key));item.set_text_alignment(j+3,HORIZONTAL_ALIGNMENT_RIGHT)
			if _value(row,key)==null:item.set_custom_color(j+3,MUTED)
			item.set_tooltip_text(j+3,_metric_name(key))
		if row["id"]==_selected_actor.get("id",""):item.select(0)
	roster_count.text="%d из %d бойцов  ·  — нет данных  ·  DPS по HP, принято = HP + щит"%[_visible_roster.size(),_report.get("aggregate",{}).get("actors",[]).size()]
	inspector_button.disabled=_selected_actor.is_empty();_suppress=false
func _select_actor(id:String)->void:
	_selected_actor={}
	for row in _report.get("aggregate",{}).get("actors",[]):
		if str(row["id"])==id:_selected_actor=row;break
	_render_inspector()
	if is_instance_valid(only_actor_events):
		only_actor_events.text="Листать события: "+str(_selected_actor.get("nick",_selected_actor.get("id","все")))
		if _selected_actor.is_empty():only_actor_events.set_pressed_no_signal(false)
func _render_inspector()->void:
	_clear(detail_sections)
	if _selected_actor.is_empty():
		detail_title.text="Выберите бойца в составе.";detail_meta.text="";compare_option.clear();compare_option.disabled=true;_compare_ids=[];inspector_button.disabled=true;return
	var a:Dictionary=_selected_actor;var m:Dictionary=a["metrics"]
	detail_title.text=str(a.get("nick",a["id"]))+"  ·  "+str(CLASS_NAMES.get(a.get("class_id",""),"—"))
	detail_meta.text="%s · %s · GS %s · ур. %s · HP %s → %s / %s · щит в конце %s"%[_role_name(str(a["role"])),("Победа" if a["won"] else "Поражение"),_display_metric(a,"gear_score"),_display_metric(a,"level"),_fmt(a["initial"]["hp"]),_fmt(a["final"]["hp"]),_fmt(a["final"]["max_hp"]),_fmt(a["final"]["shield"])]
	_render_comparison(a)
	for section in METRIC_SECTIONS:
		var found:Array=[]
		for key in section[1]:
			if m.has(key):found.append(key)
		if found.is_empty():continue
		var panel:=_card(detail_sections,PANEL,EDGE,8);var v:=_v(panel,4);_label(v,section[0],14,GOLD)
		var grid:=GridContainer.new();grid.columns=3;grid.add_theme_constant_override("h_separation",12);grid.add_theme_constant_override("v_separation",4);v.add_child(grid)
		for key in found:
			var cell:=_v(grid,1);_label(cell,str(METRIC_NAMES[key]),13,MUTED);_label(cell,_metric(m,key),20,IVORY)
	_label(detail_sections,"Показаны только фактически записанные показатели. Митигированный урон и контроль — итоговые счётчики движка, не расчёт из анимации.",13,MUTED,true)
	inspector_button.disabled=false
func set_comparison(id:String)->bool:
	if not id in _compare_ids:return false
	_compare_id=id;_render_inspector();return true
func _render_comparison(a:Dictionary)->void:
	var candidates:Array=[];_compare_ids=[];compare_option.clear()
	for row in _report["aggregate"]["actors"]:
		if row["id"]==a["id"]:continue
		candidates.append(row);_compare_ids.append(row["id"])
		compare_option.add_item(("I · " if row["side"]==0 else "II · ")+Present.identity(row))
	compare_option.disabled=candidates.is_empty()
	if candidates.is_empty():return
	if not _compare_id in _compare_ids:
		_compare_id=_actor_id if _actor_id in _compare_ids else str(_compare_ids[0])
		if a["id"]==_actor_id:
			for row in candidates:
				if row["side"]==a["side"]:_compare_id=row["id"];break
	var idx:int=_compare_ids.find(_compare_id);compare_option.select(idx)
	var b:Dictionary=candidates[idx];var panel:=_card(detail_sections,INNER,BRONZE,7);var v:=_v(panel,4)
	_label(v,"СРАВНЕНИЕ В ОДНОМ БОЮ",14,GOLD)
	var grid:=GridContainer.new();grid.columns=3;grid.add_theme_constant_override("h_separation",12);grid.add_theme_constant_override("v_separation",3);v.add_child(grid)
	_label(grid,"Показатель",13,MUTED);_label(grid,str(a.get("nick",a["id"])),15,GOLD);_label(grid,str(b.get("nick",b["id"])),15,TEAL)
	for key in ["gear_score","damage","dps","share","tanking","shield_absorbed","armor_prevented","cc_turns","lifesteal_healed"]:
		_label(grid,_metric_name(key),14,MUTED);_label(grid,_display_metric(a,key),16,IVORY);_label(grid,_display_metric(b,key),16,IVORY)
	_label(v,"Доля = урон HP бойца / полный урон его стороны. Это вклад в этот бой, не общий рейтинг.",13,MUTED,true)
func _event_count()->int:return int(_report.get("timeline",{}).get("event_count",-1))
func _reset_replay(message:String,available:bool)->void:
	_last_replay={};_replay_index=-1;_slider_dragging=false;_seek_generation+=1
	only_actor_events.set_pressed_no_signal(false);only_actor_events.disabled=not available
	_suppress=true;seek_slider.min_value=-1;seek_slider.max_value=maxi(0,_event_count());seek_slider.value=-1;seek_slider.editable=available;_suppress=false
	for b in [first_button,previous_button,next_button,final_button]:b.disabled=not available
	var status:String=str(_report.get("timeline",{}).get("status","unavailable"))
	replay_notice.text="Повтор по реальным событиям · время инициативы, не анимации." if available else (message if not message.is_empty() else str(STATUS_NAMES.get(status,"Запись недоступна"))+". Точная сводка доступна во вкладке состава; события не восстанавливаются.")
	event_label.text="";event_text.text="";event_evidence.text="";replay_team.text="";replay_observation.text="";replay_tree.clear()
func _deferred_seek(index:int,generation:int)->void:
	if generation==_seek_generation and not _slider_dragging:seek_event(index)
func seek_event(index:int)->bool:
	if _report.is_empty() or _report["timeline"]["status"]!="recorded" or index< -1 or index>_event_count():return false
	var frame:Dictionary=Report.replay_frame(_report,index)
	if not frame.get("ok",false):
		_reset_replay("Запись не прошла проверку.",false);return false
	_last_replay=frame;_replay_index=index;_seek_generation+=1
	_suppress=true;seek_slider.value=index;_suppress=false
	first_button.disabled=index==-1;previous_button.disabled=index==-1;next_button.disabled=index==_event_count();final_button.disabled=index==_event_count()
	_render_frame(frame);return true
func _step_replay(direction:int)->void:
	var count:int=_event_count()
	if not only_actor_events.button_pressed or _selected_actor.is_empty():seek_event(_replay_index+direction);return
	var ai:int=int(_selected_actor["index"]);var events:Array=_report["timeline"]["frames"]
	for i in range(_replay_index+direction,count if direction>0 else -1,direction):
		if i<0 or i>=count:continue
		if events[i]["actor"]==ai or events[i]["target"]==ai:seek_event(i);return
	seek_event(count if direction>0 else -1)
func _render_frame(frame:Dictionary)->void:
	var rows:Array=_report["aggregate"]["actors"];var index:int=frame["index"];var count:int=_event_count()
	var e:Dictionary=frame.get("event",{})
	event_evidence.text=""
	if index==-1:
		event_label.text="Начальное состояние"
		event_text.text="Фактический снимок до первого записанного события."
	elif bool(frame.get("authoritative_final",false)):
		event_label.text="Итоговое состояние боя"
		event_text.text="Авторитетный итог движка, а не последний приблизительный кадр."
	else:
		event_label.text="Событие %d / %d · ход %d · инициатива %.3f"%[index+1,count,e["round"],float(e["time"])]
		var source:Dictionary=rows[int(e["actor"])];var target:Dictionary=rows[int(e["target"])]
		event_text.text="%s\nИсточник: %s → цель: %s"%[e["text"],source.get("nick",source["id"]),target.get("nick",target["id"])]
		event_text.tooltip_text="Источник события не обязательно текущий владелец инициативы. Урон и поглощение — фактические поля события."
		var parts:Array=[str(e["skill"])] if not str(e["skill"]).is_empty() else []
		if e["kind"] in ["attack","dot","reflect"]:
			parts.append("HP −"+_fmt(e["damage"]));parts.append("Поглощено щитом "+_fmt(e["absorbed"]))
			if e["crit"]:parts.append("Крит")
		elif e["kind"]=="heal":parts.append("Восстановлено HP "+_fmt(e["amount"]))
		elif e["kind"]=="shield":parts.append("Записанное значение щита "+_fmt(e["amount"]))
		elif e["kind"]=="miss":parts.append("Промах")
		elif e["kind"]=="stun":parts.append("Пропущен ход")
		event_evidence.text=" · ".join(parts)
	var teams:Array=_report["aggregate"]["teams"]
	if e.is_empty():
		var phase:String="initial" if index==-1 else "final"
		replay_team.text="I · HP %s · щит %s     /     II · HP %s · щит %s"%[_fmt(teams[0][phase]["hp"]),_fmt(teams[0][phase]["shield"]),_fmt(teams[1][phase]["hp"]),_fmt(teams[1][phase]["shield"])]
	else:replay_team.text="I · HP %s · щит %s     /     II · HP %s · щит %s"%[_fmt(e["a_hp"]),_fmt(e["a_shield"]),_fmt(e["b_hp"]),_fmt(e["b_shield"])]
	var observed:Array=frame["observed"]
	replay_observation.text="Точный снимок: %d / %d бойцов. Остальные — последнее записанное наблюдение, не текущее состояние."%[observed.size(),rows.size()] if observed.size()<rows.size() else "Все %d бойцов фактически записаны в этом снимке."%rows.size()
	replay_tree.clear();var root:=replay_tree.create_item()
	for row in rows:
		var i:int=row["index"];var s:Dictionary=frame["state"][i];var current:bool=i in observed
		var item:=replay_tree.create_item(root);var name_text:String=str(row.get("nick",row["id"]))
		item.set_metadata(0,row["id"]);item.set_text(0,name_text);item.set_text(1,"I" if int(row["side"])==0 else "II")
		item.set_text(2,"%s / %s"%[_fmt(int(s["hp"])),_fmt(int(s["max_hp"]))]);item.set_text(3,_fmt(int(s["shield"])))
		var status:String=", ".join(s["effects"]) if s.has("effects") else "—"
		if s.has("effects") and s["effects"].is_empty():status="Нет активных эффектов"
		item.set_text(4,status);item.set_tooltip_text(4,status)
		var last:int=frame["last_observed_event"][i]
		item.set_text(5,"Точный снимок" if current else ("Ранее: начало" if last<0 else "Ранее: событие %d"%(last+1)))
		item.set_tooltip_text(5,"Фактически записано в выбранном событии." if current else "Последнее наблюдение; изменение в текущем событии неизвестно.")
		for j in 6:
			if not current:item.set_custom_color(j,MUTED)
		if current:item.set_custom_color(5,TEAL)
		if not e.is_empty() and (i==e["actor"] or i==e["target"]):item.set_custom_color(0,GOLD)
# Compact read-only view for actual UI geometry/selection tests, not a second
# combat source; physical table/labels are populated from these same values.
func view_snapshot()->Dictionary:
	return {"receipt":_selected_id,"role_filter":_role_filter,"mode_filter":_mode_filter,"history_count":_visible_history.size(),"visible_roster_ids":_visible_roster.map(func(a):return a["id"]),"selected_actor":str(_selected_actor.get("id","")),"comparison_actor":_compare_id,"replay_status":str(_report.get("timeline",{}).get("status","unavailable")),"replay_index":_replay_index,"replay_observed":_last_replay.get("observed",[]).duplicate(),"replay_event":_last_replay.get("event",{}).duplicate(true)}
