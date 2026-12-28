extends RefCounted
## Future main-thread bridge. All participants must consent to this fixture.
## Guild/Scheduler retain energy, locks, combat, and all existing rewards.
const Bracket=preload("res://scripts/season_tournament.gd")
const Guild=preload("res://scripts/guilds.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const Tactics=preload("res://scripts/tactics_experience.gd")

static func _bad(message:String)->Dictionary:return {"ok":false,"error":message}

static func _cycle(game)->Dictionary:
	var s:Dictionary=game.season_state
	if s.get("calendar_epoch")!="season30" or int(s.get("days",0))!=30:return {}
	var start:int=Scheduler.to_ms(float(s.get("start",0)))
	if Scheduler.to_ms(float(s.get("end",0)))-start!=30*Bracket.DAY_MS:return {}
	return Bracket.ensure_cycle(game.season_tournaments,int(s["index"]),start)

static func _eligible(a:Dictionary,g:Dictionary,kind:String)->bool:
	return not a.is_empty() and a.get("guild_id")==g.get("id") and a.get("id") in g.get("members",[]) and int(a.get("level",0))>=(20 if kind=="guild_mass_war" else 1)

static func _joined_ms(a:Dictionary)->int:
	var t:Variant=a.get("guild_joined_at",0.0)
	return Scheduler.to_ms(float(t)) if (t is int or t is float) and is_finite(float(t)) and float(t)>=0 else -1

static func rsvp_actor(game,row:Dictionary,kind:String,gid:String,actor:Dictionary,yes:bool)->bool:
	var g:=Guild.get_guild(game,gid)
	if g.is_empty() or not Guild._real_actor(game,actor) or not _eligible(actor,g,kind):return false
	return Bracket.rsvp(row,gid,str(actor["id"]),yes,Scheduler.now_ms(game),_joined_ms(actor))

static func _human(game,a:Dictionary)->bool:
	return Guild._real_actor(game,a) and (a.get("id")=="player" or (game.has_method("coop_real_human") and game.coop_real_human(str(a.get("id","")))))

static func _human_ready(game,a:Dictionary,explicit:bool)->bool:
	if not _human(game,a) or not game.activity_scheduler_enabled() or game.offline_catchup_active or not game._activity_clock_error.is_empty() or not game._activity_unsaved.is_empty():return false
	var id:String=str(a["id"])
	if game.activity_busy(id):return false
	if id=="player":return true
	if not game.save_enabled or not game.coop_controls_actor(id) or not bool(a.get("online",false)):return false
	return not explicit or game.get("_coop_dispatch_actor_id")==id

static func _registration_available(game,a:Dictionary,level:int)->bool:
	if not _human(game,a) or a.get("id")=="player":return Guild._available(game,a,level,0,true)
	# Registration itself is not a combat reservation or automatic attendance.
	# Current StageD ordinary shared scope is never fabricated for this read.
	if not _human_ready(game,a,false) or int(a.get("level",0))<level:return false
	if game.activity_physiology_enabled() and not Scheduler.physiology_view(game,str(a["id"])).get("can_active",true):return false
	return not game.actor_in_manual_battle(str(a["id"]))

static func _registration_problem(game,c:Dictionary,a:Dictionary,kind:String)->String:
	if c.is_empty() or not Bracket.MODES.has(kind):return "Турнир недоступен."
	var now:int=Scheduler.now_ms(game)
	var board:Dictionary=c["modes"][kind]
	if board["closed"] or now>=Bracket.registration_end(c):return "Регистрация завершена."
	var g:=Guild.guild_of(game,a)
	if g.is_empty():return "Сначала вступите в гильдию."
	if board["entries"].has(g["id"]):return "Гильдия уже зарегистрирована."
	if board["entries"].size()>=Bracket.MAX_ENTRIES:return "Все места регистрации заняты."
	if not Guild._can_manage(g,a):return "Регистрирует глава или офицер."
	if kind=="guild_mass_war" and int(g.get("level",0))<9:return "Нужна гильдия уровня 9."
	if not _registration_available(game,a,20 if kind=="guild_mass_war" else 1):return "Герой недоступен или не достиг нужного уровня."
	var count:=0
	for m in Guild.members(game,str(g["id"])):
		if _eligible(m,g,kind):count+=1
	if count<int(Bracket.MODES[kind]):return "Нужны %d реальных участников подходящего уровня."%int(Bracket.MODES[kind])
	return ""

static func _register(game,c:Dictionary,a:Dictionary,kind:String)->bool:
	if not _registration_problem(game,c,a,kind).is_empty():return false
	var g:=Guild.guild_of(game,a)
	var rating_key:String="mass_rating" if kind=="guild_mass_war" else "rating"
	return Bracket.register(c,kind,{"guild_id":g["id"],"name":g["name"],"manager_id":a["id"],"rating":int(g.get(rating_key,1000)),"registered_ms":Scheduler.now_ms(game)},Scheduler.now_ms(game))

# The existing direct atomic tournament decision, not a fictional combat
# job. Guest transport must call in its authenticated dispatch scope and
# publish only the verified saved bracket. Actual booking remains disjoint
# from shared combat until a deliberate StageD tournament contract is wired.
static func _finish_human_write(game,a:Dictionary,before:Dictionary,message:String)->Dictionary:
	if not game.save_enabled:
		game.changed.emit();return {"ok":true}
	var guest:bool=a.get("id")!="player"
	var prior:int=int(game._save_committed_generation);var prior_hash:String=str(game._save_expected_hash);var expected:int=int(game._save_generation)+1
	if not game.save_game():
		# Retain the old host rollback contract. A real guest must never be
		# told a write was undone if the exact durable identity changed.
		if guest and (int(game._save_committed_generation)!=prior or str(game._save_expected_hash)!=prior_hash or game._file_identity(game._save_absolute())!=prior_hash):
			game._activity_clock_error="Не подтверждено атомарное решение турнира."
			return _bad(game._activity_clock_error)
		game.season_tournaments=before
		return _bad(message)
	if guest and (int(game._save_committed_generation)!=expected or str(game._save_expected_hash).is_empty() or game._file_identity(game._save_absolute())!=str(game._save_expected_hash)):
		game._activity_clock_error="Не подтверждено сохранённое решение турнира."
		return _bad(game._activity_clock_error)
	game.changed.emit()
	return {"ok":true}

static func register_human(game,a:Dictionary,kind:String,expected_epoch:String)->Dictionary:
	if not _human_ready(game,a,true):return _bad("Дождитесь окончания текущего действия или подтверждения сохранения.")
	if a.get("id")!="player" and expected_epoch.is_empty():return _bad("Уточните текущий сезон.")
	var before:Dictionary=game.season_tournaments.duplicate(true)
	var c:=_cycle(game)
	if not expected_epoch.is_empty() and c.get("id")!=expected_epoch:
		game.season_tournaments=before;return _bad("Сезон изменился.")
	var problem:=_registration_problem(game,c,a,kind)
	if not problem.is_empty() or not _register(game,c,a,kind):
		game.season_tournaments=before
		return _bad(problem if not problem.is_empty() else "Регистрация недоступна.")
	return _finish_human_write(game,a,before,"Регистрация не сохранена. Изменения отменены.")

static func register_player(game,kind:String)->Dictionary:
	return register_human(game,game.player,kind,"")

static func rsvp_human(game,a:Dictionary,kind:String,match_id:String,yes:bool,expected_epoch:String)->Dictionary:
	if not _human_ready(game,a,true):return _bad("Дождитесь окончания текущего действия или подтверждения сохранения.")
	if a.get("id")!="player" and expected_epoch.is_empty():return _bad("Уточните текущий сезон.")
	var before:Dictionary=game.season_tournaments.duplicate(true)
	var c:=_cycle(game)
	if not expected_epoch.is_empty() and c.get("id")!=expected_epoch:
		game.season_tournaments=before;return _bad("Сезон изменился.")
	var g:=Guild.guild_of(game,a)
	if c.is_empty() or g.is_empty() or not Bracket.MODES.has(kind) or not _eligible(a,g,kind):
		game.season_tournaments=before
		return _bad("Нет подходящей гильдии.")
	var row:=Bracket.match_by_id(c,kind,match_id)
	if not rsvp_actor(game,row,kind,str(g["id"]),a,yes):
		game.season_tournaments=before
		return _bad("Запись на этот матч закрыта.")
	return _finish_human_write(game,a,before,"Ответ не сохранён. Изменения отменены.")

static func rsvp_player(game,kind:String,match_id:String,yes:bool)->Dictionary:
	return rsvp_human(game,game.player,kind,match_id,yes,"")

static func _npc_rsvp(game,row:Dictionary,g:Dictionary,kind:String)->void:
	var decisions:Dictionary=row["rsvp"].get(g["id"],{})
	for a in Guild.members(game,str(g["id"])):
		var aid:String=str(a["id"])
		if aid=="player" or (game.has_method("coop_real_human") and game.coop_real_human(aid)) or (decisions.has(aid) and decisions[aid].get("joined_ms")==_joined_ms(a)) or not _eligible(a,g,kind) or not bool(a.get("online",false)) or Scheduler.is_busy(game,aid):continue
		# Independent deterministic response; not a captain's implicit opt-in.
		var profile:Dictionary=a.get("profile",{})
		var chance:float=clampf(0.55+0.20*float(profile.get("sociability",0.5))+0.18*float(a.get("identity",{}).get("ambition",0.5))+(0.08 if Guild._can_manage(g,a) else 0.0),0.05,0.98)
		var roll:float=float((str(row["id"])+":"+aid+":"+str(_joined_ms(a))).sha256_text().substr(0,7).hex_to_int())/268435455.0
		rsvp_actor(game,row,kind,str(g["id"]),a,roll<chance)

static func _fixture_available(game,a:Dictionary,level:int,energy:int,allow_peer:bool)->bool:
	if not game.has_method("coop_real_human") or not game.coop_real_human(str(a.get("id",""))):
		return Guild._available(game,a,level,energy,true)
	# This is a read of actual readiness, never a battle-candidate scope.
	# Domain reservation still goes through Guild and Scheduler.
	if not allow_peer or not _human_ready(game,a,false) or int(a.get("level",0))<level or game.energy_of(a)-Guild._team_energy(game,a)<energy:return false
	if game.activity_physiology_enabled() and not Scheduler.physiology_view(game,str(a["id"])).get("can_active",true):return false
	return not game.actor_in_manual_battle(str(a["id"]))

static func _ready(game,row:Dictionary,g:Dictionary,kind:String,allow_peer:bool=false)->Array:
	var roster:Array=[]
	var managers:Array=[]
	var energy:int=25 if kind=="guild_mass_war" else 15
	var level:int=20 if kind=="guild_mass_war" else 1
	for a in Guild.members(game,str(g["id"])):
		if not Bracket.consented(row,str(g["id"]),str(a["id"]),_joined_ms(a)) or not _eligible(a,g,kind) or not _fixture_available(game,a,level,energy,allow_peer):continue
		if Guild._can_manage(g,a):managers.append(str(a["id"]))
		else:roster.append(str(a["id"]))
	managers.sort();roster.sort()
	if managers.is_empty():return []
	managers.append_array(roster)
	var needed:int=Bracket.MODES[kind]
	return managers.slice(0,needed) if managers.size()>=needed else []

static func _has_peer(game,ids:Array)->bool:
	for id in ids:
		if game.has_method("coop_real_human") and game.coop_real_human(str(id)):return true
	return false

static func shared_fixture(game,viewer:Dictionary,kind:String,epoch_id:String,match_id:String)->Dictionary:
	# Exact real bracket roster, not caller-supplied arbitrary teams.
	# The selected participant may be on either side; the initiating manager
	# is the current genuine first manager of the left roster, even an NPC.
	if not _human_ready(game,viewer,false) or not Bracket.MODES.has(kind) or epoch_id.is_empty() or match_id.is_empty() or not game.get("_coop_v5"):return _bad("Нет разрешённого совместного матча.")
	var c:=Bracket.find_cycle(game.season_tournaments,epoch_id)
	var now:int=Scheduler.now_ms(game)
	if c.is_empty() or now<int(c["start_ms"]) or now>=int(c["end_ms"]):return _bad("Сезон изменился.")
	var row:=Bracket.match_by_id(c,kind,match_id)
	if row.is_empty() or row.get("status")!="waiting" or now<int(row["open_ms"]) or now>=int(row["close_ms"]):return _bad("Матч не открыт.")
	var left_g:=Guild.get_guild(game,str(row["guild_ids"][0]));var right_g:=Guild.get_guild(game,str(row["guild_ids"][1]))
	if left_g.is_empty() or right_g.is_empty():return _bad("Нет участников матча.")
	var left:=_ready(game,row,left_g,kind,true);var right:=_ready(game,row,right_g,kind,true)
	if left.is_empty() or right.is_empty() or not viewer["id"] in left+right or not _has_peer(game,left+right):return _bad("Нет двух готовых составов с вашим актуальным согласием.")
	return {"ok":true,"actor_id":left[0],"parameters":{"target_guild_id":right_g["id"],"member_ids":left,"tournament_enemy_ids":right,"tournament":{"epoch":epoch_id,"match_id":match_id},"attend_human":true}}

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
	if row.get("status")!="running" or row.get("job_id")!=id or row.get("context")!=job.get("context"):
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
	if now%3600000==0:Bracket.compact(game.season_tournaments,now)
	if c.is_empty():return
	if now<Bracket.registration_end(c):
		if now%3600000!=0:return
		for g in game.guilds:
			if g.get("leader_id")=="player" or (game.has_method("coop_real_human") and game.coop_real_human(str(g.get("leader_id","")))):continue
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
			var left:=_ready(game,row,a,kind,true)
			var right:=_ready(game,row,b,kind,true)
			# A registered guest is never silently removed or booked by NPC tick.
			# Exact official roster must be proposed and jointly acknowledged.
			if _has_peer(game,left+right):continue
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

static func authorize(game,actor:Dictionary,kind:String,parameters:Dictionary)->Dictionary:
	# Guild calls this before any scheduler reservation or energy debit. Never
	# trust a caller-provided typed tag, even when both arrays have the right size.
	if not game.activity_scheduler_enabled() or not game._activity_clock_error.is_empty() or not game._activity_unsaved.is_empty():return _bad("Дождитесь безопасного сохранения и часов мира.")
	if not parameters.has("tournament") or not parameters.has("tournament_enemy_ids") or parameters.has("tournament_joined_ms") or parameters.has("manual") or parameters.has("controlled_ids") or Tactics.has_tactical_metadata(parameters):return _bad("Турнир доступен только в обычном автоматическом режиме.")
	var tag:Variant=parameters.get("tournament")
	if not tag is Dictionary or tag.size()!=2 or not Bracket.MODES.has(kind):return _bad("Нет разрешённого турнира.")
	var c:=Bracket.find_cycle(game.season_tournaments,str(tag.get("epoch","")))
	var now:int=Scheduler.now_ms(game)
	if c.is_empty() or now<int(c["start_ms"]) or now>=int(c["end_ms"]):return _bad("Нет текущей сетки турнира.")
	var row:=Bracket.match_by_id(c,kind,str(tag.get("match_id","")))
	if row.is_empty() or row.get("status")!="waiting" or now<int(row["open_ms"]) or now>=int(row["close_ms"]):return _bad("Матч не открыт.")
	var a:=Guild.get_guild(game,str(row["guild_ids"][0]))
	var b:=Guild.get_guild(game,str(row["guild_ids"][1]))
	if a.is_empty() or b.is_empty() or parameters.get("target_guild_id")!=b["id"]:return _bad("Соперник не соответствует сетке.")
	var shared:bool=game.has_method("coop_battle_preparing") and game.coop_battle_preparing(kind,str(actor.get("id","")))
	var left:=_ready(game,row,a,kind,shared);var right:=_ready(game,row,b,kind,shared)
	var actual_peer:bool=_has_peer(game,left+right)
	if actual_peer!=shared or left.is_empty() or right.is_empty() or actor.get("id")!=left[0] or left!=parameters.get("member_ids") or right!=parameters.get("tournament_enemy_ids") or bool(parameters.get("attend_human",false))!=("player" in left or "player" in right or actual_peer):return _bad("Отсутствуют два точных состава с актуальным согласием.")
	var joins:Dictionary={}
	for id in left+right:joins[id]=_joined_ms(game.get_actor(id))
	return {"ok":true,"joined_ms":joins}

static func bind(game,id:String)->bool:
	var job:=Scheduler.job(game,id)
	var ctx:Dictionary=job.get("context",{})
	if not Tactics.valid_mode_context(str(job.get("kind","")),ctx,bool(job.get("manual",false)),bool(job.get("legacy",false)),job.get("options",{}).get("controlled_ids",[])):return false
	var row:=_locate(game,ctx)
	if row.is_empty() or row.get("status")!="waiting" or job.get("status")!="reserved" or ctx.get("guild_id")!=row["guild_ids"][0] or ctx.get("enemy_guild_id")!=row["guild_ids"][1]:return false
	# Authority and energy reservation were already verified synchronously.
	# Confirm the same membership epoch after reservation, before job escapes.
	var joins:Dictionary=ctx.get("tournament_joined_ms",{})
	for side in [0,1]:
		var ids:Array=ctx.get("left_ids" if side==0 else "right_ids",[])
		for aid in ids:
			var a:Dictionary=game.get_actor(str(aid))
			if a.is_empty() or joins.get(aid)!=_joined_ms(a) or not Bracket.consented(row,row["guild_ids"][side],aid,_joined_ms(a)):return false
	return Bracket.attach(row,job,ctx)

static func can_unbind(game,id:String,ctx:Dictionary)->bool:
	var row:=_locate(game,ctx)
	if row.is_empty():return false
	if row.get("status")=="waiting":return row.get("job_id")=="" and row.get("context",{}).is_empty()
	return row.get("status")=="running" and row.get("job_id")==id and row.get("context")==ctx

static func unbind(game,id:String,ctx:Dictionary)->bool:
	return Bracket.unbind(_locate(game,ctx),id,ctx)

static func completion_evidence(game,packet:Dictionary)->Dictionary:
	var ctx:Dictionary=packet.get("context",{})
	if not Tactics.has_tournament_metadata(ctx):return {"ok":true,"evidence":{}}
	if not ctx.has("tournament") or not Tactics.valid_mode_context(str(packet.get("kind","")),ctx,bool(packet.get("manual",false)),bool(packet.get("legacy",false))) or Tactics.has_mode_metadata(packet.get("result",{})):return _bad("Турнирный и тактический результат нельзя объединять.")
	var row:=_locate(game,ctx)
	var id:String=str(packet.get("job_id",""))
	var job:=Scheduler.job(game,id)
	var result:Dictionary=packet.get("result",{})
	if row.is_empty() or row.get("status")!="running" or row.get("job_id")!=id or row.get("context")!=ctx or job.get("status")!="settling" or job.get("context")!=ctx or job.get("result")!=result or job.get("digest")!=Worker.digest(result) or packet.get("receipt")!=id or packet.get("ended_ms")!=job.get("end_ms") or Scheduler.now_ms(game)!=int(packet.get("ended_ms",-1)):return _bad("Резерв турнирного матча не подтверждён.")
	var winner:Variant=result.get("winner")
	if not winner is int or not winner in [0,1] or bool(result.get("won",false))!=(winner==0):return _bad("Результат турнира противоречив.")
	var evidence:=Bracket.evidence(job,ctx,result)
	if evidence["summary"].is_empty():return _bad("Отсутствует подлинная сводка боя.")
	return {"ok":true,"evidence":evidence}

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
	Bracket.compact(game.season_tournaments,Scheduler.now_ms(game))

static func view(game)->Dictionary:
	return game.season_tournaments.duplicate(true)

static func _name(board:Dictionary,id:String)->String:
	if id.is_empty():return "Нет участника"
	return str(board["entries"].get(id,{}).get("name","Гильдия"))

static func _ready_count(game,row:Dictionary,gid:String,kind:String)->Dictionary:
	var g:=Guild.get_guild(game,gid)
	var count:=0;var manager:=false
	if not g.is_empty():
		for a in Guild.members(game,gid):
			if Bracket.consented(row,gid,str(a["id"]),_joined_ms(a)) and _eligible(a,g,kind) and _fixture_available(game,a,20 if kind=="guild_mass_war" else 1,25 if kind=="guild_mass_war" else 15,true):
				count+=1
				if Guild._can_manage(g,a):manager=true
	return {"count":count,"manager":manager}

static func status_for_actor(game,viewer:Dictionary,kind:String,epoch_id:String="")->Dictionary:
	# Bounded read model. No other actor's raw RSVP or combat archive. The
	# caller must use the authenticated viewer; authority is actual membership.
	if not _human(game,viewer) or not Bracket.MODES.has(kind):return {"ok":false}
	var now:int=Scheduler.now_ms(game)
	var season:Dictionary=game.season_state
	var base:Dictionary={"ok":true,"available":false,"now_ms":now,"season_end_ms":Scheduler.to_ms(float(season.get("end",0))),"season_epoch":str(season.get("calendar_epoch","")),"epochs":[],"kind":kind,"size":Bracket.MODES[kind]}
	var current:Dictionary={}
	if season.get("calendar_epoch")=="season30" and int(season.get("days",0))==30:
		var start:int=Scheduler.to_ms(float(season.get("start",0)))
		if Scheduler.to_ms(float(season.get("end",0)))-start==30*Bracket.DAY_MS:
			var current_id:=Bracket.epoch(int(season["index"]),start)
			current=Bracket.find_cycle(game.season_tournaments,current_id)
			if current.is_empty():current=Bracket.cycle(int(season["index"]),start)
	var choices:Array=[]
	if not current.is_empty():choices.append(current)
	var cycles:Array=game.season_tournaments["cycles"]
	for i in range(cycles.size()-1,-1,-1):
		if current.is_empty() or cycles[i]["id"]!=current["id"]:choices.append(cycles[i])
	if choices.is_empty():return base
	var c:Dictionary=choices[0]
	for choice in choices:
		var current_choice:bool=not current.is_empty() and choice["id"]==current["id"]
		base["epochs"].append({"id":choice["id"],"index":choice["index"],"start_ms":choice["start_ms"],"end_ms":choice["end_ms"],"current":current_choice})
		if choice["id"]==epoch_id:c=choice
	var is_current:bool=not current.is_empty() and current["id"]==c["id"]
	var b:Dictionary=c["modes"][kind]
	var own:=Guild.guild_of(game,viewer)
	var own_id:String=str(own.get("id",""))
	var active_allowed:bool=is_current and _human_ready(game,viewer,false)
	var registration_open:bool=is_current and now<Bracket.registration_end(c) and not b["closed"]
	var problem:String=_registration_problem(game,c,viewer,kind) if is_current else "Исторический сезон."
	if not active_allowed and problem.is_empty():problem="Дождитесь окончания текущего действия."
	base.merge({"available":true,"epoch_id":c["id"],"index":c["index"],"start_ms":c["start_ms"],"end_ms":c["end_ms"],"current":is_current,
		"registration_open":registration_open,"registration_end_ms":Bracket.registration_end(c),"registered":b["entries"].size(),"qualified":b["seeded"].size(),"closed":b["closed"],"champion":b["champion"],"champion_name":_name(b,b["champion"]) if not b["champion"].is_empty() else "",
		"own_id":own_id,"own_name":str(own.get("name","")),"own_registered":b["entries"].has(own_id),"can_register":active_allowed and registration_open and problem.is_empty(),"registration_problem":problem,"rounds":[],"standings":[],"next":{}},true)
	var records:Dictionary={}
	for id in b["entries"]:
		var entry:Dictionary=b["entries"][id]
		records[id]={"id":id,"name":entry["name"],"seed_rating":entry["rating"],"seed":b["seeded"].find(id)+1,"wins":0,"losses":0,"played":0}
	var next:Dictionary={}
	for round_rows in b["rounds"]:
		var rows:Array=[]
		for row in round_rows:
			var gids:Array=row["guild_ids"];var e:Dictionary=row["result"]
			var ui_row:Dictionary={"id":row["id"],"guild_ids":gids.duplicate(),"names":[_name(b,gids[0]),_name(b,gids[1])],"status":row["status"],"open_ms":row["open_ms"],"close_ms":row["close_ms"],"winner":row["winner"],"winner_name":_name(b,row["winner"]) if not row["winner"].is_empty() else "","consent":[0,0],"ready":[0,0],"manager_ready":[false,false],"own":not own_id.is_empty() and own_id in gids,"rsvp":"","can_rsvp":false,"receipt":"","started_ms":-1,"ended_ms":-1}
			for side in [0,1]:
				for aid in row["rsvp"].get(gids[side],{}):
					var response:Dictionary=row["rsvp"][gids[side]][aid]
					var still_current:bool=not is_current or row["status"]!="waiting" or (game.get_actor(aid).get("guild_id")==gids[side] and response.get("joined_ms")==_joined_ms(game.get_actor(aid)))
					if bool(response.get("yes",false)) and still_current:ui_row["consent"][side]+=1
				if is_current and row["status"]=="waiting" and now>=int(row["open_ms"]) and now<int(row["close_ms"]):
					var available:=_ready_count(game,row,gids[side],kind)
					ui_row["ready"][side]=available["count"];ui_row["manager_ready"][side]=available["manager"]
			ui_row["can_offer_shared"]=false
			if ui_row["own"]:
				var reply:Dictionary=row["rsvp"].get(own_id,{}).get(str(viewer["id"]),{})
				ui_row["rsvp"]=("yes" if reply.get("yes")==true else ("no" if reply.get("yes")==false else "")) if reply.get("joined_ms")==_joined_ms(viewer) else ""
				ui_row["can_rsvp"]=active_allowed and row["status"]=="waiting" and now<int(row["close_ms"]) and _eligible(viewer,own,kind)
				if active_allowed and row["status"]=="waiting" and now>=int(row["open_ms"]) and now<int(row["close_ms"]):
					ui_row["can_offer_shared"]=shared_fixture(game,viewer,kind,str(c["id"]),str(row["id"])).get("ok",false)
			if row["status"]=="running":
				var job:=Scheduler.job(game,str(row["job_id"]))
				ui_row["started_ms"]=int(job.get("start_ms",-1));ui_row["ended_ms"]=int(job.get("end_ms",-1))
			elif row["status"]=="settled":
				ui_row["receipt"]=str(e["id"]);ui_row["ended_ms"]=int(e["end_ms"]);ui_row["started_ms"]=Scheduler.to_ms(float(row["context"]["started_at"]))
				for id in gids:
					if records.has(id):records[id]["played"]+=1
				if not row["winner"].is_empty():
					for id in gids:
						if records.has(id):
							if id==row["winner"]:records[id]["wins"]+=1
							else:records[id]["losses"]+=1
			if row["status"] in ["waiting","running"] and (next.is_empty() or (ui_row["own"] and not next["own"]) or (ui_row["own"]==next["own"] and int(ui_row["open_ms"])<int(next["open_ms"]))):next=ui_row
			rows.append(ui_row)
		base["rounds"].append(rows)
	base["next"]=next
	var standings:Array=records.values()
	standings.sort_custom(func(a,b):
		if a["wins"]!=b["wins"]:return int(a["wins"])>int(b["wins"])
		if a["losses"]!=b["losses"]:return int(a["losses"])<int(b["losses"])
		if a["seed_rating"]!=b["seed_rating"]:return int(a["seed_rating"])>int(b["seed_rating"])
		return str(a["id"])<str(b["id"]))
	base["standings"]=standings
	return base

static func status(game,kind:String,epoch_id:String="")->Dictionary:
	return status_for_actor(game,game.player,kind,epoch_id)

static func peer_status(game,viewer:Dictionary,kind:String,epoch_id:String="")->Dictionary:
	if not _human(game,viewer) or viewer.get("id")=="player" or not game.coop_controls_actor(str(viewer["id"])):return {"ok":false}
	var result:Dictionary=status_for_actor(game,viewer,kind,epoch_id)
	if result.get("ok",false):
		result["actor_id"]=str(viewer["id"])
		# Actor decisions exist; current StageD explicitly does not book
		# tournament+shared hybrid. Do not promise a guest battle here.
		result["shared_booking_available"]=true
	return result
