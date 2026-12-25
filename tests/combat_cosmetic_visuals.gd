extends SceneTree
const Combat=preload("res://scripts/combat.gd")
const Economy=preload("res://scripts/economy.gd")
var failures:int=0
func _check(condition:bool,label:String)->void:
	if not condition:
		failures+=1
		push_error(label)
func _init()->void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=451009
	var a:Dictionary=Economy.init_player({"id":"player","nick":"QA","class_id":"warrior"},"whale",rng)
	var b:Dictionary=Economy.init_player({"id":"enemy","nick":"Opponent","class_id":"mage"},"f2p",rng)
	_check(Economy.buy_crystals(a,"whale",5)["ok"] and a["vip"]==8,"real virtual VIP8 purchase")
	_check(Economy.equip_cosmetic(a,"wing","wing_vip8")["ok"],"earned wing")
	_check(Economy.equip_cosmetic(a,"aura","aura_vip8")["ok"],"earned aura")
	var without:Dictionary=a.duplicate(true)
	without["cosmetic_equipped"]={}
	_check(Combat.stats(a)==Combat.stats(without) and Combat.power(a)==Combat.power(without),"cosmetics no combat modifier")
	rng.seed=34109
	var themed:Dictionary=Combat.fight(a,b,rng,true)
	var state:int=rng.state
	rng.seed=34109
	var plain:Dictionary=Combat.fight(without,b,rng,true)
	_check(state==rng.state and themed["winner"]==plain["winner"] and themed["a_hp"]==plain["a_hp"] and themed["b_hp"]==plain["b_hp"],"cosmetic combat deterministic parity")
	_check(themed["a"]["cosmetic_visuals"]["wing"]["id"]=="wing_vip8","actual equipped wing in summary")
	_check(themed["initial_units"][0]["cosmetic_visuals"]["aura"]["id"]=="aura_vip8","actual equipped aura in unit")
	_check(themed["events"][0]["units"][0]["cosmetic_visuals"]["wing"]["id"]=="wing_vip8","actual visual state in replay")
	var forged:Dictionary=a.duplicate(true)
	forged["cosmetic_equipped"]["wing"]="wing_vip10"
	rng.seed=34109
	var result:Dictionary=Combat.fight(forged,b,rng,true)
	_check(result["initial_units"][0]["cosmetic_visuals"]["wing"]["id"]=="wing_none","unearned forged visual not shown")
	print("COSMETIC COMBAT QA ","PASS" if failures==0 else "FAIL"," failures=",failures)
	quit(0 if failures==0 else 1)
