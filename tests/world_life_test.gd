extends SceneTree

const GameScript=preload("res://scripts/game.gd")
const World=preload("res://scripts/world.gd")
const Finance=preload("res://scripts/world_finance.gd")
const Burnout=preload("res://scripts/world_burnout.gd")
const Economy=preload("res://scripts/economy.gd")
const Combat=preload("res://scripts/combat.gd")
const Relations=preload("res://scripts/world_relations.gd")
var fails:Array=[]
func check(ok:bool,msg:String)->void:
	if not ok:fails.append(msg);print("FAIL ",msg)
func pause_actors(game)->void:
	for a in game.npcs:
		a["online"]=false;a["next_action"]=1e9
func revenue_snapshot(a:Dictionary)->Dictionary:
	return {"level":a["level"],"xp":a["xp"],"gold":a["gold"],"crystals":a["crystals"],"vip":a["vip"],"equipment":a["equipment"].duplicate(true),"inventory":a["inventory"].duplicate(true)}
func economy_weeks(seed_value:int)->void:
	var game=GameScript.new();game.save_enabled=false
	game.create_character("Проверка жизни",0,"warrior","Рубеж","f2p",seed_value)
	check(game.npcs.size()==1000,"1000 persistent NPCs")
	var baseline:Dictionary={};var first_wallets=0;var donors=0;var whale_max=0
	for a in game.npcs:
		check(int(a["level"])==1 and int(a["vip"])==0 and int(a["donated"])==0,"everyone starts level1")
		baseline[a["id"]]=revenue_snapshot(a)
		first_wallets+=int(a["initial_budget"])
		if int(a["initial_budget"])>0:donors+=1;check(int(a["weekly_income"])>0,"paid profile has finite personal allowance")
		else:check(int(a["weekly_income"])==0,"F2P has no income")
		if a["mode"]=="whale":whale_max=maxi(whale_max,int(a["weekly_income"]))
	pause_actors(game)
	# Only the finance queue is due. These are real 7-day season boundaries,
	# deliberately isolate future paydays from all combat/market progression.
	game.time_min=10079.99;World.tick(game,10079.99)
	for a in game.npcs:check(int(a["budget_income"])==0,"no early payday")
	pause_actors(game);game.time_min=10801.0;World.tick(game,721.01)
	var income1=0;var spent=0
	for a in game.npcs:
		check(revenue_snapshot(a)==baseline[a["id"]],"wallet payday no game resources")
		check(int(a["budget_income"])==int(a["weekly_income"]),"first authentic allowance")
		income1+=int(a["budget_income"])
		if int(a["initial_budget"])>0:
			var r=Economy.buy_crystals(a,"small")
			check(bool(r.get("ok",false)),"actual RUB purchase")
			spent+=int(a["donated"])
		baseline[a["id"]]=revenue_snapshot(a)
	pause_actors(game);game.time_min=20881.0;World.tick(game,10080.0)
	var income2=0;var ledger_total=0;var sum_wallet=0
	for a in game.npcs:
		check(revenue_snapshot(a)==baseline[a["id"]],"second payday no game resources")
		check(int(a["initial_budget"])+int(a["budget_income"])==int(a["budget"])+int(a["donated"]),"real wallet conservation")
		check(int(a["budget"])<=int(a["wallet_cap"]),"wallet cap")
		check(int(a["vip"])==Economy.vip_for_spending(int(a["donated"])),"VIP only spent RUB")
		var ledger:Array=a["wallet_income_ledger"]
		if int(a["initial_budget"])>0:
			check(ledger.size()==2 and int(ledger[1]["period"])==int(ledger[0]["period"])+1,"two distinct real payday receipts")
			for entry in ledger:ledger_total+=int(entry["amount"])
			var duplicate=Economy.credit_virtual_budget(a,int(ledger[-1]["period"]),int(a["weekly_income"]),int(a["wallet_cap"]))
			check(not bool(duplicate.get("ok",true)),"duplicate payday cannot mint")
		else:check(ledger.is_empty() and int(a["budget_income"])==0 and int(a["donated"])==0,"F2P never replenished")
		income2+=int(a["budget_income"]);sum_wallet+=int(a["budget"])
	check(ledger_total==income2 and first_wallets+income2==sum_wallet+spent,"aggregate budget ledger")
	check(game.season_state["history"].size()==2 and game.season_state["history"][0]["matches"]==0 and game.season_state["history"][1]["matches"]==0,"no fabricated season matches")
	print("FINANCE seed=",seed_value," donors=",donors," initial=",first_wallets," weekly=",income1," total_income=",income2," spent=",spent," remaining=",sum_wallet," max_whale_weekly=",whale_max," exact_receipts=true")
	game.free()
