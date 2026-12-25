extends RefCounted
## Discretionary virtual real-world money. Never directly awards in-game
## currency, VIP, equipment or experience. Economy shop purchases remain the
## sole way to convert a resident's own imaginary RUB into crystals.
const Economy=preload("res://scripts/economy.gd")
const WEEK=10080.0
const LEDGER_LIMIT=104

static func ensure(a:Dictionary,now:float)->void:
	if str(a.get("id",""))=="player":return
	if not a.has("initial_budget"):
		a["initial_budget"]=maxi(0,int(a.get("budget",0))+int(a.get("donated",0))-int(a.get("budget_income",0)))
	if not a.has("budget_income"):a["budget_income"]=0
	if a.has("weekly_income") and a.has("next_income_min"):
		return
	var mode=str(a.get("mode",a.get("budget_mode","f2p")))
	var initial=maxi(0,int(a["initial_budget"]))
	var rng=RandomNumberGenerator.new()
	rng.seed=int(hash(str(a.get("id",""))+":"+str(a.get("nick",""))+":weekly_wallet"))
	var allowance=0
	if initial>0 and mode!="f2p":
		match mode:
			"small":allowance=clampi(roundi(initial*rng.randf_range(0.13,0.36)/100.0)*100,100,1800)
			"medium":allowance=clampi(roundi(initial*rng.randf_range(0.16,0.35)/100.0)*100,1000,8000)
			"whale":allowance=clampi(roundi(initial*rng.randf_range(0.10,0.24)/500.0)*500,4000,60000)
			_:allowance=0
	a["weekly_income"]=allowance
	a["wallet_cap"]=mini(Economy.MAX_BALANCE,initial+2*allowance)
	a["wallet_income_ledger"]=a.get("wallet_income_ledger",[])
	a["wallet_income_entries"]=int(a.get("wallet_income_entries",0))
	# No backfill when migrating an existing server. A new server starts with
	# its initial finite balance, first allowance after a full week + own phase.
	var phase=rng.randf_range(0.05,720.0)
	a["wallet_income_phase"]=phase
	a["next_income_min"]=(floorf(now/WEEK)+1.0)*WEEK+phase if allowance>0 else -1.0

static func due(a:Dictionary,now:float)->bool:
	return int(a.get("weekly_income",0))>0 and float(a.get("next_income_min",-1.0))>=0.0 and float(a.get("next_income_min",INF))<=now

static func credit(game,a:Dictionary)->int:
	var now=float(game.time_min)
	if not due(a,now) or str(a.get("id",""))=="player" or int(a.get("initial_budget",0))<=0:return 0
	var period=floori(float(game.calendar_minutes())/WEEK)
	var scheduled=float(a["next_income_min"])
	# Every payday is a separate actual clock event, even while the actor is
	# logged out. A full wallet consumes that payday; no skipped backfill.
	var result:Dictionary=Economy.credit_virtual_budget(a,period,int(a["weekly_income"]),int(a["wallet_cap"]))
	a["next_income_min"]=scheduled+WEEK
	if not bool(result.get("ok",false)):return 0
	var credited=int(result.get("credited",0))
	var reason="Недельный виртуальный бюджет на развлечения" if credited>0 else "Недельный бюджет учтён: кошелёк уже у лимита"
	var ledger:Array=a.get("wallet_income_ledger",[])
	ledger.append({"time":now,"time_min":now,"calendar":float(game.calendar_minutes()),"period":period,"allowance":int(a["weekly_income"]),"amount":credited,"reason":reason,"remaining":int(a["budget"]),"cap":int(a["wallet_cap"])})
	while ledger.size()>LEDGER_LIMIT:ledger.pop_front()
	a["wallet_income_ledger"]=ledger
	a["wallet_income_entries"]=int(a.get("wallet_income_entries",0))+1
	if credited>0:
		var memory:Array=a.get("memory",[])
		memory.append({"time":now,"time_min":now,"category":"Бюджет","text":"Недельное виртуальное пособие +%d ₽; остаток %d ₽. Кристаллы ещё не куплены."%[credited,int(a["budget"])]})
		while memory.size()>60:memory.pop_front()
		a["memory"]=memory
		# An actual new allowance can make a new VIP goal affordable. It does
		# not grant that VIP; spending remains an independent future decision.
		var current=int(a.get("vip",0))
		var affordable=Economy.vip_for_spending(int(a.get("donated",0))+int(a["budget"]))
		var ambition=float(a.get("identity",{}).get("ambition",0.5))
		var propensity=float(a.get("profile",{}).get("donation",0.0))*float(a.get("season",{}).get("donation_mult",1.0))
		if affordable>current and int(a.get("vip_goal",0))<=current and game.rng.randf()<clampf(ambition*propensity*0.75,0.0,0.85):
			a["vip_goal"]=mini(affordable,current+1)
	return credited
