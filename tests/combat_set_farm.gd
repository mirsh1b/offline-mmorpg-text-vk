extends SceneTree
# End-game collection benchmark at an explicitly marked levelcap QA fixture.
# Each collectible below comes from a real battle and the real stage loot roll.
const Combat=preload("res://scripts/combat.gd")
const Economy=preload("res://scripts/economy.gd")
var failures:int=0
func _check(condition:bool,label:String)->void:
	if not condition:
		failures+=1
		push_error(label)
func _init()->void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=963881
	var p:Dictionary=Economy.init_player({"id":"qa_set_farm","nick":"QA","class_id":"warrior","level":100,"progress":{}}, "f2p",rng)
	for mode in ["normal","elite","heroic"]:
		for id in range(5):p["progress"][Combat.progress_key(mode,id)]=4
	for slot in Economy.SLOTS:
		# QA start equipment is finite real item generation; no progression grants
		# occur after setup except actual combat victories.
		p["equipment"][slot]=Economy.generate_item(100,[0,0,45,55,0,0],rng,"QA baseline",slot,"warrior")
	var st:Dictionary=Combat.stage_info(4,1,"heroic")
	_check(st["set_family"]=="vanguard","fixed targeted farm source")
	var wins:int=0
	var rare:int=0
	var set_drops:int=0
	var owned_ids:Dictionary={}
	var set_pieces:Dictionary={}
	var fights:int=420
	for i in range(fights):
		var foe:Dictionary=Combat.enemy(4,1,"heroic")
		var result:Dictionary=Combat.fight(p,foe,rng,false)
		if not result["won"]:continue
		wins+=1
		var reward:Dictionary=Economy.grant_rewards(p,int(st["gold"]),int(st["xp"]),st,rng)
		for item in reward["items"]:
			var id:String=str(item["id"])
			_check(not owned_ids.has(id),"unique actual reward ID")
			owned_ids[id]=true
			if int(item["rarity"])>=2:rare+=1
			if str(item.get("set_id","")).is_empty():continue
			set_drops+=1
			_check(str(item["set_id"])=="vanguard" and int(item["rarity"])>=2,"fixed source, rare+ only")
			var slot: String=str(item["slot"])
			var existing:Dictionary=set_pieces.get(slot,{})
			if existing.is_empty() or Economy.item_score(item,"warrior")>Economy.item_score(existing,"warrior"):
				set_pieces[slot]=item
	_check(wins>300,"leveled F2P build can farm targeted set source")
	var rate:float=float(set_drops)/maxi(1,rare)
	_check(absf(rate-float(st["set_chance"]))<0.06,"honest targeted set chance")
	_check(set_pieces.size()>=6,"six distinct set slots from long actual farm")
	for item in set_pieces.values():
		_check(Economy.equip(p,str(item["id"]))["ok"],"actual owned set piece equipped")
	var active:Dictionary={}
	for row in Economy.set_status(p):
		if row["id"]=="vanguard":active=row
	_check(6 in active.get("active_tiers",[]),"real six-piece set active")
	var clone:Dictionary=p.duplicate(true)
	for it in clone["equipment"].values():it["set_id"]=""
	_check(Combat.power(p)>Combat.power(clone),"actual set changes power from earned gear")
	_check(int(p["donated"])==0 and int(p["vip"])==0 and int(p["budget"])==0,"F2P set farm")
	print("TARGET SET farm ",wins,"/",fights," rare+=",rare," set=",set_drops," measured=",rate," distinct slots=",set_pieces.size()," active tiers=",active.get("active_tiers",[])," failures=",failures)
	quit(0 if failures==0 else 1)
