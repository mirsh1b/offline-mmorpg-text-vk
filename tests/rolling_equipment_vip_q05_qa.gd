extends "res://tests/frontier_market_bag_logic_q01_qa.gd"
## Same actual small-wallet purchase trajectory before and after the UX patch.
## No assigned VIP/spending, no simulated unlock, no payments outside the game.
var baseline:=false
func _offer(id:String)->Dictionary:
	for x in E.crystal_offers():
		if x.id==id:return x
	return {}
func _purchase(id:String)->String:
	var offer:Dictionary=_offer(id)
	var row:Node=tagged(ui.center,"premium_crystal_offer",id)
	var budget:int=game.player.budget;var spent:int=game.player.donated;var crystals:int=game.player.crystals
	if row==null or not await press(find_button(row,"%s ₽"%ui._fmt(offer.price)),"actual virtual bundle "+id):return ""
	var job:Dictionary=_job("buy_crystals")
	if job.is_empty() or not check(job.context.args.offer_id==id and int(job.context.args.count)==1,"actual exact buy reservation"):return ""
	if not _advance(int(job.end_ms)):return ""
	if not check(game.player.budget==budget-int(offer.price) and game.player.donated==spent+int(offer.price) and game.player.crystals==crystals+int(offer.crystals) and game.player.vip==E.vip_for_spending(game.player.donated) and _receipt(job.id,"buy_crystals"),"actual settled virtual wallet debit and crystal/VIP receipt"):return ""
	await frames(3);ui._close_modal()
	return job.id
