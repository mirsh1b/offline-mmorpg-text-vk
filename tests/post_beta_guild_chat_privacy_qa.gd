extends SceneTree
## Actual synthetic Game, ordinary existing Guild membership and real chat
## source methods. No user save, no cadence/rate changes in production.
const S=preload("res://scripts/activity_scheduler.gd")
const G=preload("res://scripts/guilds.gd")
const C=preload("res://scripts/world_chat.gd")
const D=preload("res://scripts/world_dialogue.gd")
const W=preload("res://scripts/activity_combat_worker.gd")
var game:Node
var checks:=0
var failures:=0
func _initialize()->void:_run.call_deferred()
func check(ok:bool,label:String)->bool:
	checks+=1
	if not ok:failures+=1;printerr("FAIL ",label)
	return ok
func advance(ms:int)->bool:
	var result:Dictionary=game.activity_process_due_until(ms)
	return check(result.get("ok",false),"actual canonical due "+str(ms)+" "+str(result.get("error","")))
func settle(t:Dictionary,what:String)->bool:
	if not check(t.get("ok",false) and t.get("pending",false),what+" real Scheduler reservation"):return false
	var id:String=t["job_id"];var job:Dictionary=S.job(game,id)
	var completed:bool=advance(int(job["end_ms"]))
	return check(completed and S.job(game,id).is_empty() and game.activity_data["receipts"].back()["id"]==id,what+" actual committed receipt")
func actual_row(guild_id:String,speaker_id:String)->Dictionary:
	# A controlled QA source reports the real roster size and current clock.
	# Force one valid speaker opportunity in the fixture, not a balance/rate
	# change to production. Existing WorldChat.say emits the real stored row.
	var actor:Dictionary=game.get_actor(speaker_id)
	actor["online"]=true;actor["session_end"]=game.time_min+120.0
	actor["profile"]["sociability"]=1.0;actor["identity"]["chat_style"]="Спокойный"
	var guild:Dictionary=G.guild_of(game,actor)
	var before:Array=game.chat.duplicate()
	C.say(game,actor,"В нашей гильдии %d участников; игровая минута %.2f."%[guild["members"].size(),game.time_min],1.0,"Гильдия",{"kind":"plan","focus":"Гильдия"})
	if not check(game.chat.size()==before.size()+1,"actual private row emitted exactly once"):return {}
	var row:Dictionary=game.chat.back()
	if not check(row["actor_id"]==speaker_id and row["channel"]=="Гильдия" and row["guild_id"]==guild_id and row.get("guild_audience_tenure",{}).has(speaker_id),"real source speaker/current guild tenure captured"):return {}
	return row.duplicate(true)
func raw(path:String,data:Dictionary)->bool:
	var f:=FileAccess.open(path,FileAccess.WRITE)
	if f==null:return false
	f.store_var(data,false);f.flush();var result:bool=f.get_error()==OK;f.close();return result
