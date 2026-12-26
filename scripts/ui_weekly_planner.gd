extends RefCounted
## Compact one-week personal date browser. Only concrete next-24-hour
## existing Game actions are interactive; recurring future slots are read-only.
const GOLD=Color("dfc18d")
const IVORY=Color("eae7df")
const MUTED=Color("a7b3b8")
const TEAL=Color("77c3c4")
const GREEN=Color("a0d39d")
const RED=Color("e7a297")
const PANEL=Color("1b2832")
const EDGE=Color("58616a")
var ui
var selected_day:=0

func _init(owner)->void:ui=owner

func _short(parent:Control,text:String,size:int,color:Color)->Label:
	var l:Label=ui._text(parent,text,size,color)
	l.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;l.tooltip_text=text
	return l

func _hm(value:float,day_finish:float=-1.0)->String:
	if value==day_finish:return "24:00"
	var m:int=posmod(floori(value),1440)
	return "%02d:%02d"%[m/60,m%60]

func _date(value:float)->String:
	return ui._time_string(value) if value>=0.0 else "Не назначено"

func _time_label(row:Dictionary,day:Dictionary)->String:
	if row["start"]<0.0 or row["end"]<row["start"]:return "Сейчас"
	var start:float=maxf(float(row["start"]),float(day["start"]))
	var finish:float=minf(float(row["end"]),float(day["end"]))
	if row["start"]==row["end"]:return _hm(start)
	return "%s – %s"%[_hm(start),_hm(finish,float(day["end"]))]

func _status(row:Dictionary)->String:
	if row.get("organizer",false):return "Вы организатор сохранённого окна"
	if row.get("reserved",false):return "Отметка сохранена · без гарантии боя"
	if row.get("declined",false):return "Отмечено: не участвую"
	match str(row["state"]):
		"recurring":return "Повторяющееся окно · просмотр"
		"concrete":return "Согласовано · ближайшие 24 ч"
		"guild_plan":return "Назначено окно сбора"
		"tournament_window":return "Матч реальной турнирной сетки"
		"active":return "Начато · фактический резерв"
		"decision":return "До решения / хода"
		"calculating":return "Расчёт · конец неизвестен"
		"saved":return "Сохранено"
		"save":return "Ожидает подтверждения записи"
		"blocked":return "Часы мира остановлены"
		"unknown":return "Время неизвестно"
		"work":return "Работа · сохранённый график"
		"boundary":return "Граница сезона"
	return "Фактическая запись"

func _tone(row:Dictionary)->Color:
	if row["state"] in ["work","save"]:return GOLD
	if row["state"] in ["blocked","unknown"]:return RED
	if row.get("reserved",false):return GREEN
	if row["state"] in ["concrete","active","guild_plan","tournament_window"]:return TEAL
	return MUTED

func _open(row:Dictionary)->void:
	var kind:String=str(row.get("kind",""))
	if row.has("tournament_kind"):
		ui.rankings_ui.season_panel=str(row["tournament_kind"]);ui._go("seasons")
	elif kind.begins_with("team_arena"):
		var size:int=int(row.get("size",5 if kind=="team_arena_5v5" else 2))
		ui.arena_ui.mode=size;ui.arena_ui.sections[size]="calendar";ui._go("arena")
	elif kind.begins_with("guild_"):
		if ui.guild_ui!=null:ui.guild_ui.public_guild_id="";ui.guild_ui.browse_mode=false;ui.guild_ui.section="calendar"
		ui._go("guilds")
	elif kind.begins_with("party_"):ui._go("party")
	elif kind=="season":ui._go("seasons")
	elif kind in ["tower","dungeon","boss"]:ui._go(kind)
	else:ui._go("city")

func _submit(id:String,expected:Dictionary,revision:int,membership_epoch:int)->bool:
	# A view can outlive a roster revision or clock/consent boundary. Resolve
	# the exact fresh legal action again immediately before dispatch.
	var fresh:Dictionary=ui.game.weekly_planner()
	for row in fresh.get("rows",[]):
		if row.get("id")!=id:continue
		var actual:Dictionary=row.get("action",{})
		if actual.is_empty() or actual!=expected or int(row.get("revision",-1))!=revision or int(row.get("membership_epoch",-1))!=membership_epoch:break
		var result:Variant=ui._action(str(actual["method"]),actual["args"].duplicate(true))
		return result is Dictionary and bool(result.get("ok",false))
	ui._show_notice("Окно или состав изменились. Календарь обновлён; действие не начато.")
	ui._render_center(true)
	return false

