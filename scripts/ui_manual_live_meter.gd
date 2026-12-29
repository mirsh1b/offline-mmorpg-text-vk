extends "res://scripts/ui_battle_meter.gd"
## Manual-battle presentation only. The inherited, validated meter remains the
## sole source of counters, identities, visible prefix and canonical elapsed.
## The inherited replay controls are hidden here, not changed elsewhere.
signal preferences_changed(preferences:Dictionary)
const HudMaterial=preload("res://scripts/manual_hud_skin.gd")
const Presenter=preload("res://scripts/battle_stats_presenter.gd")
const MANUAL_SORT=["dps","damage","damage_taken","shield_absorbed","cc_applied"]
const MANUAL_LABELS=["DPS","Урон","Получ.","Щит","Контр."]
const MANUAL_TOOLTIPS=["HP-урон за каноническую секунду","Фактически нанесено HP","Фактически получено HP","Фактически поглощено щитом","Применения контроля"]
const COMPACT_WIDTH:float=330.0
var _ready_manual:bool=false
var _manual_root:VBoxContainer
var _elapsed_label:Label
var _manual_tabs:Array[Button]=[]
var _manual_sort_tabs:Array[Button]=[]
var _manual_expand:Button
var _list:VBoxContainer
var _manual_scroll:ScrollContainer
var _feed_panel:PanelContainer
var _feed_rows:VBoxContainer
var _feed_count:Label
var _detail_name:Label
var _detail_line:Label
var _detail_grid:GridContainer
var _extra_grid:GridContainer
var _detail_values:Dictionary={}
var _manual_rows:Dictionary={}
var _team:int=0
var _selection:Dictionary={}
var _scroll_by_side:Dictionary={}
var _restoring:bool=false

