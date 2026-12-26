extends SceneTree
# Accelerated long F2P run. Every item, gold, level and crystal is earned through
# actual shared rules. No actor state is granted for elapsed time or for the test.
const Combat = preload("res://scripts/combat.gd")
const Economy = preload("res://scripts/economy.gd")
const MODES=["normal","elite","heroic"]
var failures:int=0

func _complete_mode(p:Dictionary,mode:String)->bool:
	for d in Combat.dungeons(mode):
		if int(p["progress"].get(Combat.progress_key(mode,d["id"]),0))<d["stages"].size():return false
	return true

func _highest_clear(p:Dictionary)->Dictionary:
	for k in range(MODES.size()-1,-1,-1):
		var mode:String=MODES[k]
		for d in range(4,-1,-1):
			var count:int=int(p["progress"].get(Combat.progress_key(mode,d),0))
			if count>0:return {"difficulty":mode,"id":d,"stage":count}
	return {"difficulty":"normal","id":0,"stage":1}

func _next(p:Dictionary)->Dictionary:
	for mode in MODES:
		if not Combat.mode_unlocked(p,mode):return _highest_clear(p)
		for d in Combat.dungeons(mode):
			var stage:int=int(p["progress"].get(Combat.progress_key(mode,d["id"]),0))+1
			if stage>d["stages"].size():continue
			if int(p["level"])<int(d["stages"][stage-1]["min_level"]):return _highest_clear(p)
			return {"difficulty":mode,"id":d["id"],"stage":stage}
	return _highest_clear(p)

func _prune(p:Dictionary)->void:
	for rarity in [0,1]:Economy.sell_rarity(p,rarity)
	# Keep best two per set/slot and collection-worthy gear. Everything else
	# is sold through the actual inventory API rather than silently removed.
	var groups:Dictionary={}
	for item in p["inventory"]:
		var family:String=str(item.get("set_id",""))
		var slot:String=str(item["slot"])
		var key:String=family+":"+slot
		if not groups.has(key):groups[key]=[]
		groups[key].append(item)
	for key in groups:
		var list:Array=groups[key]
		list.sort_custom(func(a,b):return Economy.item_score(a,str(p["class_id"]))>Economy.item_score(b,str(p["class_id"])))
		var keep:int=2 if not str(key).begins_with(":") else 1
		for i in range(keep,list.size()):
			var it:Dictionary=list[i]
			Economy.sell(p,str(it["id"]))

func _build(p:Dictionary,rng:RandomNumberGenerator,step:int,now:float)->void:
	if Economy.daily_available(p,now):
		Economy.claim_daily(p,now)
	for pack_id in ["free","normal","elite","legendary","mythic"]:
		var available:int=Economy.available_pack_count(p,pack_id,now)
		if available>0:Economy.open_pack(p,pack_id,-1,now,rng)
	if step%5==0 and int(p["gold"])>=350:
		var n:int=mini(5,maxi(1,floori(float(p["gold"])/500.0)))
		if Economy.purchase_pack(p,"normal",n)["ok"]:Economy.open_pack(p,"normal",n,now,rng)
	if step%14==0 and int(p["crystals"])>=350:
		if Economy.purchase_pack(p,"elite",1)["ok"]:Economy.open_pack(p,"elite",1,now,rng)
	Economy.quick_equip(p)
	if step%3==0:
		_prune(p)
		var choices:Array=[]
		for slot in p["equipment"]:
			var gear:Dictionary=p["equipment"][slot]
			if int(gear["rarity"])>=1 and int(gear["level"])>=int(p["level"])-12:
				var cost:int=Economy.upgrade_cost(gear)
				if cost>0 and cost<int(p["gold"])*0.20:
					var efficiency:float=Economy.item_score(gear,str(p["class_id"]))/maxf(1.0,float(cost))
					choices.append({"gear":gear,"efficiency":efficiency})
		choices.sort_custom(func(a,b):return float(a["efficiency"])>float(b["efficiency"]))
		for i in range(mini(3,choices.size())):Economy.upgrade(p,str(choices[i]["gear"]["id"]),rng)

func _run(cls:String,seed_value:int,limit:int)->void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=seed_value
	var p:Dictionary=Economy.init_player({"id":"qa_f2p","nick":cls,"class_id":cls,"progress":{}}, "f2p",rng)
	var losses:int=0
	var wins:int=0
	var fallback:int=0
	var boss_clears:int=0
	var begin:int=Time.get_ticks_msec()
	for step in range(limit):
		var now:float=float(step)*8.0
		_build(p,rng,step,now)
		var selected:Dictionary=_next(p) if fallback<=0 else _highest_clear(p)
		fallback=maxi(0,fallback-1)
		var mode:String=selected["difficulty"]
		var id:int=selected["id"]
		var stage:int=selected["stage"]
		var key:String=Combat.progress_key(mode,id)
		var stage_data:Dictionary=Combat.stage_info(id,stage,mode)
		var foe:Dictionary=Combat.enemy(id,stage,mode)
		var actual:Dictionary=Combat.fight(p,foe,rng,false)
		if actual["won"]:
			wins+=1
			var prev:int=int(p["progress"].get(key,0))
			p["progress"][key]=maxi(prev,stage)
			Economy.grant_rewards(p,int(stage_data["gold"]),int(stage_data["xp"]),stage_data,rng)
			if prev<stage and stage==4:
				boss_clears+=1
				var ratio:float=float(Combat.power(p))/maxf(1.0,float(Combat.power(foe)))
				print("CLEAR ",cls," seed=",seed_value," ",mode," dungeon=",id," fights=",step+1," lvl=",p["level"]," ratio=",snappedf(ratio,0.01)," losses=",losses," sets=",Economy.set_status(p).map(func(a):return [a["id"],a["count"]]))
		else:
			losses+=1
			fallback=2
		if _complete_mode(p,"heroic"):
			print("FULL CLEAR ",cls," fights=",step+1," level=",p["level"]," losses=",losses," gold=",p["gold"]," time_ms=",Time.get_ticks_msec()-begin)
			_check_f2p(p)
			return
		if step%200==199:
			print("F2P progress ",cls," step=",step+1," mode=",mode," level=",p["level"]," bosses=",boss_clears," losses=",losses," inv=",p["inventory"].size())
	_check_f2p(p)
	failures+=1
	push_error("End-game not clear by %d actual F2P bouts: %s level %d progress %s" % [limit,cls,p["level"],str(p["progress"])])
func _check_f2p(p:Dictionary)->void:
	if int(p["donated"])!=0 or int(p["vip"])!=0 or int(p["budget"])!=0:
		failures+=1
		push_error("F2P budget violated")

func _init()->void:
	var args:PackedStringArray=OS.get_cmdline_user_args()
	var cls:String=args[0] if args.size()>0 else "warrior"
	var seed_value:int=int(args[1]) if args.size()>1 else 54891
	var limit:int=int(args[2]) if args.size()>2 else 1200
	_run(cls,seed_value,limit)
	print("F2P ENDGAME ","PASS" if failures==0 else "FAIL"," failures=",failures)
	quit(0 if failures==0 else 1)
