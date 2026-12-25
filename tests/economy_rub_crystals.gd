extends SceneTree
# Actual catalog, payout ledger and paced F2P battle earnings.
const Economy=preload("res://scripts/economy.gd")
const Combat=preload("res://scripts/combat.gd")
var failures:int=0
func check(ok:bool,msg:String)->void:
	if not ok:
		failures+=1
		printerr("FAIL ",msg)
func _actor(cls:String,rng:RandomNumberGenerator,mode:String="f2p")->Dictionary:
	return Economy.init_player({"id":"qa_"+cls,"nick":"QA","class_id":cls},mode,rng)
func _run(seed_value:int,cls:String)->void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=seed_value
	var p:=_actor(cls,rng)
	var progress:Dictionary={}
	var dungeons:Array=Combat.dungeons()
	var wins:int=0
	var dropped_crystals:int=0
	var daily_crystals:int=0
	var level_crystals:int=0
	var start:int=p["crystals"]
	for i in range(210):
		var day:int=floori(float(i)/30.0)
		var now:float=float(day)*1440.0+float(i%30)*6.0
		if Economy.daily_available(p,now):
			var daily:=Economy.claim_daily(p,now)
			daily_crystals+=int(daily["crystals"])
		if Economy.available_pack_count(p,"free",now)>0:Economy.open_pack(p,"free",-1,now,rng)
		for pack_id in ["normal","elite","legendary"]:
			if Economy.available_pack_count(p,pack_id,now)>0:Economy.open_pack(p,pack_id,-1,now,rng)
		Economy.quick_equip(p)
		var d:int=0
		var stage:int=1
		for j in range(dungeons.size()):
			var candidate:int=mini(int(progress.get(j,0))+1,dungeons[j]["stages"].size())
			if int(dungeons[j]["min_level"])<=int(p["level"]) and int(dungeons[j]["stages"][candidate-1]["min_level"])<=int(p["level"]):
				d=j
				stage=candidate
		if i%3==2:
			for j in range(d,-1,-1):
				if int(progress.get(j,0))>0:d=j;stage=int(progress[j]);break
		if Combat.fight(p,Combat.enemy(d,stage),rng,false)["won"]:
			wins+=1
			var entry:=Combat.stage_info(d,stage)
			var reward:=Economy.grant_rewards(p,int(entry["gold"]),int(entry["xp"]),entry,rng)
			level_crystals+=int(reward["crystals"])
			var paid:=Economy.grant_activity_crystals(p,now,"dungeon","activity:%s:%d:dungeon"%[p["id"],i+1])
			dropped_crystals+=int(paid["crystals"])
			progress[d]=maxi(stage,int(progress.get(d,0)))
		Economy.quick_equip(p)
		if i%4==0:
			for rarity in [0,1,2]:Economy.sell_rarity(p,rarity)
			if int(p["gold"])>=350:
				Economy.purchase_pack(p,"normal",2)
				Economy.open_pack(p,"normal",2,now,rng)
		if i in [4,29,209]:
			check(int(p["crystals"])==start+daily_crystals+level_crystals+dropped_crystals,"exact F2P accrual ledger")
			print("FREE TIME ",cls," seed=",seed_value," battles=",i+1," win=",wins," level=",p["level"]," daily=",daily_crystals," activity=",dropped_crystals," levelup=",level_crystals," earned=",int(p["crystals"])-start," wallet=",p["crystals"]," progress=",progress)
	check(p["donated"]==0 and int(progress.get(4,0))==4,"harder free crystals still normal campaign clear")
func _initialize()->void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=711
	var p:=_actor("warrior",rng,"whale")
	var offers:=Economy.crystal_offers()
	check(offers.size()==8 and int(offers[0]["price"])==99 and int(offers[-1]["price"])==19999 and float(offers[-1]["bonus_percent"])<15.0,"eight realistic fixed virtual offers")
	check(Economy.buy_crystals(p,"whale",5)["ok"] and p["donated"]==49995 and p["vip"]==8 and p["crystals"]==61530 and p["budget"]==250005,"exact catalog purchase and VIP")
	check(floori(float(p["crystals"])/1800.0)==34,"34 mythic packs after ~50k")
	p["budget"]=100
	p["budget_income"]=0
	var income:=Economy.credit_virtual_budget(p,1,1000,800)
	check(income["credited"]==700 and p["budget"]==800 and p["budget_income"]==700,"finite weekly allowance and cap")
	check(not Economy.credit_virtual_budget(p,1,1000,800)["ok"],"same period replay denied")
	check(Economy.credit_virtual_budget(p,2,1000,800)["credited"]==0 and not Economy.credit_virtual_budget(p,2,1000,800)["ok"],"capped period consumed, no backfill")
	var a:=_actor("mage",rng)
	for i in range(12):
		Economy.grant_activity_crystals(a,0.0,"dungeon","activity:%s:%d:dungeon"%[a["id"],i+1])
	check(a["activity_crystal_earned"]==20 and a["crystals"]==50 and a["activity_crystal_receipts"].is_empty(),"20 cap and compact highwater 12 victories")
	check(Economy.grant_activity_crystals(a,1440.0,"dungeon","activity:%s:12:dungeon"%a["id"])["crystals"]==0,"old receipt cannot pay next day")
	check(Economy.grant_activity_crystals(a,1440.0,"party_dungeon","activity:%s:13:party_dungeon"%a["id"])["crystals"]==2,"next-day real new party receipt")
	for pair in [[810,"warrior"],[712,"assassin"],[991,"mage"]]:_run(pair[0],pair[1])
	print("RUB/CRYSTALS ", "PASS" if failures==0 else "FAIL"," failures=",failures)
	quit(failures)