func _ready()->void:
	super._ready()
	_root.hide()
	custom_minimum_size=Vector2(COMPACT_WIDTH,0)
	size_flags_horizontal=Control.SIZE_FILL
	size_flags_vertical=Control.SIZE_EXPAND_FILL
	HudMaterial.material(self,HudMaterial.INK,HudMaterial.GOLD,7,5,"meter")
	name="ManualLiveCombatMeter";set_meta("manual_live_meter",true)
	_manual_root=_v(self,5)
	var header:=_h(_manual_root,4)
	var title:=_label(header,"БОЕВОЙ МЕТР",17,HudMaterial.GOLD)
	HudMaterial.label(title,17,HudMaterial.GOLD,"title")
	title.custom_minimum_size.x=125
	_manual_expand=Button.new();_manual_expand.custom_minimum_size=Vector2(103,28)
	HudMaterial.button(_manual_expand,HudMaterial.GOLD,"control",13)
	header.add_child(_manual_expand)
	_manual_expand.pressed.connect(func():set_expanded(not _expanded))
	_elapsed_label=_label(_manual_root,"Подтверждённые события · 0 с",13,HudMaterial.MUTED)
	HudMaterial.label(_elapsed_label,13,HudMaterial.MUTED,"bold")
	_elapsed_label.tooltip_text="Каноническая длительность боя; ожидание решения и скорость анимации не входят в DPS."
	_elapsed_label.set_meta("manual_meter_clock",true)
	var tabs:=_h(_manual_root,4)
	for side in 2:
		var b:=Button.new()
		b.text="Ваши" if side==0 else "Противники"
		b.toggle_mode=true;b.custom_minimum_size.y=29;b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		HudMaterial.button(b,HudMaterial.CYAN if side==0 else HudMaterial.RED,"control",14)
		b.set_meta("manual_meter_team",side);tabs.add_child(b);_manual_tabs.append(b)
		var captured:int=side
		b.pressed.connect(func():set_team(captured))
	HudMaterial.label(_label(_manual_root,"РЕЙТИНГ ПО",11,HudMaterial.MUTED),11,HudMaterial.MUTED,"bold")
	var sort_row:=_h(_manual_root,3)
	for option in MANUAL_SORT.size():
		var button:=Button.new();button.text=MANUAL_LABELS[option]
		button.tooltip_text="Сортировка: "+MANUAL_TOOLTIPS[option]
		button.toggle_mode=true;button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y=26;HudMaterial.button(button,HudMaterial.CYAN,"control",12)
		sort_row.add_child(button);_manual_sort_tabs.append(button)
		button.set_meta("manual_meter_sort",MANUAL_SORT[option])
		var key:String=MANUAL_SORT[option]
		button.pressed.connect(func():set_sort_metric(key);_emit_preferences())
	_manual_scroll=ScrollContainer.new();_manual_scroll.name="ManualCombatMeterScroll"
	_manual_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	_manual_scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	_manual_scroll.custom_minimum_size.y=145
	_manual_scroll.set_meta("manual_meter_scroll",true);_manual_root.add_child(_manual_scroll)
	_list=_v(_manual_scroll,3)
	_manual_scroll.get_v_scroll_bar().value_changed.connect(func(value:float):
		if _restoring or not _ready_manual:return
		_scroll_by_side[_team]=int(value);_emit_preferences())
	# In a duel there is a single ranked fighter rather than a full
	# scrolling roster. Use that space for real committed combat history,
	# not a giant empty sidebar or a decorative fictitious scoreboard.
	_feed_panel=PanelContainer.new();_manual_root.add_child(_feed_panel)
	HudMaterial.material(_feed_panel,HudMaterial.INK,HudMaterial.STEEL,6,4,"panel")
	_feed_panel.set_meta("manual_meter_event_feed",true)
	_feed_panel.size_flags_vertical=Control.SIZE_EXPAND_FILL
	var feed_body:=_v(_feed_panel,5)
	var feed_header:=_h(feed_body,5)
	HudMaterial.label(_label(feed_header,"ХРОНИКА БОЯ",13,HudMaterial.GOLD),13,HudMaterial.GOLD,"bold")
	_feed_count=_label(feed_header,"",11,HudMaterial.MUTED);_feed_count.size_flags_horizontal=Control.SIZE_SHRINK_END;_feed_count.clip_text=false;_feed_count.custom_minimum_size.x=76
	var feed_scroll:=ScrollContainer.new();feed_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	feed_scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL;feed_scroll.custom_minimum_size.y=48;feed_body.add_child(feed_scroll)
	_feed_rows=_v(feed_scroll,4);_feed_panel.hide()
	var detail:=PanelContainer.new();HudMaterial.material(detail,HudMaterial.SLATE,HudMaterial.CYAN,6,4,"active")
	detail.set_meta("manual_meter_detail",true);_manual_root.add_child(detail)
	var contents:=_v(detail,2)
	HudMaterial.label(_label(contents,"РАЗБОР БОЙЦА · не выбор цели",12,HudMaterial.MUTED),12,HudMaterial.MUTED,"bold")
	_detail_name=_label(contents,"—",16,HudMaterial.PARCHMENT)
	HudMaterial.label(_detail_name,16,HudMaterial.PARCHMENT,"bold")
	_detail_name.set_meta("manual_meter_detail_actor",true)
	_detail_line=_label(contents,"—",12,MUTED)
	_detail_grid=GridContainer.new();_detail_grid.columns=2
	_detail_grid.add_theme_constant_override("h_separation",5);_detail_grid.add_theme_constant_override("v_separation",1)
	contents.add_child(_detail_grid)
	for key in ["damage","dps","damage_taken","shield_absorbed","cc_applied","cc_turns"]:
		_detail_values[key]=_metric_cell(_detail_grid,key,13)
	_extra_grid=GridContainer.new();_extra_grid.columns=2
	_extra_grid.add_theme_constant_override("h_separation",5);_extra_grid.add_theme_constant_override("v_separation",1)
	contents.add_child(_extra_grid)
	for key in ["shield_granted","armor_prevented","hits","crits","turns","lifesteal_healed"]:
		_detail_values[key]=_metric_cell(_extra_grid,key,12)
	_ready_manual=true;_refresh(true)

