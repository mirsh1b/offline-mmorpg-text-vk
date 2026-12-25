extends SceneTree
const Economy=preload("res://scripts/economy.gd")
const Auction=preload("res://scripts/auction.gd")
const GameScript=preload("res://scripts/game.gd")
var failures:int=0
func check(ok:bool,msg:String)->void:
	if not ok:failures+=1;printerr("FAIL ",msg)
func _loot(g,a:Dictionary)->Dictionary:
	return Economy.grant_rewards(a,0,0,{"chance":1.0,"tier":10,"weights":[0,0,100,0,0,0],"slot":"ring","source":"QA"},g.rng)["items"][0]
func _sale(g,s:Dictionary,b:Dictionary,item:Dictionary,price:int)->bool:
	var post:=Auction.list_item(g,s,str(item["id"]),price,price,180)
	return post.get("ok",false) and Auction.buy_now(g,b,str(post["id"])).get("ok",false)
func _initialize()->void:
	var g=GameScript.new()
	g.save_enabled=false
	g.save_path="user://auction_market_%d.save"%OS.get_process_id()
	check(g.create_character("MarketQA",0,"mage","QA","f2p",28114)["ok"],"actual server")
	var p:Dictionary=g.player
	var a:Dictionary=g.npcs[0]
	var b:Dictionary=g.npcs[1]
	for actor in [p,a,b]:actor["gold"]=50000
	var item:=_loot(g,p)
	check(Auction.market_insights(g,item)["count"]==0 and Auction.market_insights(g,item)["source"]=="base","no fake price data")
	check(_sale(g,p,a,item,200),"first real comparable transaction")
	check(not Auction.list_item(g,a,str(item["id"]),900,900,180)["ok"],"instant resale cooldown")
	g.time_min+=61.0
	var second:=_loot(g,p)
	check(_sale(g,p,b,second,400),"second real comparable transaction")
	var insight:=Auction.market_insights(g,item)
	check(insight["count"]==2 and insight["median"]==300 and insight["low"]==200 and insight["high"]==400 and insight["last_price"]==400,"actual median/range/last/count")
	check(_sale(g,a,b,item,900),"legitimate resale after cooldown")
	check(Auction.market_insights(g,item)["count"]==2,"same physical item rapid resale excluded from analytics")
	var third:=_loot(g,p)
	check(_sale(g,p,b,third,1000),"actual repeated pair transaction")
	check(Auction.history(g).size()==4 and Auction.market_insights(g,item)["count"]==2,"all actual history kept; repeated pair sample cannot inflate median")
	var unsold:=_loot(g,p)
	check(Auction.list_item(g,p,str(unsold["id"]),999999,999999,180)["ok"],"real untraded ask")
	check(Auction.market_insights(g,item)["median"]==300,"asking price not market data")
	g.save_enabled=true
	var before:Dictionary=g.auction_state.duplicate(true)
	check(g.save_game() and g.load_game(false) and g.auction_state==before,"durable analytical receipts save")
	g.time_min+=8.0*1440.0
	var old:=Auction.market_insights(g,item)
	check(old["count"]==0 and old["source"]=="base" and old["median"]==0,"old sales expire from recent estimates")
	g.reset_game()
	g.free()
	print("AUCTION MARKET ", "PASS" if failures==0 else "FAIL"," failures=",failures)
	quit(failures)
