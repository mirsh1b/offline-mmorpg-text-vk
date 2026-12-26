extends SceneTree
const GameScript=preload("res://scripts/game.gd")
const World=preload("res://scripts/world.gd")
const Combat=preload("res://scripts/combat.gd")
const Economy=preload("res://scripts/economy.gd")
const Guild=preload("res://scripts/guilds.gd")
const Career=preload("res://scripts/guild_career.gd")
const Party=preload("res://scripts/parties.gd")
const Relations=preload("res://scripts/world_relations.gd")
var failures:int=0
var checks:int=0

func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("FAIL: ",label)

func _new_game(seed_value:int):
	var game=GameScript.new();game.save_enabled=false
	game.create_character("Guild career QA",0,"warrior","Рубеж QA","f2p",seed_value)
	return game

func _free(game,excluded:Array=[],cls:String="",mode:String="")->Dictionary:
	for a in game.npcs:
		if str(a["id"]) in excluded or not Guild.guild_of(game,a).is_empty():continue
		if not cls.is_empty() and str(a["class_id"])!=cls:continue
		if not mode.is_empty() and str(a["mode"])!=mode:continue
		return a
	return {}

func _ready(game,a:Dictionary)->void:
	a["online"]=true;a["energy"]=100.0;a["energy_time"]=float(game.time_min);a["session_end"]=float(game.time_min)+180.0

func _gear_fixture(game,a:Dictionary,lv:int,item_lv:int,rarity:int)->void:
	# Explicit controlled QA setup; no production action creates these levels
	# or items. Later combat, rewards, transfers and invitations are real APIs.
	a["level"]=lv;_ready(game,a)
	var weights:Array=[0,0,0,0,0,0];weights[rarity]=100
	for slot in Economy.SLOTS:
		var item:Dictionary=Economy.generate_item(item_lv,weights,game.rng,"QA controlled gear",slot,str(a["class_id"]))
		check(bool(Economy.assign_reward_item(a,item).get("ok",false)),"fixture owns item")
		check(bool(Economy.equip(a,str(item["id"])).get("ok",false)),"fixture equips legal item")

func _guild(game,leader:Dictionary,roster:Array,name:String,level:int)->Dictionary:
	Economy.grant_rewards(leader,300,0,{},game.rng)
	check(bool(Guild.create(game,leader,name,false).get("ok",false)),"create actual guild")
	var g:Dictionary=Guild.guild_of(game,leader)
	if g.is_empty():return g
	g["level"]=level # explicit progression fixture to exercise late raid gates
	g["recruit_target"]=Guild.capacity(g);g["strategy"]="elite"
	for member in roster:
		check(bool(Guild.invite(game,leader,str(member["id"])).get("ok",false)),"real guild invite")
		check(bool(Guild.accept_invite(game,member,str(g["id"])).get("ok",false)),"real guild acceptance")
	return g

func _advance(game,actors:Array,minutes:float)->void:
	game.time_min+=minutes
	for a in actors:_ready(game,a)

