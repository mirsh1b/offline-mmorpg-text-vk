extends RefCounted

# Unified world calendar. Planned rows are sourced only from authoritative
# Guild/TeamArena APIs and the existing world cycle, never invented NPC dates.
const Timing=preload("res://scripts/ui_group_timing.gd")
const WeeklyUI=preload("res://scripts/ui_weekly_planner.gd")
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
var weekly_ui

func render(owner)->void:
	ui=owner
	ui._scene_banner("city","Календарь Рубежа","Игровое время, подтверждённые совместные окна и фактическая доступность событий мира.",94)
	var period_bar=ui._h(ui.center,5)
	for pair in [[360,"6 игровых часов"],[1440,"24 игровых часа"],[10080,"Личный план · 7 дней"]]:
		var button=ui._button(period_bar,pair[1],func():horizon=int(pair[0]);page=0;ui._render_center(),0,39)
		button.size_flags_horizontal=Control.SIZE_EXPAND_FILL;ui._nav_skin(button);button.toggle_mode=true;button.set_pressed_no_signal(horizon==pair[0]);button.set_meta("calendar_period",pair[0])
	if horizon==10080 and ui.game.has_method("weekly_planner"):
		Timing.mount(ui,ui.center)
		if weekly_ui==null:weekly_ui=WeeklyUI.new(ui)
		weekly_ui.render()
		return
	var toolbar=ui._h(ui.center,8)
	ui._text(toolbar,ui._time_string(ui._display_time()),22,GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	for pair in [["all","Все"],["guild","Гильдия"],["arena","Арена"],["world","Мир"],["personal","Герой"]]:
		var button=ui._button(toolbar,pair[1],func():filter=pair[0];page=0;ui._render_center(),104,33,TEAL)
		ui._nav_skin(button);button.toggle_mode=true;button.set_pressed_no_signal(filter==pair[0])
	ui._button(toolbar,"Обновить",ui._render_center,114,33,TEAL)
	Timing.mount(ui,ui.center)
	if filter in ["all","guild"]:_tournament_calendar()
	var all=_collect()
	var rows=all.filter(func(row):return filter=="all" or filter==str(row.get("group","")))
	var count=rows.size();var limit=12 if not ui.chat_expanded else 9
	var pages=maxi(1,ceili(float(count)/float(limit)));page=clampi(page,0,pages-1)
	var table=ui._v(ui._panel(ui.center,PANEL,EDGE,0),0)
	var header=_row(table,0,true)
	for pair in [["ИГРОВОЕ ВРЕМЯ",166],["СОБЫТИЕ",310],["СТАТУС",210],["ГОТОВЫ СЕЙЧАС",125],["ПЕРЕСЕЧЕНИЯ",205],["УЧАСТИЕ",155],["ПОДРОБНОСТИ",110]]:
		_cell(header,pair[0],pair[1],13,MUTED,pair[0]=="СОБЫТИЕ")
	if rows.is_empty():_cell(_row(table,0),"В этом периоде нет доступных или подтверждённых событий.",0,17,MUTED,true)
	for i in range(page*limit,mini(count,(page+1)*limit)):
		var event=rows[i];var r=_row(table,i);r.set_meta("calendar_event",str(event.get("id","")))
		_cell(r,ui._time_string(float(event.get("calendar_min",ui._calendar()))) if event.get("deadline_known",true) else "—",166,16,IVORY)
		var description=ui._v(r,1);description.custom_minimum_size.x=310;description.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(description,str(event.get("title","Событие")),17,GOLD,true)
		var kind=str(event.get("group",""));var note=str(event.get("detail",""))
		var detail=ui._text(description,note if not note.is_empty() else str({"guild":"Гильдия","arena":"Командная арена","world":"Мир"}.get(kind,"")),14,MUTED,true);detail.tooltip_text=detail.text
		var state=str(event.get("state",""))
		_cell(r,str({"planned":"Запланировано","available":"Доступно не раньше","active":"Активно","world_cycle":"Цикл мира","season_end":"Конец сезона","due":"Выполняется","decision":"До решения","turn":"До хода","save":"Ожидает сохранения"}.get(state,"—")),210,15,GREEN if state in ["planned","active"] else TEAL)
		var ready=("%d/%d"%[event.get("ready",0),event.get("required",0)]) if event.has("required") else "—"
		_cell(r,ready,125,16,TEAL)
		_cell(r,"Пересечение окон" if bool(event.get("conflict",false)) else "—",205,15,RED if event.get("conflict",false) else MUTED)
		var reserve=bool(event.get("reserved",false))
		var attendance_method="team_arena_set_attendance" if kind=="arena" and event.has("window_key") else ("guild_set_attendance" if kind=="guild" else "")
		if not attendance_method.is_empty() and event.get("can_reserve",false) and ui.game.has_method(attendance_method):
			var id=str(event.get("window_key",event.get("id","")))
			var button=ui._button(r,"Снять участие" if reserve else "Участвовать",func():ui._action(attendance_method,[id,not reserve]),155,32,TEAL if reserve else GREEN)
			button.disabled=ui._catching_up() or ui._manual_active() or Timing.busy(ui.game);button.tooltip_text="Добровольная отметка вступит в силу после завершения операции; событие состоится при действительной готовности состава."
		else:_cell(r,"Отмечено" if reserve else ("Добровольно" if event.get("optional",false) else "—"),155,15,MUTED)
		ui._button(r,"Открыть",func():_open(event),110,32,TEAL)
	var footer=ui._h(ui.center,8)
	ui._button(footer,"‹ Назад",func():page-=1;ui._render_center(),105,30,TEAL).disabled=page<=0
	_cell(footer,"%d–%d из %d · страница %d/%d"%[page*limit+1 if count>0 else 0,mini(count,(page+1)*limit),count,page+1,pages],0,15,MUTED,true)
	ui._button(footer,"Далее ›",func():page+=1;ui._render_center(),105,30,TEAL).disabled=page>=pages-1
	var recent=ui._h(ui.center,8);ui._text(recent,"Последние события мира",22,GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ui._button(recent,"Полная хроника",func():ui._go("chronicle"),158,32,TEAL)
	var shown=0
	for i in range(ui.game.events.size()-1,-1,-1):
		var e=ui.game.events[i]
		if str(e.get("category","")) not in ["Сервер","Босс","Сезоны","Сезон"]:continue
		var line=ui._h(ui.center,7);_cell(line,ui._short_time(float(e.get("time",0))),100,15,MUTED);ui._text(line,str(e.get("text","")),16,IVORY,true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		shown+=1
		if shown>=3:break
	if shown==0:ui._text(ui.center,"Записей пока нет.",15,MUTED)

func _row(parent:Control,i:int,header:bool=false)->HBoxContainer:
	var p=PanelContainer.new();var box=ui._flat_box(Color("29343a") if header else (Color("202b34") if i%2==0 else Color("18232c")),Color("3b4647"),7,3,true);box.border_width_bottom=1
	p.add_theme_stylebox_override("panel",box);p.custom_minimum_size.y=30 if header else 47;parent.add_child(p)
	return ui._h(p,8)

func _cell(parent:Control,text:String,width:int,size:int,color:Color,expand:bool=false)->Label:
	var label=ui._text(parent,text,size,color);label.custom_minimum_size.x=width;label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;label.tooltip_text=text;label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	if expand:label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	return label

func _collect()->Array:
	var out:Array=[];var actor=ui._actor();var game=ui.game;var now=float(ui._calendar())
	var related:Array=[]
	var Guild=load("res://scripts/guilds.gd")
	if Guild!=null and Guild.has_method("upcoming_activities"):
		var guild=Guild.guild_of(game,actor)
		if not guild.is_empty():related.append([guild,"","guild"])
		for actual in Guild.upcoming_activities(game,actor,horizon):
			if not actual is Dictionary:continue
			var row=actual.duplicate(true);row["group"]="guild";out.append(row)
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
				row["group"]="arena";row["size"]=size;row["ready"]=state.get("members",[]).filter(func(m):return bool(m.get("ready",false))).size();row["required"]=size
				row["detail"]="Согласованное игровое окно · %d×%d"%[size,size]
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
	# Exact personal reservation deadlines, not forecasts of wins/loot.
	var timing=Timing.status(game)
	if timing.get("ok",false):
		var seen={}
		for lane in ["active","defense"]:
			var job:Dictionary=timing.get(lane,{})
			if job.is_empty():continue
			var phase=str(job.get("status",""));var remaining=int(job.get("remaining_ms",0))
			var known=phase not in ["reserved","computing"]
			var end=now+float(remaining)/60000.0
			if not known or end<=now+horizon:
				seen[str(job.get("job_id",""))]=true
				var label=Timing.job_name(str(job.get("kind","")))+(" · защита" if lane=="defense" else "")
				var note=Timing.job_caption(job,int(game.time_scale)==0)
				out.append({"id":str(job.get("job_id",""))+":"+lane,"group":"personal","kind":str(job.get("kind","")),"title":label,"calendar_min":end if known else now,"state":"decision" if phase=="manual_wait" else ("turn" if phase=="manual_turn" else "due"),"detail":note,"deadline_known":known,"end_min":end,"optional":false})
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
	var eligible=int(actor.get("level",1))>=3 and ui._energy(actor)>=20 and int(actor.get("boss_cycle_attempted",-1))!=int(boss.get("cycle",-1))
	if active:
		out.append({"id":"world_boss_active","group":"world","kind":"boss","title":"Древний дракон · охота","calendar_min":now,"state":"active","optional":true,"detail":"До конца %d мин. · %s"%[int(remaining),"доступен вам" if eligible else "проверьте уровень, энергию и попытку"],"end_min":now+remaining})
	var next=now+remaining+(interval-open if active and interval>open else 0)
	if active and (interval<=0 or open<=0):next=now+horizon+1
	var n=0
	while next<=now+horizon and n<20:
		out.append({"id":"world_boss_%d"%int(next),"group":"world","kind":"boss","title":"Пробуждение Древнего дракона","calendar_min":next,"state":"world_cycle","optional":true,"detail":"Окно охоты %d игровых мин."%open if open>0 else "Следующее пробуждение","end_min":next+open})
		if interval<=0:break
		next+=interval;n+=1
	var season=game.get("season_state")
	if season is Dictionary and not season.is_empty():
		var until=float(season.get("end",0))-float(game.time_min)
		if until>=0 and until<=horizon:out.append({"id":"season_end","group":"world","kind":"season","title":"Завершение сезона %d"%(int(season.get("index",0))+1),"calendar_min":now+until,"state":"season_end","detail":"Фактическая граница текущего сезона"})
	# Compare only confirmed optional team/guild windows; availability/repeating
	# world encounters aren't obligations or conflicts in themselves.
	for i in range(out.size()):
		var a=out[i]
		if str(a.get("state",""))!="planned":continue
		for j in range(i+1,out.size()):
			var b=out[j]
			if str(b.get("state",""))!="planned":continue
			var start_a=float(a.get("calendar_min",now));var start_b=float(b.get("calendar_min",now))
			var end_a=float(a.get("end_min",start_a));var end_b=float(b.get("end_min",start_b))
			var intersects=maxf(start_a,start_b)<minf(end_a,end_b)
			# Guild plans can be exact instants rather than known-duration
			# intervals. An instant inside a half-open team interval conflicts.
			if start_a==end_a:intersects=(start_a>=start_b and start_a<end_b) or start_a==start_b
			elif start_b==end_b:intersects=start_b>=start_a and start_b<end_a
			if intersects:a["conflict"]=true;b["conflict"]=true
	out.sort_custom(func(a,b):return float(a.get("calendar_min",0))<float(b.get("calendar_min",0)))
	return out

func _open(event:Dictionary)->void:
	match str(event.get("group","")):
		"guild":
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
	var panel=ui._panel(ui.center,Color("20323b"),Color("776448"),7)
	panel.set_meta("tournament_calendar",true)
	var body=ui._v(panel,4)
	ui._text(body,"Гильдейские турниры · ближайшие подтверждённые окна",19,GOLD,true)
	for kind in ["guild_war","guild_mass_war"]:
		var data:Dictionary=ui.game.tournament_status(kind)
		var row=ui._h(body,8)
		var col=ui._v(row,1);col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(col,"5×5" if kind=="guild_war" else "30×30",16,TEAL)
		var next:Dictionary=data.get("next",{})
		if data.get("available",false) and not next.is_empty():
			var opens:float=float(next["open_ms"])/60000.0+float(ui.game.clock_origin_min)
			var closes:float=float(next["close_ms"])/60000.0+float(ui.game.clock_origin_min)
			ui._text(col,"%s · %s · окно %s — %s"%[next["names"][0],next["names"][1],ui._time_string(opens),ui._time_string(closes)],15,IVORY,true)
			ui._text(col,"Бой идёт" if next["status"]=="running" else "Старт только после согласия и полной готовности обоих составов.",13,MUTED,true)
		elif data.get("registration_open",false):
			var close:float=float(data["registration_end_ms"])/60000.0+float(ui.game.clock_origin_min)
			ui._text(col,"Регистрация до "+ui._time_string(close)+" · сетка появится после настоящих заявок.",15,MUTED,true)
		else:ui._text(col,"Нет предстоящего подтверждённого матча.",15,MUTED,true)
		ui._button(row,"Сетка / участие",func():
			ui.rankings_ui.season_panel=kind
			ui._go("seasons"),145,32,TEAL)

func _weekly_tournament_signature(game)->Array:
	# Only the already-authorized current own-guild fixture fields rendered
	# by the weekly planner. No raw brackets, unrelated guild rows, private
	# NPC answers, or historical Combat evidence enter this signature.
	if game.player.is_empty() or str(game.player.get("guild_id","")).is_empty() or not game.has_method("tournament_status"):return []
	var now:float=float(game.calendar_minutes())
	var origin:float=now-float(game.time_min)
	var stop:float=float(floori(now/1440.0)+7)*1440.0
	var out:Array=[]
	for kind in ["guild_war","guild_mass_war"]:
		var data:Dictionary=game.tournament_status(kind)
		if not bool(data.get("current",false)):continue
		for round_rows in data.get("rounds",[]):
			for row in round_rows:
				if not bool(row.get("own",false)):continue
				var state:String=str(row.get("status",""))
				if state=="waiting":
					var start:float=origin+float(row["open_ms"])/60000.0
					var end:float=origin+float(row["close_ms"])/60000.0
					if start<0.0 or start>=stop or end<=now or end<=start:continue
					out.append([kind,row["id"],state,row["names"],start,end,row.get("rsvp",""),start<=now+1440.0 and bool(row.get("can_rsvp",false))])
				elif state=="running" and not str(row.get("job_id","")).is_empty():
					# The same actual job is projected as one pending row.
					out.append([kind,row["id"],state,row["names"],row["job_id"],row.get("started_ms",-1),row.get("ended_ms",-1)])
	return out

func weekly_signature()->String:
	# The weekly view updates with factual game/roster/attendance changes,
	# not wall-clock seconds while the game is paused. This preserves current
	# Controls under a user's pointer; the exact action is revalidated on press.
	if ui==null or horizon!=10080:return str(int(Time.get_ticks_msec()/5000.0))
	var game=ui.game
	var p:Dictionary=game.player
	var teams:Array=[]
	var state:Dictionary=game.team_arena_data
	for mode in ["2","5"]:
		var id:String=str(state.get("membership",{}).get(mode,{}).get("player",""))
		var t:Dictionary=state.get("teams",{}).get(mode,{}).get(id,{})
		teams.append([id,t.get("revision",-1),hash(t.get("schedule",{})),hash(t.get("rsvp",{})),t.get("pending_match","")])
	var g:Dictionary={}
	for candidate in game.guilds:
		if candidate.get("id")==p.get("guild_id"):g=candidate;break
	var party:Dictionary={}
	for candidate in game.parties:
		if candidate.get("id")==p.get("party_id"):party=candidate;break
	var guild_state:Array=[g.get("id",""),hash(g.get("activity_plan",{})),g.get("pending_activity",""),g.get("pending_action","")]
	var party_state:Array=[party.get("id",""),party.get("name",""),party.get("target_size",0),hash(party.get("members",[])),party.get("difficulty",""),party.get("dungeon_id",0),party.get("stage",0),party.get("next_dungeon_at",0),party.get("pending_activity","")]
	return str([floori(float(game.time_min)),game.activity_data.get("seq",0),game.activity_data.get("last_completed_ms",-1),game.season_state.get("index",-1),game.season_state.get("end",0),p.get("guild_id",""),p.get("guild_joined_at",-1),p.get("party_id",""),hash(p.get("time_profile",{})),game.player_resting,teams,guild_state,party_state,_weekly_tournament_signature(game)])
