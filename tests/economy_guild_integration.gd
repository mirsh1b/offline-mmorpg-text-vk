extends SceneTree
# Adversarial integration for real guild, shared economy, combat, and FileAccess.
const Economy = preload("res://scripts/economy.gd")
const Guilds = preload("res://scripts/guilds.gd")
const GameScript = preload("res://scripts/game.gd")
const INT64_MAXIMUM: int = 9223372036854775807
var failures: int = 0

func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: ", label)

func _take_free(game, count: int) -> Array:
	var result: Array = []
	for a in game.npcs:
		if str(a.get("guild_id","")).is_empty():
			result.append(a)
			if result.size() == count:
				break
	return result

func _global_ids(game) -> Dictionary:
	var ids: Dictionary = {}
	var actors: Array = [game.player]
	actors.append_array(game.npcs)
	for actor in actors:
		var items: Array = actor["inventory"].duplicate()
		items.append_array(actor["equipment"].values())
		for item in items:
			var id: String = str(item["id"])
			check(not ids.has(id),"duplicate item ID across actual actors")
			ids[id] = str(actor["id"])
			if item.has("owner_id"):
				check(str(item["owner_id"]) == str(actor["id"]),"owned item metadata matches actor")
	for guild in game.guilds:
		for item in guild["bank"]:
			var id: String = str(item["id"])
			check(not ids.has(id),"duplicate item ID across guild bank and actors")
			ids[id] = str(guild["id"])
			check(str(item.get("owner_id","")) == str(guild["id"]),"bank item metadata matches guild")
	return ids

func _prepare(actor: Dictionary, level: int, game) -> void:
	# Test fixture only; actual battle, stamina, loot and currency reward methods
	# below are the same game APIs used by human and virtual players.
	actor["level"] = level
	actor["xp"] = 0
	actor["online"] = true
	actor["energy"] = 100.0
	actor["energy_time"] = game.time_min

