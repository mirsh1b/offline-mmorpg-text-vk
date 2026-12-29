extends RefCounted

# Unified world calendar. Planned rows are sourced only from authoritative
# Guild/TeamArena APIs and the existing world cycle, never invented NPC dates.
const SocialSkin=preload("res://scripts/ui_social_skin.gd")
const Timing=preload("res://scripts/ui_group_timing.gd")
const GOLD=Color("e4c28a")
const IVORY=Color("eee9df")
const MUTED=Color("adb8bd")
const GREEN=Color("9cd09b")
const RED=Color("ea9b8a")
const TEAL=Color("7dc5c8")
const PANEL=Color("1b2630")
const EDGE=Color("4b514c")
var ui
var filter="all"
var horizon=360
var page=0

func render(owner)->void:
	ui=owner
	ui._scene_banner("city","Календарь Рубежа","Подтверждённые планы, личные действия и реальные окна мира. Время в игре, не реальные часы.",86)
	var all:Array=_collect()
	var rows:Array=all.filter(func(row):return filter=="all" or (filter=="booked" and _is_commitment(row)) or filter==str(row.get("group","")))
	var toolbar=ui._h(SocialSkin.surface(ui,ui.center,TEAL,4),8)
	var clock=ui._v(toolbar,1);clock.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ui._text(clock,"ИГРОВОЕ ВРЕМЯ · ×%s"%ui.game.time_scale,14,MUTED)
	ui._text(clock,ui._time_string(ui._display_time()),22,GOLD)
	var period=OptionButton.new();period.add_item("6 игровых часов");period.add_item("24 игровых часа");period.select(0 if horizon==360 else 1);period.custom_minimum_size.x=168;toolbar.add_child(period)
	period.item_selected.connect(func(idx):horizon=360 if idx==0 else 1440;page=0;ui._render_center())
	ui._button(toolbar,"Обновить",ui._render_center,114,34,TEAL)
	var filters=ui._h(ui.center,5)
	for pair in [["all","Все"],["guild","Гильдия"],["arena","Арена"],["world","Мир"],["personal","Герой"],["booked","Мои записи"]]:
		var button=ui._button(filters,pair[1],func():filter=pair[0];page=0;ui._render_center(),0,35,TEAL)
		ui._nav_skin(button);button.toggle_mode=true;button.set_pressed_no_signal(filter==pair[0]);button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_summary(all)
	Timing.mount(ui,ui.center)
	var count:int=rows.size();var limit:int=9 if ui.chat_expanded else 12
	var pages:int=maxi(1,ceili(float(count)/float(limit)));page=clampi(page,0,pages-1)
	SocialSkin.chapter(ui,ui.center,"Расписание","%d событий в выбранном периоде"%count)
	var schedule_panel=SocialSkin.surface(ui,ui.center,EDGE,0)
	schedule_panel.set_meta("calendar_schedule",true)
	var table=ui._v(schedule_panel,0)
	var header=_row(table,0,true)
	SocialSkin.cell_label(_cell(header,"КОГДА",155,14,MUTED),155,.9)
	SocialSkin.cell_label(_cell(header,"СОБЫТИЕ",190,14,MUTED),190,2.1)
	SocialSkin.cell_label(_cell(header,"СОСТОЯНИЕ",146,14,MUTED),146,1.0)
	_cell(header,"УЧАСТИЕ",270,14,MUTED)
	if rows.is_empty():_cell(_row(table,0),"В выбранном периоде у вас нет отмеченных событий." if filter=="booked" else "В этом периоде нет доступных или подтверждённых событий.",0,17,MUTED,true)
	for i in range(page*limit,mini(count,(page+1)*limit)):_event_row(table,rows[i],i)
	var footer=ui._h(ui.center,8)
	ui._button(footer,"‹ Назад",func():page-=1;ui._render_center(),105,32,TEAL).disabled=page<=0
	_cell(footer,"%d–%d из %d · страница %d/%d"%[page*limit+1 if count>0 else 0,mini(count,(page+1)*limit),count,page+1,pages],0,15,MUTED,true)
	ui._button(footer,"Далее ›",func():page+=1;ui._render_center(),105,32,TEAL).disabled=page>=pages-1
	# Keep the requested 6/24-hour schedule above longer-range tournaments.
	if filter in ["all","guild"]:_tournament_calendar()
	var recent=ui._h(ui.center,8);ui._text(recent,"Последние события мира",22,GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ui._button(recent,"Полная хроника",func():ui._go("chronicle"),158,32,TEAL)
	var shown=0
	for i in range(ui.game.events.size()-1,-1,-1):
		var e=ui.game.events[i]
		if str(e.get("category","")) not in ["Сервер","Босс","Сезоны","Сезон"]:continue
		var line=ui._h(ui.center,7);_cell(line,ui._short_time(float(e.get("time",0))),100,15,MUTED)
		ui._text(line,str(e.get("text","")),16,IVORY,true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		shown+=1
		if shown>=3:break
	if shown==0:ui._text(ui.center,"Записей пока нет.",15,MUTED)

func _summary(all:Array)->void:
	var choices:int=0;var conflicts:int=0;var marked:int=0;var next:Dictionary={};var next_booked:Dictionary={}
	for event in all:
		if event.get("state")=="planned":
			choices+=1
			if event.get("conflict",false):conflicts+=1
			if _is_commitment(event):
				marked+=1
				if next_booked.is_empty():next_booked=event
			if next.is_empty() and float(event.get("calendar_min",0))>=float(ui._calendar()):next=event
	if not next_booked.is_empty() or filter=="booked":next=next_booked
	var card=SocialSkin.surface(ui,ui.center,TEAL,6)
	var line=ui._h(card,14)
	var lead=ui._v(line,1);SocialSkin.cols(lead,220,2.7)
	var personal:bool=not next_booked.is_empty() or filter=="booked"
	ui._text(lead,"БЛИЖАЙШАЯ ВАША ЗАПИСЬ" if personal else "БЛИЖАЙШЕЕ ПОДТВЕРЖДЁННОЕ ОКНО",14,MUTED,true)
	var title=ui._text(lead,("Нет отмеченных событий" if personal else "Нет запланированного окна") if next.is_empty() else str(next.get("title","Событие")),18,IVORY,true)
	title.set_meta("calendar_next_my_event",str(next.get("id","")) if personal else "")
	if not next.is_empty():ui._text(lead,ui._time_string(float(next["calendar_min"]))+" · "+_relative(next),16,TEAL,true)
	for pair in [["ПЛАНЫ",str(choices),IVORY],["ОТМЕЧЕНО",str(marked),GREEN],["ПЕРЕСЕЧЕНИЯ",str(conflicts),RED if conflicts>0 else MUTED]]:
		SocialSkin.metric(ui,line,pair[0],pair[1],pair[2])

func _relative(event:Dictionary)->String:
	if not event.get("deadline_known",true):return "Время пока неизвестно"
	var left:float=float(event.get("calendar_min",ui._calendar()))-float(ui._calendar())
	if left<=0.0:return "Сейчас"
	var minutes:int=ceili(left)
	return "%d ч %02d мин"%[minutes/60,minutes%60] if minutes>=60 else "Через %d мин"%minutes

func _event_row(table:Control,event:Dictionary,index:int)->void:
	var hue:Color=RED if event.get("conflict",false) or event.get("sleep_conflict",false) else (GREEN if event.get("reserved",false) else (TEAL if event.get("state","")=="planned" else Color(0,0,0,0)))
	var r=SocialSkin.row(ui,table,index,false,hue);r.set_meta("calendar_event",str(event.get("id","")))
	var when=ui._v(r,1);SocialSkin.cols(when,155,.9)
	var time:String=ui._time_string(float(event.get("calendar_min",ui._calendar()))) if event.get("deadline_known",true) else "Без срока"
	ui._text(when,time,16,IVORY,true)
	ui._text(when,_relative(event),14,TEAL,true)
	var description=ui._v(r,1);SocialSkin.cols(description,190,2.1)
	var kind:String=str(event.get("group",""))
	ui._text(description,str(event.get("title","Событие")),17,GOLD,true)
	var note:String=str(event.get("detail",""))
	ui._text(description,note if not note.is_empty() else str({"guild":"Гильдия","arena":"Командная арена","world":"Мир","personal":"Герой"}.get(kind,"")),15,MUTED,true)
	if not event.get("sleep_conflicts",[]).is_empty():
		var titles:Array=event["sleep_conflicts"].map(func(row):return str(row["title"]))
		var warning=ui._text(description,"Сон: "+", ".join(titles.slice(0,2))+(" и ещё %d"%[titles.size()-2] if titles.size()>2 else ""),14,RED,true)
		warning.tooltip_text=", ".join(titles)
	var marked_conflicts:Array=event.get("conflicts_with",[])
	if not marked_conflicts.is_empty():
		var names:Array=marked_conflicts.map(func(row):return str(row.get("title","Событие")))
		var warning=ui._text(description,"Ваша запись: "+", ".join(names.slice(0,2))+(" и ещё %d"%[names.size()-2] if names.size()>2 else ""),14,RED,true)
		warning.tooltip_text="Пересечение с отмеченными: "+", ".join(names)
		warning.set_meta("calendar_conflict_detail",str(event.get("id","")))
	elif _is_commitment(event) and not event.get("overlaps_with",[]).is_empty():
		var names:Array=event["overlaps_with"].map(func(row):return str(row.get("title","Событие")))
		var alternate=ui._text(description,"Другое окно (без записи): "+", ".join(names.slice(0,2))+(" и ещё %d"%[names.size()-2] if names.size()>2 else ""),14,MUTED,true)
		alternate.tooltip_text=", ".join(names)
	var state:String=str(event.get("state",""))
	var readiness=ui._v(r,1);SocialSkin.cols(readiness,146,1.0)
	var state_text:String=str({"planned":"Запланировано","available":"Доступно не раньше","active":"Активно","world_cycle":"Цикл мира","season_end":"Конец сезона","due":"Выполняется","decision":"До решения","turn":"До хода","save":"Ожидает сохранения"}.get(state,"—"))
	ui._text(readiness,state_text,15,GREEN if state in ["planned","active"] else TEAL,true)
	if event.has("rsvp_count"):
		ui._text(readiness,"Записаны %d / %d"%[event["rsvp_count"],event.get("required",0)],15,IVORY,true)
	elif event.has("required") and event.has("ready"):
		ui._text(readiness,"Готовы %d · нужно %d"%[event["ready"],event["required"]],15,IVORY,true)
	var reason:String=str(event.get("reason",""))
	if event.get("sleep_conflict",false):ui._text(readiness,"Пересекается со сном",14,RED,true)
	if not reason.is_empty():ui._text(readiness,reason,14,RED,true)
	elif event.get("conflict",false):ui._text(readiness,"Пересечение с отмеченным",14,RED,true)
	elif event.get("overlap",false):ui._text(readiness,"Совпадает с другим окном",14,MUTED,true)
	var actions_col=ui._v(r,1);actions_col.custom_minimum_size.x=270
	var actions=ui._h(actions_col,6);actions.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	var reserve:bool=bool(event.get("reserved",false))
	var attendance_method:String="team_arena_set_attendance" if kind=="arena" and event.has("window_key") else ("guild_set_attendance" if kind=="guild" else "")
	if not attendance_method.is_empty() and ui.game.has_method(attendance_method) and (event.get("can_reserve",false) or event.has("window_key") or (event.get("state")=="planned" and event.has("can_reserve"))):
		var button=ui._button(actions,"Снять участие" if reserve else "Участвовать",func():_attendance(event,not reserve),130,32,TEAL if reserve else GREEN)
		button.disabled=not _can_attend(event,not reserve) or ui._catching_up() or ui._manual_active() or Timing.busy(ui.game)
		button.tooltip_text=reason if not reason.is_empty() else "Добровольная отметка, вступает в силу после завершения операции"
		button.set_meta("calendar_attendance_action",str(event.get("id","")))
		if reserve:ui._text(actions_col,"Вы записаны",14,GREEN,true)
	elif reserve:ui._text(actions_col,"Участие отмечено",14,GREEN,true)
	elif event.get("optional",false):ui._text(actions_col,"Добровольно",14,MUTED,true)
	ui._button(actions,"Открыть",func():_open(event),130,31,TEAL)

static func _is_commitment(event:Dictionary)->bool:
	return str(event.get("state",""))=="planned" and bool(event.get("reserved",false))

# Both guild-local and unified calendar use the same canonical read-only
# action quote. A projected window is not permission to reserve it. Preserve
# the domain's manager/reservation flags and never create or settle an action.
static func guild_attendance_row(game,actor:Dictionary,source:Dictionary)->Dictionary:
	var row:Dictionary=source.duplicate(true)
	if row.get("state")!="planned" or not row.has("can_reserve"):return row
	var Guild=load("res://scripts/guilds.gd")
	var reserved:bool=bool(row.get("reserved",false));var base:bool=bool(row.get("can_reserve",false))
	row["can_cancel"]=reserved and base
	if Guild!=null and Guild._timed(game) and (not reserved or base):
		var quote:Dictionary=Guild._quote_action(game,actor,"guild_attendance",{"plan_id":str(row.get("id","")),"attend":not reserved})
		if not quote.get("ok",false):
			row["reason"]=str(quote.get("error","Участие недоступно."))
			if reserved:row["can_cancel"]=false
			else:row["can_reserve"]=false
	return row

func _can_attend(event:Dictionary,desired:bool)->bool:
	return bool(event.get("can_reserve",false)) if desired else bool(event.get("can_cancel",event.get("can_reserve",false)))

func _attendance(previous:Dictionary,desired:bool)->void:
	if ui._catching_up() or ui._manual_active() or Timing.busy(ui.game):return
	var id:String=str(previous.get("window_key",previous.get("id","")))
	var kind:String=str(previous.get("group",""))
	for event in _collect():
		if str(event.get("window_key",event.get("id","")))!=id or event.get("group")!=kind:continue
		# Don't toggle an outdated checkbox after a schedule/attendance change.
		if not _can_attend(event,desired) or bool(event.get("reserved",false))==desired:break
		if event.has("window_key"):
			# An active window's displayed start advances with now. The exact
			# absolute slot key, not this presentation timestamp, identifies it.
			if event.get("start_slot")!=previous.get("start_slot") or event.get("end_slot")!=previous.get("end_slot"):break
		elif event.get("calendar_min")!=previous.get("calendar_min"):break
		var method:String="team_arena_set_attendance" if kind=="arena" and event.has("window_key") else ("guild_set_attendance" if kind=="guild" else "")
		if not method.is_empty() and ui.game.has_method(method):ui._action(method,[id,desired]);return
	ui._show_notice("Окно или ваша отметка изменились. Проверьте текущий календарь.")
	ui._render_center()

func _row(parent:Control,i:int,header:bool=false)->HBoxContainer:
	return SocialSkin.row(ui,parent,i,header)

func _cell(parent:Control,text:String,width:int,size:int,color:Color,expand:bool=false)->Label:
	var label=ui._text(parent,text,size,color);label.custom_minimum_size.x=width;label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;label.tooltip_text=text;label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	if expand:label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	return label

# Read-only committed intervals shared by the calendar and the sleep menu.
# Exact current RSVP/manager identity only; a possible future event is not a
# commitment. All bounds below use the same absolute game-calendar minutes.
static func committed_windows(game,actor:Dictionary,through:float)->Array:
	var now:float=float(game.calendar_minutes());var out:Array=[]
	if actor.is_empty() or not is_finite(through) or through<=now:return out
	var lookahead:float=clampf(through-now,0.0,1440.0)
	var origin:float=now-float(game.time_min)
	if not str(actor.get("guild_id","")).is_empty():
		var Guild=load("res://scripts/guilds.gd")
		var guild:Dictionary=Guild.guild_of(game,actor);var plan:Dictionary=guild.get("activity_plan",{})
		if not plan.is_empty():
			for row in Guild.upcoming_activities(game,actor,lookahead):
				if row.get("state")!="planned" or not bool(row.get("reserved",false)) or row.get("id")!=plan.get("id"):continue
				_add_commitment(out,str(row["id"]),str(row["title"]),float(row["calendar_min"]),origin+float(plan.get("expires",plan["at"])),now,through)
		if game.has_method("tournament_status"):
			for kind in ["guild_war","guild_mass_war"]:
				var tournament:Dictionary=game.tournament_status(kind)
				if not bool(tournament.get("current",false)):continue
				for round_rows in tournament.get("rounds",[]):
					for match_row in round_rows:
						if not bool(match_row.get("own",false)) or match_row.get("status")!="waiting" or match_row.get("rsvp")!="yes":continue
						var side:int=match_row.get("guild_ids",[]).find(tournament.get("own_id",""))
						var names:Array=match_row.get("names",[])
						var opponent:String=str(names[1-side]) if side in [0,1] and names.size()==2 else "Соперник"
						_add_commitment(out,"tournament:"+kind+":"+str(match_row["id"]),"Турнир %d×%d · %s"%[int(tournament.get("size",0)),int(tournament.get("size",0)),opponent],origin+float(match_row["open_ms"])/60000.0,origin+float(match_row["close_ms"])/60000.0,now,through)
	var Team=load("res://scripts/team_arena.gd")
	if Team!=null and Team.has_method("attendance_windows"):
		for row in Team.attendance_windows(game,str(actor.get("id","")),lookahead):
			if not bool(row.get("reserved",false)):continue
			_add_commitment(out,str(row["id"]),str(row["title"]),float(row["start_slot"])*30.0,float(row["end_slot"])*30.0,now,through)
	out.sort_custom(func(a,b):return float(a["start"])<float(b["start"]))
	return out

static func _add_commitment(out:Array,id:String,title:String,start:float,end:float,now:float,through:float)->void:
	if id.is_empty() or not is_finite(start) or not is_finite(end) or end<start:return
	if _interval_overlaps(start,end,now,through):out.append({"id":id,"title":title,"start":start,"end":end})

static func _interval_overlaps(start:float,end:float,lo:float,hi:float)->bool:
	if hi<=lo:return false
	return start>=lo and start<hi if start==end else maxf(start,lo)<minf(end,hi)

static func sleep_overlaps(windows:Array,now:float,wake:float)->Array:
	return windows.filter(func(row):return _interval_overlaps(float(row["start"]),float(row["end"]),now,wake))

func _collect()->Array:
	var out:Array=[];var actor=ui._actor();var game=ui.game;var now=float(ui._calendar())
	var related:Array=[]
	var Guild=load("res://scripts/guilds.gd")
	if Guild!=null and Guild.has_method("upcoming_activities"):
		var guild=Guild.guild_of(game,actor)
		if not guild.is_empty():related.append([guild,"","guild"])
		for actual in Guild.upcoming_activities(game,actor,horizon):
			if not actual is Dictionary:continue
			var row=guild_attendance_row(game,actor,actual);row["group"]="guild";out.append(row)
	if game.has_method("team_arena_state"):
		for size in [2,5]:
			var state=game.team_arena_state(size)
			if not state is Dictionary or not state.get("ok",false):continue
			var own_team:Dictionary=state.get("team",{})
			if not own_team.is_empty():related.append([own_team,"team_arena_2v2" if size==2 else "team_arena_5v5","arena"])
			for actual in state.get("attendance_windows",state.get("upcoming",[])):
				if not actual is Dictionary or float(actual.get("calendar_min",now))>now+horizon:continue
				var row=actual.duplicate(true)
				if not row.has("id"):row["id"]="arena_%d_%s_%d"%[size,row.get("team_id",""),int(row.get("calendar_min",now))]
				row["group"]="arena";row["size"]=size;row["required"]=size
				if row.has("window_key"):
					var count:int=0
					for id in own_team.get("members",[]):
						if str(own_team.get("rsvp",{}).get(str(id),{}).get("window_key",""))==str(row.get("window_key","")):count+=1
					row["rsvp_count"]=count
				row["detail"]="Согласованное игровое окно · %d×%d · не обещание матча"%[size,size]
				var start=float(row.get("calendar_min",now))
				if row.has("end_calendar_min"):
					row["end_min"]=float(row["end_calendar_min"])
					row["detail"]+=" · до "+ui._time_string(float(row["end_min"]))
				else:
					# Legacy rows have only confirmed half-hour slots.
					var slots=state.get("team",{}).get("schedule",{}).get("slots",[])
					var slot=floori(start/30.0);var end_slot=slot
					while slots is Array and posmod(end_slot,336) in slots and end_slot<slot+12:end_slot+=1
					row["end_min"]=maxf(start,float(end_slot*30))
				out.append(row)
	# Tournament rows are the player's guild's actual waiting bracket matches.
	# No other guild's match is treated as the player's obligation. RSVP is
	# changed on the tournament screen, not via a generic guild activity ID.
	if game.has_method("tournament_status"):
		for kind in ["guild_war","guild_mass_war"]:
			var tournament:Dictionary=game.tournament_status(kind)
			if not bool(tournament.get("current",false)):continue
			for round_rows in tournament.get("rounds",[]):
				for match_row in round_rows:
					if not bool(match_row.get("own",false)) or str(match_row.get("status",""))!="waiting":continue
					var opens:float=now+float(match_row.get("open_ms",0))/60000.0-float(game.time_min)
					var closes:float=now+float(match_row.get("close_ms",0))/60000.0-float(game.time_min)
					if closes<=now or opens>now+horizon:continue
					var side:int=match_row.get("guild_ids",[]).find(tournament.get("own_id",""))
					var consents:Array=match_row.get("consent",[])
					if side<0 or side>=consents.size():continue
					var names:Array=match_row.get("names",[])
					var opponent:String=str(names[1-side]) if names.size()==2 else "Соперник"
					out.append({"id":"tournament:"+kind+":"+str(match_row.get("id","")),"group":"guild","kind":"tournament","tournament_kind":kind,"title":"Турнир %d×%d · %s"%[int(tournament.get("size",0)),int(tournament.get("size",0)),opponent],"calendar_min":maxf(now,opens),"end_min":closes,"state":"planned","optional":true,"reserved":match_row.get("rsvp")=="yes","rsvp_count":int(consents[side]),"required":int(tournament.get("size",0)),"detail":"Подтверждённое окно сетки до "+ui._time_string(closes)+" · участие в сетке турнира"})
	# Exact personal reservation deadlines, not forecasts of wins/loot.
	var timing=Timing.status(game)
	if timing.get("ok",false):
		var seen={}
		var sleep_conflicts:Array=[]
		for lane in ["active","defense"]:
			var job:Dictionary=timing.get(lane,{})
			if job.is_empty():continue
			var phase=str(job.get("status",""));var remaining=int(job.get("remaining_ms",0))
			var known=phase not in ["reserved","computing"]
			var end=now+float(remaining)/60000.0
			var sleep:bool=lane=="active" and str(job.get("kind",""))=="sleep"
			if not known or end<=now+horizon or sleep:
				seen[str(job.get("job_id",""))]=true
				var label=Timing.job_name(str(job.get("kind","")))+(" · защита" if lane=="defense" else "")
				var note=Timing.job_caption(job,int(game.time_scale)==0)
				if sleep and known:
					label="Пробуждение"
					sleep_conflicts=sleep_overlaps(committed_windows(game,actor,end),now,end)
					if end>now+horizon:note+=" · за пределами выбранного периода"
					if not sleep_conflicts.is_empty():note+=" · пересекает "+str(sleep_conflicts.size())+" отмеч. событий"
				out.append({"id":str(job.get("job_id",""))+":"+lane,"group":"personal","kind":str(job.get("kind","")),"title":label,"calendar_min":end if known else now,"state":"decision" if phase=="manual_wait" else ("turn" if phase=="manual_turn" else "due"),"detail":note,"deadline_known":known,"end_min":end,"optional":false,"sleep_conflicts":sleep_conflicts.duplicate() if sleep else []})
		if not sleep_conflicts.is_empty():
			var overlap_ids:Array=sleep_conflicts.map(func(row):return row["id"])
			for row in out:
				if row.get("state")=="planned" and bool(row.get("reserved",false)) and row.get("id") in overlap_ids:row["sleep_conflict"]=true
		var Party=load("res://scripts/parties.gd")
		if Party!=null:
			var own_party=Party.party_of(game,actor)
			if not own_party.is_empty():related.append([own_party,"","personal"])
		for entry in related:
			var job=Timing.group_job(game,entry[0],entry[1])
			var id=str(job.get("job_id",""))
			if id.is_empty() or seen.has(id):continue
			seen[id]=true
			var phase=str(job.get("status",""));var known=phase not in ["reserved","computing"]
			var end=now+float(job.get("remaining_ms",0))/60000.0
			if known and end>now+horizon:continue
			var kind=str(job.get("kind",""))
			out.append({"id":id+":group","group":entry[2],"kind":kind,"size":2 if entry[1]=="team_arena_2v2" else 5,"title":Timing.job_name(kind)+" · группа","calendar_min":end if known else now,"state":"decision" if phase=="manual_wait" else ("turn" if phase=="manual_turn" else "due"),"detail":Timing.job_caption(job,int(game.time_scale)==0),"deadline_known":known,"end_min":end,"optional":false})
		if timing.get("pending_save",false):
			out.append({"id":"pending_save","group":"personal","kind":"save","title":"Подтверждение результата","calendar_min":now,"state":"save","detail":"Операция ожидает записи; время завершения не обещано.","deadline_known":false})
	# Existing encounter schedule: derive exact intervals from Game's constants
	# and current phase. No arbitrary reminders or promises of future rewards.
	var boss=game.boss_status();var constants=game.get_script().get_script_constant_map()
	var interval=int(constants.get("BOSS_INTERVAL",0));var open=int(constants.get("BOSS_OPEN",0))
	var remaining=float(boss.get("remaining",0));var active=bool(boss.get("active",false))
	var min_level:int=int(boss.get("min_level",0))
	var eligible:bool=min_level>0 and int(actor.get("level",1))>=min_level and ui._energy(actor)>=20 and int(actor.get("boss_cycle_attempted",-1))!=int(boss.get("cycle",-1))
	if active:
		var tier:String=str(boss.get("tier_name","Мировой босс"))
		var threshold:String=" · герой ур. %d+"%min_level if min_level>0 else ""
		out.append({"id":"world_boss_active","group":"world","kind":"boss","title":"%s · ур. %d"%[tier,int(boss.get("level",0))],"calendar_min":now,"state":"active","optional":true,"detail":"До конца %d мин.%s · %s"%[int(remaining),threshold,"доступен вам сейчас" if eligible else "проверьте уровень, энергию и попытку"],"end_min":now+remaining})
	var next:float=now+float(boss.get("next_at",float(game.time_min)+remaining+(interval-open if active and interval>open else 0)))-float(game.time_min)
	if active and (interval<=0 or open<=0):next=now+horizon+1
	var n=0
	while next<=now+horizon and n<20:
		var title:String="Пробуждение мирового босса"
		var detail:String="Окно охоты %d игровых мин."%open if open>0 else "Следующее пробуждение"
		if n==0 and boss.has("next_level") and boss.has("next_min_level"):
			title="%s · ур. %d"%[str(boss.get("next_tier_name","Следующий босс")),int(boss["next_level"])]
			detail+=" · герой ур. %d+"%int(boss["next_min_level"])
		elif boss.has("next_cycle") and ui.Combat!=null and ui.Combat.has_method("world_boss_tier"):
			var upcoming:Dictionary=ui.Combat.world_boss_tier(int(boss["next_cycle"])+n)
			title="%s · ур. %d"%[str(upcoming.get("tier_name","Мировой босс")),int(upcoming["level"])]
			detail+=" · герой ур. %d+"%int(upcoming["min_level"])
		out.append({"id":"world_boss_%d"%int(next),"group":"world","kind":"boss","title":title,"calendar_min":next,"state":"world_cycle","optional":true,"detail":detail,"end_min":next+open})
		if interval<=0:break
		next+=interval;n+=1
	var season=game.get("season_state")
	if season is Dictionary and not season.is_empty():
		var until=float(season.get("end",0))-float(game.time_min)
		if until>=0 and until<=horizon:out.append({"id":"season_end","group":"world","kind":"season","title":"Завершение сезона %d"%(int(season.get("index",0))+1),"calendar_min":now+until,"state":"season_end","detail":"Фактическая граница текущего сезона"})
	# Compare only actual planned windows. The two domain directions use
	# their own exact fifteen-minute guild/arena boundary rules. A displayed
	# name is evidence for an existing commitment, not a new RSVP or promise.
	for i in range(out.size()):
		var a:Dictionary=out[i]
		if str(a.get("state",""))!="planned":continue
		for j in range(i+1,out.size()):
			var b:Dictionary=out[j]
			if str(b.get("state",""))!="planned":continue
			_compare_commitment(a,b,now)
			_compare_commitment(b,a,now)
	out.sort_custom(func(a,b):return float(a.get("calendar_min",0))<float(b.get("calendar_min",0)))
	return out

# Preserve exact original approved-team bounds even when its displayed
# active window begins at now. Tournament windows are informational only;
# their participation remains in the tournament workspace.
static func _window_bounds(row:Dictionary,now:float)->Array:
	if row.has("start_slot") and row.has("end_slot"):
		return [float(row["start_slot"])*30.0,float(row["end_slot"])*30.0]
	var start:float=float(row.get("calendar_min",now))
	return [start,float(row.get("end_min",start))]

static func _compare_commitment(candidate:Dictionary,other:Dictionary,now:float)->void:
	var a:Array=_window_bounds(candidate,now);var b:Array=_window_bounds(other,now)
	var intersects:bool=maxf(a[0],b[0])<minf(a[1],b[1])
	if a[0]==a[1]:intersects=(a[0]>=b[0] and a[0]<b[1]) or a[0]==b[0]
	elif b[0]==b[1]:intersects=b[0]>=a[0] and b[0]<a[1]
	if _is_commitment(other):
		var guild_a:bool=candidate.get("group")=="guild" and candidate.get("kind")!="tournament"
		var guild_b:bool=other.get("group")=="guild" and other.get("kind")!="tournament"
		if guild_a and other.has("window_key"):intersects=intersects or maxf(a[0]-15.0,b[0])<minf(a[0]+15.0,b[1])
		elif candidate.has("window_key") and guild_b:intersects=intersects or (b[0]>=a[0]-15.0 and b[0]<a[1]+15.0)
		if intersects:
			candidate["conflict"]=true
			var records:Array=candidate.get("conflicts_with",[])
			records.append({"id":str(other.get("id","")),"title":str(other.get("title","Событие"))})
			candidate["conflicts_with"]=records
	elif intersects:
		candidate["overlap"]=true
		var optional:Array=candidate.get("overlaps_with",[])
		optional.append({"id":str(other.get("id","")),"title":str(other.get("title","Событие"))})
		candidate["overlaps_with"]=optional

func _open(event:Dictionary)->void:
	match str(event.get("group","")):
		"guild":
			if event.get("kind")=="tournament":
				ui.rankings_ui.season_panel=str(event.get("tournament_kind","guild_war"));ui._go("seasons");return
			if ui.guild_ui!=null:ui.guild_ui.public_guild_id="";ui.guild_ui.browse_mode=false;ui.guild_ui.section="calendar"
			ui._go("guilds")
		"arena":
			ui.arena_ui.mode=int(event.get("size",2));ui.arena_ui.sections[ui.arena_ui.mode]="calendar";ui._go("arena")
		"world":ui._go("seasons" if event.get("kind","")=="season" else "boss")
		"personal":
			var kind=str(event.get("kind",""))
			if kind.begins_with("guild_"):ui._go("guilds")
			elif kind.begins_with("party_"):ui._go("party")
			elif kind.begins_with("team_") or kind=="arena":ui._go("arena")
			elif kind in ["dungeon","tower","boss"]:ui._go(kind)
			else:ui._go("city")

func _tournament_calendar()->void:
	if not ui.game.has_method("tournament_status"):return
	var panel=SocialSkin.surface(ui,ui.center,GOLD,4)
	panel.set_meta("tournament_calendar",true)
	var body=ui._v(panel,4)
	SocialSkin.chapter(ui,body,"Гильдейские турниры","Ближайшие подтверждённые окна")
	var pair_row=ui._h(body,8)
	for kind in ["guild_war","guild_mass_war"]:
		var data:Dictionary=ui.game.tournament_status(kind)
		var card=SocialSkin.surface(ui,pair_row,TEAL,5)
		SocialSkin.cols(card,350)
		card.set_meta("calendar_tournament_mode",kind)
		var row=ui._h(card,6)
		var col=ui._v(row,1);col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(col,"Турнир 5×5" if kind=="guild_war" else "Турнир 30×30",16,TEAL)
		var next:Dictionary=data.get("next",{})
		if data.get("available",false) and not next.is_empty():
			var opens:float=float(next["open_ms"])/60000.0+float(ui.game.clock_origin_min)
			var closes:float=float(next["close_ms"])/60000.0+float(ui.game.clock_origin_min)
			ui._text(col,"%s · %s · окно %s — %s"%[next["names"][0],next["names"][1],ui._time_string(opens),ui._time_string(closes)],15,IVORY,true)
			ui._text(col,"Бой идёт" if next["status"]=="running" else "Старт только при полной готовности и подтверждении обоих составов.",15,MUTED,true)
		elif data.get("registration_open",false):
			var close:float=float(data["registration_end_ms"])/60000.0+float(ui.game.clock_origin_min)
			ui._text(col,"Регистрация до "+ui._time_string(close)+" · сетка появится после настоящих заявок.",15,MUTED,true)
		else:ui._text(col,"Нет предстоящего подтверждённого матча.",15,MUTED,true)
		ui._button(row,"Сетка / участие",func():
			ui.rankings_ui.season_panel=kind
			ui._go("seasons"),145,32,TEAL).size_flags_vertical=Control.SIZE_SHRINK_CENTER
