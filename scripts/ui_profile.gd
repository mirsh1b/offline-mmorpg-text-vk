extends RefCounted

# Public hero profile and history presentation. The shell retains its shared
# theme, navigation and selection state; actions still enter through Game.
const Availability=preload("res://scripts/world_availability.gd")
const Activity=preload("res://scripts/ui_activity.gd")
const VisualInspector=preload("res://scripts/visual_inspector.gd")
var ui

func _init(owner)->void:
	ui=owner

func _screen_profile() -> void:
	var a=ui._find_actor(ui.selected_profile)
	var head=ui._h(ui.center,10)
	var origin=ui.profile_return if ui.profile_return!="profile" else "ranking"
	var origin_label=str({"ranking":"Рейтинг","guilds":"Гильдии","arena":"Арена","city":"Город","party":"Группа","chat":"Чат","auction":"Аукцион","stats":"Статистика","history":"История"}.get(origin,"Назад"))
	ui._button(head,"‹ "+origin_label,func():ui._back_from_profile(),135,35)
	if a.is_empty():
		ui._text(head,"Игрок не найден.",23,ui.RED);return
	var identity=ui._v(head,0)
	identity.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ui._text(identity,"ПРОФИЛЬ ГЕРОЯ",13,ui.MUTED)
	ui._text(identity,str(a.get("nick","?")),30,ui._nick_color(a),true)
	ui._button(head,"Статистика боёв",func():ui._show_actor_stats(str(a.get("id",""))),165,35,ui.TEAL)
	if str(a.get("id",""))!=str(ui._actor().get("id","")):
		var challenge=ui._timed_button("player_arena",head,"Арена · 10 эн.",func():ui._battle_action("player_arena",[ui.selected_profile]),160,38,ui.GREEN)
		challenge.disabled=ui._energy(ui._actor())<10 or ui._catching_up()
	var strip=ui._panel(ui.center,Color("17222d"),Color("40515c"),7)
	var metrics=ui._h(strip,12)
	for pair in [["КЛАСС",ui._class(a)],["УРОВЕНЬ",str(a.get("level",1))],["ГС",ui._fmt(ui._gear_score(a))],["МОЩЬ",ui._fmt(ui._stat_power(a))],["ELO",ui._fmt(a.get("rating",1000))],["VIP",str(a.get("vip",0))],["ЭНЕРГИЯ","%d/100"%ui._energy(a)],["СВЯЗЬ","В сети" if a.get("online",false) else "Офлайн"]]:
		var info=ui._v(metrics,1);info.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var cap=ui._text(info,pair[0],13,ui.MUTED)
		var value=ui._text(info,pair[1],19,ui.TEAL if pair[0]=="ГС" else (ui.GREEN if pair[0]=="СВЯЗЬ" and a.get("online",false) else ui.GOLD if pair[0] in ["МОЩЬ","ELO","VIP"] else ui.IVORY))
		if pair[0] in ["ГС","МОЩЬ"]:
			var kind:String="gs" if pair[0]=="ГС" else "power"
			ui._attach_rating_hint(cap,kind);ui._attach_rating_hint(value,kind)
	var nav_plate=ui._panel(ui.center,Color("10151d"),Color("36434c"),5)
	var nav=ui._h(nav_plate,8)
	for pair in [["overview","Обзор"],["gear","Экипировка и сравнение"],["career","Карьера и бюджет"],["identity","Личность и активность"],["history","История боёв"]]:
		var button=ui._button(nav,pair[1],func():ui.profile_section=pair[0];ui._render_center(),0,38)
		ui._nav_skin(button);button.toggle_mode=true;button.set_pressed_no_signal(ui.profile_section==pair[0]);button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	match ui.profile_section:
		"gear":_profile_gear(a)
		"career":_profile_career(a)
		"identity":_profile_identity(a)
		"history":
			ui._heading(ui.center,"История сражений")
			ui._history(ui.center,a,false,14)
			ui._button(ui.center,"Вся история игрока",func():ui._show_actor_history(str(a.get("id",""))),0,35,ui.TEAL)
		_:_profile_overview(a)

func _guild_role_label(module,guild:Dictionary,actor:Dictionary)->String:
	var rank:String=module.rank_name(str(actor.get("guild_rank","member")))
	var role:String=module.member_role(guild,actor)
	return "Заместитель · звание: "+rank if role=="deputy" else rank