func _check_merit()->void:
	var game=_new_game(731849)
	game.offline_catchup_active=true
	var low:Dictionary=_free(game,[],"berserker","f2p")
	var whale:Dictionary=_free(game,[low["id"]],"warrior","whale")
	var manager:Dictionary=_free(game,[low["id"],whale["id"]],"warrior","f2p")
	if low.is_empty() or whale.is_empty() or manager.is_empty():check(false,"real controlled candidates");game.free();return
	_gear_fixture(game,low,40,35,2);_gear_fixture(game,whale,75,75,5);_gear_fixture(game,manager,75,75,4)
	var ids:Array=[low["id"],whale["id"],manager["id"]]
	var allies:Array=[]
	for cls in ["mage","assassin","berserker","warrior"]:
		var a:Dictionary=_free(game,ids,cls,"f2p");ids.append(a["id"]);allies.append(a);_gear_fixture(game,a,75,75,4)
	# Low-GS candidate actually fights varied opponents, then co-plays with
	# actual teammates. Whale does not receive fake history or hidden skill.
	var duel_wins:int=0
	for i in 8:
		var enemy:Dictionary=_free(game,ids,["warrior","mage","assassin"][i%3]);ids.append(enemy["id"])
		_gear_fixture(game,enemy,40,35,2);_advance(game,[low,enemy],65)
		var battle:Dictionary=game.do_arena(low,enemy,false)
		check(bool(battle.get("ok",false)),"actual F2P arena evidence")
		if battle.get("won",false):duel_wins+=1
		var winner_reward:Dictionary=battle.get("reward",{})
		check(int(winner_reward.get("activity_crystals",0))<=20,"daily capped arena crystals")
	var helpers:Array=[]
	for cls in ["mage","warrior"]:
		var helper:Dictionary=_free(game,ids,cls,"f2p");ids.append(helper["id"]);helpers.append(helper);_gear_fixture(game,helper,40,35,2)
	for a in [low]+helpers:a["progress"]["4"]=3
	_advance(game,[low]+helpers,20)
	check(bool(Party.create(game,low,"Career earned group",true,3).get("ok",false)),"actual F2P party formed")
	var party:Dictionary=Party.party_of(game,low)
	if not party.is_empty():
		for helper in helpers:
			check(bool(Party.join(game,helper,str(party["id"])).get("ok",false)),"actual party member joins")
		check(bool(Party.set_goal(game,low,4,4,"normal",3,true).get("ok",false)),"actual party stage eligible")
		for i in 6:
			_advance(game,[low]+helpers,65)
			var battle:Dictionary=Party.run_dungeon(game,low,4,4,"normal")
			check(bool(battle.get("ok",false)),"actual party evidence")
		check(bool(Party.disband(game,low).get("ok",false)),"close actual party")
	var strong:Dictionary=_guild(game,manager,allies,"Career elite strong",14)
	if strong.is_empty():game.free();return
	for i in 3:
		_advance(game,[manager]+allies,210)
		var battle:Dictionary=Guild.raid(game,manager,4,Guild._ids([manager]+allies))
		check(bool(battle.get("ok",false)) and bool(battle.get("won",false)),"actual strong guild late raid victory")
	check(int(strong["raid_wins"])>=3,"strong guild has real raid proofs")
	check(int(manager.get("cosmetic_achievements",{}).get("raid_receipts",{}).values().count(4))>=3,"exact earned new raid receipt ID")
	# Only the two candidates and existing guild members are online in this
	# controlled comparison. No result or score is inserted by the fixture.
	for a in game.npcs:a["online"]=false
	for a in [low,whale,manager]+allies:_ready(game,a)
	var ls:Dictionary=Guild.career_snapshot(game,low,str(strong["id"]))
	var hs:Dictionary=Guild.career_snapshot(game,whale,str(strong["id"]))
	check(Economy.gear_score(low)<Economy.gear_score(whale) and int(low["donated"])==0,"F2P lower real equipment score")
	check(int(ls["score"])>int(hs["score"])+10 and bool(ls["eligible"]) and not bool(hs["score_passes"]),"actual active F2P beats inactive higher-GS whale in selective admission")
	var best:Dictionary=Guild._best_recruit(game,strong,manager)
	check(not best.is_empty() and str(best["id"])==str(low["id"]),"real elite recruiter chooses stronger career evidence")
	strong["next_recruit_at"]=0.0
	check(Guild._recruit(game,strong,manager) and Guild._find_request(strong["invitations"],str(low["id"]))>=0,"real invitation issued to F2P by AI")
	check(bool(Guild.accept_invite(game,low,str(strong["id"])).get("ok",false)),"F2P actually accepted elite guild")
	# Same evidence and equipment cannot score differently merely because the
	# actor id represents a human. Isolated copies have identical links.
	var clone_a:Dictionary=low.duplicate(true);var clone_b:Dictionary=low.duplicate(true);clone_b["id"]="player";clone_a["relations"]={};clone_b["relations"]={}
	var roster:Array=Guild.members(game,str(strong["id"]));var ctx:Dictionary=Career.context(game,strong,roster)
	var equal_a:Dictionary=Career.profile(game,clone_a,strong,roster,ctx);var equal_b:Dictionary=Career.profile(game,clone_b,strong,roster,ctx)
	check(equal_a["score"]==equal_b["score"] and equal_a["components"]==equal_b["components"],"same evidence/gear yields same human/NPC admission score")
	for i in 2:
		_advance(game,[manager,low]+allies,210)
		var battle:Dictionary=Guild.raid(game,manager,4,Guild._ids([manager,low]+allies.slice(0,3)))
		check(bool(battle.get("ok",false)) and bool(battle.get("won",false)),"F2P participates in real stronger guild raid")
	var service:int=int(low["guild_contrib"])-int(low.get("guild_gold_contrib",0))
	check(service>0,"earned non-gold guild service")
	for i in 10:Guild._auto_promote(game,strong,manager)
	check(str(low["guild_rank"])!="recruit","F2P promoted by actual guild service")
	# The strongest whale does not become an officer just by depositing gold.
	print("CAREER_CAUSAL low_gs=",Economy.gear_score(low)," high_gs=",Economy.gear_score(whale)," low_score=",ls["score"]," whale_score=",hs["score"]," threshold=",ls["threshold"]," arena_wins=",duel_wins," guild_strength=",ls["guild_strength"]," service=",service," rank=",low["guild_rank"])
	# Bind a genuine player into the guild and schedule actual optional combat.
	game.offline_catchup_active=false
	var player:Dictionary=game.player;_gear_fixture(game,player,75,75,4)
	check(bool(Guild.invite(game,manager,"player").get("ok",false)) and bool(Guild.accept_invite(game,player,str(strong["id"])).get("ok",false)),"player uses same actual invitation acceptance")
	_advance(game,[manager,low,player]+allies,230)
	strong["next_plan_at"]=0.0;strong["next_war_at"]=float(game.time_min)+500;strong["next_mass_war_at"]=float(game.time_min)+500
	check(Guild._schedule_plan(game,strong,manager),"real guild window planned")
	var plan:Dictionary=strong.get("activity_plan",{})
	if not plan.is_empty():
		var agenda:Array=Guild.upcoming_activities(game,player)
		check(not agenda.is_empty() and agenda[0]["state"]=="planned" and agenda[0]["optional"],"calendar shows actual optional scheduled event")
		check(bool(Guild.set_attendance(game,player,str(plan["id"]),true).get("ok",false)),"explicit attendance only")
		game.time_min=float(plan["at"])
		for a in [manager,low,player]+allies:_ready(game,a)
		var before: int=game.energy_of(player);var history_before:int=player.get("combat_stats_history",[]).size()
		check(Guild._execute_plan(game,strong,manager),"actual scheduled attempt")
		check(game.energy_of(player)==before-20 and int(player.get("combat_stats_history",[]).size())==history_before+1,"reserved participant actual energy and receipt settled once")
		check(strong.get("activity_plan",{}).is_empty(),"completed plan cleared")
		_advance(game,[manager,low,player]+allies,250)
		strong["next_plan_at"]=0.0;strong["next_war_at"]=float(game.time_min)+500
		check(Guild._schedule_plan(game,strong,manager),"other real optional window")
		plan=strong.get("activity_plan",{})
		if not plan.is_empty():
			check(bool(Guild.set_attendance(game,player,str(plan["id"]),true).get("ok",false)),"reserve second window")
			game.time_min=float(plan["at"]);game.offline_catchup_active=true
			for a in [manager,low,player]+allies:_ready(game,a)
			var old_player:PackedByteArray=var_to_bytes(player)
			Guild._execute_plan(game,strong,manager)
			check(var_to_bytes(player)==old_player,"missed/offline attendance never auto plays, rewards or penalizes")
	game.free()