func _run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg=="--size=1600x900":resolution=Vector2i(1600,900)
		if arg=="--baseline":baseline=true
		if arg.begins_with("--out="):out=arg.trim_prefix("--out=")
	label="%dx%d VIP %s"%[resolution.x,resolution.y,"BEFORE" if baseline else "AFTER"]
	game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_enabled=false
	var xdg:=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not check(xdg.is_absolute_path() and OS.get_user_data_dir().begins_with(xdg+"/") and game.player.is_empty() and not FileAccess.file_exists(game.save_path),"fresh isolated user data root"):_end();return
	if not out.is_empty() and not check(DisplayServer.get_name()!="headless" and out.is_absolute_path() and DirAccess.make_dir_recursive_absolute(out)==OK,"native captures only"):_end();return
	game.save_path="user://q05_vip_%d.save"%OS.get_process_id()
	if not check(game.create_character("Дозорный",0,"warrior","QA VIP","small",928137).get("ok",false) and game.npcs.size()==1000 and game.player.budget==E.BUDGET_MODES.small and game.player.donated==0 and game.player.vip==0,"actual new seeded small virtual wallet, VIP0"):_end();return
	game.set_speed(0);game.save_enabled=true
	if not check(game.save_game(),"actual isolated initial save"):_end();return
	root.borderless=true;root.size=resolution;root.position=Vector2i.ZERO
	ui=load("res://scenes/main.tscn").instantiate();root.add_child(ui);await frames(5);ui._close_modal()
	if not await press(ui.nav_buttons.get("donation"),"actual virtual donation"):_end();return
	var first:String=await _purchase("mini")
	if first.is_empty() or not check(game.player.vip==2 and game.player.budget==2701 and game.player.donated==299,"same real VIP2 fixture following actual paid-in-game receipt"):_end();return
	var snapshot:Dictionary=_journal()
	if not baseline:
		var wallet:Node=tagged(ui.center,"commerce_donation_wallet",true)
		if not check(wallet!=null and contains_text(wallet,"Всего потрачено: 299 вирт. ₽") and contains_text(wallet,"ОСТАТОК КОШЕЛЬКА") and contains_text(wallet,"2 701 вирт. ₽") and contains_text(wallet,"ДОСТУПНО НАБОРОВ ×1") and contains_text(wallet,"5 / 8"),"actual spent versus remaining virtual wallet and exact single-offer affordability"):_end();return
		var copy:Dictionary=game.player.duplicate(true)
		# Compare the read-only UI reason with canonical purchasing on isolated
		# copies; no extra transactions or modifications of the actual actor.
		for mode in ["small","f2p","sandbox","cap"]:
			var fixture:Dictionary=copy.duplicate(true)
			if mode=="f2p":fixture.budget=0;fixture.budget_mode="f2p"
			if mode=="sandbox":fixture.budget=-1;fixture.budget_mode="sandbox"
			if mode=="cap":fixture.crystals=E.MAX_BALANCE
			for offer in E.crystal_offers():
				var legal:bool=E.buy_crystals(fixture.duplicate(true),offer.id,1).get("ok",false)
				if not check(ui.commerce_ui._crystal_offer_reason(fixture,offer,1).is_empty()==legal,"canonical single-offer legality "+mode+" "+str(offer.id)):_end();return
		if not check(_journal()==snapshot,"wallet view and affordability checks never mutate actual player"):_end();return
	await _raw("01-virtual-wallet")
	if not await press(find_button(ui.center,"Зал VIP"),"actual VIP navigation"):_end();return
	if not check(game.player.vip==2 and contains_text(ui.center,"VIP 2") and _journal()==snapshot,"actual current VIP view read only"):_end();return
	if not baseline:
		var threshold:Label=tagged(ui.center,"vip_next_threshold",3) as Label
		var note:Label=tagged(ui.center,"vip_budget_note",true) as Label
		var benefits:Label=tagged(ui.center,"vip_next_benefits",3) as Label
		var next_row:Node=tagged(ui.center,"vip_level",3)
		if not check(threshold!=null and threshold.text.contains("700 вирт. ₽ · порог 999") and contains_text(ui.center,"Остаток кошелька: 2 701 вирт. ₽") and note.text.contains("наборы имеют фиксированную цену") and benefits.text.contains("+4 п.п.") and benefits.text.contains("+2.5 п.п.") and benefits.text.contains("+32 зол. / +8 кр.") and benefits.text.contains("+1 беспл. сундук/день") and benefits.text.contains("+1 обыч. ключ/день") and contains_text(next_row,"VIP 3 · далее") and ui.center_scroll.get_global_rect().grow(1).encloses(benefits.get_global_rect()),"real next step, precise deltas and explicit fixed bundle price caveat"):_end();return
	await _raw("02-next-vip")
	if baseline:_end();return
	if not await press(find_button(ui.center,"Донат · наборы кристаллов"),"actual donation return"):_end();return
	var second:String=await _purchase("plus")
	if second.is_empty() or not check(game.player.vip==4 and game.player.budget==702 and game.player.donated==2298,"actual further receipt, no fabricated VIP"):_end();return
	if not await press(find_button(ui.center,"Зал VIP"),"actual VIP4 navigation"):_end();return
	var b:Label=tagged(ui.center,"vip_next_benefits",5) as Label
	var note:Label=tagged(ui.center,"vip_budget_note",true) as Label
	if not check(b!=null and not b.text.contains("сундук/день") and not b.text.contains("ключ/день") and note.text.contains("1 999 вирт. ₽") and contains_text(ui.center,"До VIP 5: 2 701 вирт. ₽ · порог 4 999"),"unreachable from remaining wallet, no invented key or chest gains"):_end();return
	await _raw("03-virtual-shortfall")
	var current:Dictionary=E.vip_benefits(game.player.vip)
	var prior:Dictionary=game.player.duplicate(true)
	var daily_label:String="Получить ежедневный подарок · %s зол. + %s кр."%[ui._fmt(current.daily_gold),ui._fmt(current.daily_crystals)]
	if not await press(find_button(ui.center,daily_label),"actual daily reward at earned current VIP"):_end();return
	var daily:Dictionary=_job("daily")
	if daily.is_empty() or not _advance(int(daily.end_ms)):_end();return
	if not check(game.player.gold==prior.gold+current.daily_gold and game.player.crystals==prior.crystals+current.daily_crystals and game.player.keys.normal==prior.keys.normal+current.daily_normal_keys and game.player.keys.elite==prior.keys.elite+current.daily_elite_keys and game.player.donated==prior.donated and _receipt(daily.id,"daily"),"actual gift applies only actual current level bonuses, no virtual spend"):_end();return
	var final_state:Dictionary=_journal()
	check(game.save_game() and game.load_game(false) and _journal()==final_state and _receipt(first,"buy_crystals") and _receipt(second,"buy_crystals") and _receipt(daily.id,"daily"),"exact durable reload and all three receipts")
	_end()