func _profile_overview(a:Dictionary)->void:
	var split=ui._h(ui.center,10)
	var portrait_card=ui._panel(split,Color("17222d"),Color("766044"),10);portrait_card.custom_minimum_size.x=477
	var art=ui._v(portrait_card,6);ui._text(art,"Облик героя",23,ui.GOLD);ui._hero_stage(art,a,453,468)
	VisualInspector.add_current_button(ui,art,str(a.get("id","")))
	ui._text(art,"Облик %d/6 · %s" % [ui._visual_tier(a),ui._visual_tier_name(ui._visual_tier(a))],17,ui.GOLD,true)
	var outfit_caption:String=ui._outfit_caption(a)
	if not outfit_caption.is_empty():ui._text(art,outfit_caption,17,ui.GOLD,true)
	var enchant_caption:String=ui._enchant_caption(a)
	if not enchant_caption.is_empty():ui._text(art,enchant_caption,15,ui.TEAL,true)
	var names=ui._cosmetic_names(a)
	if not names.is_empty():ui._text(art,"Выбрано: "+names,15,ui.TEAL,true)
	for visual_caption in [ui._wing_caption(a),ui._weapon_skin_caption(a)]:
		if not visual_caption.is_empty():ui._text(art,visual_caption,14,ui.MUTED,true)
	var right=ui._v(split,7);right.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var identity_card=ui._panel(right,Color("1d2a36"),Color("41515b"),7)
	var info=ui._v(identity_card,4)
	ui._text(info,"%s · %s" % [ui._class(a),a.get("archetype","Житель")],23,ui._class_color(str(a.get("class_id","warrior"))),true)
	ui._text(info,"Активность: "+str(a.get("activity","Отдых")),17,ui.GREEN if a.get("online",false) else ui.MUTED,true)
	if not str(a.get("active_title","")).is_empty():ui._text(info,"Титул: "+str(a.get("active_title","")),17,ui.GOLD,true)
	if ui.party_ui!=null and not str(a.get("party_id","")).is_empty():
		var module=load("res://scripts/parties.gd");var party=module.party_of(ui.game,a)
		if not party.is_empty():ui._text(info,"Группа: %s · %d/%d" % [party.get("name","Отряд"),party.get("members",[]).size(),party.get("target_size",3)],16,ui.TEAL,true)
	if ui.guild_ui!=null and not str(a.get("guild_id","")).is_empty():
		var module=load("res://scripts/guilds.gd");var guild=module.guild_of(ui.game,a)
		if not guild.is_empty():
			var guild_line=ui._h(info,6)
			ui._text(guild_line,"Гильдия · "+_guild_role_label(module,guild,a),16,ui.TEAL).size_flags_horizontal=Control.SIZE_EXPAND_FILL
			ui._button(guild_line,str(guild.get("name","Гильдия")),func():ui._go("guilds");ui.guild_ui._open_public(str(guild.get("id",""))),0,31,ui.GOLD)
	ui._text(info,"Баланс: %s зол. · %s кр. · башня %d" % [ui._fmt(a.get("gold",0)),ui._fmt(a.get("crystals",0)),a.get("tower",0)],16,ui.IVORY,true)
	ui._text(info,"Победы / поражения арены: %d / %d · Миф. экипировано %d/7" % [a.get("wins",0),a.get("losses",0),ui._mythic_equipped(a)],16,ui.IVORY,true)
	ui._line(info)
	ui._text(info,"Экипировка",20,ui.GOLD)
	var gear=GridContainer.new();gear.columns=2;gear.add_theme_constant_override("h_separation",7);gear.add_theme_constant_override("v_separation",4);info.add_child(gear)
	for slot in ui.SLOT_KEYS:
		var item=a.get("equipment",{}).get(slot,{})
		var row=ui._h(gear,6);row.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._item_icon(row,item if not item.is_empty() else {"slot":slot},31)
		var col=ui._v(row,0);col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(col,ui.SLOT_NAMES[slot],13,ui.MUTED)
		var label=ui._text(col,str(item.get("name","Пусто")),15,ui._rarity_color(ui._rarity(item)));label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;label.tooltip_text=ui._item_details(item)
	ui._button(info,"Подробная экипировка и сравнение",func():ui.profile_section="gear";ui._render_center(),0,34,ui.TEAL)
	var recent=ui._panel(right,Color("17222d"),Color("40505b"),6);var chron=ui._v(recent,3)
	ui._text(chron,"Последняя активность",20,ui.GOLD)
	var memory:Array=a.get("memory",[])
	if memory.is_empty():ui._text(chron,"В хронике этого игрока ещё нет событий.",16,ui.MUTED)
	else:
		for idx in range(memory.size()-1,maxi(-1,memory.size()-4),-1):
			var e=memory[idx]
			if e is Dictionary:ui._text(chron,"%s · %s" % [ui._short_time(float(e.get("time",e.get("time_min",0)))),e.get("text","")],15,ui.IVORY,true)

