extends SceneTree

const GameScript=preload("res://scripts/game.gd")
const World=preload("res://scripts/world.gd")
const Combat=preload("res://scripts/combat.gd")
const Economy=preload("res://scripts/economy.gd")
const Auction=preload("res://scripts/auction.gd")
const Seasons=preload("res://scripts/world_seasons.gd")
var fails:Array=[]
func check(ok:bool,msg:String)->void:
	if not ok:fails.append(msg);print("FAIL ",msg)
func _initialize()->void:
	var game=GameScript.new()
	game.save_enabled=false
	game.create_character("Социальный тест",0,"warrior","Рубеж","f2p",5193781)
	var before_rng=game.rng.state
	var options:Array=game.chat_replies("Мир")
	check(game.rng.state==before_rng,"UI requesting options does not change RNG")
	check(not options.is_empty(),"actual online speaker")
	if options.is_empty():quit(1);return
	var target_id=str(options[0].get("target_id",""))
	var target:Dictionary=game.get_actor(target_id)
	check(not target.is_empty() and bool(target.get("online",false)),"option target real online")
	var chat_before=game.chat.size()
	var before_gold=int(game.player["gold"])
	var before_xp=int(game.player["xp"])
	var greeting:Dictionary=game.chat_reply("greet",target_id,"Мир")
	check(bool(greeting.get("ok",false)) and game.chat.size()==chat_before+2,"context reply + actual NPC response")
	check(bool(greeting.get("relation_changed",false)) and target.get("relations",{}).has("player"),"relation stored on real NPC")
	check(int(game.player["gold"])==before_gold and int(game.player["xp"])==before_xp,"chat no synthetic reward")
	var refused:Dictionary=game.chat_reply("greet",target_id,"Мир")
	check(not bool(refused.get("ok",false)),"chat cooldown")
	game.advance_minutes(1)
	var build:Dictionary=game.chat_reply("build",target_id,"Мир")
	check(bool(build.get("ok",false)) and not bool(build.get("relation_changed",true)),"new factual response without farming relationship")
	var count=game.chat.size()
	game.chat_send("fake free input","Мир")
	check(game.chat.size()==count,"no free text user channel")
	var fabricated={"time":game.time_min,"text":"never happened","actor_id":target_id,"context":{"kind":"loot"}}
	var fake_options=game.chat_replies("Мир",target_id,fabricated)
	var ids:Array=[]
	for o in fake_options:ids.append(o["id"])
	check(not ids.has("loot"),"fabricated contextual reward rejected")
	# A real generated item in a controlled test fixture proves string context
	# support; the live game itself only obtains such items via actual rolls.
	var item=Economy.generate_item(1,[0,0,0,0,100,0],game.rng,"Тестовая награда")
	Economy.assign_reward_item(target,item)
	game.notify_reward(target,{"items":[item]})
	var event=game.events[-1]
	var legit=game.chat_replies("Мир",target_id,event)
	var legit_ids:Array=[]
	for o in legit:legit_ids.append(o["id"])
	check(legit_ids.has("loot"),"actual rare loot context enables congratulations")
	var unrelated:Dictionary={}
	for npc in game.npcs:
		if bool(npc.get("online",false)) and str(npc["id"])!=target_id:unrelated=npc;break
	if not unrelated.is_empty():
		var mismatch=game.chat_replies("Мир",str(unrelated["id"]),event)
		var other_ids:Array=[]
		for option in mismatch:other_ids.append(option["id"])
		check(not other_ids.has("loot"),"another player's real loot cannot be falsely attributed")
	var item_id=str(item.get("id",""))
	var listed=Auction.list_item(game,target,item_id,20,40,180)
	check(bool(listed.get("ok",false)),"actual test NPC posts authentic lot")
	var trade_options=game.chat_replies("Торговля",target_id,{})
	var trade_label=""
	for o in trade_options:
		if o["id"]=="trade":trade_label=str(o["label"])
	check(str(item.get("name","")) in trade_label,"trade reply refers to actual listing")
	var a:Dictionary=game.player
	var b:Dictionary=target
	var res:Dictionary=Combat.fight(a,b,game.rng,false)
	var first=World.apply_arena_result(game,a,b,res)
	check(bool(first.get("ok",false)) and bool(first.get("arena_applied",false)),"actual combat result applied")
	var before=a.duplicate(true)
	var opponent_before=b.duplicate(true)
	World.apply_arena_result(game,a,b,res)
	check(a==before and b==opponent_before,"manual result idempotent")
	var surrendered={"winner":1,"forfeit":true,"a":{"id":a["id"]},"b":{"id":b["id"]}}
	var wallet=int(a["gold"])
	var xp=int(a["xp"])
	var sr=World.apply_arena_result(game,a,b,surrendered)
	check(bool(sr.get("ok",false)) and int(a["gold"])==wallet and int(a["xp"])==xp,"forfeit no consolation exploit")
	# Controlled short first season tests pure rollover with real prior results:
	# no combat is simulated or fabricated during the boundary itself.
	var career_before={"rating":a["rating"],"wins":a["wins"],"losses":a["losses"],"level":a["level"],"xp":a["xp"],"gold":a["gold"],"equipment":a["equipment"].duplicate(true)}
	var old_season_matches=int(a["season"]["wins"])+int(a["season"]["losses"])
	game.season_state["end"]=float(game.time_min)+0.01
	var rolled=Seasons.roll_to(game,float(game.time_min)+0.01)
	check(rolled and int(game.season_state["index"])==1 and game.season_state["history"].size()==1,"season rollover archive")
	check(int(a["season"]["rating"])==1000 and int(a["season"]["wins"])==0 and int(a["season"]["losses"])==0,"new season own actual fresh ledger")
	var archive:Dictionary=a["season_history"][-1]
	check(int(archive["wins"])+int(archive["losses"])==old_season_matches and int(archive.get("rank",0))>0,"actual season actor match/rank history")
	var proof:Dictionary=a.get("cosmetic_achievements",{}).get("season_receipts",{}).get("0",{})
	check(int(proof.get("rank",-1))==int(archive["rank"]) and int(proof.get("wins",-1))==int(archive["wins"]),"immutable cosmetic proof is actual final standings")
	for key in career_before: check(a[key]==career_before[key],"rollover preserves career "+key)
	print("WORLD_SOCIAL ","PASS" if fails.is_empty() else "FAIL"," failures=",fails.size()," quick_target=",target["nick"]," chat_count=",game.chat.size()," relation=",target.get("relations",{}).get("player",{}))
	game.free()
	quit(0 if fails.is_empty() else 1)
