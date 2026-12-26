extends SceneTree
# Read an explicitly supplied isolated QA save with no world-time advancement.
# Inspect raw held gear and actual policy decisions; never equip, sell, upgrade,
# grant currency, change rarity or write the inspected snapshot.
const GameScript=preload("res://scripts/game.gd")
const Economy=preload("res://scripts/economy.gd")
const Telemetry=preload("res://tests/economy_rarity_telemetry.gd")

func _initialize()->void:
	var args:PackedStringArray=OS.get_cmdline_user_args()
	if args.is_empty() or not args[0].is_absolute_path():
		printerr("Supply absolute path to the isolated rarity QA snapshot.")
		quit(1);return
	var game=GameScript.new()
	game.save_path=args[0];game.save_enabled=true
	if not game.load_game(false):
		game.free();quit(1);return
	game.save_enabled=false
	var late_count:int=0
	var retained:Dictionary={}
	var spending:Dictionary={"f2p":0,"budgeted_unspent":0,"actual_donor":0}
	for actor in game.npcs:
		var actual:String=Telemetry.actual_funding(actor)
		spending[actual]+=1
		if int(actor.get("level",1))<75:continue
		late_count+=1
		var equip_rows:Array=[]
		var intents:Dictionary={}
		var positive_market:int=0
		var positive_equip:int=0
		var viable_rare_upgrades:int=0
		for item in actor.get("equipment",{}).values():
			var willing:bool=Economy.npc_upgrade_willing(actor,item)
			var rank:int=int(item.get("upgrade",0))
			var rarity:int=int(item.get("rarity",0))
			if willing and rarity>=4 and rank>=3:viable_rare_upgrades+=1
			equip_rows.append({"slot":item["slot"],"level":item["level"],"rarity":rarity,"upgrade":rank,"cost":Economy.upgrade_cost(item),"chance":Economy.upgrade_chance(item),"willing":willing})
		for item in actor.get("inventory",[]):
			if not Economy.npc_protected_loot(item):continue
			var intent:String=Economy.npc_loot_intent(actor,item)
			var key:String="%s/r%d"%[intent,int(item.get("rarity",0))]
			intents[key]=int(intents.get(key,0))+1
			retained[key]=int(retained.get(key,0))+1
			if Economy.can_equip_item(actor,item):
				var gain:float=float(Economy.compare_items(actor,item)["score_delta"])
				if gain>0.001:
					if intent=="market":positive_market+=1
					if intent=="equip":positive_equip+=1
		print("RARITY_INSPECT ",JSON.stringify({"id":actor["id"],"class":actor["class_id"],"funding":Telemetry.funding(actor),
			"kind":actor.get("archetype",""),"focus":actor.get("season",{}).get("focus",""),"level":actor["level"],
			"gold":actor["gold"],"earned":actor.get("gold_earned",0),"reserve":Economy.npc_gold_reserve(actor),
			"risk":actor.get("profile",{}).get("risk",0.5),"frugality":actor.get("identity",{}).get("frugality",0.5),
			"gear_visual_tier":Economy.gear_visual_tier(actor),"equipped":equip_rows,"actual_inventory":actor.get("inventory",[]).size(),
			"intent_counts":intents,"positive_gain_market":positive_market,"positive_gain_equip":positive_equip,"viable_rare_upgrades":viable_rare_upgrades}))
	print("RARITY_INSPECT_SUMMARY ",JSON.stringify({"minute":game.time_min,"late_count":late_count,"intent_totals":retained,"actual_spending_cohorts":spending}))
	game.free();quit(0)
