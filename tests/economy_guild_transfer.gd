extends SceneTree
# Atomic shared guild-bank item custody tests; guild role/reward policy is tested separately.
const Economy = preload("res://scripts/economy.gd")
var failures: int = 0

func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: ", label)

func _adapter(guild: Dictionary) -> Dictionary:
	return {"id":guild["id"], "inventory":guild["bank"], "item_seq":guild["item_seq"], "reward_receipts":guild["reward_receipts"]}

func _initialize() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 192772
	var guild: Dictionary = {"id":"guild_qa", "bank":[], "item_seq":0, "treasury":10000, "reward_receipts":{}}
	var actor := Economy.init_player({"id":"npc_qa", "nick":"Получатель", "class_id":"warrior"}, "f2p", rng)
	var other := Economy.init_player({"id":"npc_qa_2", "nick":"Другой", "class_id":"mage"}, "f2p", rng)
	var item := Economy.generate_item(25,[0,0,0,0,100,0],rng,"Рейд","weapon","warrior")
	var copy_before_assignment: Dictionary = item.duplicate(true)
	var bank := _adapter(guild)
	var assigned := Economy.assign_reward_item(bank,item,"raid_qa:cycle0:item0")
	guild["item_seq"] = bank["item_seq"]
	check(assigned["ok"] and guild["bank"].size() == 1 and int(guild["item_seq"]) == 1, "fresh guild award gets one serial and one bank slot")
	check(is_same(item,guild["bank"][0]) and is_same(item,assigned["item"]), "exact Dictionary reference in bank, not a copy")
	var stored_id: String = str(item["id"])
	var stored_stats: Dictionary = item["stats"].duplicate(true)
	var bank_before: Dictionary = guild.duplicate(true)
	check(not Economy.assign_reward_item(bank,item)["ok"] and guild == bank_before, "same assigned object cannot be minted twice")
	check(not Economy.assign_reward_item(bank,copy_before_assignment)["ok"] and guild == bank_before, "raw duplicate while in bank rejected")
	check(not Economy.transfer_owned_item(bank,bank,stored_id)["ok"] and guild == bank_before, "same owner transfer rejected")
	check(not Economy.transfer_owned_item(bank,{"id":"alias","inventory":guild["bank"]},stored_id)["ok"] and guild == bank_before, "same backing array rejected")
	var actor_before_count: int = actor["inventory"].size()
	var moved := Economy.transfer_owned_item(bank,actor,stored_id)
	check(moved["ok"] and guild["bank"].is_empty() and actor["inventory"].size() == actor_before_count + 1, "move removes from bank and adds to actor exactly once")
	check(is_same(actor["inventory"][0],item) and is_same(moved["item"],item), "transfer preserves shared identity")
	check(item["id"] == stored_id and item["stats"] == stored_stats and item["origin_owner"] == guild["id"] and item["owner_id"] == actor["id"], "transfer preserves item identity, stats, origin and updates custody")
	var snapshot: Dictionary = actor.duplicate(true)
	check(not Economy.transfer_owned_item(bank,actor,stored_id)["ok"] and actor == snapshot and guild["bank"].is_empty(), "replaying transfer no duplicate")
	check(not Economy.assign_reward_item(bank,item)["ok"] and guild["bank"].is_empty(), "owned item may not be minted after delivery")
	check(not Economy.assign_reward_item(bank,copy_before_assignment)["ok"] and guild["bank"].is_empty(), "raw duplicate may not be minted after delivery")
	var replay_generated := Economy.generate_item(25,[0,0,0,0,100,0],rng,"Рейд")
	check(not Economy.assign_reward_item(bank,replay_generated,"raid_qa:cycle0:item0")["ok"] and guild["bank"].is_empty(), "same raid receipt rejects even newly rolled duplicate reward")
	check(not Economy.transfer_owned_item({"id":"wrong", "inventory":[item]},other,stored_id)["ok"], "forged source owner rejected")
	# Preserve ID on a second real transfer. Collision checks include equipment.
	var second := Economy.transfer_owned_item(actor,other,stored_id)
	check(second["ok"] and actor["inventory"].is_empty() and is_same(other["inventory"][0],item), "actor-to-actor real item move")
	check(item["id"] == stored_id and item["owner_id"] == other["id"], "second move preserves origin")
	other["level"] = 25
	check(Economy.equip(other,stored_id)["ok"], "equip transferred item")
	check(not Economy.transfer_owned_item(other,actor,stored_id)["ok"], "cannot silently transfer equipped item")
	check(Economy.unequip(other,"weapon")["ok"], "unequip transferred item")
	var back := Economy.transfer_owned_item(other,bank,stored_id)
	check(back["ok"] and guild["bank"].size() == 1 and is_same(guild["bank"][0],item), "return item to bank")
	actor["equipment"]["weapon"] = item.duplicate(true)
	var dest_before: Dictionary = actor.duplicate(true)
	check(not Economy.transfer_owned_item(bank,actor,stored_id)["ok"] and actor == dest_before and guild["bank"].size() == 1, "destination equipped duplicate prevents transfer")
	actor["equipment"].erase("weapon")
	guild["bank"].append(item.duplicate(true))
	check(not Economy.transfer_owned_item(bank,actor,stored_id)["ok"] and guild["bank"].size() == 2, "duplicate source ID must not authorize ambiguous transfer")
	guild["bank"].pop_back()
	# Persist bank+actor with FileAccess, then transfer from restored adapter.
	var save_path: String = "user://guild_transfer_%d.save" % OS.get_process_id()
	var file := FileAccess.open(save_path,FileAccess.WRITE)
	check(file != null,"create isolated guild transfer test file")
	if file == null:
		quit(1)
		return
	file.store_var({"guild":guild,"actor":actor,"other":other},false)
	file = null
	file = FileAccess.open(save_path,FileAccess.READ)
	var loaded: Dictionary = file.get_var(false)
	file = null
	var loaded_guild: Dictionary = loaded["guild"]
	var loaded_actor: Dictionary = loaded["actor"]
	var loaded_bank := _adapter(loaded_guild)
	var restored_item: Dictionary = loaded_guild["bank"][0]
	check(restored_item["id"] == stored_id and restored_item["owner_id"] == loaded_guild["id"] and restored_item["stats"] == stored_stats, "exact saved item identity and owner")
	var loaded_move := Economy.transfer_owned_item(loaded_bank,loaded_actor,stored_id)
	check(loaded_move["ok"] and loaded_guild["bank"].is_empty() and is_same(loaded_move["item"],loaded_actor["inventory"][0]), "loaded transfer uses restored exact reference")
	check(not Economy.transfer_owned_item(loaded_bank,loaded_actor,stored_id)["ok"], "duplicate restored transfer rejected")
	check(not Economy.assign_reward_item(loaded_bank,replay_generated,"raid_qa:cycle0:item0")["ok"], "persisted reward receipt rejects regenerated replay after reload")
	var fresh := Economy.generate_item(25,[0,0,0,0,100,0],rng,"Рейд")
	var fresh_result := Economy.assign_reward_item(loaded_bank,fresh)
	check(fresh_result["ok"] and loaded_bank["item_seq"] == guild["item_seq"]+1 and fresh["id"] != stored_id, "restored guild serial does not collide")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	print("GUILD TRANSFER QA ", "PASS" if failures == 0 else "FAIL", " failures=",failures)
	quit(failures)
