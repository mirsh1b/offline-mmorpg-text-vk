extends SceneTree
# "ГС" is equipment only; "Мощь" remains real class/level/combat power.
const Economy=preload("res://scripts/economy.gd")
const Combat=preload("res://scripts/combat.gd")
const GameScript=preload("res://scripts/game.gd")
var failures:int=0
func check(ok:bool,msg:String)->void:
	if not ok:
		failures+=1
		printerr("FAIL ",msg)
func _initialize()->void:
	var game=GameScript.new()
	game.save_enabled=false
	game.save_path="user://gear_score_%d.save"%OS.get_process_id()
	check(game.create_character("GS QA",0,"warrior","Gear QA","whale",88741)["ok"],"actual actor")
	var p:Dictionary=game.player
	var initial:int=Economy.gear_score(p)
	var power_before:int=Combat.power(p)
	var slots:=Economy.gear_breakdown(p)
	var total:int=0
	check(slots.size()==7,"exact seven gear slots")
	for score in slots.values():
		check(int(score)>0,"starter actually equipped item contributes GS")
		total+=int(score)
	check(initial==total and initial>0,"GS is exact equipped item score sum")
	p["level"]=20
	check(Economy.gear_score(p)==initial and Combat.power(p)>power_before,"hero level increases power, not GS")
	p["class_id"]="mage"
	check(Economy.gear_score(p)==initial,"class is not equipment")
	var pre_vip_power:int=Combat.power(p)
	check(game.buy_crystals("whale",5)["ok"] and p["vip"]==8,"actual virtual VIP8 purchase")
	check(game.equip_cosmetic("wing","wing_vip8")["ok"],"actual earned cosmetic")
	check(Economy.gear_score(p)==initial and Combat.power(p)==pre_vip_power,"VIP purchase and wings do not inflate GS/power")
	var old:Dictionary=p["equipment"]["weapon"]
	var item:Dictionary={}
	# Loot is global across all four weapon affinities. Retain every real
	# drop, including unwearable two-handed swords; this GS transaction needs
	# an eligible weapon as its replacement, not a bypass of the class rule.
	for i in range(32):
		var reward:=Economy.grant_rewards(p,0,0,{"chance":1.0,"tier":20,"weights":[0,0,0,0,0,100],"slot":"weapon","source":"QA actual drop"},game.rng)
		var candidate:Dictionary=reward["items"][0]
		if Economy.can_equip_item(p,candidate):
			item=candidate
			break
	check(not item.is_empty(),"actual eligible weapon drop")
	if item.is_empty():
		game.free()
		quit(1)
		return
	check(Economy.gear_score(p)==initial,"inventory drops do not affect GS")
	check(Economy.gear_item_score(item)>Economy.gear_item_score(old),"higher actual item level/rarity/stats greater GS")
	check(game.equip(str(item["id"]))["ok"],"actual gear equip")
	var worn:int=Economy.gear_score(p)
	check(worn==initial-Economy.gear_item_score(old)+Economy.gear_item_score(item),"equip changes GS exactly by replacement scores")
	p["gold"]=100000
	check(game.upgrade(str(item["id"]))["ok"],"actual paid gear upgrade")
	check(Economy.gear_score(p)>worn,"enhancing equipped real stats increases GS")
	var upgraded:int=Economy.gear_score(p)
	var item_gs:int=Economy.gear_item_score(item)
	check(game.unequip("weapon")["ok"],"unequip actual gear")
	check(Economy.gear_score(p)==upgraded-item_gs,"unequip subtracts exact real item GS")
	check(game.equip(str(item["id"]))["ok"] and Economy.gear_score(p)==upgraded,"re-equip restores GS")
	var fake:Dictionary=p.duplicate(true)
	fake["equipment"]["amulet"]=fake["equipment"]["weapon"].duplicate(true)
	fake["equipment"]["amulet"]["slot"]="amulet"
	check(Economy.gear_breakdown(fake)["amulet"]==0,"duplicate ID cannot count twice")
	var empty:Dictionary={"equipment":{},"level":100,"vip":10,"donated":999999}
	check(Economy.gear_score(empty)==0,"naked max level/VIP has zero GS")
	# Sets alter whole-character combat power, not raw identical item ratings.
	for slot in ["helmet","chest"]:
		var drop:=Economy.grant_rewards(p,0,0,{"chance":1.0,"tier":20,"weights":[0,0,100,0,0,0],"slot":slot,
			"source":"QA elite","set_family":"arcanum","set_chance":1.0},game.rng)
		check(game.equip(str(drop["items"][0]["id"]))["ok"],"actual matching set equip")
	var without_set:Dictionary=p.duplicate(true)
	for it in without_set["equipment"].values():it["set_id"]=""
	check(Economy.gear_score(p)==Economy.gear_score(without_set) and Combat.power(p)>Combat.power(without_set),"set bonus contributes to power, not raw GS")
	var final_gs:int=Economy.gear_score(p)
	var final_power:int=Combat.power(p)
	game.save_enabled=true
	check(game.save_game() and game.load_game(false),"actual FileAccess persistence")
	check(Economy.gear_score(game.player)==final_gs and Combat.power(game.player)==final_power,"GS/power recompute same from loaded actual equipment")
	print("GS QA initial=",initial," final=",final_gs," power=",final_power," slots=",Economy.gear_breakdown(game.player))
	game.reset_game()
	game.free()
	print("GEAR SCORE ", "PASS" if failures==0 else "FAIL"," failures=",failures)
	quit(failures)
