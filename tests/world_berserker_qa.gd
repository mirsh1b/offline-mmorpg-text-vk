extends SceneTree

const GameScript=preload("res://scripts/game.gd")
const World=preload("res://scripts/world.gd")
const Combat=preload("res://scripts/combat.gd")
const Economy=preload("res://scripts/economy.gd")
const Party=preload("res://scripts/parties.gd")
const Guild=preload("res://scripts/guilds.gd")
var failures:int=0

func check(ok:bool,label:String)->void:
	if not ok:
		failures+=1
		printerr("FAIL: ",label)

func _new_game(seed_value:int):
	var game=GameScript.new()
	game.save_enabled=false
	game.create_character("World QA",0,"warrior","Рубеж QA","f2p",seed_value)
	return game

func _available_actor(game,cls:String)->Dictionary:
	for a in game.npcs:
		if str(a["class_id"])==cls and Guild.guild_of(game,a).is_empty():return a
	return {}

func _all_owned(a:Dictionary,item_id:String)->int:
	var count:int=0
	for item in a.get("inventory",[])+a.get("equipment",{}).values():
		if str(item.get("id",""))==item_id:count+=1
	return count

func _item(game,a:Dictionary,slot:String,affinity:String,level:int,weights:Array, family:String="")->Dictionary:
	var item:Dictionary=Economy.generate_item(level,weights,game.rng,"QA fixture",slot,affinity,family,1.0 if not family.is_empty() else 0.0)
	var receipt:String="worldqa:%s:%s"%[a["id"],str(item["id"])]
	check(bool(Economy.assign_reward_item(a,item,receipt).get("ok",false)),"fixture assigns one owned item")
	return item

func _check_natural_world()->void:
	var game=_new_game(5193781)
	var counts:Dictionary={}
	var identities:Dictionary={}
	var nicks:Dictionary={}
	for a in game.npcs:
		var id:String=str(a["id"])
		var cls:String=str(a["class_id"])
		check(not identities.has(id) and not nicks.has(str(a["nick"])),"unique roster identity "+id)
		identities[id]=var_to_bytes([a["nick"],a["class_id"],a["identity"],a["profile"]])
		nicks[str(a["nick"])]=true
		counts[cls]=int(counts.get(cls,0))+1
		var weapon:Dictionary=a["equipment"].get("weapon",{})
		check(not weapon.is_empty() and Economy.can_equip_item(a,weapon),"compatible starter weapon "+id)
		if cls=="berserker":check(str(weapon.get("weapon_type",""))=="two_handed_sword","true berserker starter sword "+id)
	check(game.npcs.size()==1000 and counts.size()==World.CLASSES.size() and counts.size()==5,"1000 real NPCs, five seeded classes")
	# Preserve original relative cohort bound (180–320 around 250) for
	# five equal-intent natural classes (144–256 around 200), not forced quotas.
	var expected_size:float=1000.0/float(World.CLASSES.size())
	for cls in World.CLASSES:check(float(counts.get(cls,0))>expected_size*.72 and float(counts.get(cls,0))<expected_size*1.28,"substantial cohort "+str(cls))
	game.offline_catchup_active=true
	game.advance_minutes(360,false)
	var class_pvp:Dictionary={}
	var wins:int=0
	var losses:int=0
	var rating_sum:int=0
	var real_gear:int=0
	for a in game.npcs:
		var id:String=str(a["id"])
		var cls:String=str(a["class_id"])
		check(var_to_bytes([a["nick"],a["class_id"],a["identity"],a["profile"]])==identities[id],"persistent identity during simulation "+id)
		check(Economy.can_equip_item(a,a["equipment"].get("weapon",{})),"autonomous equipment remains eligible "+id)
		var w:int=int(a.get("wins",0))
		var l:int=int(a.get("losses",0))
		wins+=w;losses+=l;rating_sum+=int(a.get("rating",1000))
		class_pvp[cls]=int(class_pvp.get(cls,0))+w+l
		if Economy.gear_visual_tier(a)>0:real_gear+=1
	check(wins>0 and wins==losses,"actual NPC PvP zero-sum match accounting")
	check(rating_sum==1000000,"actual NPC Elo conservation")
	for cls in World.CLASSES:check(int(class_pvp.get(cls,0))>0,"each class entered actual PvP "+str(cls))
	check(real_gear>0,"some residents achieved real gear progression")
	print("WORLD_ROSTER counts=",counts," pvp_participations=",class_pvp," wins=",wins," losses=",losses," rating_sum=",rating_sum," real_gear_tier1plus=",real_gear)
	game.free()