func _profile_gear(a:Dictionary)->void:
	var split=ui._h(ui.center,10)
	var eq=ui._panel(split,Color("1d2a36"),Color("46535b"),7);eq.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var eqv=ui._v(eq,5);ui._text(eqv,"Экипировка · семь слотов",22,ui.GOLD)
	for slot in ui.SLOT_KEYS:
		var item=a.get("equipment",{}).get(slot,{})
		var row=ui._h(eqv,6);ui._item_icon(row,item if not item.is_empty() else {"slot":slot},43)
		var info=ui._v(row,2);info.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(info,ui.SLOT_NAMES[slot],13,ui.MUTED)
		var label=ui._text(info,str(item.get("name","Пусто")),17,ui._rarity_color(ui._rarity(item)),true);label.tooltip_text=ui._item_details(item)
		if not item.is_empty():
			ui._text(row,"Ур. %d · +%d · ГС %s" % [item.get("level",1),item.get("upgrade",0),ui._fmt(ui.Economy.gear_item_score(item))],15,ui.TEAL)
	var compare=ui._panel(split,Color("17222d"),Color("40505b"),7);compare.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var cv=ui._v(compare,4)
	ui._text(cv,"Сравнение с вашим героем",22,ui.GOLD)
	var mine_actor:Dictionary=ui._actor()
	var own_strip=ui._h(cv,5)
	ui._metric_panel(own_strip,"ВАШ ГС",ui._fmt(ui._gear_score(mine_actor)),ui.TEAL)
	ui._metric_panel(own_strip,"ГС ГЕРОЯ",ui._fmt(ui._gear_score(a)),ui.GOLD)
	var power_strip=ui._h(cv,5)
	ui._metric_panel(power_strip,"ВАША МОЩЬ",ui._fmt(ui._stat_power(mine_actor)),ui.TEAL)
	ui._metric_panel(power_strip,"МОЩЬ ГЕРОЯ",ui._fmt(ui._stat_power(a)),ui.GOLD)
	var hint=ui._text(cv,"ГС — оценка вещей · Мощь — оценка боя (детали)",15,ui.MUTED,true)
	hint.tooltip_text=ui._rating_hint("gs")+"\n"+ui._rating_hint("power")
	hint.mouse_filter=Control.MOUSE_FILTER_PASS
	if ui.Combat!=null:
		var own=ui.Combat.stats(mine_actor);var their=ui.Combat.stats(a)
		var heading=ui._h(cv,5)
		ui._text(heading,"Характеристика",14,ui.MUTED).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		_compare_cell(heading,"ВЫ",ui.TEAL,105)
		_compare_cell(heading,"ГЕРОЙ",ui.GOLD,105)
		_compare_cell(heading,"РАЗНИЦА¹",ui.MUTED,105)
		for key in ["hp","atk","matk","def","speed","crit","crit_dmg","dodge","lifesteal"]:
			var panel=ui._panel(cv,Color("1d2a36") if ["hp","matk","speed","crit_dmg","lifesteal"].has(key) else Color("17222d"),Color("354348"),3)
			var row=ui._h(panel,5)
			ui._text(row,ui._stat_name(key),16,ui.IVORY).size_flags_horizontal=Control.SIZE_EXPAND_FILL
			var own_value=float(own.get(key,0))
			var other_value=float(their.get(key,0))
			var difference=own_value-other_value
			_compare_cell(row,ui._stat_value(key,own_value),ui.TEAL,105)
			_compare_cell(row,ui._stat_value(key,other_value),ui.GOLD,105)
			var delta=ui._stat_value(key,difference)
			if difference>0 and not delta.begins_with("+"):delta="+"+delta
			_compare_cell(row,delta,ui.GREEN if difference>0 else ui.RED if difference<0 else ui.MUTED,105)
		ui._text(cv,"¹ Ваша характеристика минус характеристика героя. Это не прогноз исхода боя.",14,ui.MUTED,true)
	if ui.Economy!=null and ui.Economy.has_method("set_status"):
		for set_info in ui.Economy.set_status(a):
			if int(set_info.get("count",0))>0:ui._text(cv,"%s · %d/%d частей" % [set_info.get("name","Комплект"),set_info.get("count",0),set_info.get("total",6)],16,ui.TEAL,true)

func _compare_cell(parent:Control,value:String,accent:Color,width:int)->void:
	var label=ui._text(parent,value,15,accent)
	label.custom_minimum_size.x=width
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	label.tooltip_text=value

