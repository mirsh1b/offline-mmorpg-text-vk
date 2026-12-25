extends SceneTree
const GameScript=preload("res://scripts/game.gd")
const Party=preload("res://scripts/parties.gd")
const Economy=preload("res://scripts/economy.gd")
const World=preload("res://scripts/world.gd")
var fails:Array=[]
func check(ok:bool,what:String)->void:
	if not ok:fails.append(what);print("FAIL ",what)
func _initialize()->void:
	var game=GameScript.new();game.save_enabled=false;game.create_character("QA разговор",0,"mage","Рубеж","f2p",674311)
	var a:Dictionary=game.npcs[3];var b:Dictionary=game.npcs[7]
	for npc in [a,b]:
		npc["online"]=true;npc["level"]=5;npc["session_end"]=20000.0;npc["fatigue"]=0.0
		for slot in Economy.SLOTS:npc["equipment"][slot]=Economy.generate_item(5,[0,80,20,0,0,0],game.rng,"QA",slot,str(npc["class_id"]))
	var made=Party.create(game,game.player,"QA combat chat",true,3)
	check(bool(made.get("ok",false)),"actual party created")
	var p:Dictionary=made.get("party",{})
	if p.is_empty():quit(1);return
	for npc in [a,b]:
		check(Party.invite(game,game.player,str(npc["id"]))["ok"],"NPC invitation")
		check(Party.respond_invite(game,npc,str(p["id"]),true)["ok"],"NPC actual acceptance")
	check(Party.set_goal(game,game.player,0,1,"normal",3,true)["ok"],"real allowed dungeon")
	var reports=0;var match_board:Dictionary={};var selected:Dictionary={}
	for d in range(10):
		game.time_min=float(d*1440);var before=game.chat.size()
		for npc in [a,b]:npc["session_end"]=game.time_min+120.0
		var battle=Party.run_dungeon(game,game.player,0,1)
		check(bool(battle.get("ok",false)) and bool(battle.get("stats_recorded",false)),"actual settled party stats")
		var receipts:Dictionary={}
		for row in battle.get("scoreboard",[]):receipts[row["id"]]=row
		if receipts.is_empty():continue
		for msg in game.chat.slice(before):
			var ctx:Variant=msg.get("context",{})
			if not ctx is Dictionary or str(ctx.get("kind",""))!="combat_report":continue
			reports+=1;selected=msg;match_board=receipts
			check(receipts.has(str(msg["actor_id"])) and str(msg["actor_id"])!="player","actual participant NPC speaker")
			check(receipts.has(str(ctx["target_id"])),"actual praise target")
			var row:Dictionary=receipts.get(str(ctx["target_id"]),{})
			check(int(ctx["value"])==int(row.get(str(ctx["metric"]),-1)),"exact authoritative displayed metric")
			check(bool(ctx["won"])==(int(battle["winner"])==int(ctx["side"])),"actual outcome")
			for key in ctx["stats"]:check(int(ctx["stats"][key])==int(row.get(key,-1)),"exact contribution "+key)
		if reports>=2:break
	check(reports>0,"actual group combat generated meaningful discussion")
	if not selected.is_empty():
		var id=str(selected["actor_id"]);var options=game.chat_replies(str(selected["channel"]),id,selected)
		var has_report=false
		for o in options:
			if o["id"]=="combat_report":has_report=true
		check(has_report,"actual contextual quick reply")
		var reply=game.chat_reply("combat_report",id,str(selected["channel"]),selected)
		check(bool(reply.get("ok",false)),"actual quick result")
		print("GROUP_CHAT sample=",selected["text"]," | ",reply.get("reply",""))
	print("GROUP_CHAT ","PASS" if fails.is_empty() else "FAIL"," reports=",reports," failures=",fails.size())
	game.free();quit(0 if fails.is_empty() else 1)