func _show_row(parent:Control,row:Dictionary,day:Dictionary,now:float,unknown:bool=false)->void:
	var accent:=_tone(row)
	var card=ui._panel(parent,Color("26343b") if row["reserved"] else PANEL,accent.darkened(.4),6)
	card.set_meta("weekly_row",str(row["id"]))
	var h=ui._h(card,9)
	var t=ui._v(h,2);t.custom_minimum_size.x=124
	var timer:=_short(t,_time_label(row,day) if not unknown else "Сейчас",18,IVORY)
	timer.tooltip_text=_date(float(row["start"]))+" — "+_date(float(row["end"]))
	if unknown and float(row.get("due",-1))>=0.0:ui._text(t,"Срок: "+_date(float(row["due"])),15,TEAL,true)
	elif row["end"]>=0.0 and row["start"]<float(day["start"]):ui._text(t,"Продолжение",15,MUTED)
	var v=ui._v(h,2);v.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ui._text(v,str(row["title"]),19,IVORY,true)
	ui._text(v,_status(row),17,accent,true)
	ui._text(v,str(row["detail"]),17,MUTED,true)
	for conflict in row["conflicts"]:ui._text(v,str(conflict),17,RED,true)
	var controls=ui._v(h,4)
	controls.custom_minimum_size.x=128
	var action:Dictionary=row.get("action",{})
	# One exact action at the first visible part of a cross-midnight window.
	# Continuation on following day is the same record, not another booking.
	var first_day:int=floori(maxf(now,float(row["start"]))/1440.0)
	if not action.is_empty() and first_day==int(day["day"]):
		var expected:Dictionary=action.duplicate(true);var id:String=str(row["id"])
		var revision:int=int(row.get("revision",-1));var epoch:int=int(row.get("membership_epoch",-1))
		var btn=ui._button(controls,str(action["label"]),func():_submit(id,expected,revision,epoch),145,34,TEAL)
		btn.set_meta("weekly_action",action.duplicate(true))
		btn.set_meta("weekly_action_row",id);btn.set_meta("weekly_action_revision",revision);btn.set_meta("weekly_action_epoch",epoch)
		btn.tooltip_text="Только точное существующее игровое окно. Результат после фактического завершения и сохранения операции."
	if not str(row["kind"]) in ["work","clock","save"]:
		var detail=ui._button(controls,"Открыть",func():_open(row),122,31,MUTED)
		detail.set_meta("weekly_detail",str(row["id"]))

func render()->void:
	var data:Dictionary=ui.game.weekly_planner()
	if not data.get("ok",false):
		ui._text(ui.center,"Личный план пока недоступен.",18,MUTED,true);return
	var rows:Array=data["rows"];var days:Array=data["days"]
	selected_day=clampi(selected_day,0,days.size()-1)
	var hero=ui._panel(ui.center,Color("24363e"),Color("786b50"),8)
	var body=ui._v(hero,4)
	var headline=ui._h(body,8)
	ui._text(headline,"Личный план · сегодня и 6 следующих игровых дней",23,GOLD,true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var count:int=0;var accepted:int=0
	for r in rows:
		if r.get("state") in ["recurring","concrete","attending"]:count+=1
		if r.get("reserved",false):accepted+=1
	ui._text(body,"Окон арены: %d · Отмечено: %d. Это не обещание боёв или наград."%[count,accepted],16,TEAL,true)
	ui._text(body,str(data["work_caption"]),17,MUTED,true)
	if not bool(data["action_available"]):ui._text(body,"Сейчас просмотр: герой занят, идёт загрузка, либо запись/часы ещё не подтверждены.",15,RED,true)
	var nav=ui._h(ui.center,5)
	for i in days.size():
		var d:Dictionary=days[i]
		var label:String=("%s · %d"%["Сегодня" if i==0 else "День %d"%(int(d["day"])+1),d["ids"].size()])
		var b=ui._button(nav,label,func():selected_day=i;ui._render_center(true),0,40,TEAL)
		b.size_flags_horizontal=Control.SIZE_EXPAND_FILL;ui._nav_skin(b);b.toggle_mode=true;b.set_pressed_no_signal(i==selected_day)
		b.add_theme_font_size_override("font_size",18);b.set_meta("weekly_day",i)
		b.tooltip_text="День %d · %d фактических записей/повторяющихся окон"%[int(d["day"])+1,d["ids"].size()]
	var day:Dictionary=days[selected_day]
	var title=ui._h(ui.center,8)
	title.set_meta("weekly_day_heading",true)
	# Both labels reserve horizontal width; wrapping a non-expanding HBox
	# sibling can assign it almost zero width and push all rows below fold.
	_short(title,"День %d · Записей: %d"%[int(day["day"])+1,day["ids"].size()],22,GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var hint:=_short(title,"Отметка только в ближайшие 24 игровых часа",16,MUTED)
	hint.custom_minimum_size.x=390
	hint.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	if selected_day==0 and not data["unscheduled"].is_empty():
		for r in data["unscheduled"]:_show_row(ui.center,r,day,float(data["now"]),true)
	if day["ids"].is_empty():
		var empty=ui._panel(ui.center,PANEL,EDGE,8)
		ui._text(empty,"На этот день нет сохранённых событий или согласованных игровых окон. Это не означает, что весь день свободен.",17,MUTED,true)
	for row in rows:
		if row["id"] in day["ids"]:_show_row(ui.center,row,day,float(data["now"]))
	var party:Dictionary=data.get("party",{})
	if not party.is_empty():
		var footer=ui._panel(ui.center,Color("202e37"),EDGE,6)
		var h=ui._h(footer,8)
		var col=ui._v(h,2);col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(col,"Группа · %s · %d/%d"%[party["name"],party["members"],party["target"]],17,GOLD,true)
		var details:String="Цель: подземелье %d, этап %d · %s. "%[int(party["dungeon_id"])+1,party["stage"],party["difficulty"]]+str(party["detail"])
		if float(party["earliest"])>float(data["now"]):details+=" Доступно не раньше "+_date(float(party["earliest"]))+"."
		ui._text(col,details,17,MUTED,true)
		ui._button(h,"Группа",func():ui._go("party"),100,33,TEAL)
	ui._text(ui.center,"Повторы дальше 24 ч доступны только для просмотра. Рабочие пересечения показаны лишь по сохранённому графику, сон и отдых — только по фактическому резерву.",15,MUTED,true)
