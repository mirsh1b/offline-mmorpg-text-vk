extends RefCounted
## Tower presentation only. The canonical Game caps progression at 100.
## The terminal state is read-only and keeps legitimate milestone claims available.
const FrontierVisual=preload("res://scripts/frontier_activity_skin.gd")
const LAST_FLOOR:int=100

static func render(ui)->void:
	var p:Dictionary=ui._actor()
	var reached:int=clampi(int(p.get("tower",0)),0,LAST_FLOOR)
	var completed:bool=reached==LAST_FLOOR
	var floor_next:int=mini(reached+1,LAST_FLOOR)
	var enemy:Dictionary=ui.Combat.tower_enemy(floor_next) if ui.Combat!=null else {}
	ui._heading(ui.center,"Башня испытаний","Все этажи покорены. Награды за пройденные этапы по-прежнему доступны." if completed else "Каждая новая ступень открывается победой над её стражем.")
	var split:HBoxContainer=ui._h(ui.center,16)
	var now:Control=ui._panel(split,ui.SURFACE,ui.BRONZE,9)
	now.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	now.size_flags_stretch_ratio=0.85
	now.size_flags_vertical=Control.SIZE_SHRINK_BEGIN
	now.set_meta("tower_progression_state","complete" if completed else "next")
	var hunt:VBoxContainer=ui._v(now,7)
	ui._text(hunt,"БАШНЯ ПОКОРЕНА" if completed else "СЛЕДУЮЩЕЕ ИСПЫТАНИЕ",13,ui.TEAL)
	ui._text(hunt,("Последний страж повержен · %s"%enemy.get("nick","Страж башни")) if completed else ("Этаж %d · %s"%[floor_next,enemy.get("nick",enemy.get("name","Страж башни"))]),23,ui.IVORY,true)
	FrontierVisual.encounter_art(ui,hunt,enemy)
	var stats:HBoxContainer=ui._h(hunt,5)
	FrontierVisual.small_metric(ui,stats,"ПОКОРЕНО","%d / %d"%[reached,LAST_FLOOR],ui.IVORY,"Этажей")
	FrontierVisual.small_metric(ui,stats,"ВАША МОЩЬ",ui._fmt(ui._stat_power(p)),ui.TEAL)
	FrontierVisual.small_metric(ui,stats,"МОЩЬ СТРАЖА" if completed else "МОЩЬ ПРОТИВНИКА",ui._fmt(ui._stat_power(enemy)),ui.GOLD)
	if completed:
		ui._text(hunt,"100-й этаж — предел текущей башни.",17,ui.TEAL,true)
		ui._text(hunt,"Проверьте оставшиеся награды за пройденные этапы.",15,ui.MUTED,true)
	else:
		ui._text(hunt,"Энергия %d / 100 · требуется 15"%ui._energy(p),15,ui.GREEN if ui._energy(p)>=15 else ui.RED)
		var challenge:Button=ui._timed_button("player_tower",hunt,"Испытать силу · 15 эн.",func():ui._battle_action("player_tower",[floor_next]),0,45,ui.GREEN)
		challenge.disabled=ui._energy(p)<15 or ui._catching_up()
		challenge.set_meta("tower_floor_next",floor_next)
		if ui._energy(p)<15:challenge.tooltip_text="Недостаточно энергии. Отдохните или дождитесь восстановления."
	var ledger:VBoxContainer=ui._v(split,7);ledger.size_flags_horizontal=Control.SIZE_EXPAND_FILL;ledger.size_flags_stretch_ratio=1.5
	if ui.Economy!=null and ui.Economy.has_method("tower_milestone_catalog"):
		ui._text(ledger,"Награды за этажи Башни",24,ui.IVORY)
		ui._text(ledger,"Получаются за первое реальное прохождение. На 100-м этаже — мифический ключ и титул, а не гарантированный мифический предмет.",16,ui.MUTED,true)
		var reward_grid:=GridContainer.new();reward_grid.columns=2;reward_grid.add_theme_constant_override("h_separation",7);reward_grid.add_theme_constant_override("v_separation",5);ledger.add_child(reward_grid)
		var milestones:Array=ui.Economy.tower_milestone_catalog(p)
		var next_mark:int=0
		for candidate in milestones:
			var threshold:int=int(candidate.get("floor",0))
			if threshold>reached and (next_mark==0 or threshold<next_mark):next_mark=threshold
		for milestone in milestones:
			var floor:int=int(milestone.get("floor",10))
			var done:bool=bool(milestone.get("claimed",false))
			var milestone_card:Control=ui._panel(reward_grid,Color("1b2932"),Color("5d987f") if done else Color("45565b"),6);milestone_card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			var available:bool=bool(milestone.get("can_claim",false))
			var highlighted:bool=available or floor==next_mark
			milestone_card.add_theme_stylebox_override("panel",FrontierVisual.surface(Color("22333a") if highlighted else Color("17242d"),ui.TEAL if highlighted else Color("38464e"),9,6,highlighted))
			var milestone_row:HBoxContainer=ui._h(milestone_card,8)
			var milestone_v:VBoxContainer=ui._v(milestone_row,3)
			milestone_v.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			ui._text(milestone_v,"Этаж %d · %s"%[floor,"Награда получена" if done else "%d/%d"%[mini(reached,floor),floor]],18,ui.GREEN if done else (ui.GOLD if highlighted else ui.IVORY))
			var reward:Dictionary=milestone.get("rewards",{})
			var words:PackedStringArray=[]
			if int(reward.get("gold",0))>0:words.append(ui._fmt(reward.get("gold",0))+" зол.")
			if int(reward.get("crystals",0))>0:words.append(ui._fmt(reward.get("crystals",0))+" кр.")
			for id in reward.get("keys",{}):words.append("%s ключей: %d"%[{"normal":"Обычных","elite":"Элитных","legendary":"Легендарных","mythic":"Мифических"}.get(str(id),str(id)),reward.get("keys",{})[id]])
			if not str(reward.get("title","")).is_empty():words.append("Титул «"+str(reward.get("title",""))+"»")
			ui._text(milestone_v,", ".join(words),15,ui.IVORY,true)
			if ui.game.has_method("claim_tower_milestone") and available:ui._timed_button("claim_tower_milestone",milestone_row,"Получить",func():ui._action("claim_tower_milestone",[floor]),112,37,ui.GREEN)
