extends RefCounted
## Compact seasons workspace. Reads only Game.tournament_status; submits
## only Game.tournament_register / tournament_rsvp and re-renders committed state.
const SocialSkin=preload("res://scripts/ui_social_skin.gd")
const Heraldry=preload("res://scripts/ui_heraldry.gd")
const GOLD=Color("dfc18d")
const IVORY=Color("eae7df")
const MUTED=Color("a7b3b8")
const TEAL=Color("77c3c4")
const GREEN=Color("a0d39d")
const RED=Color("e7a297")
const PANEL=Color("1b2832")
const EDGE=Color("58616a")
var ui
var chosen_epochs:Dictionary={}
var chosen_rounds:Dictionary={}
var standings_expanded:Dictionary={}

func _init(owner)->void:ui=owner

func _date(ms:int)->String:
	if ms<0:return "Не определено"
	var minutes:float=float(ms)/60000.0+float(ui.game.clock_origin_min)
	return ui._time_string(minutes)+(":%02d"%int((ms/1000)%60) if ms%60000!=0 else "")

func _short(s:String,parent:Control,sz:int,color:Color)->Label:
	var label:Label=ui._text(parent,s,sz,color)
	label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	label.tooltip_text=s
	return label

func _stat(parent:Control,caption:String,value:String,tone:Color=GOLD)->void:
	SocialSkin.metric(ui,parent,caption,value,tone)

func _action_register(kind:String)->void:
	var result:Dictionary=ui.game.tournament_register(kind)
	if result.get("ok",false):ui._show_notice("Гильдия зарегистрирована. Составы подтверждают участие отдельно.")
	else:ui._show_notice(str(result.get("error","Регистрация не подтверждена.")))
	ui._render_center(true)

func _action_rsvp(kind:String,match_id:String,yes:bool)->void:
	var result:Dictionary=ui.game.tournament_rsvp(kind,match_id,yes)
	if result.get("ok",false):ui._show_notice("Участие подтверждено." if yes else "Участие отменено.")
	else:ui._show_notice(str(result.get("error","Ответ не сохранён.")))
	ui._render_center(true)

func _epoch_picker(parent:Control,data:Dictionary,kind:String)->void:
	var epochs:Array=data.get("epochs",[])
	if epochs.size()<2:return
	var row=ui._h(parent,8)
	ui._text(row,"Архив турнирных сезонов",15,MUTED).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var select:=OptionButton.new()
	select.custom_minimum_size=Vector2(245,30)
	select.add_theme_font_size_override("font_size",15)
	row.add_child(select)
	for i in epochs.size():
		var epoch:Dictionary=epochs[i]
		select.add_item("Сезон %d%s"%[int(epoch["index"])+1," · текущий" if epoch["current"] else " · архив"])
		if epoch["id"]==data["epoch_id"]:select.select(i)
	select.item_selected.connect(func(i:int):
		chosen_epochs[kind]=epochs[i]["id"]
		ui._render_center(true))
	select.set_meta("tournament_epoch_picker",true)

func _window(row:Dictionary,now:int)->String:
	match str(row["status"]):
		"settled":return "Завершён "+_date(int(row["ended_ms"]))
		"running":return "Начат "+_date(int(row["started_ms"]))+(" · конец "+_date(int(row["ended_ms"])) if int(row["ended_ms"])>=0 else " · время окончания вычисляется")
		"void":return "Нет двух участников предыдущего раунда" if "" in row["guild_ids"] else "Окно закрыто без боя"
		_:return ("Окно истекло · ожидает обработки" if now>=int(row["close_ms"]) else "Сбор открыт до "+_date(int(row["close_ms"]))) if now>=int(row["open_ms"]) else ("Начало окна "+_date(int(row["open_ms"]))+" · до "+_date(int(row["close_ms"])))

func _status(row:Dictionary)->String:
	match str(row["status"]):
		"settled":return "Победитель: "+str(row["winner_name"]) if not str(row["winner"]).is_empty() else "Без прохода в следующий раунд"
		"running":return "Реальный бой идёт"
		"void":return "Не сыгран · победителя нет"
		_:return "Ожидает двух полных составов"

