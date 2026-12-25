extends SceneTree
const Combat=preload("res://scripts/combat.gd")
const Economy=preload("res://scripts/economy.gd")

func quantiles(values:Array)->Dictionary:
	if values.is_empty():return {}
	values.sort()
	var n=values.size()
	var total=0.0
	for value in values:total+=float(value)
	return {"count":n,"mean":total/n,"p50":values[int(n*0.5)],"p95":values[mini(n-1,int(n*0.95))],"max":values[-1],"total":total}

func _initialize()->void:
	var args=OS.get_cmdline_user_args()
	var seed_value=int(args[0]) if not args.is_empty() else 20261225
	var path="user://world_soak_%d.save"%seed_value
	var file=FileAccess.open_compressed(path,FileAccess.READ,FileAccess.COMPRESSION_ZSTD)
	if file==null:
		print("SNAPSHOT_SAVE_UNAVAILABLE ",path);quit(1);return
	var data:Variant=file.get_var(false)
	if not data is Dictionary:
		print("SNAPSHOT_INVALID");quit(1);return
	var gold:Array=[];var crystals:Array=[];var f2p_gold:Array=[];var whale_gold:Array=[]
	var inv:Array=[];var memory:Array=[];var history:Array=[];var relations:Array=[];var whale_budget:Array=[];var whale_spent:Array=[]
	var budget_initial=0;var budget_left=0;var budget_spent=0;var budget_income=0;var depleted=0;var whale_depleted=0;var max_level=0;var costume_receipts=0;var cosmetic_qualifiers=0
	for actor in data["npcs"]:
		gold.append(int(actor["gold"]));crystals.append(int(actor["crystals"]));inv.append(actor.get("inventory",[]).size());memory.append(actor.get("memory",[]).size());history.append(actor.get("history",[]).size());relations.append(actor.get("relations",{}).size())
		var initial=int(actor.get("initial_budget",0));var budget=int(actor.get("budget",0));var spent=int(actor.get("donated",0))
		budget_initial+=initial;budget_left+=budget;budget_spent+=spent;budget_income+=int(actor.get("budget_income",0))
		if initial==0:f2p_gold.append(int(actor["gold"]))
		if initial>0 and budget<100:depleted+=1
		if str(actor.get("archetype",""))=="Кит":
			whale_gold.append(int(actor["gold"]));whale_budget.append(budget);whale_spent.append(spent)
			if budget<100:whale_depleted+=1
		if int(actor["level"])>=100:max_level+=1
		var receipts:Dictionary=actor.get("cosmetic_achievements",{}).get("season_receipts",{})
		costume_receipts+=receipts.size()
		for proof in receipts.values():
			if int(proof.get("rank",1001))<=100 and int(proof.get("wins",0))>=10:cosmetic_qualifiers+=1
	var guild_treasury=0;var guild_bank=0
	for guild in data.get("guilds",[]):guild_treasury+=int(guild.get("treasury",0));guild_bank+=guild.get("bank",[]).size()
	var auction:Dictionary=data.get("auction_state",{})
	var sale_prices:Array=[];var sold_by_level:Dictionary={};var escrowed=0
	for lot in auction.get("listings",[]):escrowed+=int(lot.get("highest_bid",0))
	for h in auction.get("history",[]):
		if str(h.get("status",""))!="sold":continue
		var price=int(h.get("price",0));sale_prices.append(price)
		var band=str(int(h.get("level",1))/10*10)
		if not sold_by_level.has(band):sold_by_level[band]=[]
		sold_by_level[band].append(price)
	var sales:Dictionary={}
	for band in sold_by_level:sales[band]=quantiles(sold_by_level[band])
	print("SOAK_SNAPSHOT minute=",data.get("time_min")," gold=",quantiles(gold)," crystals=",quantiles(crystals)," f2p_gold=",quantiles(f2p_gold)," whale_gold=",quantiles(whale_gold)," inventory=",quantiles(inv)," memory=",quantiles(memory)," history=",quantiles(history)," relations=",quantiles(relations))
	print("SOAK_FINANCE initial_virtual_budget=",budget_initial," actual_income=",budget_income," actual_spent=",budget_spent," remaining=",budget_left," donors_depleted=",depleted," whales_depleted=",whale_depleted," whale_budget=",quantiles(whale_budget)," whale_spent=",quantiles(whale_spent)," max_level_NPCs=",max_level," guild_treasury=",guild_treasury," guild_bank_items=",guild_bank," auction_escrow_gold=",escrowed," auction_sales=",quantiles(sale_prices)," auction_by_level=",sales," season_cosmetic_receipts=",costume_receipts," qualified=",cosmetic_qualifiers)
	var ranked:Array=data["npcs"].duplicate()
	ranked.sort_custom(func(a,b):
		if int(a["rating"])!=int(b["rating"]):return int(a["rating"])>int(b["rating"])
		if int(a["level"])!=int(b["level"]):return int(a["level"])>int(b["level"])
		return str(a["id"])<str(b["id"]))
	var examples:Array=ranked.slice(0,5)
	for actor in ranked:
		if int(actor.get("donated",0))>0:
			if actor not in examples:examples.append(actor)
			break
	for actor in ranked:
		if str(actor.get("archetype",""))=="Кит":
			if actor not in examples:examples.append(actor)
			break
	var strongest:Dictionary={};var strongest_whale:Dictionary={};var top_power=-1;var whale_power=-1
	for actor in ranked:
		var power=Combat.power(actor)
		if power>top_power:top_power=power;strongest=actor
		if str(actor.get("archetype",""))=="Кит" and power>whale_power:whale_power=power;strongest_whale=actor
	for actor in [strongest,strongest_whale]:
		if not actor.is_empty() and actor not in examples:examples.append(actor)
	for actor in examples:
		var build:Array=[]
		for item in actor.get("equipment",{}).values():build.append({"name":item.get("name",""),"rarity":item.get("rarity",0),"level":item.get("level",1),"upgrade":item.get("upgrade",0),"set":item.get("set_id","")})
		print("SOAK_LEADER ",actor["nick"]," class=",actor["class_id"]," type=",actor.get("archetype","")," level=",actor["level"]," rating=",actor["rating"]," power=",Combat.power(actor)," GS=",Economy.gear_score(actor)," stability=",actor.get("identity",{}).get("stability",0)," build_focus=",actor.get("identity",{}).get("build_focus","")," playtime=",actor.get("playtime_min",0)," wins=",actor.get("wins",0)," losses=",actor.get("losses",0)," donated=",actor["donated"]," income=",actor.get("budget_income",0)," burnout=",actor.get("burnout",0)," metrics=",actor.get("metrics",{})," equipment=",build)
	quit()
