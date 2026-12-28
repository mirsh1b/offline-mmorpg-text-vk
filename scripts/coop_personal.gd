extends RefCounted
## Guest individual activity facade and authorized real choice projection.
## Existing Game/Combat/Guild/Party rules own all eligibility/energy/rewards.
## No local quote, special peer buff, alternate RNG, or world time.
const Combat=preload("res://scripts/combat.gd")
const World=preload("res://scripts/world.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Guild=preload("res://scripts/guilds.gd")
const Party=preload("res://scripts/parties.gd")
const Social=preload("res://scripts/coop_social.gd")
const Contract=preload("res://scripts/coop_battle_contract.gd")
const COMMANDS=["dungeon","tower","boss","arena","formation"]
static func _bad(error:String)->Dictionary:return {"ok":false,"error":error}
static func _keys(a:Dictionary,k:Array)->bool:
	if a.size()!=k.size():return false
	for x in k:
		if not a.has(x):return false
	return true
static func valid_command(kind:String,args:Dictionary)->bool:
	var clean:Dictionary=args.duplicate()
	if clean.has("manual"):
		if kind=="formation" or not clean["manual"] is bool:return false
		clean.erase("manual")
	args=clean
	match kind:
		"dungeon":return args.is_empty() or (_keys(args,["dungeon_id","stage","difficulty"]) and args.get("dungeon_id") is int and args.get("stage") is int and args.get("difficulty") in ["normal","elite","heroic"])
		"tower":return args.is_empty() or (_keys(args,["floor"]) and args.get("floor") is int)
		"boss":return args.is_empty()
		"arena":return _keys(args,["target_id"]) and args.get("target_id") is String and not str(args["target_id"]).is_empty() and str(args["target_id"]).length()<=128
		"formation":return _keys(args,["value"]) and args.get("value") in ["auto","front","back"]
	return false
static func start(game,aid:String,kind:String,args:Dictionary)->Dictionary:
	var a:Dictionary=game.get_actor(aid)
	if a.is_empty() or not game.coop_controls_actor(aid) or not valid_command(kind,args):return _bad("Нет разрешённого героя или действия.")
	match kind:
		"dungeon":return game.activity_start_solo(a,kind,{"dungeon_id":int(args.get("dungeon_id",0)),"stage":int(args.get("stage",1)),"difficulty":str(args.get("difficulty","normal"))},true,bool(args.get("manual",false)))
		"tower":return game.activity_start_solo(a,kind,{"floor":int(args.get("floor",int(a.get("tower",0))+1))},true,bool(args.get("manual",false)))
		"boss":return game.activity_start_solo(a,kind,{},true,bool(args.get("manual",false)))
		"arena":
			var target:Dictionary=game.get_actor(str(args["target_id"]))
			if target.is_empty() or not game.npcs.has(target):return _bad("Для боя с настоящим игроком нужно совместное согласие.")
			return game.activity_start_solo(a,kind,{"npc_id":str(target["id"])},true,bool(args.get("manual",false)))
		"formation":return game.activity_start_simple(a,kind,{"value":args["value"]})
	return _bad("Неизвестное действие.")
static func passive_arena_scope(game,kind:String,ctx:Dictionary,ids:Array,passive:Array,aid:String)->bool:
	if kind!="arena" or ctx.get("actor_id")!=aid or ctx.get("passive_defense")!=true or not ctx.get("npc_id") is String:return false
	var target:String=ctx["npc_id"]
	if target==aid or target=="player" or game.coop_real_human(target) or ids!=[aid,target] or passive!=[target]:return false
	var b:Dictionary=game.get_actor(target)
	return not b.is_empty() and game.npcs.has(b)
static func owned_job(j:Dictionary,aid:String)->bool:
	var kind:String=str(j.get("kind",""))
	if not kind in ["dungeon","tower","boss","arena"] or not j.get("context") is Dictionary or not j.get("real_ids") is Array or not j.get("passive_ids",[]) is Array or not j.get("costs") is Dictionary or not j.get("options") is Dictionary or j.get("category")!="combat" or j.get("legacy",true):return false
	var ctx:Dictionary=j["context"];var target:String=str(ctx.get("npc_id",""))
	if ctx.get("actor_id")!=aid or ctx.has(Contract.KEY) or j["options"].get("controlled_ids")!=([aid] if j.get("manual",false) else []):return false
	if kind!="arena":return j["real_ids"]==[aid] and j.get("passive_ids",[]).is_empty() and j["costs"].size()==1 and j["costs"].get(aid)=={"dungeon":12,"tower":15,"boss":20}[kind]
	return ctx.get("passive_defense")==true and not target.is_empty() and target!=aid and target!="player" and not Contract.peer(target) and j["real_ids"]==[aid,target] and j.get("passive_ids")==[target] and j["costs"].get(aid)==10 and j["costs"].get(target)==0
static func rollback(game,id:String)->bool:
	var job:Dictionary=Scheduler.job(game,id)
	var a:Dictionary=game.get_actor(str(job.get("context",{}).get("actor_id","")))
	if job.get("kind")=="boss" and (a.is_empty() or not boss_bound(job,a)):return false
	if not Scheduler.rollback_start(game,id):return false
	if job.get("kind")=="boss":
		var ctx:Dictionary=job["context"]
		if ctx["coop_boss_had_cycle"]:a["boss_cycle_attempted"]=ctx["coop_boss_previous_cycle"]
		else:a.erase("boss_cycle_attempted")
	return true
static func boss_bound(j:Dictionary,a:Dictionary)->bool:
	if j.get("kind")!="boss":return true
	var ctx:Dictionary=j.get("context",{})
	return ctx.get("coop_boss_previous_cycle") is int and ctx.get("coop_boss_had_cycle") is bool and ctx.get("cycle") is int and a.get("boss_cycle_attempted")==ctx["cycle"] and ctx["coop_boss_previous_cycle"]!=ctx["cycle"]
static func _public(a:Dictionary)->Dictionary:
	return {"id":str(a.get("id","")),"nick":str(a.get("nick","")),"class_id":str(a.get("class_id","")),"level":int(a.get("level",1))}
static func _reason(game,a:Dictionary,kind:String,domain:Dictionary)->String:
	if not domain.get("ok",false):return str(domain.get("error","Действие недоступно."))
	if game.activity_busy(str(a["id"])):return "Герой уже занят."
	if not Scheduler.physiology_view(game,str(a["id"])).get("can_active",true):return "Герою нужен отдых."
	if game.energy_of(a)-game.reserved_group_energy(a)<int(game.ENERGY_COST.get(kind,0)):return "Не хватает свободной энергии."
	return ""
static func _row(game,a:Dictionary,kind:String,domain:Dictionary)->Dictionary:
	var reason:String=_reason(game,a,kind,domain)
	return {"title":str(domain.get("title","")),"cost":int(game.ENERGY_COST.get(kind,0)),"can_start":reason.is_empty(),"reason":reason}
static func _party_choices(game,a:Dictionary)->Dictionary:
	var p:Dictionary=Party.party_of(game,a)
	if p.is_empty():return {}
	var rows:Array=[];var ready:int=0
	game.coop_battle_prepare_scope("party_dungeon",str(a["id"]),p.get("members",[]))
	for x in Party.members(game,str(p["id"])):
		var row:Dictionary=_public(x);var why:String=Party._available(game,x,str(p["difficulty"]),int(p["dungeon_id"]),int(p["stage"]))
		row["ready"]=why.is_empty();row["reason"]=why;row["human"]=x["id"]=="player" or game.coop_real_human(str(x["id"]))
		if row["ready"]:ready+=1
		rows.append(row)
	game.coop_battle_clear_scope()
	var busy:bool=not str(p.get("pending_battle","")).is_empty() or not str(p.get("pending_activity","")).is_empty()
	return {"id":p["id"],"name":p["name"],"leader_id":p["leader_id"],"dungeon_id":p["dungeon_id"],"stage":p["stage"],"difficulty":p["difficulty"],"member_ids":p["members"].duplicate(),"members":rows,"min_members":2,"max_members":mini(5,int(p["target_size"])),"can_offer":not busy and ready>=2 and float(game.time_min)>=float(p.get("next_dungeon_at",0.0)),"cost":Party.ENERGY}
static func _guild_ready(game,g:Dictionary,min_level:int,cost:int)->Array:
	var rows:Array=[]
	for x in Guild.members(game,str(g["id"])):
		var row:Dictionary=_public(x);row["human"]=x["id"]=="player" or game.coop_real_human(str(x["id"]))
		row["ready"]=Guild._available(game,x,min_level,cost,true);rows.append(row)
	return rows
static func _ready_count(rows:Array)->int:
	var count:int=0
	for row in rows:
		if row.get("ready",false):count+=1
	return count
static func _guild_choices(game,a:Dictionary)->Dictionary:
	var g:Dictionary=Guild.guild_of(game,a)
	if g.is_empty() or not Guild._can_manage(g,a):return {}
	var ids:Array=[]
	for x in game.guilds:ids.append_array(x.get("members",[]))
	# Read-only actual availability of public member rows. This ephemeral
	# quote scope cannot reserve or consent. A fresh exact offer is required.
	game.coop_battle_prepare_scope("guild_raid",str(a["id"]),ids)
	var raids:Array=[];var wars:Array=[]
	var blocked:bool=not str(g.get("pending_raid","")).is_empty() or not str(g.get("pending_war","")).is_empty() or not str(g.get("pending_action","")).is_empty()
	for cfg in Guild.RAIDS:
		var rows:Array=_guild_ready(game,g,int(cfg["min_level"]),int(cfg["energy"]))
		raids.append({"raid_id":int(cfg["id"]),"name":str(cfg["name"]),"min_guild_level":int(cfg["min_guild_level"]),"min_level":int(cfg["min_level"]),"min_members":int(cfg["min_members"]),"max_members":int(cfg["max_members"]),"cost":int(cfg["energy"]),"members":rows,"can_offer":not blocked and int(g["level"])>=int(cfg["min_guild_level"]) and float(game.time_min)>=float(g["next_raid_at"]) and _ready_count(rows)>=int(cfg["min_members"])})
	for spec in [["guild_war",1,15,3,5,"next_war_at"],["guild_mass_war",20,25,30,30,"next_mass_war_at"]]:
		var own:Array=_guild_ready(game,g,int(spec[1]),int(spec[2]));var targets:Array=[]
		for target in game.guilds:
			if target["id"]==g["id"]:continue
			var enemy:Array=_guild_ready(game,target,int(spec[1]),int(spec[2]))
			var enemy_busy:bool=not str(target.get("pending_war","")).is_empty() or not str(target.get("pending_raid","")).is_empty() or not str(target.get("pending_action","")).is_empty()
			var levels_ok:bool=spec[0]!="guild_mass_war" or (int(g["level"])>=9 and int(target["level"])>=9)
			targets.append({"id":target["id"],"name":target["name"],"level":int(target["level"]),"members":enemy,"can_offer":not blocked and not enemy_busy and levels_ok and float(game.time_min)>=float(g.get(spec[5],0.0)) and float(game.time_min)>=float(target.get(spec[5],0.0)) and _ready_count(own)>=int(spec[3]) and _ready_count(enemy)>=int(spec[3])})
		wars.append({"kind":spec[0],"min_members":spec[3],"max_members":spec[4],"cost":spec[2],"members":own,"targets":targets})
	game.coop_battle_clear_scope()
	return {"id":g["id"],"name":g["name"],"raids":raids,"wars":wars}
static func shared_choices(game,aid:String)->Dictionary:
	var a:Dictionary=game.get_actor(aid)
	if a.is_empty() or (aid!="player" and not game.coop_controls_actor(aid)):return {}
	var other:Array=[]
	for x in [game.player]+game.peer_actors:
		if x.is_empty() or x["id"]==aid:continue
		if x["id"]!="player" and not game.coop_controls_actor(str(x["id"])):continue
		var row:Dictionary=_public(x);row["ready"]=(x["id"]=="player" or bool(x.get("online",false))) and not game.activity_busy(str(x["id"])) and game.energy_of(x)-game.reserved_group_energy(x)>=10
		other.append(row)
	return {"actor_id":aid,"party":_party_choices(game,a),"guild":_guild_choices(game,a),"human_arena":other}
static func view(game,aid:String,confirmed:Dictionary)->Dictionary:
	var a:Dictionary=game.get_actor(aid)
	if a.is_empty() or not game.coop_controls_actor(aid) or confirmed.get("economy",{}).get("actor_id")!=aid:return {}
	var dungeons:Array=[];var tower:Array=[];var opponents:Array=[]
	for difficulty in Combat.available_difficulties(a):
		for d in Combat.dungeons(difficulty):
			for stage in range(1,int(d.get("stages",[]).size())+1):
				var ctx:Dictionary=game._dungeon_context(a,int(d["id"]),stage,difficulty)
				var row:Dictionary=_row(game,a,"dungeon",ctx)
				row["dungeon_id"]=int(d["id"]);row["name"]=str(d["name"]);row["stage"]=stage;row["difficulty"]=difficulty;dungeons.append(row)
	for floor in range(1,mini(100,int(a.get("tower",0))+1)+1):
		var row:Dictionary=_row(game,a,"tower",game._tower_context(a,floor));row["floor"]=floor;tower.append(row)
	for b in World.arena_opponents(game,a,6):
		if b["id"]=="player" or game.coop_real_human(str(b["id"])):continue
		var allowed:bool=Scheduler.can_passive_defend(game,str(b["id"])) and not game.actor_in_manual_battle(str(b["id"]))
		var row:Dictionary=_row(game,a,"arena",{"ok":allowed,"title":"Арена · "+str(b["nick"]),"error":"Соперник недоступен."})
		row.merge(_public(b),true);row["rating"]=int(b.get("rating",1000));opponents.append(row)
		if opponents.size()>=5:break
	var shared:Dictionary={}
	if Social.live_access(game,aid,"guild",confirmed.get("guild",{})) and Social.live_access(game,aid,"party",confirmed.get("party",{})):shared=shared_choices(game,aid)
	return {"actor_id":aid,"dungeons":dungeons,"tower":tower,"next_tower":mini(100,int(a.get("tower",0))+1),"boss":_row(game,a,"boss",game._boss_context(a)),"arena":opponents,"formation":str(a.get("combat_formation","auto")),"formation_options":["auto","front","back"],"shared":shared}
