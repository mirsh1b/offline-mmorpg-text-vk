extends RefCounted
## Ephemeral ordinary auto-combat offer. Every required real human explicitly
## accepts the exact prepared digest before the existing domain books once.
const C=preload("res://scripts/coop_battle_contract.gd")
const Manual=preload("res://scripts/coop_manual.gd")
const Party=preload("res://scripts/parties.gd")
const Guild=preload("res://scripts/guilds.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const Combat=preload("res://scripts/combat.gd")
const COMMANDS=["battle_offer","battle_respond","battle_cancel","battle_view","battle_turn"]
const OFFER_MS=300000
var _game:Node
var _session:Node
var _offer:Dictionary={}
var _booked:Dictionary={}
var revision:int=0

func _init(game:Node,session:Node)->void:
	_game=game;_session=session
static func _bad(error:String)->Dictionary:return {"ok":false,"error":error}
static func _keys(a:Dictionary,fields:Array)->bool:
	if a.size()!=fields.size():return false
	for k in fields:
		if not a.has(k):return false
	return true
static func _text(v:Variant)->bool:return v is String and not v.is_empty() and v.length()<=128
static func _roster(v:Variant,allow_empty:bool=false)->bool:
	if not v is Array or v.size()>30 or (v.is_empty() and not allow_empty):return false
	var seen:Array=[]
	for id in v:
		if not _text(id) or id in seen:return false
		seen.append(id)
	return true
static func valid_command(action:String,args:Dictionary)->bool:
	match action:
		"battle_view":return args.is_empty()
		"battle_turn":return Manual.valid_command(args)
		"battle_cancel":return _keys(args,["offer_id","digest"]) and C.hex(args["offer_id"],32) and C.hex(args["digest"],64)
		"battle_respond":return _keys(args,["offer_id","digest","accept"]) and C.hex(args["offer_id"],32) and C.hex(args["digest"],64) and args["accept"] is bool
		"battle_offer":
			if not (_keys(args,["kind","parameters"]) or (_keys(args,["kind","parameters","manual"]) and args["manual"] is bool)) or not args.get("kind") in C.KINDS or not args.get("parameters") is Dictionary:return false
			var p:Dictionary=args["parameters"]
			match str(args["kind"]):
				"party_dungeon":return _keys(p,["dungeon_id","stage","difficulty","member_ids"]) and p.get("dungeon_id") is int and p.get("stage") is int and p.get("difficulty") in ["normal","elite","heroic"] and _roster(p.get("member_ids"))
				"guild_raid":return _keys(p,["raid_id","member_ids"]) and p.get("raid_id") is int and _roster(p.get("member_ids"))
				"guild_war","guild_mass_war":return _keys(p,["target_guild_id","member_ids","enemy_ids"]) and _text(p.get("target_guild_id")) and _roster(p.get("member_ids")) and _roster(p.get("enemy_ids"),true)
				"arena":return _keys(p,["target_id"]) and _text(p.get("target_id"))
	return false
func _human(aid:String)->bool:
	return aid=="player" or (_game.coop_real_human(aid) and aid==_session._guest_actor_id and _game.coop_controls_actor(aid))
func _ready(aid:String)->bool:
	if not _human(aid) or not _game.save_enabled or _game.offline_catchup_active or _session._custody_blocked():return false
	var a:Dictionary=_game.get_actor(aid)
	return not a.is_empty() and (aid=="player" or bool(a.get("online",false))) and not _game.activity_busy(aid)
func _prepare(aid:String,kind:String,p:Dictionary,manual:bool=false)->Dictionary:
	if not _ready(aid):return _bad("Герой недоступен или занят.")
	var a:Dictionary=_game.get_actor(aid)
	var candidates:Array=[aid]+p.get("member_ids",[])+p.get("enemy_ids",[])
	if p.has("target_id"):candidates.append(p["target_id"])
	_game.coop_battle_prepare_scope(kind,aid,candidates)
	var plan:Dictionary={}
	match kind:
		"party_dungeon":plan=Party.prepare_scheduled(_game,a,p["dungeon_id"],p["stage"],p["difficulty"],p["member_ids"],false)
		"guild_raid":plan=Guild.prepare_scheduled(_game,a,kind,{"raid_id":p["raid_id"],"member_ids":p["member_ids"],"attend_human":true},false)
		"guild_war","guild_mass_war":plan=Guild.prepare_scheduled(_game,a,kind,{"target_guild_id":p["target_guild_id"],"member_ids":p["member_ids"],"coop_enemy_ids":p["enemy_ids"],"attend_human":true},false)
		"arena":
			var b:Dictionary=_game.get_actor(p["target_id"])
			# Actual consenting other human. Ordinary NPC opponent arena
			# keeps its existing passive-defense path, not this challenge.
			if not _ready(str(p["target_id"])) or aid==p["target_id"] or b.is_empty():plan=_bad("Нужен другой готовый игрок.")
			elif _game.energy_of(a)-_game.reserved_group_energy(a)<10 or _game.energy_of(b)-_game.reserved_group_energy(b)<10:plan=_bad("Участникам нужно по 10 свободной энергии.")
			else:
				var ctx:Dictionary={"ok":true,"kind":"arena","actor_id":aid,"npc_id":b["id"],"passive_defense":false,"auto_farm":false,"left_ids":[aid],"right_ids":[str(b["id"])],"title":"Арена · "+str(b["nick"]),"a_power_before":Combat.power(a),"b_power_before":Combat.power(b)}
				var costs:Dictionary={};costs[aid]=10;costs[str(b["id"])]=10
				plan={"ok":true,"context":ctx,"left":[Worker.project_actor(a)],"right":[Worker.project_actor(b)],"costs":costs,"options":{"controlled_ids":[],"detailed":true,"rule":"normal","starting_hp":[]}}
	_game.coop_battle_clear_scope()
	if not plan.get("ok",false):return plan
	plan["options"]["detailed"]=true
	var real:Array=[]
	for row in plan["left"]+plan["right"]:
		var id:String=str(row.get("id",""))
		if not _game.get_actor(id).is_empty():real.append(id)
	var humans:Array=C.human_ids(real);var scopes:Dictionary={};var has_peer:bool=false
	for id in humans:
		if not _ready(id):return _bad("Один из реальных игроков недоступен.")
		if _game.coop_real_human(id):has_peer=true
		scopes[id]=C.actor_scope(_game.get_actor(id))
	if not has_peer or not aid in humans:return _bad("Это предложение должно включать настоящего гостя.")
	plan["options"]["controlled_ids"]=humans.duplicate() if manual else []
	plan["real_ids"]=real;plan["humans"]=humans;plan["scopes"]=scopes
	return plan
func _expire()->void:
	if not _offer.is_empty() and Scheduler.now_ms(_game)>int(_offer["core"]["expires_ms"]):
		_offer.clear();revision+=1
func _public_rows(rows:Array,side:int,offset:int)->Array:
	var out:Array=[]
	for i in rows.size():
		var a:Dictionary=rows[i]
		out.append({"index":offset+i,"side":side,"nick":str(a.get("nick",a.get("name",""))),"class_id":str(a.get("class_id","")),"level":int(a.get("level",1))})
	return out
func view(aid:String)->Dictionary:
	_expire()
	if not _offer.is_empty() and aid in _offer["core"]["humans"]:
		var core:Dictionary=_offer["core"];var plan:Dictionary=_offer["plan"];var answers:Array=[]
		for id in core["humans"]:
			answers.append({"own":id==aid,"nick":str(_game.get_actor(id).get("nick","")),"accepted":_offer["decisions"].has(id)})
		return {"state":"waiting","offer_id":core["offer_id"],"digest":core["offer_digest"],"kind":core["kind"],"title":str(plan["context"].get("title","")),"initiator":str(_game.get_actor(core["actor"]).get("nick","")),"expires_ms":core["expires_ms"],"left":_public_rows(plan["left"],0,0),"right":_public_rows(plan["right"],1,plan["left"].size()),"own_energy_cost":int(plan["costs"].get(aid,0)),"answers":answers,"own_accepted":_offer["decisions"].has(aid),"manual":not plan["options"]["controlled_ids"].is_empty()}
	if not _booked.is_empty() and aid in _booked.get("humans",[]):
		var id:String=_booked["job_id"];var j:Dictionary=Scheduler.job(_game,id)
		if not j.is_empty() and aid in j.get("real_ids",[]):return {"state":"booked","job_id":id,"kind":_booked["kind"],"durable":true}
		for row in _game.activity_data.get("receipts",[]):
			if row.get("id")==id and row.get("kind")==_booked["kind"] and row.get(C.KEY)==_booked["link"]:return {"state":"completed","job_id":id,"kind":_booked["kind"],"durable":true}
	return {}
func _offer_new(aid:String,kind:String,p:Dictionary,manual:bool=false)->Dictionary:
	_expire()
	if not _offer.is_empty():return _bad("Уже есть предложение боя.")
	var plan:Dictionary=_prepare(aid,kind,p,manual)
	if not plan.get("ok",false):return plan
	var id:String=Crypto.new().generate_random_bytes(16).hex_encode();var at:int=Scheduler.now_ms(_game)
	var digest:String=C.plan_digest(plan["context"],plan["left"],plan["right"],plan["costs"],plan["options"])
	if not C.hex(id,32) or not C.hex(digest,64):return _bad("Не удалось подтвердить точную подготовку.")
	var core:Dictionary={"offer_id":id,"world":str(_game.world_nonce),"kind":kind,"actor":aid,"plan_digest":digest,"expires_ms":at+OFFER_MS,"humans":plan["humans"],"scopes":plan["scopes"]}
	core["offer_digest"]=C.offer_digest(id,core["world"],kind,aid,digest,core["expires_ms"],core["humans"],core["scopes"])
	_offer={"core":core,"plan":plan,"parameters":p.duplicate(true),"decisions":{},"manual":manual}
	_booked.clear();revision+=1
	return {"ok":true,"offer":view(aid)}
func _rollback(id:String,kind:String)->bool:
	if kind=="party_dungeon":return Party.rollback_scheduled_start(_game,id)
	if kind.begins_with("guild_"):return Guild.rollback_scheduled_start(_game,id)
	return Scheduler.rollback_start(_game,id)
func _book()->Dictionary:
	var core:Dictionary=_offer["core"];var kind:String=core["kind"]
	var plan:Dictionary=_prepare(core["actor"],kind,_offer["parameters"],bool(_offer.get("manual",false)))
	if not plan.get("ok",false) or plan.get("humans")!=core["humans"] or plan.get("scopes")!=core["scopes"] or C.plan_digest(plan["context"],plan["left"],plan["right"],plan["costs"],plan["options"])!=core["plan_digest"]:
		_offer.clear();revision+=1;return _bad("Состав, экипировка или условия изменились. Нужно новое подтверждение.")
	var seal:Dictionary=C.seal(core,_offer["decisions"],Scheduler.now_ms(_game));var ctx:Dictionary=plan["context"];ctx[C.KEY]=seal
	if not C.valid_bound(kind,ctx,plan["left"],plan["right"],plan["real_ids"],[],plan["costs"],plan["options"],Scheduler.now_ms(_game)):
		_offer.clear();revision+=1;return _bad("Не подтверждён точный согласованный бой.")
	_game.coop_battle_reserve_scope(seal)
	var started:Dictionary={}
	if kind=="party_dungeon":started=Party.commit_prepared(_game,plan)
	elif kind.begins_with("guild_"):started=Guild.commit_prepared(_game,kind,plan)
	else:started=Scheduler.reserve_combat(_game,kind,ctx,plan["left"],plan["right"],plan["costs"],plan["options"])
	_game.coop_battle_clear_scope()
	_offer.clear();revision+=1
	if not started.get("ok",false):return started
	var id:String=str(started["job_id"]);var job:Dictionary=Scheduler.job(_game,id);var account:Dictionary={};var peer_id:String=""
	for h in core["humans"]:
		if _game.coop_real_human(h):peer_id=h;account=_game.coop_account(h)
	var binding:Dictionary=C.binding(job,peer_id)
	if account.is_empty() or binding.is_empty() or not account.get("jobs",{}).is_empty():
		if not _rollback(id,kind):_game._activity_clock_error="Не удалось вернуть совместный резерв."
		return _bad("Нет точной связи с реальным участником.")
	account["jobs"][id]=binding
	var old_farm:bool=_game.farm_enabled
	if "player" in core["humans"]:_game.farm_enabled=false
	var prior:int=int(_game._save_committed_generation);var prior_hash:String=str(_game._save_expected_hash);var expected:int=int(_game._save_generation)+1
	if not _game.save_game():
		if int(_game._save_committed_generation)!=prior or str(_game._save_expected_hash)!=prior_hash or _game._file_identity(_game._save_absolute())!=prior_hash:
			_game._activity_clock_error="Не подтверждено атомарное сохранение совместного боя.";return _bad(_game._activity_clock_error)
		account["jobs"].erase(id);_game.farm_enabled=old_farm
		if not _rollback(id,kind):_game._activity_clock_error="Не удалось вернуть совместный резерв."
		return _bad("Не удалось записать резерв совместного боя.")
	var proof:Dictionary=_session._committed_proof
	if _session._committed_generation!=expected or int(_game._save_committed_generation)!=expected or proof.get("world_nonce")!=str(_game.world_nonce) or proof.get("accounts",{}).get(peer_id,{}).get("jobs",{}).get(id)!=binding or proof.get("jobs",{}).get(id)!=job:
		_game._activity_clock_error="Не подтверждён сохранённый совместный резерв.";return _bad(_game._activity_clock_error)
	_booked={"job_id":id,"kind":kind,"humans":core["humans"].duplicate(),"link":C.completed_link(seal,kind)}
	_game.changed.emit()
	return {"ok":true,"booked":true,"job_id":id,"kind":kind,"durable":true}
func execute(aid:String,seq:int,action:String,args:Dictionary)->Dictionary:
	if not _human(aid) or not valid_command(action,args) or _session._custody_blocked():return _bad("Совместный бой сейчас недоступен.")
	_expire()
	if action=="battle_view":return {"ok":true,"offer":view(aid)}
	if action=="battle_turn":return Manual.execute(_game,aid,args)
	if action=="battle_offer":return _offer_new(aid,args["kind"],args["parameters"],bool(args.get("manual",false)))
	if _offer.is_empty() or not aid in _offer["core"]["humans"] or args["offer_id"]!=_offer["core"]["offer_id"] or args["digest"]!=_offer["core"]["offer_digest"]:return _bad("Предложение изменилось или недоступно.")
	if action=="battle_cancel" or not args.get("accept",false):
		_offer.clear();revision+=1;return {"ok":true,"cancelled":true}
	if not _ready(aid):return _bad("Герой недоступен или занят.")
	if not _offer["decisions"].has(aid):
		_offer["decisions"][aid]={"accept":true,"request_seq":seq if aid!="player" else 0}
		revision+=1
	if _offer["decisions"].size()!=_offer["core"]["humans"].size():return {"ok":true,"offer":view(aid)}
	return _book()