func _match(parent:Control,row:Dictionary,kind:String,now:int,size:int)->void:
	var hue:Color=GOLD if row["own"] else EDGE
	var plate=SocialSkin.surface(ui,parent,hue,7)
	plate.set_meta("tournament_match_id",row["id"])
	var column=ui._v(plate,4)
	var line=ui._h(column,8)
	var side_a=ui._h(line,6);side_a.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if not str(row["guild_ids"][0]).is_empty():ui._texture(side_a,Heraldry.crest(str(row["guild_ids"][0])),42,42)
	var left=ui._v(side_a,1);left.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var versus=ui._text(line,"VS",21,GOLD);versus.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	var side_b=ui._h(line,6);side_b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if not str(row["guild_ids"][1]).is_empty():ui._texture(side_b,Heraldry.crest(str(row["guild_ids"][1])),42,42)
	var right=ui._v(side_b,1);right.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var p1:=_short(str(row["names"][0]),left,16,GREEN if row["winner"]==row["guild_ids"][0] and not row["winner"].is_empty() else IVORY)
	p1.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var p2:=_short(str(row["names"][1]),right,16,GREEN if row["winner"]==row["guild_ids"][1] and not row["winner"].is_empty() else IVORY)
	p2.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if row["status"]=="waiting":
		ui._text(left,("Согласие %d · готовы %d/%d"%[row["consent"][0],row["ready"][0],size]+(" · нет главы/офицера" if not row["manager_ready"][0] else "")) if now>=int(row["open_ms"]) else "Согласие %d"%row["consent"][0],13,MUTED,true)
		ui._text(right,("Согласие %d · готовы %d/%d"%[row["consent"][1],row["ready"][1],size]+(" · нет главы/офицера" if not row["manager_ready"][1] else "")) if now>=int(row["open_ms"]) else "Согласие %d"%row["consent"][1],13,MUTED,true)
	var details=ui._h(column,7)
	var info=ui._v(details,1);info.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var accent:Color=GREEN if not str(row["winner"]).is_empty() else (RED if row["status"]=="void" else TEAL)
	_short(_status(row),info,15,accent)
	ui._text(info,_window(row,now),13,MUTED,true)
	if not str(row["receipt"]).is_empty():
		var receipt=ui._text(info,"Канонический протокол: "+str(row["receipt"]),13,MUTED)
		receipt.set_meta("tournament_receipt",row["receipt"])
	if row["own"] and row["status"]=="waiting":
		var controls=ui._v(details,3)
		ui._text(controls,"Ваш ответ: "+("участвую" if row["rsvp"]=="yes" else ("не участвую" if row["rsvp"]=="no" else "не дан")),14,GOLD)
		var buttons=ui._h(controls,4)
		var yes=ui._button(buttons,"Участвую",func():_action_rsvp(kind,str(row["id"]),true),99,31,TEAL)
		yes.disabled=not bool(row["can_rsvp"]) or row["rsvp"]=="yes";yes.set_meta("tournament_rsvp",true)
		var no=ui._button(buttons,"Не участвую",func():_action_rsvp(kind,str(row["id"]),false),105,31,RED)
		no.disabled=not bool(row["can_rsvp"]) or row["rsvp"]=="no";no.set_meta("tournament_rsvp",false)
		yes.tooltip_text="Согласие не гарантирует место: в момент начала нужны полные реальные составы и доступная энергия."

