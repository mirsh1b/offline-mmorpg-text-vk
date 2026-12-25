extends SceneTree
const Combat=preload("res://scripts/combat.gd")
const Economy=preload("res://scripts/economy.gd")
var failures:int=0
var checks:int=0
func _check(condition:bool,label:String)->void:
	checks+=1
	if not condition:failures+=1;push_error(label)
func _init()->void:
	var rng:=RandomNumberGenerator.new();rng.seed=9274
	var p:Dictionary=Economy.init_player({"id":"player","nick":"QA","class_id":"warrior","level":1},"f2p",rng)
	p["level"]=75
	var original_stats:Dictionary=Combat.stats(p)
	_check(Economy.gear_visual_tier(p)==0,"hero level alone never changes starter appearance")
	var vanity:Dictionary=p.duplicate(true);vanity["vip"]=10;vanity["cosmetic_equipped"]={"wing":"wing_vip10"}
	_check(Economy.gear_visual_tier(vanity)==0 and Combat.stats(vanity)==original_stats,"VIP and cosmetic cannot fake equipment or add stats")
	for slot in Economy.SLOTS:
		p["inventory"].append(Economy.generate_item(75,[0,0,0,0,0,100],rng,"QA",slot,"warrior"))
	_check(Economy.gear_visual_tier(p)==0,"powerful bag contents are not equipped")
	for i in range(3):
		var slot:String=Economy.SLOTS[i]
		var item:Dictionary=Economy.generate_item(20,[0,0,100,0,0,0],rng,"QA",slot,"warrior")
		p["inventory"].append(item)
		_check(Economy.equip(p,str(item["id"]))["ok"],"equip real mid-quality gear")
	_check(Economy.gear_visual_tier(p)==1,"actual developed equipment changes tier")
	for i in range(4):
		var slot:String=Economy.SLOTS[i]
		var item:Dictionary=Economy.generate_item(75,[0,0,0,100,0,0],rng,"QA",slot,"warrior")
		p["inventory"].append(item)
		_check(Economy.equip(p,str(item["id"]))["ok"],"equip real ornate equipment")
	_check(Economy.gear_visual_tier(p)==2,"actual ornate equipped items change tier")
	var b:Dictionary=Economy.init_player({"id":"b","class_id":"mage","level":1},"f2p",rng)
	b["level"]=75
	var battle:Dictionary=Combat.fight(p,b,rng,true)
	_check(int(battle["a"]["gear_visual_tier"])==2 and int(battle["b"]["gear_visual_tier"])==0,"actual summary gear tiers")
	_check(int(battle["initial_units"][0]["gear_visual_tier"])==2 and int(battle["events"][0]["units"][0]["gear_visual_tier"])==2,"actual visual tier frozen in runtime/replay")
	var clone:Dictionary=p.duplicate(true)
	clone["equipment"]={}
	var one:Dictionary=p["equipment"]["weapon"].duplicate(true)
	for slot in Economy.SLOTS:
		var duplicate:Dictionary=one.duplicate(true);duplicate["slot"]=slot;clone["equipment"][slot]=duplicate
	_check(Economy.gear_visual_tier(clone)==0,"same physical item cannot count across slots")
	p["equipment"]={}
	_check(Economy.gear_visual_tier(p)==0,"visual tier drops on unequip")
	print("GEAR VISUAL QA checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
