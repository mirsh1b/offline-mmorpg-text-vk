extends SceneTree
const Auction = preload("res://scripts/auction.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if ok: print("PASS ",message)
	else:
		push_error("FAIL "+message)
		failures+=1

func _run() -> void:
	var game:Node = root.get_node("Game")
	game.set_process(false)
	game.save_path="user://offline_market_summary.save"
	if FileAccess.file_exists(game.save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(game.save_path))
	game.reset_game()
	check(bool(game.create_character("Торговец",0,"mage","Тест рынка", "f2p", 5193781).get("saved",false)),"real server")
	var opened:Dictionary=game.open_pack("free",1)
	check(bool(opened.get("ok",false)),"actual free chest")
	var item_id:=str(opened["items"][0]["id"])
	var lot:Dictionary=game.auction_list(item_id,10,0,60)
	check(bool(lot.get("ok",false)),"actual escrow listing")
	var bidder:Dictionary={}
	for npc:Dictionary in game.npcs:
		if int(npc.get("gold",0))>=10:
			bidder=npc
			break
	check(bool(Auction.bid(game,bidder,str(lot["id"]),10).get("ok",false)),"actual bidder escrow")
	var before_gold:int=game.player["gold"]
	var before_xp:int=game.player["xp"]
	var before_rating:int=game.player["rating"]
	check(game.save_game(Time.get_unix_time_from_system()-61.0*60.0),"age save")
	check(game.load_game(true,false),"offline actual market simulation")
	check(int(game.offline_summary.get("player_market_sales",0))>=1,"actual offline sale in summary")
	check(not game.offline_summary.get("player_market_events",[]).is_empty(),"real sale history preserved")
	check(int(game.player["gold"])>before_gold and int(game.offline_summary.get("player_gold_delta",0))==int(game.player["gold"])-before_gold,"only legitimate market proceeds")
	check(int(game.player["xp"])==before_xp and int(game.player["rating"])==before_rating,"no fabricated combat XP/rating")
	game.save_enabled=false
	print("OFFLINE MARKET SUMMARY FAILURES=",failures)
	quit(0 if failures==0 else 1)
