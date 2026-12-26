extends SceneTree
## Isolated XDG required. Corrupt only fresh test copies, never the source save.
const GameScript=preload("res://scripts/game.gd")
var failures:=0

func _initialize()->void:call_deferred("_run")

func check(ok:bool,label:String)->void:
	if ok:print("PASS ",label)
	else:push_error("FAIL "+label);failures+=1

func _raw(path:String,data:Dictionary)->bool:
	var f:=FileAccess.open(path,FileAccess.WRITE)
	if f==null:return false
	f.store_var(data,false);f.flush();return f.get_error()==OK

func _reject_copy(game:Node,path:String,data:Dictionary,expected_player:Dictionary,expected_npcs:Array)->void:
	check(_raw(path,data),"write only malformed QA copy "+path)
	var digest:=FileAccess.get_sha256(path)
	game.save_path=path
	check(not game.load_game(false),"reject invalid restore "+path)
	check(game.player==expected_player and game.npcs==expected_npcs,"live state unchanged on rejection "+path)
	check(not game.save_game() and not game.request_save() and FileAccess.get_sha256(path)==digest,"blocked sync/async preserves malformed original "+path)

func _run()->void:
	var game:Node=root.get_node("Game");game.set_process(false)
	var prefix:="user://save_guard_%d"%OS.get_process_id()
	var good:=prefix+".save";game.save_path=good
	check(game.create_character("QA06 guard",0,"warrior","QA06 ownership","f2p",5193781).get("saved",false),"actual baseline save")
	if game.player.is_empty():quit(1);return
	game.set_speed(0)
	var opened:Dictionary=game.open_pack("free",1)
	check(bool(opened.get("ok",false)),"actual free pack")
	if not bool(opened.get("ok",false)):quit(1);return
	var offered:String=str(opened["items"][0]["id"])
	check(bool(game.auction_list(offered,10,0,60).get("ok",false)),"actual unique escrow item")
	# History may legitimately reference the same owned item, and must not
	# be treated as an extra owned copy by the validation pass.
	game.add_event("QA","Historical gear reference",{"items":[game.player["equipment"]["weapon"].duplicate(true)]})
	check(game.save_game() and game.load_game(false),"valid ownership plus historical item reference loads intact")
	var baseline:Dictionary=game._read_save_data(good)
	var expected_player:Dictionary=game.player.duplicate(true);var expected_npcs:Array=game.npcs.duplicate(true)
	var item:Dictionary=baseline["player"]["equipment"]["weapon"]
	var bad:Dictionary=baseline.duplicate(true)
	bad["player"]["inventory"].append(item.duplicate(true))
	_reject_copy(game,prefix+"_duplicate_worn.save",bad,expected_player,expected_npcs)
	var gold_before:int=game.player["gold"]
	check(not bool(game.sell(str(item["id"])).get("ok",false)) and int(game.player["gold"])==gold_before and game.player["equipment"]["weapon"]["id"]==item["id"],"rejected worn duplicate cannot be sold for profit")
	bad=baseline.duplicate(true)
	bad["npcs"][0]["inventory"].append(item.duplicate(true))
	_reject_copy(game,prefix+"_duplicate_other_owner.save",bad,expected_player,expected_npcs)
	bad=baseline.duplicate(true)
	bad["player"]["inventory"].append(bad["auction_state"]["listings"][0]["item"].duplicate(true))
	_reject_copy(game,prefix+"_duplicate_escrow.save",bad,expected_player,expected_npcs)
	bad=baseline.duplicate(true)
	if not bad["guilds"].is_empty():
		bad["guilds"][0]["bank"].append(item.duplicate(true))
		_reject_copy(game,prefix+"_duplicate_bank.save",bad,expected_player,expected_npcs)
	bad=baseline.duplicate(true);bad["events"]=[42]
	_reject_copy(game,prefix+"_events_int.save",bad,expected_player,expected_npcs)
	game.save_path=good
	check(game.load_game(false),"valid source remains loadable after rejects")
	var digest:=FileAccess.get_sha256(good)
	# A second writable session must be rejected even through a path alias.
	var alias_path:=ProjectSettings.globalize_path(good).get_base_dir()+"/./"+good.get_file()
	var other:=GameScript.new();other.save_path=alias_path
	check(not other.load_game(false) and other.player.is_empty(),"second writable instance blocked at load")
	check(not bool(other.claim_daily().get("ok",false)) and not bool(other.open_pack("free",1).get("ok",false)),"blocked instance cannot claim economy rewards")
	other.reset_game()
	check(not other.save_game() and not other.request_save() and FileAccess.get_sha256(good)==digest,"blocked second writer cannot reset or commit file")
	other.save_enabled=false
	check(other.load_game(false) and other.player==game.player,"explicit read-only inspection remains supported")
	check(not other.save_game(),"read-only instance cannot write")
	other.free()
	check(game.claim_daily().get("ok",false) and FileAccess.get_sha256(good)!=digest,"owner still performs durable economy transaction")
	game.save_enabled=false
	print("SAVE INTEGRITY GUARD FAILURES=",failures)
	quit(0 if failures==0 else 1)
