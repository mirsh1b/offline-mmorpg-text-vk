extends RefCounted
## Completed-result composition only. Called at the same actual terminal replay
## boundary as the former inline panel; only the existing UI marker is written.
## Recorded counters and loot are never recomputed from live gear or animation.
const HudMaterial=preload("res://scripts/manual_hud_skin.gd")
const Present=preload("res://scripts/battle_stats_presenter.gd")
const HP_METRICS=[["damage","УРОН HP"],["dps","DPS"],["damage_taken","ПОЛУЧЕНО HP"],["shield_absorbed","ЩИТ"],["cc_turns","КОНТРОЛЬ · ХОДЫ"]]

static func _label(ui,parent:Control,text:String,px:int,color:Color,weight:String="regular")->Label:
	var l:Label=ui._text(parent,text,px,color,true)
	HudMaterial.label(l,px,color,weight);return l

static func _card(ui,parent:Control,accent:Color=HudMaterial.STEEL,kind:String="panel",padding:int=8)->PanelContainer:
	var p:PanelContainer=ui._panel(parent,HudMaterial.INK,accent,padding)
	HudMaterial.material(p,HudMaterial.SLATE,accent,padding,padding,kind)
	p.size_flags_horizontal=Control.SIZE_EXPAND_FILL;return p

static func _background(record:Dictionary)->String:
	# Same actual environment selection used by the battle stage. No added
	# emblem, victory art, rank or loot artwork invented from an outcome.
	for row in record.get("initial_units",[]):
		if int(row.get("side",0))!=1:continue
		var art:String=str(row.get("art_variant",""))
		if art.contains("goblin"):return "forest"
		if art.contains("mine") or art in ["miner","golem"]:return "mine"
		if art in ["skeleton","ghoul","necromancer","lich"]:return "crypt"
		if art.contains("fire") or art=="sentinel":return "volcano"
		if art.contains("dragon") or art in ["drake","world_boss"]:return "boss"
		if art=="tower_guard":return "tower"
	return "arena"

static func _hero(ui,parent:Control,record:Dictionary,won:bool,ms:int)->void:
	var accent:Color=HudMaterial.GOLD if won else HudMaterial.RED
	var frame:PanelContainer=_card(ui,parent,accent,"arena",3)
	var canvas:=Control.new();canvas.clip_contents=true;canvas.custom_minimum_size.y=188;frame.add_child(canvas)
	ui._background(canvas,_background(record))
	# A readable chapter-title scrim over the existing real arena art.
	var shade:=ColorRect.new();shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);shade.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var sh:=Shader.new();sh.code="shader_type canvas_item; render_mode unshaded; void fragment(){float a=1.0-smoothstep(.22,.80,UV.x);float floor=smoothstep(.60,1.0,UV.y)*.25;COLOR=vec4(.02,.035,.055,clamp(.17+a*.70+floor,0.,.94));}"
	var mat:=ShaderMaterial.new();mat.shader=sh;shade.material=mat;canvas.add_child(shade)
	var inset:=MarginContainer.new();inset.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inset.add_theme_constant_override("margin_left",27);inset.add_theme_constant_override("margin_right",24);inset.add_theme_constant_override("margin_top",10);inset.add_theme_constant_override("margin_bottom",9);canvas.add_child(inset)
	var head:HBoxContainer=ui._h(inset,22)
	var text:VBoxContainer=ui._v(head,2);text.size_flags_horizontal=Control.SIZE_EXPAND_FILL;text.alignment=BoxContainer.ALIGNMENT_CENTER
	_label(ui,text,"СРАЖЕНИЕ ЗАВЕРШЕНО",14,HudMaterial.PARCHMENT,"bold")
	var outcome:Label=_label(ui,text,"ПОБЕДА!" if won else "ПОРАЖЕНИЕ",47,accent,"title")
	outcome.set_meta("postbattle_outcome",int(record.get("winner",1)))
	_label(ui,text,str(record.get("title","Сражение")),24,HudMaterial.PARCHMENT,"title")
	var description:PackedStringArray=[]
	if record.has("rounds"):description.append("Ходов: %d"%int(record.rounds))
	if ms>0:description.append("Бой: %.3f с"%(float(ms)/1000.0))
	if bool(record.get("forfeit",false)):description.append("Сдача")
	if not str(record.get("canonical_job_id","")).is_empty():description.append("Результат применён в мире")
	_label(ui,text,"  ·  ".join(description),15,HudMaterial.PARCHMENT,"bold")
	var delta:int=int(record.get("rating_delta",0))
	if delta!=0:
		var rating:PanelContainer=_card(ui,head,accent,"active",12)
		rating.size_flags_horizontal=Control.SIZE_SHRINK_END;rating.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		var rating_v:VBoxContainer=ui._v(rating,1)
		_label(ui,rating_v,"ИЗМЕНЕНИЕ ELO",13,HudMaterial.MUTED,"bold")
		_label(ui,rating_v,("+" if delta>0 else "")+str(delta),30,HudMaterial.GREEN if delta>0 else HudMaterial.RED,"title")