# Supply only the actual authoritative snapshot boundary already accepted by
# the inherited meter. Raw text is native, every feed entry is one real event.
func show_committed_history(snapshot:Dictionary)->void:
	if not _ready_manual:return
	var live:Dictionary=meter_snapshot()
	var events:Array=snapshot.get("events",[])
	var duel:bool=_roster.size()==2
	_feed_panel.visible=duel
	_manual_scroll.size_flags_vertical=Control.SIZE_SHRINK_BEGIN if duel else Control.SIZE_EXPAND_FILL
	_manual_scroll.custom_minimum_size.y=88 if duel else 145
	if not duel:return
	for old in _feed_rows.get_children():_feed_rows.remove_child(old);old.queue_free()
	if not live.authoritative or events.size()!=int(live.visible_events):
		_feed_count.text="—";return
	_feed_count.text="%d событий"%events.size()
	_feed_panel.set_meta("manual_meter_feed_count",events.size())
	if events.is_empty():
		var no_events:=_label(_feed_rows,"Нет подтверждённых действий",13,HudMaterial.MUTED)
		no_events.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;return
	for index in range(events.size()-1,maxi(-1,events.size()-7),-1):
		var ev:Dictionary=events[index]
		var actor:int=int(ev.get("actor",-1));var kind:String=str(ev.get("kind",""))
		if not actor in range(_roster.size()):continue
		var accent:Color=HudMaterial.CYAN if int(_roster[actor].side)==0 else HudMaterial.RED
		if kind=="heal":accent=HudMaterial.GREEN
		elif kind=="miss":accent=HudMaterial.MUTED
		elif kind in ["status","shield","stun"]:accent=HudMaterial.GOLD
		var entry:=PanelContainer.new();_feed_rows.add_child(entry)
		HudMaterial.material(entry,HudMaterial.SLATE,accent,5,4,"panel")
		entry.set_meta("manual_meter_feed_event",index)
		var text_col:=_v(entry,1)
		var head:=_h(text_col,4)
		var round_label:=_label(head,"Ход %02d"%int(ev.get("round",0)),11,accent)
		HudMaterial.label(round_label,11,accent,"bold");round_label.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN;round_label.clip_text=false;round_label.custom_minimum_size.x=48
		var ability:=_label(head,str(ev.get("skill","")),12,HudMaterial.PARCHMENT)
		ability.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
		var text:String=str(ev.get("text",ev.get("skill","")))
		var line:=_label(text_col,text,14,HudMaterial.PARCHMENT)
		line.clip_text=false;line.text_overrun_behavior=TextServer.OVERRUN_NO_TRIMMING;line.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		line.set_meta("manual_meter_feed_text",index);entry.tooltip_text=text

static func _manual_caption(key:String)->String:
	return str({"damage":"Урон","dps":"DPS","damage_taken":"Получ.","shield_absorbed":"Щит","cc_applied":"Контроль","cc_turns":"КК ходы","shield_granted":"Щит дан","armor_prevented":"Броня","hits":"Попад.","crits":"Криты","turns":"Ходы","lifesteal_healed":"Вамп."}.get(key,key))

static func _manual_long_caption(key:String)->String:
	return str({"damage":"Фактически нанесено HP","dps":"HP-урон в каноническую секунду","damage_taken":"Фактически получено HP","shield_absorbed":"Поглощено щитом","cc_applied":"Применения контроля","cc_turns":"Фактические ходы контроля","shield_granted":"Выданный щит","armor_prevented":"Предотвращено бронёй","hits":"Попадания","crits":"Критические попадания","turns":"Выполненные ходы","lifesteal_healed":"Восстановлено вампиризмом"}.get(key,key))

func _metric_cell(parent:Control,key:String,px:int)->Label:
	var label:=_label(parent,_manual_caption(key)+" —",px,HudMaterial.CYAN if key=="dps" else HudMaterial.PARCHMENT)
	HudMaterial.label(label,px,HudMaterial.CYAN if key=="dps" else HudMaterial.PARCHMENT,"bold" if key=="dps" else "regular")
	label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	label.custom_minimum_size.x=126
	label.set_meta("manual_meter_metric",key)
	return label

func _actual_metric(actor:Dictionary,key:String)->Variant:
	return Presenter.metric(actor,key,_elapsed)

func _write_metric(label:Label,actor:Dictionary,key:String)->void:
	var actual:Variant=_actual_metric(actor,key)
	var formatted:String=Presenter.formatted(actual,key)
	_put(label,_manual_caption(key)+" "+formatted)
	_tip(label,_manual_long_caption(key)+": "+formatted+(" · не записано на этой границе" if actual==null else ""))
	label.set_meta("manual_meter_value",formatted)