func _member_fixture(game,a:Dictionary,level:int)->void:
	# Explicit QA fixture for checking transaction and compatibility boundaries;
	# this is NOT used in the autonomous progression test below.
	a["level"]=level
	a["online"]=true
	a["energy"]=100.0
	a["energy_time"]=game.time_min
	a["session_end"]=game.time_min+120.0

func _check_members()->void:
	var game=_new_game(735193)
	var warrior:Dictionary=_available_actor(game,"warrior")
	var berserker:Dictionary=_available_actor(game,"berserker")
	var mage:Dictionary=_available_actor(game,"mage")
	var assassin:Dictionary=_available_actor(game,"assassin")
	check(not warrior.is_empty() and not berserker.is_empty() and not mage.is_empty() and not assassin.is_empty(),"real class candidates")
	if warrior.is_empty() or berserker.is_empty() or mage.is_empty() or assassin.is_empty():game.free();return
	check(Party.role(berserker)=="Мощный ближний бой" and Party.role(warrior)!=Party.role(berserker) and Party.role(mage)!=Party.role(berserker),"separate grouping role")
	check(World._class_matchup_cost(berserker,warrior)<World._class_matchup_cost(berserker,mage),"soft armour counter preference")
	for actor in [warrior,berserker,mage,assassin]:_member_fixture(game,actor,40)
	var bad:Dictionary=_item(game,berserker,"weapon","warrior",40,[0,0,0,0,0,100],"berserker")
	var good:Dictionary=_item(game,berserker,"weapon","berserker",40,[0,0,100,0,0,0])
	check(World._build_score(berserker,bad)==0.0 and World._build_score(berserker,good)>0.0,"NPC scorer uses canonical weapon eligibility")
	World._maybe_equip(game,berserker,true)
	check(str(berserker["equipment"]["weapon"]["id"])==str(good["id"]) and _all_owned(berserker,str(bad["id"]))==1,"direct picker skips incompatible but preserves property")
	var armor:Dictionary=_item(game,berserker,"chest","",40,[0,0,0,100,0,0],"berserker")
	World._maybe_equip(game,berserker,true)
	check(Economy.can_equip_item(berserker,berserker["equipment"]["weapon"]) and _all_owned(berserker,str(armor["id"]))==1,"incompatible set weapon does not hide legal upgrades")
	check(World.wanted_set_family(berserker)=="berserker", "class-specific family")
	var stage_cfg:Dictionary=Combat.stage_info(0,3,"elite")
	check(World.stage_targets_set(stage_cfg,"berserker") and World.stage_targets_set(stage_cfg,"arcanum") and not World.stage_targets_set(stage_cfg,"vanguard"),"dual stage target advertised to AI")
	# Guild owns the single bank item until a real compatible contributing
	# member gets the transfer; the strongest, but wrong-class member loses.
	Economy.grant_rewards(warrior,300,0,{},game.rng)
	var created:Dictionary=Guild.create(game,warrior,"QA Four Roles",true)
	check(bool(created.get("ok",false)),"found actual test guild")
	var guild:Dictionary=Guild.guild_of(game,warrior)
	if guild.is_empty():game.free();return
	for actor in [berserker,mage,assassin]:
		check(bool(Guild.invite(game,warrior,str(actor["id"])).get("ok",false)),"invite real member")
		check(bool(Guild.accept_invite(game,actor,str(guild["id"])).get("ok",false)),"accept real membership")
	var owner:Dictionary=Guild._bank_owner(guild)
	var bank_item:Dictionary=Economy.generate_item(40,[0,0,0,0,0,100],game.rng,"QA bank","weapon","berserker")
	bank_item["guild_contributors"]={str(warrior["id"]):{"damage":9000},str(mage["id"]):{"damage":6000}}
	check(bool(Economy.assign_reward_item(owner,bank_item,"qa:raid:1").get("ok",false)),"bank holds actual single receipt")
	guild["item_seq"]=owner["item_seq"]
	guild["reward_receipts"]=owner["reward_receipts"]
	var item_id:String=str(bank_item["id"])
	check(not Guild._auto_allocate(game,guild,warrior) and guild["bank"].size()==1,"no eligible contributor: keep bank ownership")
	bank_item["guild_contributors"][str(berserker["id"])]={"damage":25}
	check(Guild._auto_allocate(game,guild,warrior),"eligible contributor gets real bank allocation")
	check(guild["bank"].is_empty() and _all_owned(berserker,item_id)==1 and _all_owned(warrior,item_id)==0 and _all_owned(mage,item_id)==0 and str(bank_item.get("owner_id",""))==str(berserker["id"]),"single custody and eligible member")
	check(not Guild._auto_allocate(game,guild,warrior),"allocation cannot replay a spent bank item")
	# All four roles are actual guild members; explicit rosters remain exact.
	var team:Array=Guild._team(game,guild,warrior,[],3,4,1,15,false)
	check(team.size()==4 and Guild._role_counts(team).size()==4,"four real guild combat roles")
	# Member-specific stage metadata is independent even inside one party.
	for actor in [berserker,mage]:
		_member_fixture(game,actor,90)
		for d in range(5):
			actor["progress"][str(d)]=4
			actor["progress"][Combat.progress_key("elite",d)]=4
		actor["progress"][Combat.progress_key("heroic",0)]=2
		for slot in Economy.SLOTS:
			_item(game,actor,slot,str(actor["class_id"]),90,[0,0,0,0,100,0])
		World._maybe_equip(game,actor,true)
	check(bool(Party.create(game,berserker,"QA Dual Set",false,2).get("ok",false)),"create actual berserker-led party")
	var p:Dictionary=Party.party_of(game,berserker)
	if not p.is_empty():
		check(bool(Party.invite(game,berserker,str(mage["id"])).get("ok",false)),"invite actual mage")
		check(bool(Party.respond_invite(game,mage,str(p["id"]),true).get("ok",false)),"mage accepts")
		check(bool(Party.set_goal(game,berserker,0,3,"heroic",2,false).get("ok",false)),"real dual-family stage eligible")
		var prep:Dictionary=Party.begin_manual(game,berserker,0,3,"heroic")
		check(bool(prep.get("ok",false)),"actual party battle begins")
		if bool(prep.get("ok",false)):
			var contexts:Dictionary=prep["context"]["member_contexts"]
			check(contexts[berserker["id"]]["loot"]["set_family"]=="berserker" and contexts[mage["id"]]["loot"]["set_family"]=="arcanum","per-member reward family not leader's family")
			var result:Dictionary=Combat.battle_auto(prep["session"])
			var finished:Dictionary=Party.finish_manual(game,prep["context"],result)
			check(bool(finished.get("ok",false)),"party actual result settled once")
	print("WORLD_GUILD_PARTY fixture=explicit custody and family checks")
	game.free()