static func _metric(ui,parent:Control,row:Dictionary,key:String,caption:String,ms:int,personal:bool=false,total:Variant=null)->void:
	var value:Variant=Present.metric(row,key,ms) if total==null else total
	var formatted:String=Present.formatted(value,key)
	var tile:PanelContainer=_card(ui,parent,HudMaterial.STEEL,"panel",6)
	var col:VBoxContainer=ui._v(tile,1)
	_label(ui,col,caption,12,HudMaterial.MUTED,"bold")
	var accent:Color=HudMaterial.CYAN if key=="dps" else HudMaterial.PARCHMENT
	var number:Label=_label(ui,col,formatted,25,accent,"bold")
	if personal:number.set_meta("postbattle_personal_metric",key);number.set_meta("postbattle_value",formatted)
	number.tooltip_text=caption+": "+formatted+(" · нет записанного значения" if value==null else "")

static func _recorded_stats(ui,parent:Control,record:Dictionary,ms:int)->void:
	var rows:Array=record.get("scoreboard",record.get("rows",[]))
	if rows.is_empty():return
	var actor_id:String=str(ui._actor().get("id","player"));var own:Dictionary={}
	for row in rows:
		if row.get("id")==actor_id:own=row;break
	var teams:HBoxContainer=ui._h(parent,9)
	for side in 2:
		var accent:Color=HudMaterial.CYAN if side==0 else HudMaterial.RED
		var side_rows:Array=rows.filter(func(r):return int(r.get("side",-1))==side)
		if side_rows.is_empty():continue
		var box:PanelContainer=_card(ui,teams,accent,"active" if side==int(record.get("winner",-1)) else "panel",7)
		var v:VBoxContainer=ui._v(box,4)
		var title:String=("ВАША СТОРОНА" if own.get("side",-1)==side else "ПРОТИВНИКИ") if not own.is_empty() else ("СТОРОНА I" if side==0 else "СТОРОНА II")
		if side_rows.size()==1:title=str(side_rows[0].get("nick",title))+"  ·  "+title
		_label(ui,v,title+"  ·  %d"%side_rows.size(),15,accent,"bold")
		var lane:HBoxContainer=ui._h(v,5)
		if side_rows.size()==1:
			for pair in HP_METRICS:_metric(ui,lane,side_rows[0],pair[0],pair[1],ms,side_rows[0].get("id")==actor_id)
		else:
			var totals:Dictionary={}
			for pair in HP_METRICS:
				if pair[0]=="dps":continue
				var n:Variant=Present.side_total(rows,side,pair[0]);if n!=null:totals[pair[0]]=n
			for pair in HP_METRICS:_metric(ui,lane,totals,pair[0],pair[1],ms)
	if rows.size()>2 and not own.is_empty():
		var personal:PanelContainer=_card(ui,parent,HudMaterial.GOLD,"selected",7)
		var v:VBoxContainer=ui._v(personal,4)
		_label(ui,v,"ВАШ ВКЛАД  ·  "+Present.identity(own),16,HudMaterial.GOLD,"bold")
		var lane:HBoxContainer=ui._h(v,5)
		for pair in HP_METRICS:_metric(ui,lane,own,pair[0],pair[1],ms,true)