func _check_repeat_farm()->void:
	var game=_new_game(832019);game.offline_catchup_active=true
	var a:Dictionary=_free(game,[],"berserker","f2p");var b:Dictionary=_free(game,[a["id"]],"mage")
	_gear_fixture(game,a,40,40,4);_gear_fixture(game,b,1,1,0)
	var before_items:int=a["inventory"].size()
	for i in 8:
		_advance(game,[a,b],65)
		var r:Dictionary=game.do_arena(a,b,false)
		check(bool(r.get("ok",false)) and bool(r.get("won",false)),"actual repeated weak duel")
		check(r.get("reward",{}).get("items",[]).is_empty(),"weak repeatedly farmed opponent never grants competitive trophy")
	var evidence_data:Dictionary=Career.evidence(a,float(game.time_min))
	check(float(evidence_data["effective_battles"])<0.6 and float(evidence_data["activity"])<0.10,"weak repeated opponent cannot build strong career evidence")
	check(a["inventory"].size()==before_items,"no fabricated arena equipment")
	print("ARENA_ANTI_FARM effective_battles=",evidence_data["effective_battles"]," activity=",evidence_data["activity"])
	game.free()

func _check_loot_treasury()->void:
	var game=_new_game(88291)
	var leader:Dictionary=game.player;_gear_fixture(game,leader,75,75,4)
	var low:Dictionary=_free(game,[],"berserker","f2p");var rich:Dictionary=_free(game,[low["id"]],"warrior","whale")
	var ids:Array=[low["id"],rich["id"]]
	var extras:Array=[]
	for cls in ["mage","assassin"]:
		var a:Dictionary=_free(game,ids,cls);ids.append(a["id"]);extras.append(a);_gear_fixture(game,a,75,75,4)
	_gear_fixture(game,low,75,35,2);_gear_fixture(game,rich,75,75,5)
	var roster:Array=[low,rich]+extras
	var guild:Dictionary=_guild(game,leader,roster,"QA loot and treasury",14)
	if guild.is_empty():game.free();return
	check(bool(Guild.set_loot_policy(game,leader,"need").get("ok",false)),"declared actual need policy")
	for i in 3:
		_advance(game,[leader]+roster,210)
		var result:Dictionary=Guild.raid(game,leader,5,Guild._ids([leader]+roster))
		check(bool(result.get("ok",false)) and bool(result.get("won",false)),"real late raid yields finite bank trophies")
	var unfair:int=0;var fair_id:String=""
	for item in guild["bank"].duplicate():
		var item_id:String=str(item["id"])
		var candidates:Array=Guild.loot_candidates(game,str(guild["id"]),item_id)
		var lrow:Dictionary={};var rrow:Dictionary={}
		for row in candidates:
			if row["actor_id"]==low["id"]:lrow=row
			if row["actor_id"]==rich["id"]:rrow=row
		if lrow.is_empty() or not lrow["available"] or float(lrow["need"])<0.08:continue
		var rich_score:float=float(rrow.get("score",0.0))
		if float(lrow["score"])-rich_score>=0.18 and unfair<3:
			check(bool(Guild.allocate_loot(game,leader,item_id,str(rich["id"])).get("ok",false)),"actual leader unfair manual transfer")
			check(not bool(Guild.allocate_loot(game,leader,item_id,str(low["id"])).get("ok",false)),"same real trophy cannot be transferred twice")
			unfair+=1
			if unfair==1:check(Guild._dispute_exit_chance(game,low,guild)==0.0,"single unfair item never triggers departure decision")
		elif not candidates.is_empty() and str(candidates[0]["actor_id"])==str(low["id"]) and fair_id.is_empty():fair_id=item_id
	check(unfair>=2,"repeat actual eligible unfair allocations tested")
	var grievance:float=Relations.loot_grievance(low,leader)
	check(grievance>0.0 and Relations.loot_grievance(low,rich)==0.0,"grievance against true decision maker, not innocent recipient")
	check(str(low["guild_id"])==str(guild["id"]),"no automatic breakup on allocation")
	var exit_chance:float=Guild._dispute_exit_chance(game,low,guild)
	check(exit_chance>0.0 and exit_chance<=0.04,"repeated real serious unfairness permits rare nonautomatic exit")
	if fair_id.is_empty():
		for item in guild["bank"]:
			var rows:Array=Guild.loot_candidates(game,str(guild["id"]),str(item["id"]))
			if not rows.is_empty() and str(rows[0]["actor_id"])==str(low["id"]):fair_id=str(item["id"]);break
	if not fair_id.is_empty():
		check(bool(Guild.allocate_loot(game,leader,fair_id,str(low["id"])).get("ok",false)),"later fair real allocation")
		check(Relations.loot_grievance(low,leader)<grievance,"fair actual trophy reduces grievance")
		check(Guild._dispute_exit_chance(game,low,guild)==0.0,"fair allocation removes serious-departure trigger")
	else:check(false,"controlled real bank had later fair trophy")
	var before_treasury:int=int(guild["treasury"]);var before_gold:int=int(leader["gold"])
	for i in 2:
		var amount:int=roundi(float(guild["treasury"])*0.45)
		check(bool(Guild.grant_treasury(game,leader,"player",amount).get("ok",false)),"actual self withdrawal")
	check(int(leader["gold"])-before_gold==before_treasury-int(guild["treasury"]),"treasury custody conserves exact gold")
	check(not bool(Guild.grant_treasury(game,leader,"player",int(guild["treasury"])+1).get("ok",false)),"no overdraft")
	var treasury:Dictionary=Guild.treasury_snapshot(game,str(guild["id"]))
	var ledger:Array=treasury.get("ledger",[])
	check(not ledger.is_empty() and int(ledger[-1]["after"])==int(guild["treasury"]),"actual private ledger current balance")
	var outsider:Dictionary=_free(game,ids)
	check(Guild.treasury_snapshot(game,str(guild["id"]),outsider).is_empty(),"outsider cannot read private treasury ledger")
	var treasury_grief:float=Relations.treasury_grievance(low,leader)
	check(treasury_grief>0.0 and treasury_grief<=1.0,"real treasury abuse causes a separate bounded grievance")
	var receipts:Dictionary={}
	for i in ledger.size():
		var tx:Dictionary=ledger[i]
		check(not receipts.has(tx["receipt"]) and int(tx["before"])>=0 and int(tx["after"])>=0,"treasury unique, bounded receipts")
		receipts[tx["receipt"]]=true
		if i>0:check(int(tx["before"])==int(ledger[i-1]["after"]),"custody ledger continuous")
	var before_reconcile:Dictionary={"gold":[leader["gold"],low["gold"]],"xp":[leader["xp"],low["xp"]],"items":[leader["inventory"].duplicate(true),low["inventory"].duplicate(true)],"treasury":guild["treasury"]}
	var talk:Dictionary=Relations.reconcile_loot(game,leader,low)
	check(bool(talk.get("ok",false)) and not bool(Relations.reconcile_loot(game,leader,low).get("ok",false)),"actual grievance permits conversation once per cooldown")
	check(before_reconcile=={"gold":[leader["gold"],low["gold"]],"xp":[leader["xp"],low["xp"]],"items":[leader["inventory"],low["inventory"]],"treasury":guild["treasury"]},"reconciliation never manufactures progression or rewards")
	check(not Guild.rank_rights("recruit")["can_treasury"] and Guild.rank_rights("officer")["can_recruit"] and not Guild.rank_rights("officer")["can_allocate_loot"] and Guild.rank_rights("leader")["can_treasury"],"actual role authorities explicit")
	print("LOOT_CAREER unfair=",unfair," prior_grievance=",grievance," after_fair=",Relations.loot_grievance(low,leader)," treasury_grievance=",Relations.treasury_grievance(low,leader)," ledger=",ledger.size())
	game.free()