func _profile_career(a:Dictionary)->void:
	var split=ui._h(ui.center,9)
	var wallet=ui._panel(split,Color("1d2a36"),Color("766044"),7);wallet.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var info=ui._v(wallet,5);ui._text(info,"Виртуальный бюджет",23,ui.GOLD)
	ui._text(info,"Траты: %s ₽ · остаток: %s ₽" % [ui._fmt(a.get("donated",0)),ui._fmt(a.get("budget",0))],20,ui.GOLD,true)
	ui._text(info,"Стратегия: %s · начальный бюджет %s ₽" % [a.get("spend_style","Без доната"),ui._fmt(a.get("initial_budget",a.get("budget",0)))],16,ui.MUTED,true)
	if int(a.get("vip_goal",0))>int(a.get("vip",0)):ui._text(info,"Личная цель этого NPC: VIP %d" % a.get("vip_goal",0),16,ui.TEAL)
	if a.has("weekly_income"):
		ui._text(info,"Регулярный виртуальный доход: %s ₽/нед. · получено %s ₽ · лимит кошелька %s ₽" % [ui._fmt(a.get("weekly_income",0)),ui._fmt(a.get("budget_income",0)),ui._fmt(a.get("wallet_cap",0))],16,ui.TEAL,true)
		if float(a.get("next_income_min",0))>ui.game.time_min and int(a.get("weekly_income",0))>0:ui._text(info,"Следующее начисление: "+ui._time_string(float(ui.game.get("clock_origin_min"))+float(a.get("next_income_min",0))),15,ui.MUTED,true)
	var career=ui._panel(split,Color("17222d"),Color("40505b"),7);career.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var cv=ui._v(career,5);ui._text(cv,"Карьерные достижения",23,ui.GOLD)
	var metrics=a.get("metrics",{})
	ui._text(cv,"Бои арены: %d · победы %d · поражения %d" % [metrics.get("pvp_matches",a.get("wins",0)+a.get("losses",0)),a.get("wins",0),a.get("losses",0)],17,ui.IVORY,true)
	ui._text(cv,"Мифические предметы: %d/7 · башня %d" % [ui._mythic_equipped(a),a.get("tower",0)],16,ui.GOLD,true)
	ui._text(cv,"Открыто паков %d · редких выпадений %d · покупок валюты %d" % [metrics.get("pack_opened",0),metrics.get("rare_drops",0),metrics.get("recharges",0)],16,ui.IVORY,true)
	var goals:Array=a.get("goals",[])
	for g in goals.slice(0,4):ui._text(cv,"Цель: "+str(g),15,ui.MUTED,true)
	if a.has("goal") and goals.is_empty():ui._text(cv,"Цель: "+str(a.get("goal","")),15,ui.MUTED,true)
	var Guild=load("res://scripts/guilds.gd")
	if Guild!=null:
		var guild=Guild.guild_of(ui.game,a)
		if not guild.is_empty():
			var line=ui._h(cv,6)
			ui._text(line,"Братство · "+_guild_role_label(Guild,guild,a),16,ui.TEAL).size_flags_horizontal=Control.SIZE_EXPAND_FILL
			ui._button(line,str(guild.get("name","Гильдия")),func():ui._go("guilds");ui.guild_ui._open_public(str(guild.get("id",""))),0,31,ui.GOLD)
	var season=a.get("season",{})
	if not season.is_empty():
		ui._heading(ui.center,"Сезоны игрока")
		ui._text(ui.center,"Сезон %d · Elo %d · %d побед / %d поражений" % [int(season.get("index",0))+1,season.get("rating",1000),season.get("wins",0),season.get("losses",0)],20,ui.GOLD)
		ui._text(ui.center,"Текущий фокус: %s. %s" % [season.get("focus",""),season.get("note","")],16,ui.MUTED,true)
		for old in a.get("season_history",[]).slice(maxi(0,a.get("season_history",[]).size()-3)):
			ui._text(ui.center,"Сезон %d · Elo %d · потрачено %s ₽ · +%d уровней" % [int(old.get("index",0))+1,old.get("rating",1000),ui._fmt(old.get("spent",0)),old.get("level_gain",0)],16,ui.IVORY,true)
	var income=a.get("wallet_income_ledger",[])
	if not income.is_empty():
		ui._heading(ui.center,"История виртуальных начислений")
		for entry in income.slice(maxi(0,income.size()-5)):
			ui._text(ui.center,"%s · +%s ₽ · %s" % [ui._time_string(float(ui.game.get("clock_origin_min"))+float(entry.get("time_min",entry.get("time",0)))),ui._fmt(entry.get("amount",0)),entry.get("reason","Еженедельный доход")],16,ui.IVORY,true)

