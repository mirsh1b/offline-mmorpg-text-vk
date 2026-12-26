extends RefCounted
## Personal seven-calendar-day projection of existing durable facts.
## No automatic reservations, forced login, battle forecasts or guessed work.
const Team=preload("res://scripts/team_arena.gd")
const Guild=preload("res://scripts/guilds.gd")
const Party=preload("res://scripts/parties.gd")
const Availability=preload("res://scripts/world_availability.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const DAY=1440.0
const DAYS=7
const RSVP_HORIZON=1440.0

static func _row(id:String,kind:String,title:String,start:float,finish:float,state:String,detail:String="")->Dictionary:
	return {"id":id,"kind":kind,"title":title,"start":start,"end":finish,"state":state,"detail":detail,"reserved":false,"action":{},"conflicts":[],"blocks_active":false,"personal":true,"conflict_relevant":true}

static func _in_horizon(r:Dictionary,now:float,stop:float)->bool:
	var lo:float=r["start"];var hi:float=r["end"]
	return lo>=0.0 and ((hi>lo and lo<stop and hi>now) or (hi==lo and lo>=now and lo<stop))

static func _overlap(a:Dictionary,b:Dictionary)->bool:
	var al:float=a["start"];var ah:float=a["end"];var bl:float=b["start"];var bh:float=b["end"]
	if al<0.0 or bl<0.0 or ah<al or bh<bl:return false
	if al==ah:return al>=bl and al<bh if bl<bh else al==bl
	if bl==bh:return bl>=al and bl<ah
	return maxf(al,bl)<minf(ah,bh)

static func _note(row:Dictionary,message:String)->void:
	if not message in row["conflicts"]:row["conflicts"].append(message)

static func _action_allowed(game,status:Dictionary)->bool:
	return bool(status.get("ok",false)) and not bool(status.get("busy",false)) and not bool(game.offline_catchup_active) and not bool(game.player_resting) and game.manual_pending.is_empty() and not bool(status.get("pending_save",false)) and str(status.get("clock_error","")).is_empty()

static func _work(game,now:float,stop:float)->Dictionary:
	# Never call Availability.profile() here: it synthesizes tendencies when
	# a profile is absent. Only the player's already stored valid schedule
	# is factual enough to label a real work shift/conflict.
	var stored:Variant=game.player.get("time_profile")
	if not Availability.valid(stored) or bool(stored.get("legacy_schedule",false)):return {"known":false,"caption":"Рабочий график героя не задан. Смены неизвестны.","rows":[]}
	var rows:Array=[]
	if int(stored["work_duration_min"])>0 and int(stored["work_week_mask"])>0:
		for day in range(floori(now/DAY)-1,ceili(stop/DAY)):
			if (int(stored["work_week_mask"])&(1<<posmod(day,7)))==0:continue
			var start:float=float(day)*DAY+float(stored["work_start_min"])
			var finish:float=start+float(stored["work_duration_min"])
			var r:=_row("work:%d"%day,"work","Рабочая смена",start,finish,"work","Сохранённый недельный рабочий график героя.")
			if _in_horizon(r,now,stop):
				r["blocks_active"]=true;rows.append(r)
	return {"known":true,"caption":"Работа по сохранённому графику." if not rows.is_empty() else "На этой неделе нет сохранённых рабочих смен.","rows":rows}

static func _key(team_id:String,size:int,slot:int,last:int)->String:
	return "%s:%d:%d:%d"%[team_id,size,slot,last]

static func _team_rows(game,now:float,stop:float,allowed:bool)->Array:
	var out:Array=[]
	# This is the ONLY authority for a concrete real RSVP command. It never
	# returns appointments further than the next 24 game hours.
	var exact:Dictionary={}
	for r in Team.attendance_windows(game,"player",RSVP_HORIZON):
		exact[_key(str(r["team_id"]),int(r["size"]),int(r["start_slot"]),int(r["end_slot"]))]=r
	var guild_rows:=Guild.upcoming_activities(game,game.player,RSVP_HORIZON)
	var spans:=Team.recurring_spans(game,"player",stop-now)
	for span in spans:
		var r:=_row(span["id"],span["kind"],"Арена %d×%d · %s"%[span["size"],span["size"],span["team_name"]],float(span["start_calendar_min"]),float(span["end_calendar_min"]),"recurring","Полностью согласованное повторяющееся окно. Это возможность встречи, не назначенный бой.")
		r["team_id"]=span["team_id"];r["size"]=span["size"];r["approved_members"]=span["approved_members"].duplicate()
		r["revision"]=span["revision"]
		if not _in_horizon(r,now,stop):continue
		var token:=_key(str(span["team_id"]),int(span["size"]),int(span["start_slot"]),int(span["end_slot"]))
		var live:Dictionary=exact.get(token,{})
		if not live.is_empty() and float(span["start_calendar_min"])<=now+RSVP_HORIZON:
			r["state"]="attending" if bool(live.get("reserved",false)) else "concrete"
			r["reserved"]=bool(live.get("reserved",false))
			r["detail"]="Добровольная отметка сохранена; реальный бой возможен только при готовности состава." if r["reserved"] else "Подтверждённое общее окно в ближайшие 24 часа. Отметка добровольная."
			var team_conflict:bool=Team.attendance_conflict(game,"player",float(live["window_start_min"]),float(live["end_time_min"]),str(live["team_id"]))
			var guild_conflict:=false
			for g in guild_rows:
				if str(g.get("state",""))!="planned" or not bool(g.get("reserved",false)):continue
				var at:float=float(g.get("time_min",-1e9))
				if at>=float(live["window_start_min"])-15.0 and at<float(live["end_time_min"])+15.0:guild_conflict=true
			if team_conflict:_note(r,"Уже записано пересекающееся окно другой команды.")
			if guild_conflict:_note(r,"Уже отмечено пересекающееся событие гильдии.")
			# Mirror the actual backend's known rejection conditions only;
			# withdrawal remains available whenever the player can act.
			if allowed and (r["reserved"] or (bool(live.get("available",false)) and not team_conflict and not guild_conflict)):
				r["action"]={"method":"team_arena_set_attendance","args":[str(live["window_key"]),not r["reserved"]],"label":"Снять отметку" if r["reserved"] else "Участвовать"}
		else:
			r["detail"]="Согласованное повторяющееся окно; дальше 24 ч только просмотр. Состав и расписание могут измениться."
		out.append(r)
	return out

static func _guild_rows(game,origin:float,now:float,stop:float,allowed:bool)->Array:
	var out:Array=[]
	var actor:Dictionary=game.player
	var guild:=Guild.guild_of(game,actor)
	if guild.is_empty() or not Guild._plan_valid(guild,float(game.time_min)):return out
	var plan:Dictionary=guild["activity_plan"]
	var start:float=float(plan["at"])+origin
	var finish:float=float(plan["expires"])+origin
	if finish<start:return out
	var r:=_row(str(plan["id"]),"guild_"+str(plan["kind"]),Guild._plan_title(plan),start,finish,"guild_plan","Назначено реальное окно сбора гильдии; бой только при готовности. Окончание сбора — не время окончания боя.")
	r["guild_id"]=guild["id"];r["membership_epoch"]=Scheduler.to_ms(float(actor.get("guild_joined_at",0.0)))
	r["organizer"]=str(plan.get("manager_id",""))=="player"
	r["reserved"]="player" in plan.get("reserved_ids",[])
	if r["organizer"]:r["detail"]="Вы организатор сохранённого окна сбора. Фактический состав ещё должен быть готов."
	if not _in_horizon(r,now,stop):return []
	# Use the actual current Guild action source, not a projected cooldown.
	if start<=now+RSVP_HORIZON:
		for a in Guild.upcoming_activities(game,actor,RSVP_HORIZON):
			if a.get("id")!=plan["id"] or a.get("state")!="planned":continue
			r["ready"]=int(a.get("ready",0));r["required"]=int(a.get("required",0))
			if allowed and bool(a.get("can_reserve",false)):
				r["action"]={"method":"guild_set_attendance","args":[str(a["id"]),not r["reserved"]],"label":"Снять отметку" if r["reserved"] else "Участвовать"}
			break
	else:r["detail"]+=" Пока только просмотр."
	out.append(r)
	return out

static func _tournament_rows(game,origin:float,now:float,stop:float,allowed:bool)->Array:
	var out:Array=[]
	if not game.has_method("tournament_status"):return out
	for kind in ["guild_war","guild_mass_war"]:
		var data:Dictionary=game.tournament_status(kind)
		if not bool(data.get("current",false)):continue
		for round_rows in data.get("rounds",[]):
			for m in round_rows:
				# Only actual bracket fixtures of the player's guild. No
				# extrapolated future pairings or invented champion.
				if not m.get("own",false) or m["status"]!="waiting":continue
				var start:float=origin+float(m["open_ms"])/60000.0
				var finish:float=origin+float(m["close_ms"])/60000.0
				var r:=_row(str(m["id"]),"tournament","Турнир %d×%d · %s / %s"%[data["size"],data["size"],m["names"][0],m["names"][1]],start,finish,"tournament_window","Фактическое окно сетки. Старт только при двух полных составах; победитель не определён заранее.")
				r["tournament_kind"]=kind;r["membership_epoch"]=Scheduler.to_ms(float(game.player.get("guild_joined_at",0.0)));r["reserved"]=m.get("rsvp")=="yes"
				r["declined"]=m.get("rsvp")=="no"
				if not _in_horizon(r,now,stop):continue
				if start<=now+RSVP_HORIZON and allowed and bool(m.get("can_rsvp",false)):
					r["action"]={"method":"tournament_rsvp","args":[kind,str(m["id"]),not r["reserved"]],"label":"Снять согласие" if r["reserved"] else "Участвую"}
				elif start>now+RSVP_HORIZON:r["detail"]+=" Пока только просмотр."
				out.append(r)
	return out

static func _job_title(kind:String)->String:
	var names={"sleep":"Сон героя","rest":"Отдых героя","guild_raid":"Гильдейский рейд","guild_war":"Война гильдий","guild_mass_war":"Война 30×30","team_arena_2v2":"Арена 2×2","team_arena_5v5":"Арена 5×5","party_dungeon":"Групповой поход","arena":"Дуэль","tower":"Башня","dungeon":"Подземелье","boss":"Мировой босс","guild_attendance":"Отметка участия гильдии","team_attendance":"Отметка участия арены"}
	return str(names.get(kind,"Действие героя" if not kind.begins_with("guild_") and not kind.begins_with("party_") and not kind.begins_with("team_") else "Групповое действие"))

static func _job(r:Dictionary,origin:float,personal:bool,passive:bool)->Dictionary:
	var k:String=str(r["kind"]);var phase:String=str(r["status"])
	var start:float=origin+float(r["start_ms"])/60000.0
	var finish:float=origin+float(r["due_ms"])/60000.0
	var known:bool=phase=="timed"
	var manual_due:bool=phase in ["manual_wait","manual_turn"]
	var caption:String="Расчёт; время завершения пока неизвестно." if not known and not manual_due else ("Срок решения/хода, не конец боя." if manual_due else "Фактический резерв; завершение рассчитывается в игровом времени.")
	if passive:caption+=" Пассивная защита не мешает сну."
	elif not personal:caption+=" Групповое действие без подтверждённого участия героя."
	var row:=_row(str(r["job_id"]),k,_job_title(k)+(" · защита" if passive else ""),start,finish if known else -1.0,"active" if known else ("decision" if manual_due else "calculating"),caption)
	row["due"]=finish if known or manual_due else -1.0
	row["personal"]=personal;row["conflict_relevant"]=personal and not passive;row["blocks_active"]=personal and not passive and known
	return row

static func _pending(game,status:Dictionary,origin:float,now:float,stop:float)->Dictionary:
	var rows:Array=[];var unscheduled:Array=[];var seen:Dictionary={}
	if bool(status.get("ok",false)):
		for lane in ["active","defense"]:
			var j:Dictionary=status.get(lane,{})
			if j.is_empty():continue
			var r:=_job(j,origin,true,lane=="defense");seen[r["id"]]=true
			if _in_horizon(r,now,stop):rows.append(r)
			else:unscheduled.append(r)
		var groups:Array=[]
		var g:=Guild.guild_of(game,game.player);var p:=Party.party_of(game,game.player)
		if not g.is_empty():groups.append("guild:"+str(g["id"]))
		if not p.is_empty():groups.append("party:"+str(p["id"]))
		var team_data:Dictionary=game.team_arena_data
		if not team_data.is_empty():
			for size in [2,5]:
				var t:=Team._team_of(team_data,size,"player")
				if not t.is_empty():groups.append("team:"+str(t["id"]))
		for key in groups:
			var j:Dictionary=game.activity_group_status(key)
			if j.is_empty() or seen.has(j.get("job_id")):continue
			var r:=_job(j,origin,false,false);seen[r["id"]]=true
			if _in_horizon(r,now,stop):rows.append(r)
			else:unscheduled.append(r)
		if status.get("pending_save",false):unscheduled.append(_row("pending_save","save","Результат ожидает сохранения",-1.0,-1.0,"save","Срок не обещан."))
		if not str(status.get("clock_error","")).is_empty():unscheduled.append(_row("clock_error","clock","Часы мира остановлены",-1.0,-1.0,"blocked",str(status["clock_error"])))
	if bool(game.player_resting) and status.get("active",{}).is_empty():
		unscheduled.append(_row("rest_unknown","rest","Герой отдыхает",-1.0,-1.0,"unknown","Нет подтверждённого времени окончания."))
	return {"rows":rows,"unscheduled":unscheduled}

static func _decorate_tournament_pending(game,pending:Dictionary)->void:
	# A live bracket fixture may be the very same canonical Guild job.
	# Retain a single actual pending row and its personal/defense truth.
	if not game.has_method("tournament_status"):return
	for kind in ["guild_war","guild_mass_war"]:
		var data:Dictionary=game.tournament_status(kind)
		if not bool(data.get("current",false)):continue
		for round_rows in data.get("rounds",[]):
			for m in round_rows:
				if not m.get("own",false) or m["status"]!="running" or str(m.get("job_id","")).is_empty():continue
				for r in pending["rows"]+pending["unscheduled"]:
					if r["id"]!=m["job_id"]:continue
					r["tournament_kind"]=kind
					r["title"]="Турнир %d×%d · %s / %s"%[data["size"],data["size"],m["names"][0],m["names"][1]]

static func _party_summary(game,origin:float)->Dictionary:
	var p:=Party.party_of(game,game.player)
	if p.is_empty():return {}
	return {"name":str(p.get("name","Группа")),"members":p["members"].size(),"target":int(p.get("target_size",0)),"dungeon_id":int(p.get("dungeon_id",0)),"stage":int(p.get("stage",1)),"difficulty":str(p.get("difficulty","normal")),"earliest":origin+float(p.get("next_dungeon_at",game.time_min)),"scheduled":false,"detail":"Цель настоящей группы; точное будущее время похода не назначено."}

static func _conflicts(rows:Array)->void:
	for i in rows.size():
		var a:Dictionary=rows[i]
		for j in range(i+1,rows.size()):
			var b:Dictionary=rows[j]
			if not _overlap(a,b) or not a["conflict_relevant"] or not b["conflict_relevant"]:continue
			# Work/rest are facts only if an actual stored shift or known
			# canonical active reserve. Pending group or passive defense
			# never becomes the player's invented time block.
			if a["kind"]=="work" and b["kind"]!="work" and b["personal"]:_note(b,"Пересечение с сохранённой рабочей сменой.")
			elif b["kind"]=="work" and a["kind"]!="work" and a["personal"]:_note(a,"Пересечение с сохранённой рабочей сменой.")
			elif a["blocks_active"] and b["personal"] and not b["blocks_active"]:_note(b,"Пересечение с фактически начатым действием: "+a["title"]+".")
			elif b["blocks_active"] and a["personal"] and not a["blocks_active"]:_note(a,"Пересечение с фактически начатым действием: "+b["title"]+".")
			elif a["reserved"] and b["reserved"] and a["personal"] and b["personal"]:
				_note(a,"Пересечение добровольно отмеченных окон.")
				_note(b,"Пересечение добровольно отмеченных окон.")

static func view(game)->Dictionary:
	if game.player.is_empty():return {"ok":false}
	var now:float=float(game.calendar_minutes());var origin:float=now-float(game.time_min)
	var day:int=floori(now/DAY);var stop:float=float(day+DAYS)*DAY
	var status:Dictionary=game.activity_status("player")
	var allowed:=_action_allowed(game,status)
	var work:=_work(game,now,stop)
	var rows:Array=work["rows"].duplicate()
	rows.append_array(_team_rows(game,now,stop,allowed))
	rows.append_array(_guild_rows(game,origin,now,stop,allowed))
	rows.append_array(_tournament_rows(game,origin,now,stop,allowed))
	var pending:=_pending(game,status,origin,now,stop)
	_decorate_tournament_pending(game,pending)
	rows.append_array(pending["rows"])
	var season:Dictionary=game.season_state
	if not season.is_empty():
		var at:float=origin+float(season["end"])
		var r:=_row("season_end","season","Граница сезона %d"%(int(season["index"])+1),at,at,"boundary","Настоящая сохранённая граница сезона; не обещание награды.")
		r["personal"]=false;r["conflict_relevant"]=false
		if _in_horizon(r,now,stop):rows.append(r)
	_conflicts(rows)
	rows.sort_custom(func(a,b):
		if a["start"]!=b["start"]:return float(a["start"])<float(b["start"])
		return str(a["id"])<str(b["id"]))
	var days:Array=[]
	for i in DAYS:
		var start:float=float(day+i)*DAY;var finish:float=start+DAY
		var ids:Array=[]
		for r in rows:
			if _overlap(r,{"start":start,"end":finish}):ids.append(r["id"])
		days.append({"day":day+i,"start":start,"end":finish,"ids":ids})
	return {"ok":true,"now":now,"week_start":float(day)*DAY,"week_end":stop,"days":days,"rows":rows,"unscheduled":pending["unscheduled"],"work_known":work["known"],"work_caption":work["caption"],"party":_party_summary(game,origin),"action_available":allowed}