func _check_solo_party()->void:
	var game=_new_game(991104)
	var a:Dictionary=game.player;var b:Dictionary=_free(game,[],"warrior");var solo:Dictionary=_free(game,[b["id"]],"mage","f2p")
	_ready(game,b);_ready(game,solo)
	check(bool(Party.create(game,a,"Two beginners",true,2).get("ok",false)),"real two level1 companions")
	var party:Dictionary=Party.party_of(game,a)
	check(bool(Party.join(game,b,str(party["id"])).get("ok",false)),"real beginning companion")
	check(bool(Party.set_goal(game,a,0,1,"normal",2,true).get("ok",false)),"valid first stage")
	var solo_wins:int=0;var party_wins:int=0
	var sample_solo:int=0;var sample_party:int=0
	for i in 24:
		_advance(game,[a,b,solo],20)
		var single:Dictionary=game.do_dungeon(solo,0,1,false)
		if bool(single.get("ok",false)) and int(single.get("winner",1))==0:solo_wins+=1;sample_solo=int(single.get("reward",{}).get("xp",0))
		var group:Dictionary=Party.run_dungeon(game,a,0,1,"normal")
		if bool(group.get("ok",false)) and bool(group.get("won",false)):
			party_wins+=1
			var rewards:Dictionary=group.get("individual_rewards",{})
			check(rewards.has("player") and rewards.has(b["id"]),"one personal reward for each real party member")
			var items:Dictionary={}
			for reward in rewards.values():
				for item in reward.get("items",[]):
					check(not items.has(item["id"]),"party does not duplicate loot id");items[item["id"]]=true
			sample_party=int(rewards["player"].get("xp",0))
		World._maybe_equip(game,solo,true);World._maybe_equip(game,b,true);Economy.quick_equip(a)
	var journey:Dictionary=Relations.journey(a,b)
	check(solo_wins>0 and party_wins>0 and int(solo["level"])>1 and int(a["level"])>1 and int(b["level"])>1,"solo and two player party earn real progression")
	check(journey["first_levels"]==[1,1] and int(journey["shared_receipts"])>0,"joint journey records real starting level1")
	if int(a["level"])>=5 and int(b["level"])>=5:check(5 in journey["milestones"],"actual joint level milestone")
	check(sample_party==sample_solo,"no artificial per-person XP multiplier for same stage F2P")
	print("SOLO_PARTY actual_wins=",solo_wins,"/",party_wins," levels=",solo["level"],"/",a["level"],"/",b["level"]," per_win_xp=",sample_solo,"/",sample_party," journey=",journey)
	game.free()