func _profile_identity(a:Dictionary)->void:
	var split=ui._h(ui.center,9)
	var life=ui._panel(split,Color("1d2a36"),Color("40505b"),7);life.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var lv=ui._v(life,5);ui._text(lv,"Активность и расписание",23,ui.GOLD)
	ui._text(lv,"%s · %s" % ["В сети" if a.get("online",false) else "Не в сети",a.get("activity","Отдых")],17,ui.GREEN if a.get("online",false) else ui.MUTED,true)
	ui._text(lv,"Энергия %d/100 · усталость игровой сессии %d%% · %s" % [ui._energy(a),roundi(float(a.get("fatigue",0))*100),a.get("schedule",{}).get("chronotype","Свой график")],16,ui.MUTED,true)
	if a.has("burnout"):
		ui._text(lv,"Длительная нагрузка %d%% · восстановление %d%% · перерывов %d" % [roundi(float(a.get("burnout",0))*100),roundi(float(a.get("resilience",0))*100),a.get("burnout_breaks",0)],16,ui.RED if float(a.get("burnout",0))>.7 else ui.MUTED,true)
		if not str(a.get("burnout_reason","")).is_empty():ui._text(lv,str(a.get("burnout_reason","")),15,ui.MUTED,true)
	_profile_schedule(lv,a)
	_profile_status(lv,a)
	var character=ui._panel(split,Color("1d2a36"),Color("40505b"),7);character.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var cv=ui._v(character,5);ui._text(cv,"Личность и игровой стиль",23,ui.GOLD)
	var identity=a.get("identity",{})
	if not identity.is_empty():
		ui._text(cv,"Приоритет: %s · любимое подземелье: %s" % [identity.get("preferred_activity",""),identity.get("favorite_dungeon_name","—")],17,ui.IVORY,true)
		ui._text(cv,"Сборка: %s · манера общения: %s · любимый слот: %s" % [identity.get("build_focus",""),identity.get("chat_style",""),ui.SLOT_NAMES.get(str(identity.get("favorite_slot","")),identity.get("favorite_slot","—"))],16,ui.MUTED,true)
		ui._text(cv,"Постоянство %d%% · амбициозность %d%%" % [roundi(float(identity.get("stability",0.5))*100),roundi(float(identity.get("ambition",0.5))*100)],16,ui.TEAL,true)
	if ui.Combat!=null and ui.Combat.has_method("tactical_profile"):
		var tactic=ui.Combat.tactical_profile(a)
		if tactic is Dictionary and not tactic.is_empty():
			ui._line(cv)
			ui._text(cv,"Тактический стиль автобоя",20,ui.GOLD)
			ui._text(cv,"Выбор действий: "+str(tactic.get("skill_label","—")),16,ui.TEAL,true)
			ui._text(cv,"Манера принятия решений: "+str(tactic.get("decision_label","—")),16,ui.IVORY,true)
			ui._text(cv,"Поведенческие склонности при автоматическом выборе способностей и целей. Не боевой параметр, не бонус от доната и не навык человека.",14,ui.MUTED,true)
	_render_relationship(cv,a)
	ui._heading(ui.center,"Последние события")
	var memory:Array=a.get("memory",[])
	if memory.is_empty():ui._text(ui.center,"В хронике этого игрока ещё нет событий.",16,ui.MUTED)
	else:
		for idx in range(memory.size()-1,maxi(-1,memory.size()-10),-1):
			var e=memory[idx]
			if e is Dictionary:ui._text(ui.center,"%s · %s" % [ui._short_time(float(e.get("time",e.get("time_min",0)))),e.get("text","")],16,ui.IVORY,true)

# Display the genuinely saved weekly cycle, not an inferred work schedule.
# Day numbers follow the game's seven-day calendar cycle (day 1..7).
static func _cycle_days(mask:int)->String:
	var days:Array=[]
	for day in 7:
		if (mask & (1<<day))!=0:days.append(str(day+1))
	return ", ".join(days)

static func _clock_text(minutes:float)->String:
	var m:int=posmod(floori(minutes),1440)
	return "%02d:%02d"%[m/60,m%60]

static func _clock_span(start:float,duration:float)->String:
	return _clock_text(start)+"–"+_clock_text(start+duration)+(" (+день)" if start+duration>=1440.0 else "")

