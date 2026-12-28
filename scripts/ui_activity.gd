extends RefCounted
## Read-only presentation of the canonical Game activity API. This controller
## never consults scheduler internals, advances the clock, or computes rewards.
const Calendar=preload("res://scripts/ui_calendar.gd")
const NAMES:Dictionary={
	"dungeon":"Подземелье","tower":"Башня","boss":"Мировой босс","arena":"Арена 1×1",
	"team_arena_2v2":"Арена 2×2","team_arena_5v5":"Арена 5×5","party_dungeon":"Групповой поход",
	"guild_raid":"Рейд гильдии","guild_war":"Война гильдий","guild_mass_war":"Массовая война",
	"rest":"Короткий отдых","sleep":"Сон","equip":"Надеть предмет","unequip":"Снять предмет",
	"quick_equip":"Подбор экипировки","upgrade":"Заточка","sell":"Продажа предмета","sell_rarity":"Продажа предметов",
	"pack_buy":"Покупка ключей","pack_open":"Открытие сундуков","buy_gear":"Покупка снаряжения",
	"buy_crystals":"Виртуальная покупка кристаллов","daily":"Ежедневный подарок","tower_claim":"Награда башни",
	"collection_claim":"Награда коллекции","cosmetic_equip":"Выбор внешности","title_equip":"Выбор титула",
	"auction_list":"Выставление лота","auction_bid":"Ставка","auction_buy":"Выкуп лота","auction_cancel":"Снятие лота",
	"auction_claim":"Получение золота","formation":"Выбор позиции","chat_reply":"Ответ в чате",
	"party_create":"Создание группы","party_set_goal":"Назначение цели группы","party_join":"Вступление в группу",
	"party_invite":"Приглашение в группу","party_respond_invite":"Ответ на приглашение","party_decide_application":"Решение по заявке",
	"party_leave":"Выход из группы","party_kick":"Исключение из группы","party_disband":"Роспуск группы",
	"party_offer_help":"Запрос помощи","party_friend_offer":"Приглашение друга","team_create":"Создание команды",
	"team_recruit":"Приглашение в команду","team_apply":"Заявка в команду","team_decide_application":"Решение команды",
	"team_leave":"Выход из команды","team_disband":"Роспуск команды","team_schedule":"Расписание команды",
	"team_defense":"Подготовка обороны","team_attendance":"Подтверждение участия",
	"guild_create":"Создание гильдии","guild_join":"Вступление в гильдию","guild_leave":"Выход из гильдии",
	"guild_invite":"Приглашение в гильдию","guild_kick":"Исключение из гильдии","guild_invest":"Вклад в гильдию",
	"guild_set_attendance":"Подтверждение участия","guild_set_loot_policy":"Настройка добычи","guild_set_recruit_policy":"Настройка приёма",
}
var ui:Control
var panel:Control
var label:Label
var progress:ProgressBar
var forward:Button
var physiology:Label
var save_retry:Button
var status:Dictionary={}
var last_key:String=""

func _init(owner:Control)->void:ui=owner

static func enabled(game:Variant)->bool:
	return is_instance_valid(game) and game.has_method("activity_scheduler_enabled") and bool(game.activity_scheduler_enabled())

static func current(game:Variant)->Dictionary:
	if not enabled(game):return {}
	if game.has_method("activity_status"):
		var state=game.activity_status("player")
		if state is Dictionary:return state
	# Only the explicitly enabled development stage can lack the final API.
	# Fail closed on mutations, do not invent deadlines or completion.
	return {"ok":false,"busy":true,"active":{},"defense":{},"pending_save":false,"fast_forward":false}

static func flag(v:Variant)->bool:
	if v is Dictionary or v is Array:return not v.is_empty()
	return bool(v)

static func kind_name(kind:String)->String:return str(NAMES.get(kind,"Действие героя"))

static func time_text(ms:int)->String:
	var seconds:int=maxi(0,ceili(float(ms)/1000.0))
	if seconds>=3600:return "%d:%02d:%02d"%[seconds/3600,(seconds%3600)/60,seconds%60]
	return "%02d:%02d"%[seconds/60,seconds%60]

static func active_state(state:Dictionary)->Dictionary:
	var value=state.get("active",{})
	return value if value is Dictionary else {}

static func manual_locked(state:Dictionary)->bool:return bool(active_state(state).get("manual",false))