func _standings(parent:Control,data:Dictionary,key:String)->void:
	var entries:Array=data["standings"]
	var title=ui._h(parent,8)
	ui._text(title,"Турнирная таблица · %d гильдий"%entries.size(),20,GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if entries.size()>8:
		ui._button(title,"Свернуть" if standings_expanded.get(key,false) else "Все %d"%entries.size(),func():
			standings_expanded[key]=not standings_expanded.get(key,false)
			ui._render_center(true),105,32,TEAL)
	if entries.is_empty():
		ui._text(parent,"Ни одна подходящая гильдия ещё не зарегистрирована.",15,MUTED,true)
		return
	var surface=SocialSkin.surface(ui,parent,EDGE,0)
	var body=ui._v(surface,2)
	var headers=ui._h(body,8)
	_short("ГИЛЬДИЯ",headers,13,MUTED).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	for col in ["ПОСЕВ","ELO ПРИ ВХОДЕ","ИГРЫ","В / П"]:
		var x:=_short(col,headers,13,MUTED);x.custom_minimum_size.x=96;x.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	for i in mini(entries.size(),entries.size() if standings_expanded.get(key,false) else 8):
		var e:Dictionary=entries[i]
		var accent:Color=GOLD if e["id"]==data["own_id"] else EDGE
		var row=SocialSkin.row(ui,body,i,false,accent if e["id"]==data["own_id"] else Color(0,0,0,0))
		if not str(e.get("id","")).is_empty():ui._texture(row,Heraldry.crest(str(e["id"])),30,30)
		_short(str(e["name"])+((" · ваша" if data["current"] else " · ваша нынешняя") if e["id"]==data["own_id"] else ""),row,15,IVORY).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		for value in [str(e["seed"]) if int(e["seed"])>0 else "—",str(e["seed_rating"]),str(e["played"]),"%d / %d"%[e["wins"],e["losses"]]]:
			var l:=_short(value,row,15,GOLD if e["id"]==data["own_id"] else IVORY);l.custom_minimum_size.x=96;l.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER

func render(kind:String)->void:
	var data:Dictionary=ui.game.tournament_status(kind,str(chosen_epochs.get(kind,"")))
	if not data.get("available",false):
		var empty=ui._panel(ui.center,PANEL,EDGE,10);var v=ui._v(empty,4)
		ui._text(v,"Турнирных матчей ещё нет",23,GOLD)
		ui._text(v,"Новая 30-дневная эпоха начинается после прежнего календаря: "+_date(int(data.get("season_end_ms",-1)))+". Исторические результаты не создаются задним числом.",16,MUTED,true)
		return
	var key:String=str(data["epoch_id"])+":"+kind
	var hero=SocialSkin.surface(ui,ui.center,GOLD,7)
	var h=ui._v(hero,6)
	var headline=ui._h(h,8)
	ui._text(headline,"Гильдейский турнир %d×%d · Сезон %d"%[data["size"],data["size"],int(data["index"])+1],24,GOLD,true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ui._button(headline,"Обновить",func():ui._render_center(true),95,32,TEAL)
	_epoch_picker(h,data,kind)
	var metrics=ui._h(h,12)
	_stat(metrics,"РЕГИСТРАЦИЯ",str(data["registered"])+" гильдий")
	_stat(metrics,"СЕТКА",str(data["qualified"])+" мест" if data["closed"] else "После регистрации",TEAL)
	_stat(metrics,"ЧЕМПИОН",str(data["champion_name"]) if not str(data["champion_name"]).is_empty() else "Не определён",GREEN if not str(data["champion_name"]).is_empty() else MUTED)
	ui._text(h,"Регистрация до "+_date(int(data["registration_end_ms"]))+" · сезон до "+_date(int(data["end_ms"]))+" · карьерный рейтинг, имущество и экипировка сохраняются.",14,MUTED,true)
	if data["current"]:
		var entry=ui._h(h,8)
		var info=ui._v(entry,2);info.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(info,"Ваша гильдия: "+(data["own_name"] if not str(data["own_name"]).is_empty() else "Нет гильдии"),16,IVORY,true)
		ui._text(info,"Заявка подтверждена. Каждый боец отвечает отдельно." if data["own_registered"] else str(data["registration_problem"]),14,TEAL if data["own_registered"] else MUTED,true)
		if not data["own_registered"]:
			var register=ui._button(entry,"Зарегистрировать гильдию",func():_action_register(kind),218,38,TEAL)
			register.disabled=not bool(data["can_register"]);register.set_meta("tournament_register",kind)
	var next:Dictionary=data.get("next",{})
	if not next.is_empty():
		var n=SocialSkin.surface(ui,ui.center,TEAL,6);var v=ui._v(n,3)
		ui._text(v,"Ближайший матч вашей гильдии" if next["own"] and data["current"] else "Ближайший матч турнира",18,TEAL)
		ui._text(v,"%s  ·  %s"%next["names"],18,IVORY,true)
		ui._text(v,_window(next,int(data["now_ms"])),15,MUTED,true)
	var rounds:Array=data["rounds"]
	if rounds.is_empty():
		ui._text(ui.center,"Сетка ещё не сформирована" if not data["closed"] else "Сетка не сформирована: недостаточно подходящих зарегистрированных гильдий.",18,MUTED,true)
	else:
		var nav=ui._h(ui.center,5)
		ui._text(nav,"Сетка",20,GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var selected:int=clampi(int(chosen_rounds.get(key,rounds.size()-1)),0,rounds.size()-1)
		for i in rounds.size():
			var label:String="Финал" if rounds[i].size()==1 else "Раунд %d"%(i+1)
			var b=ui._button(nav,label,func():chosen_rounds[key]=i;ui._render_center(true),86,32,TEAL)
			b.toggle_mode=true;b.set_pressed_no_signal(i==selected)
		for row in rounds[selected]:_match(ui.center,row,kind,int(data["now_ms"]),int(data["size"]))
	_standings(ui.center,data,key)
	ui._text(ui.center,"Победа появляется только после настоящего завершённого боя и канонического протокола. Недобор, отказ или пропуск окна не создают победителя или турнирных выплат.",14,MUTED,true)