static func _rewards(ui,parent:Control,reward:Dictionary)->void:
	if reward.is_empty():return
	var box:PanelContainer=_card(ui,parent,HudMaterial.GOLD,"panel",8)
	var top:HBoxContainer=ui._h(box,12)
	var wallet:VBoxContainer=ui._v(top,3);wallet.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_label(ui,wallet,"ПОЛУЧЕННАЯ НАГРАДА",15,HudMaterial.GOLD,"bold")
	var lane:HBoxContainer=ui._h(wallet,7)
	for pair in [["gold","Золото"],["xp","Опыт"],["crystals","Кристаллы"]]:
		if not reward.has(pair[0]) or (pair[0]=="crystals" and int(reward[pair[0]])<=0):continue
		var tile:PanelContainer=_card(ui,lane,HudMaterial.STEEL,"panel",6);var line:HBoxContainer=ui._h(tile,6)
		if pair[0] in ["gold","crystals"] and ui.Art!=null:ui._texture(line,ui.Art.icon("gold" if pair[0]=="gold" else "crystal","legendary" if pair[0]=="gold" else "rare",52),48,48)
		var names:VBoxContainer=ui._v(line,1);names.size_flags_horizontal=Control.SIZE_EXPAND_FILL;names.alignment=BoxContainer.ALIGNMENT_CENTER
		_label(ui,names,pair[1],14,HudMaterial.MUTED).autowrap_mode=TextServer.AUTOWRAP_OFF
		var value:Label=_label(ui,names,ui._fmt(reward[pair[0]]),28,HudMaterial.GOLD,"bold");value.autowrap_mode=TextServer.AUTOWRAP_OFF;value.set_meta("postbattle_reward_key",pair[0]);value.set_meta("postbattle_reward_amount",reward[pair[0]])
	for key in reward.get("keys",{}):
		_label(ui,wallet,"%s ключей: %d"%[{"normal":"Обычных","elite":"Элитных","legendary":"Легендарных","mythic":"Мифических"}.get(str(key),str(key)),reward.get("keys",{})[key]],15,HudMaterial.GOLD)
	if reward.has("milestone"):_label(ui,wallet,"Достигнута веха Башни!",17,HudMaterial.CYAN,"bold")
	if not str(reward.get("title","" )).is_empty():_label(ui,wallet,"Получен титул «"+str(reward.title)+"»",16,HudMaterial.GOLD)
	if not reward.get("items",[]).is_empty():
		var loot:VBoxContainer=ui._v(top,3);loot.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		_label(ui,loot,"ТРОФЕИ",15,HudMaterial.GOLD,"bold")
		var grid=GridContainer.new();grid.columns=mini(3,reward.items.size());grid.add_theme_constant_override("h_separation",5);grid.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		if reward.items.size()>3:
			var sc:=ScrollContainer.new();sc.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;sc.custom_minimum_size.y=97;loot.add_child(sc);sc.add_child(grid)
		else:loot.add_child(grid)
		for item in reward.items:
			if not item is Dictionary:continue
			var it:PanelContainer=_card(ui,grid,ui._rarity_color(ui._rarity(item)),"panel",4);var row:HBoxContainer=ui._h(it,5)
			ui._item_icon(row,item,60)
			var name_label:Label=_label(ui,row,str(item.get("name","Предмет")),17,ui._rarity_color(ui._rarity(item)),"bold")
			name_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL;name_label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER;name_label.custom_minimum_size.x=100
			name_label.tooltip_text=ui._item_details(item);it.tooltip_text=name_label.tooltip_text
			name_label.set_meta("postbattle_loot_name",str(item.get("name","Предмет")))