static func blocked(game:Variant,method:String,args:Array=[])->bool:
	if not enabled(game):return false
	var s:=current(game);var a:=active_state(s)
	if method in ["save_game","activity_cancel_fast_forward"]:return false
	if flag(s.get("pending_save",false)):return true
	if not bool(s.get("ok",false)):return true
	if method=="set_speed":return flag(s.get("fast_forward",false)) or (manual_locked(s) and (args.is_empty() or not int(args[0]) in [0,1]))
	if method=="activity_advance_until_wake":return str(a.get("kind",""))!="sleep" or flag(s.get("fast_forward",false))
	if method in ["manual_step","manual_auto","manual_forfeit"]:return not manual_locked(s) or str(a.get("status",""))!="manual_wait" or int(a.get("remaining_ms",0))<=0
	if method=="set_auto_farm" and not args.is_empty() and not bool(args[0]):return false
	# An independent passive defense can coincide with rest/sleep only; Game
	# remains the final authority and never gets a second active reservation.
	if method in ["rest_player","sleep_player"]:return not a.is_empty() or flag(s.get("fast_forward",false))
	if bool(s.get("busy",false)) or flag(s.get("fast_forward",false)):return true
	if game.has_method("activity_physiology_view"):
		var p=game.activity_physiology_view("player")
		if p is Dictionary and p.get("ok",false) and not p.get("can_active",true):return true
	return false

static func reason(game:Variant)->String:
	var s:=current(game);var a:=active_state(s)
	if flag(s.get("pending_save",false)):return "Действие ожидает подтверждения записи. Можно повторить сохранение."
	if flag(s.get("fast_forward",false)):return "Мир продвигается до пробуждения. Можно остановить перемотку."
	if not a.is_empty():return "%s · осталось %s игрового времени. Новое действие после завершения."%[kind_name(str(a.get("kind",""))),time_text(int(a.get("remaining_ms",0)))]
	if bool(s.get("busy",false)):return "Герой участвует в обороне. Доступен короткий отдых или сон."
	if game.has_method("activity_physiology_view"):
		var p=game.activity_physiology_view("player")
		if p is Dictionary and p.get("ok",false) and not p.get("can_active",true):return "Герою нужен продолжительный отдых (сон 6–8 игровых часов)."
	return "Действие пока недоступно."

func build(parent:Control)->void:
	panel=ui._panel(parent,Color("172730"),Color("4e6870"),3)
	panel.set_meta("activity_status_panel",true)
	var row=ui._h(panel,8)
	label=ui._text(row,"",15,ui.TEAL);label.size_flags_horizontal=Control.SIZE_EXPAND_FILL;label.set_meta("activity_status_text",true)
	label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	progress=ProgressBar.new();progress.min_value=0;progress.max_value=100;progress.show_percentage=false;progress.custom_minimum_size=Vector2(148,12);progress.set_meta("activity_progress",true);row.add_child(progress)
	physiology=ui._text(row,"",14,ui.MUTED);physiology.set_meta("activity_physiology",true)
	forward=ui._button(row,"До пробуждения",func():
		if flag(current(ui.game).get("fast_forward",false)):ui._action("activity_cancel_fast_forward",[],false)
		else:ui._action("activity_advance_until_wake",[],false)
	,162,28,ui.TEAL);forward.set_meta("activity_wake_button",true)
	save_retry=ui._button(row,"Повторить запись",func():ui._action("save_game",[],false),154,28,ui.TEAL);save_retry.set_meta("activity_save_retry",true)
	refresh()

func refresh()->void:
	if not is_instance_valid(panel):return
	status=current(ui.game)
	var a:=active_state(status)
	var defense:Variant=status.get("defense",{})
	var save_pending:=flag(status.get("pending_save",false))
	var advancing:=flag(status.get("fast_forward",false))
	panel.visible=enabled(ui.game) and (save_pending or ui.current_tab not in ["battle","manual"] or (ui.current_tab=="battle" and (not a.is_empty() or flag(defense))))
	if not panel.visible:return
	var text:String="Свободен · следующее действие доступно"
	if not status.get("ok",false):text="Ожидается состояние планировщика"
	elif save_pending:text="Операция ожидает подтверждения сохранения"
	elif not a.is_empty():
		var remaining:=int(a.get("remaining_ms",0));var kind:=str(a.get("kind",""))
		text=kind_name(kind)+" · "+("решение: "+time_text(remaining)+" · ×1" if a.get("status","")=="manual_wait" else ("осталось "+time_text(remaining)+" игрового времени" if remaining>0 else "ожидание расчёта текущего события"))
		if int(ui.game.time_scale)==0 and not advancing:text+=" · пауза"
		if advancing:text+=" · перемотка до пробуждения"
	if defense is Dictionary and not defense.is_empty():
		var passive_text="Пассивная оборона: "+time_text(int(defense.get("remaining_ms",0)))
		text=text+" · "+passive_text if not a.is_empty() or save_pending else passive_text
	var phys:Dictionary={}
	if ui.game.has_method("activity_physiology_view"):phys=ui.game.activity_physiology_view("player")
	if phys.get("ok",false) and not phys.get("can_active",true) and a.is_empty() and not save_pending:text="Нужен продолжительный отдых · сон 6–8 ч"
	label.text=text;label.tooltip_text=text
	label.add_theme_color_override("font_color",ui.RED if save_pending else ui.TEAL)
	progress.visible=not a.is_empty() and not save_pending
	if progress.visible:
		var duration:=maxi(1,int(a.get("due_ms",0))-int(a.get("start_ms",0)))
		if str(a.get("status",""))=="manual_wait":duration=60000
		progress.value=clampf(100.0*(1.0-float(a.get("remaining_ms",0))/float(duration)),0,100)
		progress.tooltip_text="Доля текущего игрового интервала. Награда только после завершения и подтверждения записи."
	physiology.visible=bool(phys.get("ok",false))
	if physiology.visible:
		physiology.text="Нагрузка %d%%"%clampi(roundi(float(phys.get("fatigue_percent",0))),0,100)
		physiology.tooltip_text="Нагрузка бодрствования, отдельно от боевой энергии. До предела: "+time_text(int(phys.get("awake_remaining_ms",0)))+". Сон или длительный отдых восстанавливают её."
	save_retry.visible=save_pending
	forward.visible=str(a.get("kind",""))=="sleep" or advancing
	forward.text="Стоп перемотки" if advancing else "До пробуждения"
	forward.disabled=save_pending or (not advancing and blocked(ui.game,"activity_advance_until_wake"))
	forward.tooltip_text="Явное продвижение настоящего игрового мира; дела всех NPC продолжаются. Не отменяет сон и не выдаёт наград."