func _profile_schedule(parent:Control,a:Dictionary)->void:
	var schedule:Dictionary=a.get("schedule",{})
	var mask:Variant=schedule.get("week_mask")
	var windows:Variant=schedule.get("windows",[])
	if mask is int and mask>0 and mask<=127 and windows is Array:
		var spans:Array=[]
		for row in windows:
			if not row is Dictionary:continue
			var start:Variant=row.get("start");var duration:Variant=row.get("duration")
			if not (start is int or start is float) or not (duration is int or duration is float):continue
			if not is_finite(float(start)) or not is_finite(float(duration)) or float(start)<0.0 or float(start)>=1440.0 or float(duration)<=0.0 or float(duration)>1440.0:continue
			spans.append(_clock_span(float(start),float(duration)))
		if not spans.is_empty():
			var label=ui._text(parent,"Обычные игровые окна · дни цикла "+_cycle_days(mask)+" · "+", ".join(spans),15,ui.TEAL,true)
			label.set_meta("npc_play_schedule",true)
			label.tooltip_text="Сохранённые привычки; работа, сон, перерыв или реальные события могут изменить следующий вход."
	var availability:Variant=a.get("time_profile")
	if Availability.valid(availability):
		var work_kind:String=str(availability["work_kind"])
		var work_text:String="Работа: нет фиксированной смены"
		if int(availability["work_duration_min"])>0:
			var kind:String=str({"day":"дневная","evening":"вечерняя","night":"ночная","flexible":"гибкая"}.get(work_kind,""))
			work_text="Работа · "+kind+" · дни цикла "+_cycle_days(int(availability["work_week_mask"]))+" · "+_clock_span(float(availability["work_start_min"]),float(availability["work_duration_min"]))
		var work=ui._text(parent,work_text,15,ui.MUTED,true);work.set_meta("npc_work_schedule",true)

func _profile_status(parent:Control,a:Dictionary)->void:
	var game=ui.game;var now:float=float(game.time_min);var origin:float=float(game.calendar_minutes())-now
	var timing:Dictionary=game.activity_status(str(a.get("id",""))) if game.has_method("activity_status") else {}
	var active:Dictionary=timing.get("active",{})
	for lane in ["active","defense"]:
		var job:Dictionary=timing.get(lane,{})
		if job.is_empty():continue
		var phase:String=str(job.get("status",""));var kind:String=str(job.get("kind",""))
		var name:String=("Пассивная оборона · " if lane=="defense" else "")+Activity.kind_name(kind)
		var caption:String=name+" · резерв / расчёт"
		if phase not in ["reserved","computing"] and int(job.get("due_ms",-1))>=int(timing.get("now_ms",0)):
			var end:String=ui._time_string(origin+float(job["due_ms"])/60000.0)
			caption=("Спит до " if kind=="sleep" else name+" · "+("решение до " if phase=="manual_wait" else ("следующий ход до " if phase=="manual_turn" else "до ")))+end
		var label=ui._text(parent,caption,16,ui.TEAL,true)
		label.set_meta("npc_job_lane",lane)
	if float(a.get("break_until",0))>now and is_finite(float(a["break_until"])):
		ui._text(parent,"Длительный перерыв до "+ui._time_string(origin+float(a["break_until"])),16,ui.GOLD,true)
	elif bool(a.get("online",false)):
		var session_end:float=float(a.get("session_end",0))
		if is_finite(session_end) and session_end>now:ui._text(parent,"План сессии до "+ui._time_string(origin+session_end),15,ui.MUTED,true)
	elif active.is_empty():
		var next:float=float(a.get("next_action",INF))
		if is_finite(next) and next>now:
			var label=ui._text(parent,"Следующая проверка NPC: "+ui._time_string(origin+next)+" · не обещание входа",15,ui.MUTED,true)
			label.set_meta("npc_next_check",true)

func identity_schedule_signature(a:Dictionary)->Array:
	var state:Dictionary=ui.game.activity_status(str(a.get("id",""))) if ui.game.has_method("activity_status") else {}
	var sig:Array=[a.get("next_action",0),a.get("session_end",0),a.get("break_until",0),hash(a.get("schedule",{})),hash(a.get("time_profile",{})),roundi(float(a.get("fatigue",0))*100),roundi(float(a.get("burnout",0))*100)]
	for lane in ["active","defense"]:
		var job:Dictionary=state.get(lane,{})
		sig.append_array([job.get("job_id",""),job.get("status",""),job.get("due_ms",0)])
	return sig