static func _individual_rewards(ui,parent:Control,record:Dictionary)->void:
	var individual:Variant=record.get("individual_rewards",record.get("fighter_rewards",{}))
	if not individual is Dictionary or individual.is_empty():return
	var panel:PanelContainer=_card(ui,parent,HudMaterial.STEEL,"panel",5);var v:VBoxContainer=ui._v(panel,4)
	_label(ui,v,"Награды реальных участников · %d"%individual.size(),16,HudMaterial.GOLD,"bold")
	var sc:=ScrollContainer.new();sc.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;sc.custom_minimum_size.y=mini(90,individual.size()*30+4);v.add_child(sc)
	var body:VBoxContainer=ui._v(sc,3);body.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var identities:Dictionary={}
	for r in record.get("initial_units",[]):identities[str(r.get("id",""))]=r
	for id in individual:
		var r:Variant=individual[id];var actor:Dictionary=identities.get(str(id),{})
		if actor.is_empty():actor=ui._find_actor(str(id))
		if actor.is_empty() or not r is Dictionary:continue
		var row:HBoxContainer=ui._h(body,6);ui._portrait(row,actor,29)
		_label(ui,row,str(actor.get("nick","?")),14,HudMaterial.PARCHMENT).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		_label(ui,row,"%s зол. · %s XP · %s кр."%[ui._fmt(r.get("gold",0)),ui._fmt(r.get("xp",0)),ui._fmt(r.get("crystals",0))],14,HudMaterial.PARCHMENT)
		var contribution:Variant=record.get("contributions",{}).get(str(id),{})
		if contribution is Dictionary and contribution.has("damage"):_label(ui,row,"Урон "+ui._fmt(contribution.damage),13,HudMaterial.MUTED)
		for it in r.get("items",[]).slice(0,3):
			var icon=ui._item_icon(row,it,28);icon.tooltip_text=ui._item_details(it)

static func render(ui)->void:
	if ui.current_tab!="battle" or not is_instance_valid(ui.center) or ui.center.get_node_or_null("ResultPanel")!=null:return
	var record:Dictionary=ui.battle_result
	record["ui_replay_complete"]=true
	var won:bool=int(record.get("winner",1))==0
	var ms:int=Present.duration_ms(record)
	var card:PanelContainer=_card(ui,ui.center,HudMaterial.GOLD if won else HudMaterial.RED,"dock",8);card.name="ResultPanel"
	var body:VBoxContainer=ui._v(card,7)
	_hero(ui,body,record,won,ms)
	var reward:Variant=record.get("reward",{})
	if reward is Dictionary:_rewards(ui,body,reward)
	_recorded_stats(ui,body,record,ms)
	if record.has("summary") and not str(record.summary).is_empty():_label(ui,body,str(record.summary),15,HudMaterial.PARCHMENT)
	_individual_rewards(ui,body,record)
	var actions:HBoxContainer=ui._h(body,7)
	if ui._has_scoreboard(record):
		var board:Button=ui._button(actions,"ИТОГОВАЯ ТАБЛИЦА · урон, щиты, лечение, контроль и MVP",func():ui._show_scoreboard(record),0,44,HudMaterial.GOLD)
		HudMaterial.button(board,HudMaterial.GOLD,"primary",16);board.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if ui.game.has_method("battle_report_archive"):
		var archive:Button=ui._button(actions,"Подробный архив боя",func():ui._open_battle_reports(str(record.get("canonical_job_id",""))),220,42,HudMaterial.CYAN)
		HudMaterial.button(archive,HudMaterial.CYAN,"control",16)
	var inventory:Button=ui._button(actions,"Просмотреть инвентарь",func():ui._go("inventory"),220,42,HudMaterial.GOLD)
	HudMaterial.button(inventory,HudMaterial.GOLD,"control",16)
	# Result is the focal screen on arrival, not a strip below a giant
	# duplicate replay overlay. The original completed replay and its meter
	# remain present below, with the original title and command controls.
	ui.center.move_child(card,mini(2,card.get_index()))
	if is_instance_valid(ui.active_battle):
		var overlay:Control=ui.active_battle.find_child("ReplayOutcomeCard",true,false) as Control
		# The same actual result is already prominent above the final replay.
		# Keep all actors, labels, real meter and final state visible below.
		if is_instance_valid(overlay):overlay.hide()
	if is_instance_valid(ui.center_scroll):ui.center_scroll.set_deferred("scroll_vertical",0)