func _run()->void:
	game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_enabled=false
	var good:String="user://post_beta_chat_privacy_%d.save"%OS.get_process_id()
	game.save_path=good
	if not check(game.create_character("QA приватность",0,"warrior","QA гильдия","f2p",809217).get("ok",false) and game.npcs.size()==1000,"actual synthetic 1000 NPC world"):quit(1);return
	game.set_speed(0)
	var guild:Dictionary={}
	for candidate in game.guilds:
		if bool(candidate.get("open",false)) and int(candidate.get("min_level",1))<=int(game.player["level"]) and G.capacity(candidate)>=4 and candidate["members"].size()<G.capacity(candidate):
			guild=candidate;break
	if not check(not guild.is_empty() and game.player.get("guild_id","")=="","actual available open existing guild and non-member player"):quit(1);return
	var guild_id:String=guild["id"]
	# Fresh production guilds have one real NPC founder. Populate through
	# actual canonical open-guild applications, never edit roster membership.
	for actor in game.npcs:
		if guild["members"].size()>=3:break
		if not str(actor.get("guild_id","")).is_empty() or int(actor.get("level",1))<int(guild.get("min_level",1)):continue
		actor["online"]=true;actor["energy"]=100.0;actor["energy_time"]=game.time_min;actor["session_end"]=game.time_min+120.0
		S.transition_presence(game,str(actor["id"]),true)
		if not settle(G.apply(game,actor,guild_id),"actual NPC open-guild join"):quit(1);return
	if not check(guild["members"].size()>=3 and guild["members"].size()<G.capacity(guild),"actual founder and recruited NPC members"):quit(1);return
	var ids:Array=guild["members"].slice(0,3)
	var before_join:Dictionary=actual_row(guild_id,ids[0])
	if before_join.is_empty():quit(1);return
	check(not before_join["guild_audience_tenure"].has("player") and not game.chat_entry_visible(before_join,"Гильдия") and not game.chat_entry_visible(before_join,"Мир"),"prejoin private actual row inaccessible")
	var before:String=W.digest([game.player,game.activity_data,game.rng.state,game.chat])
	check(game.chat_replies("Мир",ids[0],before_join).is_empty(),"actual private row replay into public channel rejected")
	var forged:Dictionary=before_join.duplicate(true);forged["channel"]="Мир";forged.erase("guild_audience_tenure")
	check(game.chat_replies("Мир",ids[0],forged).is_empty() and not game.chat_reply("build",ids[0],"Мир",forged).get("ok",false),"stripped actual private source cannot create public reply")
	check(W.digest([game.player,game.activity_data,game.rng.state,game.chat])==before,"privacy reads/rejection consume no RNG or action")
	game.save_enabled=true
	if not settle(game.guild_apply(guild_id),"join actual existing open guild"):quit(1);return
	check(not game.chat_entry_visible(before_join,"Гильдия"),"joining cannot read genuine earlier private row")
	check(advance(S.now_ms(game)+12000),"advance existing per-guild primary floor")
	var allowed_row:Dictionary=actual_row(guild_id,ids[1])
	if allowed_row.is_empty():quit(1);return
	var joined_at:float=float(game.player["guild_joined_at"])
	check(allowed_row["guild_audience_tenure"].get("player")==joined_at and game.chat_entry_visible(allowed_row,"Гильдия"),"actual source roster/current continuous tenure permits same guild read")
	var legacy:Dictionary=allowed_row.duplicate(true);legacy.erase("guild_audience_tenure")
	check(game.chat_entry_visible(legacy,"Гильдия"),"structural old metadata-absent row with proven uninterrupted tenure may be read")
	var typed_audience:Dictionary=D._audience(game,"player",ids[1],"guild")
	check(D.allowed(game,"player",typed_audience,"player",ids[1]),"actual guild roster authorizes captured typed audience")
	check(not game.chat_entry_visible(allowed_row,"Мир") and game.chat_replies("Мир",ids[1],allowed_row).is_empty(),"even actual current member cannot replay private source into public")
	var options:Array=game.chat_replies("Гильдия",ids[1],allowed_row)
	var valid_reply:bool=false
	for option in options:
		if option["id"]=="build" and option.get("enabled",false):valid_reply=true
	check(valid_reply,"legitimate existing sourced private reply available")
	var count_before:int=game.chat.size();var gold:int=game.player["gold"];var xp:int=game.player["xp"]
	check(settle(game.chat_reply("build",ids[1],"Гильдия",allowed_row),"legitimate private actual reply"),"actual original private reply remains possible")
	check(game.chat.size()==count_before+2 and game.chat.back()["channel"]=="Гильдия" and game.chat.back().get("guild_audience_tenure",{}).has("player") and game.player["gold"]==gold and game.player["xp"]==xp,"actual private reply emitted in intended guild only, no reward")
	check(game.save_game() and game.load_game(false) and game.chat_entry_visible(allowed_row,"Гильдия"),"actual audience captured durably, exact retained row visible after reload")
	if not settle(game.guild_leave(),"leave actual guild"):quit(1);return
	check(not game.chat_entry_visible(allowed_row,"Гильдия") and game.chat_replies("Гильдия",ids[1],allowed_row).is_empty(),"former member cannot read or reply old private row")
	if not settle(game.guild_apply(guild_id),"rejoin actual same guild"):quit(1);return
	check(float(game.player["guild_joined_at"])>joined_at and not game.chat_entry_visible(allowed_row,"Гильдия") and not game.chat_entry_visible(legacy,"Гильдия"),"actual same-guild new tenure cannot read earlier captured or legacy row")
	check(not D.allowed(game,"player",typed_audience,"player",ids[1]),"typed captured audience also denies real same-guild rejoin")
	check(game.chat_replies("Гильдия",ids[1],allowed_row).is_empty() and game.chat_replies("Мир",ids[1],allowed_row).is_empty(),"actual older private source cannot be reused after rejoin in either channel")
	check(advance(S.now_ms(game)+12000),"advance existing channel floor for actual next speaker")
	var new_row:Dictionary=actual_row(guild_id,ids[2])
	if new_row.is_empty():quit(1);return
	check(game.chat_entry_visible(new_row,"Гильдия") and new_row["guild_audience_tenure"]["player"]==float(game.player["guild_joined_at"]),"current new source captures actual new tenure and visible")
	check(game.save_game() and game.load_game(false) and game.chat_entry_visible(new_row,"Гильдия") and not game.chat_entry_visible(allowed_row,"Гильдия"),"actual durable rejoin privacy survives reload")
	var saved:Dictionary=game._read_save_data(good);var malformed:Dictionary=saved.duplicate();malformed["chat"]=saved["chat"].duplicate(true)
	for row in malformed["chat"]:
		if row==new_row:
			row["guild_audience_tenure"]["player"]=float(row["time"])+1.0;break
	var bad_path:String="user://post_beta_chat_privacy_invalid_%d.save"%OS.get_process_id()
	check(raw(bad_path,malformed),"isolated malformed audience copy")
	var digest:String=FileAccess.get_sha256(bad_path);var stable:String=W.digest([game.player,game.chat,game.rng.state])
	game.save_path=bad_path
	check(not game.load_game(false) and W.digest([game.player,game.chat,game.rng.state])==stable and not game.save_game() and FileAccess.get_sha256(bad_path)==digest,"damaged audience rejected before live replacement/no overwrite")
	game.save_path=good
	check(game.load_game(false) and game.chat_entry_visible(new_row,"Гильдия") and not game.chat_entry_visible(before_join,"Гильдия"),"genuine source protected and current tenure restored")
	game.save_enabled=false
	print("POST_BETA_GUILD_CHAT_PRIVACY ",checks-failures,"/",checks," checks; failures=",failures)
	quit(failures)