func rest_menu()->void:
	if not enabled(ui.game):ui._action("rest_player",[15]);return
	if blocked(ui.game,"rest_player") or ui._catching_up():ui._show_notice(reason(ui.game));return
	if is_instance_valid(ui.modal):ui._close_modal()
	var modal=Control.new();modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);modal.z_index=9;ui.add_child(modal);ui.modal=modal
	modal.set_meta("activity_rest_menu",true)
	var fade=ColorRect.new();fade.color=Color(0.01,.012,.02,.78);fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);modal.add_child(fade)
	var cent=CenterContainer.new();cent.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);modal.add_child(cent)
	var card=ui._panel(cent,Color("1b2932"),Color("796d50"),14);card.custom_minimum_size=Vector2(610,0)
	var v=ui._v(card,8);ui._text(v,"Отдых героя",25,ui.GOLD)
	ui._text(v,"Мир продолжает жить. Здесь нет наград за ожидание.",16,ui.MUTED,true)
	ui._text(v,"Короткий отдых · 5–15 игровых минут",18,ui.TEAL)
	var row=ui._h(v,6)
	for minutes in [5,10,15]:
		var b=ui._button(row,"%d мин."%minutes,func():ui._close_modal();ui._action("rest_player",[minutes]),120,40,ui.GREEN);b.set_meta("activity_rest_minutes",minutes)
	ui._line(v);ui._text(v,"Сон · 6–8 игровых часов",18,ui.TEAL)
	ui._text(v,"Сон снижает накопленную нагрузку. После начала можно явно промотать мир до пробуждения или оставить обычную скорость.",15,ui.MUTED,true)
	var choices:Array=[]
	for hours in [6,7,8]:
		var sleep_row=ui._h(v,8)
		var b=ui._button(sleep_row,"%d ч."%hours,func():ui._close_modal();ui._action("sleep_player",[hours*60,false]),95,38,ui.GREEN);b.set_meta("activity_sleep_minutes",hours*60)
		var details=ui._v(sleep_row,1);details.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var wake=ui._text(details,"",16,ui.IVORY,true);wake.set_meta("sleep_wake_preview",hours*60)
		var warning=ui._text(details,"",14,ui.MUTED,true);warning.set_meta("sleep_overlap_preview",hours*60)
		choices.append([hours*60,wake,warning])
	var refresh_choices=func():
		if not is_instance_valid(modal):return
		var now:float=float(ui.game.calendar_minutes())
		var windows:Array=Calendar.committed_windows(ui.game,ui._actor(),now+480.0)
		for choice in choices:
			var wake_at:float=now+float(choice[0])
			var overlaps:Array=Calendar.sleep_overlaps(windows,now,wake_at)
			choice[1].text="Если начать сейчас: "+ui._time_string(wake_at)
			var titles:Array=overlaps.map(func(row):return str(row["title"]))
			var warning:Label=choice[2]
			warning.text="Нет пересечений с отмеченными событиями" if titles.is_empty() else "Пересечение: "+", ".join(titles.slice(0,2))+(" и ещё %d"%[titles.size()-2] if titles.size()>2 else "")
			warning.tooltip_text="; ".join(overlaps.map(func(row):return str(row["title"])+" · "+ui._time_string(float(row["start"]))+" — "+ui._time_string(float(row["end"]))))
			warning.add_theme_color_override("font_color",ui.MUTED if titles.is_empty() else ui.RED)
	refresh_choices.call()
	var preview_timer=Timer.new();preview_timer.wait_time=1.5;preview_timer.timeout.connect(refresh_choices);modal.add_child(preview_timer);preview_timer.start()
	ui._text(v,"Пересечения не запрещают сон. Участие может быть пропущено.",14,ui.MUTED,true)
	ui._button(v,"Закрыть",ui._close_modal,0,35,ui.TEAL)