func _check_progression()->void:
	var game=_new_game(5193781)
	var actor:Dictionary={}
	for a in game.npcs:
		if a["class_id"]=="berserker" and a["mode"]=="f2p" and a["archetype"]=="Оптимизатор":actor=a;break
	check(not actor.is_empty(),"authentic fresh berserker F2P optimizer")
	if actor.is_empty():game.free();return
	var first_tiers:Dictionary={0:0}
	var elite_at:int=-1
	var heroic_at:int=-1
	var heroic_full:int=-1
	for i in range(2500):
		# Same operation and reward paths used by world.tick; compressed idle
		# periods here exercise one persistent NPC without speeding up outcomes.
		game.time_min+=8.0
		if i%7==0:World._try_maintenance(game,actor)
		if i%11==0:World._try_pack(game,actor)
		if i%5==0:World._try_special_pve(game,actor)
		World._farm(game,actor)
		var tier:int=Economy.gear_visual_tier(actor)
		if not first_tiers.has(tier):first_tiers[tier]=i
		if elite_at<0 and int(actor.get("metrics",{}).get("elite_wins",0))>0:elite_at=i
		if heroic_at<0 and int(actor.get("metrics",{}).get("heroic_wins",0))>0:heroic_at=i
		if heroic_full<0 and World._dungeons_complete(actor,"heroic"):heroic_full=i
		if i%500==0:print("WORLD_PROGRESSION STEP ",i," lv=",actor["level"]," gear=",tier," elite_at=",elite_at," heroic_at=",heroic_at," full=",heroic_full)
		if tier>=5 and heroic_full>=0:break
	check(elite_at>=0 and heroic_at>=0,"earned elite and heroic progression")
	check(int(actor["donated"])==0,"ordinary F2P progression, no currency injection")
	check(Economy.gear_visual_tier(actor)>=4 and heroic_full>=0,"earned real relic tier and complete heroic progression")
	check(Economy.can_equip_item(actor,actor["equipment"].get("weapon",{})),"eligible endgame sword")
	print("WORLD_PROGRESSION final_tier=",Economy.gear_visual_tier(actor)," first_tiers=",first_tiers," level=",actor["level"]," elite_at=",elite_at," heroic_at=",heroic_at," heroic_full=",heroic_full," gear=",actor["equipment"].values().map(func(it):return [it.get("slot"),it.get("level"),it.get("rarity"),it.get("upgrade")]))
	game.free()

func _initialize()->void:
	var args:=OS.get_cmdline_user_args()
	if not args.has("progression-only"):
		_check_natural_world()
		_check_members()
	if args.has("progression") or args.has("progression-only"):_check_progression()
	print("WORLD BERSERKER QA ","PASS" if failures==0 else "FAIL"," failures=",failures)
	quit(0 if failures==0 else 1)