func restore_preferences(preferences:Dictionary)->void:
	_restoring=true
	_team=clampi(int(preferences.get("side",0)),0,1)
	_selection=preferences.get("selection",{}).duplicate(true)
	_scroll_by_side=preferences.get("scroll",{}).duplicate(true)
	_expanded=bool(preferences.get("expanded",false))
	var key:String=str(preferences.get("sort","dps"))
	if not key in MANUAL_SORT:key="dps"
	_sort=key
	_restoring=false
	_refresh(true)
	_restore_scroll.call_deferred()

func preference_snapshot()->Dictionary:
	return {"side":_team,"selection":_selection.duplicate(),"scroll":_scroll_by_side.duplicate(),"expanded":_expanded,"sort":_sort}

func _emit_preferences()->void:
	if _ready_manual and not _restoring:preferences_changed.emit(preference_snapshot())

func _restore_scroll()->void:
	if not is_instance_valid(_manual_scroll):return
	_restoring=true
	_manual_scroll.scroll_vertical=int(_scroll_by_side.get(_team,0))
	_restoring=false

func set_team(side:int)->void:
	if not side in [0,1] or side==_team:return
	_scroll_by_side[_team]=_manual_scroll.scroll_vertical
	_team=side
	_restoring=true
	_refresh(true)
	_restore_scroll.call_deferred()
	_restoring=false
	_emit_preferences()

func set_expanded(enabled:bool)->void:
	# Same-width sibling: extra exact counters appear in the detail card;
	# unlike replay's full table this does not reparent or cover the arena.
	_expanded=enabled;_refresh(true);_emit_preferences();expanded_changed.emit(enabled)

func select_actor(index:int)->bool:
	if index<0 or index>=_roster.size() or int(_roster[index].side)!=_team:return false
	_selection[_team]=index;_refresh(true);_emit_preferences();return true

func _make_row(index:int)->Dictionary:
	var frame:=PanelContainer.new()
	frame.set_meta("manual_meter_row",index);frame.set_meta("manual_meter_actor_id",str(_roster[index].id))
	_list.add_child(frame)
	var body:=_v(frame,1)
	var top:=_h(body,5)
	var rank:=_label(top,"—",13,HudMaterial.GOLD)
	HudMaterial.label(rank,13,HudMaterial.GOLD,"bold");rank.custom_minimum_size.x=25;rank.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
	var choose:=Button.new();choose.flat=true;choose.alignment=HORIZONTAL_ALIGNMENT_LEFT
	choose.clip_text=true;choose.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	choose.custom_minimum_size.y=25;choose.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	HudMaterial.button(choose,HudMaterial.PARCHMENT,"skill",14);top.add_child(choose)
	choose.add_theme_color_override("font_color",HudMaterial.PARCHMENT)
	choose.set_meta("manual_meter_select_actor",index)
	choose.pressed.connect(func():select_actor(index))
	var dps:=_label(top,"DPS —",16,HudMaterial.CYAN)
	HudMaterial.label(dps,16,HudMaterial.CYAN,"bold")
	dps.size_flags_horizontal=Control.SIZE_SHRINK_END;dps.custom_minimum_size.x=90
	dps.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT;dps.set_meta("manual_meter_metric","dps")
	var metrics:=GridContainer.new();metrics.columns=2
	metrics.add_theme_constant_override("h_separation",5);metrics.add_theme_constant_override("v_separation",0)
	body.add_child(metrics)
	var values:Dictionary={"dps":dps}
	for key in ["damage","damage_taken","shield_absorbed","cc_applied"]:
		values[key]=_metric_cell(metrics,key,13)
	var bar:=ProgressBar.new();bar.max_value=1.0;bar.show_percentage=false;bar.custom_minimum_size.y=5
	bar.mouse_filter=Control.MOUSE_FILTER_IGNORE
	HudMaterial.meter(bar,HudMaterial.CYAN if _team==0 else HudMaterial.RED)
	body.add_child(bar)
	return {"frame":frame,"choose":choose,"values":values,"bar":bar,"rank":rank}