func actual_behavior(seed_value:int)->void:
	var game=GameScript.new();game.save_enabled=false;game.create_character("Проверка жизни",0,"warrior","Рубеж","f2p",seed_value)
	game.offline_catchup_active=true
	for i in 120:game.advance_minutes(1)
	var group:Dictionary={"f2p":{"n":0,"levels":0,"spend":0,"pve":0,"pvp":0,"power":0,"crystals":0},"paid":{"n":0,"levels":0,"spend":0,"pve":0,"pvp":0,"power":0,"crystals":0}}
	for a in game.npcs:
		var tag="f2p" if int(a["initial_budget"])==0 else "paid";var g:Dictionary=group[tag]
		g["n"]+=1;g["levels"]+=int(a["level"]);g["spend"]+=int(a["donated"]);g["pve"]+=int(a["metrics"].get("pve_attempts",0));g["pvp"]+=int(a["metrics"].get("pvp_matches",0));g["power"]+=Combat.power(a);g["crystals"]+=int(a["crystals"])
		check(int(a["initial_budget"])==int(a["budget"])+int(a["donated"]),"first 2h no premature mint")
		check(float(a["burnout"])>=0.0 and float(a["burnout"])<=1.0,"valid burnout burden")
		if tag=="f2p":check(int(a["donated"])==0,"F2P no spending")
	check(group["paid"]["spend"]>0 and group["paid"]["pve"]>0 and group["f2p"]["pve"]>0,"actual paid and F2P combat")
	print("ACTUAL_120 seed=",seed_value," ",group)
	game.free()
func burnout_causality()->void:
	var game=GameScript.new();game.save_enabled=false;game.create_character("Проверка жизни",0,"warrior","Рубеж","f2p",314159)
	var fragile:Dictionary=game.npcs[0];var stable:Dictionary=game.npcs[1];var casual:Dictionary=game.npcs[2]
	fragile["resilience"]=0.22;stable["resilience"]=0.95;casual["resilience"]=0.22
	for a in [fragile,stable,casual]:a["burnout_updated_at"]=0.0
	# Controlled workload evidence, not the live simulation: same heavy online
	# minutes for two actors, third little play. Actual fight counters here
	# intentionally zero, proving prolonged presence alone causes overload.
	var break_found=false
	for d in range(1,8):
		game.time_min=float((d-1)*1440+600)
		Burnout.update(game,fragile,true);Burnout.update(game,stable,true);Burnout.update(game,casual,false)
		if Burnout.should_break(game,fragile):break_found=true
		game.time_min=float(d*1440)
		Burnout.update(game,fragile,false);Burnout.update(game,stable,false);Burnout.update(game,casual,false)
	check(break_found,"repeated real elapsed overload can cause long break")
	check(float(fragile["burnout_peak"])>float(stable["burnout_peak"])+0.40 and float(casual["burnout_peak"])==0.0,"individual resilience and actual activity distinguish pressure")
	var before=float(fragile["burnout"]);game.time_min+=4320.0;Burnout.update(game,fragile,false)
	check(float(fragile["burnout"])<before,"actual long rest heals overload")
	check(int(fragile["rating"])==1000 and int(stable["rating"])==1000 and int(fragile["level"])==1,"burnout never adjusts Elo or levels")
	print("BURNOUT fragile_peak=",fragile["burnout_peak"]," stable_peak=",stable["burnout_peak"]," inactive_peak=",casual["burnout_peak"]," breaks=",fragile["burnout_breaks"]," rest_from=",before," rest_to=",fragile["burnout"])
	game.free()
func _initialize()->void:
	for seed_value in [42,740211]:economy_weeks(seed_value)
	for seed_value in [42,740211]:actual_behavior(seed_value)
	burnout_causality()
	print("WORLD_LIFE ","PASS" if fails.is_empty() else "FAIL"," failures=",fails.size())
	quit(0 if fails.is_empty() else 1)
