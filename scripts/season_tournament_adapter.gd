extends RefCounted
## Future main-thread bridge. All participants must consent to this fixture.
## Guild/Scheduler retain energy, locks, combat, and all existing rewards.
const Bracket=preload("res://scripts/season_tournament.gd")
const Guild=preload("res://scripts/guilds.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")

static func _bad(message:String)->Dictionary:return {"ok":false,"error":message}

static func _cycle(game)->Dictionary:
	var s:Dictionary=game.season_state
	if s.get("calendar_epoch")!="season30" or int(s.get("days",0))!=30:return {}
	var start:int=Scheduler.to_ms(float(s.get("start",0)))
	if Scheduler.to_ms(float(s.get("end",0)))-start!=30*Bracket.DAY_MS:return {}
	return Bracket.ensure_cycle(game.season_tournaments,int(s["index"]),start)

static func _eligible(a:Dictionary,g:Dictionary,kind:String)->bool:
	return not a.is_empty() and a.get("guild_id")==g.get("id") and a.get("id") in g.get("members",[]) and int(a.get("level",0))>=(20 if kind=="guild_mass_war" else 1)

static func _register(game,c:Dictionary,a:Dictionary,kind:String)->bool:
	var g:=Guild.guild_of(game,a)
	if g.is_empty() or not Bracket.MODES.has(kind) or not Guild._can_manage(g,a) or (kind=="guild_mass_war" and int(g.get("level",0))<9):return false
	if not Guild._available(game,a,20 if kind=="guild_mass_war" else 1,0,true):return false
	var count:=0
	for m in Guild.members(game,str(g["id"])):
		if _eligible(m,g,kind):count+=1
	if count<int(Bracket.MODES[kind]):return false
	var rating_key:String="mass_rating" if kind=="guild_mass_war" else "rating"
	return Bracket.register(c,kind,{"guild_id":g["id"],"name":g["name"],"manager_id":a["id"],"rating":int(g.get(rating_key,1000)),"registered_ms":Scheduler.now_ms(game)},Scheduler.now_ms(game))

static func register_player(game,kind:String)->Dictionary:
	if not game.activity_scheduler_enabled() or game.offline_catchup_active or game.activity_busy("player"):return _bad("Дождитесь окончания текущего действия.")
	var before:Dictionary=game.season_tournaments.duplicate(true)
	var c:=_cycle(game)
	if c.is_empty() or not _register(game,c,game.player,kind):
		game.season_tournaments=before
		return _bad("Регистрация недоступна: нужны подходящая гильдия и полномочия.")
	if game.save_enabled and not game.save_game():
		game.season_tournaments=before
		return _bad("Регистрация не сохранена. Изменения отменены.")
	game.changed.emit()
	return {"ok":true}

static func rsvp_player(game,kind:String,match_id:String,yes:bool)->Dictionary:
	if not game.activity_scheduler_enabled() or game.offline_catchup_active or game.activity_busy("player"):return _bad("Дождитесь окончания текущего действия.")
	var before:Dictionary=game.season_tournaments.duplicate(true)
	var c:=_cycle(game)
	var g:=Guild.guild_of(game,game.player)
	if c.is_empty() or g.is_empty() or not Bracket.MODES.has(kind) or not _eligible(game.player,g,kind):
		game.season_tournaments=before
		return _bad("Нет подходящей гильдии.")
	var row:=Bracket.match_by_id(c,kind,match_id)
	if not Bracket.rsvp(row,str(g["id"]),"player",yes,Scheduler.now_ms(game)):
		game.season_tournaments=before
		return _bad("Запись на этот матч закрыта.")
	if game.save_enabled and not game.save_game():
		game.season_tournaments=before
		return _bad("Ответ не сохранён. Изменения отменены.")
	game.changed.emit()
	return {"ok":true}

static func _npc_rsvp(game,row:Dictionary,g:Dictionary,kind:String)->void:
	var decisions:Dictionary=row["rsvp"].get(g["id"],{})
	for a in Guild.members(game,str(g["id"])):
		var aid:String=str(a["id"])
		if aid=="player" or decisions.has(aid) or not _eligible(a,g,kind) or not bool(a.get("online",false)) or Scheduler.is_busy(game,aid):continue
		# Independent deterministic response; not a captain's implicit opt-in.
		var profile:Dictionary=a.get("profile",{})
		var chance:float=clampf(0.55+0.20*float(profile.get("sociability",0.5))+0.18*float(a.get("identity",{}).get("ambition",0.5))+(0.08 if Guild._can_manage(g,a) else 0.0),0.05,0.98)
		var roll:float=float((str(row["id"])+":"+aid).sha256_text().substr(0,7).hex_to_int())/268435455.0
		Bracket.rsvp(row,str(g["id"]),aid,roll<chance,Scheduler.now_ms(game))

static func _ready(game,row:Dictionary,g:Dictionary,kind:String)->Array:
	var roster:Array=[]
	var managers:Array=[]
	var energy:int=25 if kind=="guild_mass_war" else 15
	var level:int=20 if kind=="guild_mass_war" else 1
	for a in Guild.members(game,str(g["id"])):
		if not Bracket.consented(row,str(g["id"]),str(a["id"])) or not _eligible(a,g,kind) or not Guild._available(game,a,level,energy,true):continue
		if Guild._can_manage(g,a):managers.append(str(a["id"]))
		else:roster.append(str(a["id"]))
	managers.sort();roster.sort()
	if managers.is_empty():return []
	managers.append_array(roster)
	var needed:int=Bracket.MODES[kind]
	return managers.slice(0,needed) if managers.size()>=needed else []