func _refresh(now:bool=true)->void:
	if not _ready_manual:
		super._refresh(now);return
	if not _built or (is_inside_tree() and not is_visible_in_tree()):return
	var snapshot:Dictionary=meter_snapshot()
	var rows_now:Array=snapshot.rows
	var ranked:Array[int]=[]
	for index in _ordered_indices():
		if int(_roster[index].side)==_team:ranked.append(index)
	# Committed visible prefix, never render/wall clock, never a hidden future.
	var seconds:String=("%.3f"% (float(snapshot.canonical_elapsed_ms)/1000.0)).replace(".",",")
	var status:String=("%d событий · %s с"%[snapshot.visible_events,seconds]) if snapshot.authoritative else ("Префикс %d · %s с"%[snapshot.visible_events,seconds])
	_put(_elapsed_label,status)
	_tip(_elapsed_label,("Точный снимок подтверждённых действий. " if snapshot.authoritative else "Только доступные подтверждённые события. ")+"DPS: HP-урон / канонические секунды боя. Анимация и ожидание решения не учитываются.")
	_elapsed_label.set_meta("manual_meter_elapsed_ms",snapshot.canonical_elapsed_ms)
	_elapsed_label.set_meta("manual_meter_authoritative",snapshot.authoritative)
	_manual_expand.text="Компактно" if _expanded else "Развернуть"
	_extra_grid.visible=_expanded
	for side in 2:_manual_tabs[side].set_pressed_no_signal(side==_team)
	for option in MANUAL_SORT.size():_manual_sort_tabs[option].set_pressed_no_signal(_sort==MANUAL_SORT[option])
	var selected:int=int(_selection.get(_team,-1))
	if not selected in ranked:
		selected=ranked.front() if not ranked.is_empty() else -1
		_selection[_team]=selected
	# Keep stable widgets and real identity sorting while this live state
	# exists; only remove rows when the user explicitly switches teams.
	for index in _manual_rows.keys():
		if index in ranked:continue
		var frame:Control=_manual_rows[index].frame
		_list.remove_child(frame);frame.queue_free();_manual_rows.erase(index)
	var top:Variant=null if ranked.is_empty() else _rank_value(ranked.front())
	for position in ranked.size():
		var index:int=ranked[position];var actor:Dictionary=rows_now[index]
		if not _manual_rows.has(index):_manual_rows[index]=_make_row(index)
		var widget:Dictionary=_manual_rows[index];var frame:Control=widget.frame
		if frame.get_index()!=position:_list.move_child(frame,position)
		var accent:Color=HudMaterial.GOLD if selected==index else (HudMaterial.CYAN if _team==0 else HudMaterial.RED)
		var bg:Color=HudMaterial.LIFT if selected==index else (HudMaterial.SLATE if position%2==0 else HudMaterial.INK.lightened(.025))
		HudMaterial.material(frame,bg,accent,5,3,"selected" if selected==index else "panel")
		widget.rank.text="%02d"%(position+1)
		widget.choose.text=str(actor.nick)
		widget.choose.tooltip_text=str(actor.nick)+" · место "+str(position+1)+" · нажмите для разбора, не меняет цель"
		widget.choose.add_theme_color_override("font_color",HudMaterial.GOLD if selected==index else HudMaterial.PARCHMENT)
		for key in widget.values:_write_metric(widget.values[key],actor,key)
		var value:Variant=_rank_value(index)
		var show_bar:bool=top!=null and float(top)>0.0 and value!=null
		widget.bar.visible=show_bar;widget.bar.value=clampf(float(value)/float(top),0.0,1.0) if show_bar else 0.0
	if selected<0:
		_put(_detail_name,"Нет бойца")
		_put(_detail_line,"—")
		for key in _detail_values:_write_metric(_detail_values[key],{},key)
		return
	var actor:Dictionary=rows_now[selected]
	_put(_detail_name,str(actor.nick));_tip(_detail_name,str(actor.nick))
	_put(_detail_line,"Ваш отряд" if int(actor.side)==0 else "Противники")
	_detail_name.set_meta("manual_meter_selected_index",selected)
	_detail_name.set_meta("manual_meter_selected_id",str(actor.id))
	for key in _detail_values:_write_metric(_detail_values[key],actor,key)