func _initialize() -> void:
	var game = GameScript.new()
	game.save_path = "user://guild_economy_%d.save" % OS.get_process_id()
	game.save_enabled = false
	check(game.create_character("QA Guild",0,"warrior","Guild economy QA","f2p",623551)["ok"],"1000 actor test server")
	check(game.npcs.size() == 1000 and not game.guilds.is_empty(),"real NPC guilds on server creation")
	var p: Dictionary = game.player
	var initial_gold: int = int(p["gold"])
	var creation: Dictionary = game.guild_create("QA Guild",true)
	check(creation["ok"],"create guild through Game wrapper")
	if not creation["ok"]:
		quit(1)
		return
	var guild: Dictionary = creation["guild"]
	var guild_id: String = str(guild["id"])
	check(int(p["gold"]) == initial_gold - Guilds.CREATE_COST and int(guild["treasury"]) == Guilds.FOUNDING_TREASURY,"real formation fee and treasury")
	var before_create: Dictionary = p.duplicate(true)
	check(not game.guild_create("QA duplicate",true)["ok"] and p == before_create,"cannot found duplicate membership")
	var free_actors := _take_free(game,8)
	check(free_actors.size() == 8,"actual free NPC recruits")
	var team: Array = [free_actors[0],free_actors[1],free_actors[2],free_actors[3]]
	var outsider: Dictionary = free_actors[4]
	var team_ids: Array = []
	for a in team:
		check(Guilds.apply(game,a,guild_id)["ok"],"actual NPC joins player guild")
		team_ids.append(str(a["id"]))
	check(not Guilds.apply(game,team[0],guild_id)["ok"],"duplicate membership rejected")
	check(not Guilds.set_rank(game,team[0],str(team[1]["id"]),"leader")["ok"],"recruit cannot promote self/others")
	check(not Guilds.grant_treasury(game,team[0],str(team[0]["id"]),1)["ok"],"recruit cannot take treasury")
	check(not Guilds.invite(game,team[0],str(outsider["id"]))["ok"],"recruit cannot invite")
	check(not Guilds.raid(game,team[0],0,team_ids)["ok"],"recruit cannot order raid")
	# Adversarial reversible transfers cannot create guild experience.
	p["gold"] = 10000
	var gold_before: int = int(p["gold"])
	var treasury_before: int = int(guild["treasury"])
	var xp_before: int = int(guild["xp"])
	var level_before: int = int(guild["level"])
	var contribution_before: int = int(p.get("guild_gold_contrib",0))
	for i in range(25):
		var contributed: Dictionary = game.guild_contribute(1000)
		check(contributed["ok"],"valid contribution")
		var returned: Dictionary = game.guild_grant_treasury(str(p["id"]),1000)
		if not returned["ok"]:
			break # disallowing self grants is also a valid anti-loop policy
	check(int(guild["xp"]) == xp_before and int(guild["level"]) == level_before,"same gold cannot infinitely farm guild XP")
	check(int(p.get("guild_gold_contrib",0))==contribution_before,"same returned gold cannot artificially farm contribution rank")
	check(int(p["gold"])+int(guild["treasury"]) == gold_before+treasury_before,"contribution/grant conserve total currency")
	var before_invalid: Dictionary = guild.duplicate(true)
	var p_before_invalid: Dictionary = p.duplicate(true)
	check(not game.guild_contribute(-1)["ok"] and not game.guild_contribute(INT64_MAXIMUM)["ok"],"reject malformed contributions")
	check(not game.guild_grant_treasury(str(outsider["id"]),1)["ok"] and not game.guild_grant_treasury(str(team[0]["id"]),INT64_MAXIMUM)["ok"],"reject outsider/overflow treasury grants")
	check(guild == before_invalid and p == p_before_invalid,"invalid treasury transactions atomic")
	var safe_treasury: int = int(guild["treasury"])
	guild["treasury"] = Economy.MAX_BALANCE
	var old_gold: int = int(p["gold"])
	check(not game.guild_contribute(1)["ok"] and int(p["gold"]) == old_gold and guild["treasury"] == Economy.MAX_BALANCE,"treasury overflow atomic")
	guild["treasury"] = safe_treasury
	var old_target_gold: int = int(team[0]["gold"])
	team[0]["gold"] = Economy.MAX_BALANCE
	check(not game.guild_grant_treasury(str(team[0]["id"]),1)["ok"] and guild["treasury"] == safe_treasury and team[0]["gold"] == Economy.MAX_BALANCE,"recipient overflow atomic")
	team[0]["gold"] = old_target_gold
	check(game.guild_set_rank(str(team[0]["id"]),"officer")["ok"],"leader promotes officer")
	check(not Guilds.grant_treasury(game,team[0],str(team[0]["id"]),1)["ok"],"officer cannot take treasury")
	# Irreversible real treasury investment can advance a guild, unlike a
	# reversible deposit. The investment must be burned and not refundable.
	check(not Guilds.invest(game,team[0],100)["ok"],"officer cannot spend treasury on investment")
	var investment_before: int=int(guild["treasury"])
	var invest_xp_before: int=int(guild["xp"])
	check(not game.guild_invest(INT64_MAXIMUM)["ok"],"oversized guild investment rejected")
	var investment: Dictionary=game.guild_invest(100)
	check(investment["ok"] and int(guild["treasury"])==investment_before-100 and int(guild["investment_total"])>=100,"investment permanently consumes treasury")
	check(int(guild["xp"])>invest_xp_before,"irreversible real investment awards guild XP")
	# Move to a valid raid window and run actual combat through guild API.
	game.time_min = float(guild["next_raid_at"])
	_prepare(p,3,game)
	for i in range(team.size()):
		_prepare(team[i],3 if i < 3 else 18,game)
	var bank_before: int = guild["bank"].size()
	var all_before: Dictionary = _global_ids(game)
	var raid: Dictionary = game.guild_raid(0,team_ids)
	check(raid.get("ok",false) and raid.get("won",false),"actual raid victory")
	if not raid.get("ok",false) or not raid.get("won",false):
		printerr("Raid failure: ", raid.get("error","lost"))
		game.free()
		quit(1)
		return
	var participants: Array = raid["participants"].duplicate()
	var actual_loot_count: int = int(raid["loot_count"])
	check(not participants.is_empty() and participants.size() <= team.size()+1,"raid only actual combat participants")
	for member in [p]+team:
		var raid_receipts: Dictionary = member.get("cosmetic_achievements",{}).get("raid_receipts",{})
		if str(member["id"]) in participants:
			check(raid_receipts.size()==1,"only real winning raid participant earns durable cosmetic proof")
		else:
			check(raid_receipts.is_empty(),"nonparticipant receives no raid cosmetic proof")
	check(outsider.get("cosmetic_achievements",{}).get("raid_receipts",{}).is_empty(),"outsider receives no raid cosmetic proof")
	check(guild["bank"].size() == bank_before+int(raid["loot_count"]) and int(raid["loot_count"]) == int(Guilds.raid_catalog()[0]["loot_count"]),"single shared bank loot table, no replicated player rewards")
	var after_ids: Dictionary = _global_ids(game)
	check(after_ids.size() == all_before.size()+int(raid["loot_count"]),"raid created exactly shared loot count")
	var after_raid: Dictionary = guild.duplicate(true)
	var after_player: Dictionary = p.duplicate(true)
	var after_members: Array = team.duplicate(true)
	check(not game.guild_raid(0,team_ids)["ok"],"raid cooldown blocks duplicated reward")
	check(guild == after_raid and p == after_player and team == after_members,"raid replay changes no gold, XP, cooldown, item or member")
	# Save and reload immediately before leader allocates actual earned bank items.
	game.save_enabled = true
	check(game.save_game(),"save real guild raid and loot")
	check(game.load_game(false),"load actual guild raid and loot")
	guild = Guilds.get_guild(game,guild_id)
	p = game.player
	var loaded_team: Array = []
	for id in team_ids:
		loaded_team.append(game.get_actor(id))
	team = loaded_team
	outsider = game.get_actor(str(outsider["id"]))
	check(guild == after_raid and p == after_player,"exact guild treasury/XP/bank/cooldown and player persistence")
	check(not game.guild_raid(0,team_ids)["ok"],"save/reload cannot duplicate raid reward")
	var item: Dictionary = guild["bank"][0]
	var item_id: String = str(item["id"])
	var bank_item_count: int = guild["bank"].size()
	check(not Guilds.allocate_loot(game,team[0],item_id,str(team[1]["id"]))["ok"],"officer cannot allocate raid loot")
	check(not game.guild_allocate_loot(item_id,str(outsider["id"]))["ok"],"cannot allocate to outsider")
	check(guild["bank"].size() == bank_item_count,"unauthorized allocations leave bank intact")
	var alloc: Dictionary = game.guild_allocate_loot(item_id,str(team[1]["id"]))
	check(alloc["ok"] and guild["bank"].size() == bank_item_count-1,"leader distributes actually earned item once")
	check(is_same(Economy.find_item(team[1],item_id),item) and item["id"] == item_id,"leader distribution transfers same Dictionary and ID")
	check(not game.guild_allocate_loot(item_id,str(team[2]["id"]))["ok"],"same earned item cannot be given again")
	# Persist awarded item and verify it cannot be claimed even after reload.
	check(game.save_game() and game.load_game(false),"save/reload item ownership after distribution")
	guild = Guilds.get_guild(game,guild_id)
	p = game.player
	team.clear()
	for id in team_ids:
		team.append(game.get_actor(id))
	check(not game.guild_allocate_loot(item_id,str(team[2]["id"]))["ok"],"awarded item unavailable after reload")
	check(not Economy.find_item(team[1],item_id).is_empty(),"item persists with actual recipient")
	# Appoint a real NPC leader; its loot decision uses actual contribution
	# data, not a random fabricated drop. The existing last raid has one item.
	check(game.guild_set_rank(str(team[0]["id"]),"leader")["ok"],"leadership transferred to real NPC")
	var chief: Dictionary = team[0]
	check(not game.guild_allocate_loot(str(guild["bank"][0]["id"]),str(p["id"]))["ok"],"previous leader no longer has allocation permission")
	var remaining_item: Dictionary = guild["bank"][0]
	var remaining_id: String = str(remaining_item["id"])
	var eligible: Dictionary = remaining_item["guild_contributors"]
	check(Guilds._auto_allocate(game,guild,chief),"NPC leader actually distributes raid item")
	var owner_id: String = str(remaining_item.get("owner_id",""))
	check(eligible.has(owner_id) and guild["bank"].is_empty(),"NPC allocation to actual eligible participant")
	var recipient: Dictionary = game.get_actor(owner_id)
	check(not recipient.is_empty() and is_same(Economy.find_item(recipient,remaining_id),remaining_item),"NPC allocation preserves actual item identity")
	check(not Guilds.allocate_loot(game,chief,remaining_id,str(p["id"]))["ok"],"NPC cannot duplicate its own allocation")
	check(_global_ids(game).size() == after_ids.size(),"total real items conserved after all allocations")
	print("GUILD INTEGRATION QA raid_members=",participants," real_loot=",actual_loot_count," npc_allocated=",owner_id," guild_xp=",guild["xp"]," receipts=",guild.get("reward_receipts",{}).size())
	game.reset_game()
	game.free()
	print("GUILD ECONOMY INTEGRATION ", "PASS" if failures == 0 else "FAIL", " failures=",failures)
	quit(failures)