static func _start(game,c:Dictionary,kind:String,row:Dictionary,left:Array,right:Array)->bool:
	# Guild still validates roles, membership, cooldown, energy and lock state.
	var now:int=Scheduler.now_ms(game)
	if row.get("status")!="waiting" or now<int(row["open_ms"]) or now>=int(row["close_ms"]) or not Bracket.MODES.has(kind):return false
	var left_g:=Guild.get_guild(game,str(row["guild_ids"][0]))
	var right_g:=Guild.get_guild(game,str(row["guild_ids"][1]))
	if left_g.is_empty() or right_g.is_empty() or left.is_empty() or right.is_empty() or left!=_ready(game,row,left_g,kind) or right!=_ready(game,row,right_g,kind):return false
	var before:Dictionary=game.season_tournaments.duplicate(true)
	var manager:Dictionary=game.get_actor(str(left[0]))
	var params:Dictionary={"target_guild_id":row["guild_ids"][1],"member_ids":left,"tournament_enemy_ids":right,"tournament":{"epoch":c["id"],"match_id":row["id"]},"attend_human":"player" in left or "player" in right}
	var result:=Guild.start_scheduled(game,manager,kind,params)
	if not bool(result.get("ok",false)):return false
	var id:String=result["job_id"]
	var job:=Scheduler.job(game,id)
	if not Bracket.attach(row,job,job["context"]):
		Guild.rollback_scheduled_start(game,id)
		return false
	if game.save_enabled and not game.offline_catchup_active and not game.save_game():
		if not Guild.rollback_scheduled_start(game,id):
			game._activity_clock_error="Не удалось безопасно отменить резерв турнира."
			return false
		game.season_tournaments=before
		return false
	return true

static func tick(game)->void:
	if not game.activity_scheduler_enabled() or game.season_state.is_empty() or not game._activity_unsaved.is_empty():return
	var c:=_cycle(game)
	var now:int=Scheduler.now_ms(game)
	for recorded in game.season_tournaments["cycles"]:Bracket.advance(recorded,now)
	if c.is_empty():return
	if now<Bracket.registration_end(c):
		if now%3600000!=0:return
		for g in game.guilds:
			if g.get("leader_id")=="player":continue
			var manager:=Guild._npc_manager(game,g)
			if manager.is_empty():continue
			for kind in Bracket.MODES:
				if not c["modes"][kind]["entries"].has(g["id"]):_register(game,c,manager,kind)
		return
	for kind in Bracket.MODES:
		for row in Bracket.open_rows(c,kind,now):
			var a:=Guild.get_guild(game,str(row["guild_ids"][0]))
			var b:=Guild.get_guild(game,str(row["guild_ids"][1]))
			if a.is_empty() or b.is_empty():continue
			_npc_rsvp(game,row,a,kind);_npc_rsvp(game,row,b,kind)
			var left:=_ready(game,row,a,kind)
			var right:=_ready(game,row,b,kind)
			if not left.is_empty() and not right.is_empty():
				# At most one newly reserved match per service boundary.
				_start(game,c,kind,row,left,right)
				return

static func _locate(game,ctx:Dictionary)->Dictionary:
	var tag:Variant=ctx.get("tournament")
	if not tag is Dictionary:return {}
	var c:=Bracket.find_cycle(game.season_tournaments,str(tag.get("epoch","")))
	if c.is_empty():return {}
	return Bracket.match_by_id(c,str(ctx.get("kind","")),str(tag.get("match_id","")))

static func completion_evidence(game,packet:Dictionary)->Dictionary:
	var ctx:Dictionary=packet.get("context",{})
	if not ctx.has("tournament"):return {"ok":true,"evidence":{}}
	var row:=_locate(game,ctx)
	var id:String=str(packet.get("job_id",""))
	var job:=Scheduler.job(game,id)
	var result:Dictionary=packet.get("result",{})
	if row.is_empty() or row.get("status")!="running" or row.get("job_id")!=id or row.get("context")!=ctx or job.get("status")!="settling" or job.get("context")!=ctx or job.get("result")!=result or job.get("digest")!=Worker.digest(result) or packet.get("receipt")!=id or packet.get("ended_ms")!=job.get("end_ms") or Scheduler.now_ms(game)!=int(packet.get("ended_ms",-1)):return _bad("Резерв турнирного матча не подтверждён.")
	var winner:Variant=result.get("winner")
	if not winner is int or not winner in [0,1] or bool(result.get("won",false))!=(winner==0):return _bad("Результат турнира противоречив.")
	return {"ok":true,"evidence":{"id":id,"kind":str(job["kind"]),"seq":int(job["seq"]),"end_ms":int(job["end_ms"]),"digest":job["digest"],"context_digest":Worker.digest(ctx),"winner":winner,"forfeit":bool(result.get("forfeit",false)),"combat_result":result.duplicate(true)}}

static func record(game,ctx:Dictionary,evidence:Dictionary)->void:
	if evidence.is_empty():return
	# Prevalidated immediately before normal Guild mutation. Scheduler appends
	# its receipt in the same call, before atomic save or success presentation.
	var row:=_locate(game,ctx)
	if not Bracket.settle(row,evidence):
		game._activity_clock_error="Нарушена целостность подтверждения турнира."
		push_error(game._activity_clock_error)
		return
	var c:=Bracket.find_cycle(game.season_tournaments,str(ctx["tournament"]["epoch"]))
	Bracket.advance(c,Scheduler.now_ms(game))

static func view(game)->Dictionary:
	return game.season_tournaments.duplicate(true)