# Only facts about the inspected actor's relationship with the viewer are
# shown here. Never expose a third person's relation book or private receipts.
func _render_relationship(parent:Control,a:Dictionary)->void:
	var viewer:Dictionary=ui._actor()
	var peer_id:String=str(a.get("id",""));var viewer_id:String=str(viewer.get("id",""))
	if peer_id.is_empty() or peer_id==viewer_id:return
	var from_peer:Dictionary=a.get("relations",{}).get(viewer_id,{})
	var from_viewer:Dictionary=viewer.get("relations",{}).get(peer_id,{})
	var Relations=load("res://scripts/world_relations.gd")
	if Relations==null:return
	ui._line(parent)
	ui._text(parent,"Ваши отношения",21,ui.GOLD)
	if from_peer.is_empty() and from_viewer.is_empty():
		ui._text(parent,"Нет сохранённых совместных событий или личных отношений.",15,ui.MUTED,true);return
	var mutual:float=Relations.friendship(viewer,a)
	var caption="Друг" if mutual>=0.58 else ("Соратник" if mutual>=0.45 else "Знакомство")
	ui._text(parent,"Взаимная связь: %s · %d%%"%[caption,roundi(mutual*100.0)],17,ui.TEAL,true)
	for pair in [["Вы → "+str(a.get("nick","Герой")),from_viewer],[str(a.get("nick","Герой"))+" → вы",from_peer]]:
		var entry:Dictionary=pair[1]
		if entry.is_empty():
			ui._text(parent,pair[0]+": нет сохранённых данных",14,ui.MUTED,true);continue
		ui._text(parent,"%s: доверие %d%% · соперничество %d%%"%[pair[0],roundi(float(entry.get("trust",0))*100.0),roundi(float(entry.get("rivalry",0))*100.0)],15,ui.IVORY,true)
		ui._text(parent,"Разговоры %d · дней взаимодействия %d · помогал %d · получил помощь %d"%[entry.get("conversations",0),entry.get("interaction_days",[]).size(),entry.get("help_given",0),entry.get("help_received",0)],14,ui.MUTED,true)
	var journey:Dictionary=Relations.journey(viewer,a)
	var other_journey:Dictionary=Relations.journey(a,viewer)
	# Legacy pair records can differ. The smaller total is supported in both
	# directions, while retained individual counts are not added together.
	var shared:int=mini(int(journey.get("shared_receipts",0)),int(other_journey.get("shared_receipts",0)))
	if shared>0:
		ui._text(parent,"Общий путь · совместных завершённых боёв %d"%shared,17,ui.GOLD,true)
		ui._text(parent,"Побед %d · поражений %d"%[mini(int(from_viewer.get("shared_wins",0)),int(from_peer.get("shared_wins",0))),mini(int(from_viewer.get("shared_losses",0)),int(from_peer.get("shared_losses",0)))],15,ui.TEAL,true)
		var levels:Array=journey.get("first_levels",[]);var other_levels:Array=other_journey.get("first_levels",[])
		if levels.size()==2 and other_levels.size()==2 and int(levels[0])==int(other_levels[1]) and int(levels[1])==int(other_levels[0]):
			ui._text(parent,"Первый совместный бой: вы ур. %d · %s ур. %d"%[levels[0],a.get("nick","Соратник"),levels[1]],15,ui.IVORY,true)
		var milestones:Array=journey.get("milestones",[]).filter(func(level):return level in other_journey.get("milestones",[]))
		if not milestones.is_empty():
			var tags=ui._h(parent,4);ui._text(tags,"Общие вехи",14,ui.MUTED)
			# Retain a compact textual value instead of a wide row of tags.
			var values:PackedStringArray=[]
			for level in milestones:values.append(str(level))
			ui._text(tags,"Ур. "+", ".join(values),15,ui.GOLD,true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var dispute:bool=false
	for pair in [["Ваше недовольство",from_viewer],["Недовольство собеседника",from_peer]]:
		var entry:Dictionary=pair[1]
		for kind in ["loot","treasury"]:
			var severity:float=clampf(float(entry.get(kind+"_grievance",0.0)),0.0,1.0)
			var count:int=int(entry.get(kind+"_unfair_count",0))
			if severity<=0.0:continue
			if not dispute:
				ui._line(parent);ui._text(parent,"Нерешённые споры",19,ui.GOLD)
				dispute=true
			var title:String="Трофеи" if kind=="loot" else "Казна"
			var supported:String=" · отмечено решений: %d"%count if count>0 else " · число решений не сохранилось"
			ui._text(parent,"%s · %s: %d%%%s"%[pair[0],title,roundi(severity*100.0),supported],15,ui.RED,true)
	if not dispute:return
	# Discussion belongs to the actual shared guild. Never offer to publish a
	# directional guild grievance into the world chat or promise forgiveness.
	if str(viewer.get("guild_id","" )).is_empty() or viewer.get("guild_id")!=a.get("guild_id") or not ui.game.has_method("chat_replies"):
		ui._text(parent,"Совместное обсуждение здесь недоступно.",14,ui.MUTED,true);return
	var wait:bool=float(ui.game.time_min)-maxf(float(from_viewer.get("last_loot_discussion",-10000.0)),float(from_peer.get("last_loot_discussion",-10000.0)))<60.0
	for option in ui.game.chat_replies("Гильдия",peer_id,{}):
		if str(option.get("id",""))!="loot_reconcile" or str(option.get("target_id",""))!=peer_id:continue
		var reply=ui._timed_button("chat_reply",parent,str(option.get("label","Обсудить спор")),func():
			for current in ui.game.chat_replies("Гильдия",peer_id,{}):
				if current.get("id")=="loot_reconcile" and current.get("target_id")==peer_id and bool(current.get("enabled",false)):
					ui._action("chat_reply",["loot_reconcile",peer_id,"Гильдия",current.get("context",{})]);return
			ui._show_notice("Собеседник или условия обсуждения изменились.");ui._render_center()
		,0,35,ui.TEAL)
		reply.set_meta("timing_base_disabled",not bool(option.get("enabled",false)) or wait)
		reply.tooltip_text="Обсуждение не гарантирует примирения." if not wait else "Спор уже обсуждали менее часа назад."
		ui._timing_control_refresh(reply)
		return
	ui._text(parent,"Обсуждение доступно, когда собеседник в сети и готов говорить.",14,ui.MUTED,true)

func _screen_history()->void:
	var a=ui._find_actor(ui.history_actor_id)
	if a.is_empty():ui._text(ui.center,"Игрок не найден.",18,ui.RED);return
	ui._heading(ui.center,"История сражений · "+str(a.get("nick","?")),"Все сохранённые результаты принадлежат именно этому герою.")
	var tabs=ui._h(ui.center,6)
	for pair in [["all","Все"],["arena","Арена"],["pve","PvE"],["guild","Гильдии"]]:
		var b=ui._button(tabs,pair[1],func():ui.history_filter=pair[0];ui.history_page=0;ui._render_center(),0,40)
		b.size_flags_horizontal=Control.SIZE_EXPAND_FILL;b.toggle_mode=true;b.set_pressed_no_signal(ui.history_filter==pair[0])
	ui._button(tabs,"Профиль",func():ui._profile(ui.history_actor_id,true),120,40)
	var logs:Array=[]
	var source=a.get("history",[])
	for idx in range(source.size()-1,-1,-1):
		var event=source[idx]
		if not event is Dictionary:continue
		var kind=str(event.get("kind","arena" if event.has("rating_delta") or event.has("opponent_id") else "pve"))
		if ui.history_filter=="arena" and kind!="arena" and not kind.begins_with("team_arena_"):continue
		if ui.history_filter=="pve" and (kind=="arena" or kind.begins_with("team_arena_") or kind.begins_with("guild")):continue
		if ui.history_filter=="guild" and not kind.begins_with("guild"):continue
		logs.append(event)
	var pages=maxi(1,ceili(float(logs.size())/ui.HISTORY_PAGE_SIZE));ui.history_page=clampi(ui.history_page,0,pages-1)
	var pager=ui._h(ui.center,6)
	var prev=ui._button(pager,"‹ Назад",func():ui.history_page-=1;ui._render_center(),98,35);prev.disabled=ui.history_page==0
	var page_label=ui._text(pager,"Страница %d / %d · %d боёв" % [ui.history_page+1,pages,logs.size()],16,ui.MUTED);page_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL;page_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var next=ui._button(pager,"Далее ›",func():ui.history_page+=1;ui._render_center(),98,35);next.disabled=ui.history_page>=pages-1
	if logs.is_empty():ui._text(ui.center,"Нет записей этой категории.",18,ui.MUTED)
	for event in logs.slice(ui.history_page*ui.HISTORY_PAGE_SIZE,mini(logs.size(),(ui.history_page+1)*ui.HISTORY_PAGE_SIZE)):
		var kind=str(event.get("kind","arena" if event.has("rating_delta") or event.has("opponent_id") else "pve"))
		var won=bool(event.get("won",false))
		var card=ui._panel(ui.center,Color("172e3b"),Color("5d987f") if won else Color("7a5056"),5)
		var row=ui._h(card,9)
		ui._text(row,ui._short_time(float(event.get("time",event.get("time_min",0)))),15,ui.MUTED)
		ui._text(row,{"arena":"Арена","dungeon":"Подземелье","tower":"Башня","boss":"Босс","guild_raid":"Рейд","guild_war":"Война","guild_mass_war":"30×30","party_dungeon":"Группа"}.get(kind,"PvE"),16,ui.GOLD)
		ui._text(row,"ПОБЕДА" if won else "ПОРАЖЕНИЕ",16,ui.GREEN if won else ui.RED)
		ui._text(row,str(event.get("opponent_nick",event.get("opponent","Противник"))),17,ui.IVORY,true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		if kind=="arena":
			var delta=int(event.get("rating_delta",event.get("delta",0)))
			ui._text(row,"%s%d Elo" % ["+" if delta>=0 else "",delta],16,ui.GREEN if delta>=0 else ui.RED)
			var id=str(event.get("opponent_id",""))
			if not id.is_empty() and not ui._find_actor(id).is_empty():
				ui._button(row,"Профиль",func():ui._profile(id),96,33)
				if ui.history_actor_id==str(ui._actor().get("id","")):
					var rev=ui._button(row,"Реванш",func():ui._battle_action("player_arena",[id]),101,33,ui.TEAL);rev.disabled=ui._energy(ui._actor())<10