func _soak()->void:
	var game=_new_game(5193781);game.offline_catchup_active=true
	var roster:Dictionary={};var initial_player:PackedByteArray=var_to_bytes(game.player)
	for a in game.npcs:roster[str(a["id"])]=[a["nick"],a["class_id"]]
	var started:int=Time.get_ticks_msec()
	game.advance_minutes(360,false)
	var wins:int=0;var losses:int=0;var elo:int=0;var raids:int=0;var wars:int=0;var ledger_rows:int=0;var owners:Dictionary={}
	for a in game.npcs:
		check(roster[str(a["id"])]==[a["nick"],a["class_id"]],"stable real resident identity")
		check(int(a["gold"])>=0 and int(a["crystals"])>=0 and int(a["budget"])>=0,"nonnegative real balances")
		wins+=int(a["wins"]);losses+=int(a["losses"]);elo+=int(a["rating"])
		for it in a.get("inventory",[])+a.get("equipment",{}).values():
			var id:String=str(it.get("id",""));check(not owners.has(id),"one owner per item "+id);owners[id]=str(a["id"])
	for g in game.guilds:
		raids+=int(g["raid_count"]);wars+=int(g["war_count"])+int(g.get("mass_war_count",0))
		var ledger:Array=g.get("treasury_ledger",[]);ledger_rows+=ledger.size()
		if not ledger.is_empty():check(int(ledger[-1]["after"])==int(g["treasury"]),"ledger matches actual current balance")
		for it in g.get("bank",[]):
			var id:String=str(it.get("id",""));check(not owners.has(id),"guild bank item single custody");owners[id]=str(g["id"])
	check(game.npcs.size()==1000 and wins==losses and elo==1000000 and wins>0,"1000 persistent NPC and actual zero-sum solo PvP")
	check(raids>0 and wars>0,"natural world actual guild raid and war events")
	check(var_to_bytes(game.player)==initial_player,"offline human did not auto-play or receive guild rewards")
	print("CAREER_SOAK 360min npc=1000 arena_wins=",wins," guild_raids=",raids," guild_wars=",wars," ledger_rows=",ledger_rows," wall_ms=",Time.get_ticks_msec()-started)
	game.free()

func _initialize()->void:
	var args:=OS.get_cmdline_user_args()
	if not args.has("soak-only"):
		_check_merit();_check_repeat_farm();_check_loot_treasury();_check_solo_party()
	if args.has("soak") or args.has("soak-only"):_soak()
	print("GUILD CAREER QA ","PASS" if failures==0 else "FAIL"," checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
