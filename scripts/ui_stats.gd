extends RefCounted

## Reads the authoritative combat ledger. Missing legacy metrics stay unknown.
const GOLD=Color("e4c28a")
const IVORY=Color("eee9df")
const MUTED=Color("adb8bd")
const TEAL=Color("7dc5c8")
const GREEN=Color("9cd09b")
const RED=Color("ea9b8a")
const PANEL=Color("1b2932")
const EDGE=Color("485751")
const PAGE=15
const Present=preload("res://scripts/battle_stats_presenter.gd")
const METRICS={"damage":"Урон нанесён","damage_taken":"Урон получен","shield_absorbed":"Поглощено щитом","shield_damage":"Урон по щиту","shield_granted":"Создано щитов","armor_prevented":"Предотвращено бронёй","overkill":"Избыточный урон","healing":"Восстановлено HP","lifesteal_healed":"Вампиризм","heals":"Восстановлений","attacks":"Атак","hits":"Попаданий","misses":"Промахов","dodges":"Уклонений","crits":"Критов","crit_damage":"Крит. урон","cc_applied":"Контроль наложен","cc_turns":"Ходы контроля","cc_received":"Контроль получен","bleeds":"Кровотечения","burns":"Горение","withers":"Истощение","turns":"Ходов","turns_skipped":"Пропущено ходов","kills":"Убийств","deaths":"Смертей","max_hp":"Макс. HP","final_hp":"HP в конце","rage_gained":"Ярость накоплена","rage_spent":"Ярость потрачена","cleave_hits":"Попадания рассечения","cleave_damage":"Урон рассечения","marks_applied":"Прицелы установлены","marks_consumed":"Прицелы израсходованы","volley_hits":"Попадания града стрел","volley_damage":"Урон града стрел"}
const CLASS_METRICS=["rage_gained","rage_spent","cleave_hits","cleave_damage","marks_applied","marks_consumed","volley_hits","volley_damage"]
const SORTS=["damage","dps","tanking","shield_absorbed","damage_taken","armor_prevented","lifesteal_healed","cc_turns","crits","kills","turns","share"]
const EXTRA={"dps":"DPS по HP","tanking":"Принято HP + щит","share":"Доля урона стороны"}
const BOARD_COLUMNS=["damage","dps","tanking","shield_absorbed","cc_turns","share"]
var ui
var sort_key="damage"
var page=0
var side_filter=-1
var expanded=""
var actor_page=0
var actor_expanded=""

func render_scoreboard(owner,record:Dictionary)->void:
	ui=owner
	ui._heading(ui.center,"Итоги боя · "+str(record.get("title","Сражение")),"Урон по HP отдельно от щита; принято = потеря HP + поглощение щитом. DPS по каноническому времени боя, не по скорости анимации.")
	var rows:Array=_rows(record)
	if rows.is_empty():ui._text(ui.center,"Подробная статистика для этой сохранённой записи недоступна.",18,MUTED,true);return
	var matched:Dictionary={}
	if ui.game.has_method("battle_report_archive"):matched=Present.matched_report(record,rows,ui.game.battle_report_archive(),str(ui._actor().get("id","player")))
	var ms:int=Present.duration_ms(record,matched);var winner:int=int(record.get("winner",-1));var viewer_side:int=-1
	for row in rows:
		if row.get("id")==ui._actor().get("id","player"):viewer_side=int(row.get("side",-1));break
	var status:String="Победа стороны I" if winner==0 else ("Победа стороны II" if winner==1 else "Вклад участников")
	if viewer_side>=0 and winner in [0,1]:status="Ваша победа" if viewer_side==winner else "Ваше поражение"
	var head=ui._h(ui.center,8)
	ui._text(head,"%s · %d бойцов"%[status,rows.size()],23,GREEN if viewer_side==winner and winner>=0 else (RED if viewer_side>=0 and winner>=0 else GOLD)).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ui._text(head,"Время боя: %.3f с"%(float(ms)/1000.0) if ms>0 else "Время старой записи неизвестно",16,MUTED)
	_highlights(ui.center,rows,ms)
	_tactics(ui.center,record,rows)
	var filter=ui._h(ui.center,7);var sort:=OptionButton.new();sort.name="ScoreSort"
	for key in SORTS:sort.add_item(_metric_name(key))
	sort.select(maxi(0,SORTS.find(sort_key)))
	sort.item_selected.connect(func(idx):sort_key=SORTS[idx];page=0;ui._render_center())
	filter.add_child(sort)
	var side:=OptionButton.new();side.name="ScoreSide";side.add_item("Все бойцы");side.add_item("Сторона I");side.add_item("Сторона II");side.select(side_filter+1)
	side.item_selected.connect(func(idx):side_filter=idx-1;page=0;ui._render_center());filter.add_child(side)
	ui._button(filter,"‹ К результату",func():ui._go(ui.score_return),130,39,TEAL)
	ui._button(filter,"В историю боёв",func():ui.stats_actor_id=str(ui._actor().get("id",""));ui._go("stats"),157,39)
	if not matched.is_empty():ui._button(filter,"Состав и повтор ›",func():ui._open_battle_reports(str(matched["receipt"])),150,39,TEAL)
	var filtered:Array=[];var totals:Dictionary={0:Present.side_total(rows,0,"damage"),1:Present.side_total(rows,1,"damage")}
	for row in rows:
		if side_filter<0 or int(row.get("side",-1))==side_filter:filtered.append(row)
	filtered.sort_custom(func(a,b):
		var av:Variant=Present.metric(a,sort_key,ms,totals.get(a.get("side")));var bv:Variant=Present.metric(b,sort_key,ms,totals.get(b.get("side")))
		if (av==null)!=(bv==null):return av!=null
		if av!=null and bv!=null and av!=bv:return av>bv
		return int(a.get("index",0))<int(b.get("index",0)))
	var columns:Array=BOARD_COLUMNS.duplicate()
	if not sort_key in columns:columns[-1]=sort_key
	var note=ui._text(ui.center,"%d из %d бойцов · — нет записанного значения · выберите бойца для подробностей"%[filtered.size(),rows.size()],14,MUTED,true)
	note.name="ScoreRosterNote"
	var tree:=Tree.new();tree.name="ScoreRoster";tree.hide_root=true;tree.select_mode=Tree.SELECT_ROW;tree.column_titles_visible=true;tree.columns=columns.size()+2
	tree.size_flags_horizontal=Control.SIZE_EXPAND_FILL;tree.custom_minimum_size.y=clampf(float(filtered.size()+1)*29.0,126.0,350.0);ui.center.add_child(tree)
	tree.set_column_title(0,"Боец · класс");tree.set_column_title(1,"Стор.");tree.set_column_custom_minimum_width(0,200);tree.set_column_custom_minimum_width(1,51);tree.set_column_expand(0,true);tree.set_column_expand(1,false)
	for col in columns.size():
		var k:String=columns[col];tree.set_column_title(col+2,str({"damage":"Урон HP","dps":"DPS","tanking":"Принято","shield_absorbed":"Щит","cc_turns":"Контр. ход","share":"Доля"}.get(k,_metric_name(k))))
		tree.set_column_custom_minimum_width(col+2,83);tree.set_column_expand(col+2,true)
	var root_item:=tree.create_item();var selected:Dictionary={};var selected_item:TreeItem=null
	for row in filtered:
		var id:String=str(row.get("id",""));var key:String=str([id,row.get("index",0)]);var item:=tree.create_item(root_item)
		var side_id:int=int(row.get("side",-1));var name_text:String=Present.identity(row);item.set_metadata(0,row);item.set_text(0,name_text);item.set_tooltip_text(0,name_text+" · ID "+id+" · GS "+_number(row,"gear_score"))
		item.set_text(1,"I" if side_id==0 else ("II" if side_id==1 else "—"));item.set_custom_color(1,TEAL if side_id==0 else RED if side_id==1 else MUTED)
		if id==str(ui._actor().get("id","player")):item.set_custom_color(0,GOLD)
		for col in columns.size():
			var k:String=columns[col];var value:Variant=Present.metric(row,k,ms,totals.get(side_id));item.set_text(col+2,Present.formatted(value,k));item.set_text_alignment(col+2,HORIZONTAL_ALIGNMENT_RIGHT);item.set_tooltip_text(col+2,_metric_name(k))
			if value==null:item.set_custom_color(col+2,MUTED)
		if key==expanded or (selected_item==null and id==str(ui._actor().get("id","player"))):selected=row;selected_item=item
	if selected_item==null and not filtered.is_empty():selected=filtered[0];selected_item=root_item.get_first_child()
	var detail=ui._panel(ui.center,PANEL,EDGE,8);detail.name="ScoreActorDetails"
	_board_details(detail,selected,ms,totals)
	if selected_item!=null:selected_item.select(0)
	tree.item_selected.connect(func():
		var item:=tree.get_selected()
		if item==null:return
		var actor:Dictionary=item.get_metadata(0);expanded=str([actor.get("id",""),actor.get("index",0)])
		_board_details(detail,actor,ms,totals))

func _metric_name(key:String)->String:return str(EXTRA.get(key,METRICS.get(key,key)))

func _rows(record:Dictionary)->Array:
	var rows=record.get("scoreboard",record.get("rows",[]))
	if rows is Array and not rows.is_empty():return rows.duplicate()
	var contributions=record.get("contributions",{})
	var out:Array=[]
	if not contributions is Dictionary:return out
	var units=record.get("initial_units",[])
	for key in contributions:
		var value=contributions[key]
		if not value is Dictionary:continue
		var row=value.duplicate(true)
		row["id"]=str(row.get("id",key))
		for unit in units:
			if str(unit.get("id",""))==row.id:row["index"]=unit.get("index",0);row["side"]=unit.get("side",-1);break
		out.append(row)
	return out

func _number(row:Dictionary,key:String)->String:return Present.formatted(Present.metric(row,key),key)

func _highlights(parent:Control,rows:Array,ms:int)->void:
	var cards=ui._h(parent,8)
	for side in 2:
		var card=ui._panel(cards,PANEL,EDGE,8);card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var v=ui._v(card,3);ui._text(v,"СТОРОНА %s"%("I" if side==0 else "II"),17,TEAL if side==0 else RED)
		var damage:Variant=Present.side_total(rows,side,"damage");var tank:Variant=Present.side_total(rows,side,"tanking")
		var dps:Variant=float(damage)*1000.0/float(ms) if damage!=null and ms>0 else null
		ui._text(v,"Урон HP %s · DPS %s · принято %s"%[Present.formatted(damage,"damage"),Present.formatted(dps,"dps"),Present.formatted(tank,"tanking")],16,IVORY,true)
		for pair in [["damage","Урон"],["tanking","Принято"],["cc_turns","Контроль"],["lifesteal_healed","Вампиризм"]]:
			var best:Dictionary=Present.positive_leader(rows,side,pair[0])
			if best.is_empty():continue
			var leaders:Array=best["rows"];var label=ui._text(v,"%s: %s%s · %s"%[pair[1],str(leaders[0].get("nick",leaders[0].get("id","?"))),(" +%d (поровну)"%(leaders.size()-1)) if leaders.size()>1 else "",Present.formatted(best["value"],pair[0])],15,GOLD,true)
			label.tooltip_text=" · ".join(leaders.map(func(a):return str(a.get("nick",a.get("id","?")))))

func _board_details(parent:Control,row:Dictionary,ms:int,totals:Dictionary)->void:
	for child in parent.get_children():parent.remove_child(child);child.queue_free()
	var box=ui._v(parent,5)
	if row.is_empty():ui._text(box,"Нет бойца по этому фильтру.",16,MUTED);return
	var header=ui._h(box,8);var id:String=str(row.get("id",""))
	ui._text(header,Present.identity(row)+"  ·  GS "+_number(row,"gear_score"),20,GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	# Historical identity is recorded, never decorated with present gear art.
	if not ui._find_actor(id).is_empty():ui._button(header,"Текущий профиль ›",func():ui._profile(id),152,35,TEAL)
	var grid:=GridContainer.new();grid.columns=4;grid.add_theme_constant_override("h_separation",10);grid.add_theme_constant_override("v_separation",6);box.add_child(grid)
	for key in ["dps","tanking","share"]+METRICS.keys():
		var value:Variant=Present.metric(row,key,ms,totals.get(row.get("side")))
		if value==null and not key in EXTRA:continue
		var cell=ui._v(grid,2);cell.size_flags_horizontal=Control.SIZE_EXPAND_FILL;ui._text(cell,_metric_name(key),14,MUTED,true);ui._text(cell,Present.formatted(value,key),20,IVORY)

func _tactics(parent:Control,record:Dictionary,rows:Array)->void:
	var command:Variant=record.get("tactic_command");var events:Variant=record.get("tactic_events");var receipt:String=str(record.get("canonical_job_id",""))
	if receipt.is_empty() or not command is Dictionary or not events is Array or command.get("executed_count")!=events.size() or command.get("receipt_id")!=receipt:return
	var names:Dictionary={}
	for row in rows:names[row.get("id")]=row.get("nick",row.get("id"))
	var issuer:String=str(command.get("issuer_id",""));var card=ui._panel(parent,PANEL,EDGE,8);var v=ui._v(card,4)
	ui._text(v,"Тактика · %s · %d выполненных решений"%[names.get(issuer,issuer),events.size()],18,GOLD,true)
	var diagnostic:Dictionary=command.get("diagnostic",{})
	if diagnostic.has("eligible_count"):ui._text(v,"Особые результативные решения: %s · совпали с обычным выбором: %s"%[str(diagnostic["eligible_count"]),str(diagnostic.get("matching_count","—"))],15,MUTED,true)
	if command.get("ended_by") in ["auto","timeout"]:ui._text(v,"Передано автобою" if command["ended_by"]=="auto" else "Передано автобою по таймеру решения",15,MUTED)
	if events.is_empty():return
	var table:=Tree.new();table.hide_root=true;table.column_titles_visible=true;table.columns=5;table.custom_minimum_size.y=clampf(float(events.size()+1)*29.0,85.0,200.0);v.add_child(table)
	for i in 5:table.set_column_title(i,["Ход","Боец → цель","Действие","Урон HP","Щит / контроль"][i]);table.set_column_custom_minimum_width(i,[50,185,140,80,120][i]);table.set_column_expand(i,i in [1,2,4])
	var root_item:=table.create_item()
	for event in events:
		if not event is Dictionary:continue
		var item:=table.create_item(root_item);item.set_text(0,str(event.get("round","—")));item.set_text(1,"%s → %s"%[names.get(event.get("fighter"),event.get("fighter","—")),names.get(event.get("target"),event.get("target","—"))]);item.set_text(2,str(event.get("skill","—")));item.set_text(3,str(event.get("damage","—")));item.set_text(4,"%s / %s"%[event.get("shield_granted","—"),event.get("control","—")]);item.set_tooltip_text(2,str(event.get("skill","—")))

func render_actor(owner,actor:Dictionary)->void:
	ui=owner
	if actor.is_empty():ui._text(ui.center,"Игрок не найден.",18,RED);return
	ui._heading(ui.center,"Статистика · "+str(actor.get("nick","?")),"Карьера, вклад в бою и подробности сохранённых сражений.")
	var back=ui._h(ui.center,7)
	ui._button(back,"‹ Профиль",func():ui._profile(str(actor.get("id","")),true),120,38,TEAL)
	if str(actor.get("id",""))==str(ui._actor().get("id","")):
		ui._button(back,"‹ Герой",func():ui._go("hero"),100,38)
		if ui.game.has_method("battle_report_archive"):ui._button(back,"Отчёты и повторы",func():ui._open_battle_reports(),166,38,TEAL)
	var totals=actor.get("combat_stats_totals",{})
	var battles=int(totals.get("battles",0))
	if battles>0:
		var box=ui._panel(ui.center,PANEL,EDGE,8);var v=ui._v(box,5)
		ui._text(v,"%d боёв · победы %d · поражения %d" % [battles,totals.get("wins",0),totals.get("losses",0)],22,GOLD)
		var grid=GridContainer.new();grid.columns=6;grid.add_theme_constant_override("h_separation",8);grid.add_theme_constant_override("v_separation",5);v.add_child(grid)
		for metric in METRICS:
			if not totals.has(metric):continue
			var card=ui._panel(grid,Color("1c2933"),Color("43545a"),4);card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			var c=ui._v(card,2);ui._text(c,METRICS[metric],14,MUTED);ui._text(c,_number(totals,metric),20,IVORY)
			# New class-only counters may be absent from older battle records.
			ui._text(c,"Сумма записанных действий",13,TEAL)
	else:ui._text(ui.center,"Подробные боевые показатели пока не накоплены.",18,MUTED,true)
	if str(actor.get("id",""))==str(ui._actor().get("id","")):
		var boards=actor.get("combat_scoreboards",[])
		if not boards.is_empty():
			ui._text(ui.center,"Подробные итоговые таблицы",23,GOLD)
			for i in range(boards.size()-1,-1,-1):
				var record=boards[i];var r=ui._h(ui.center,7)
				ui._text(r,"%s · %s" % [ui._short_time(float(record.get("time",0))),record.get("title","Бой")],17,IVORY,true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
				ui._button(r,"Открыть таблицу",func():ui._show_scoreboard(record),165,35,TEAL)
	ui._text(ui.center,"Сохранённые статистические записи",23,GOLD)
	var history: Array=actor.get("combat_stats_history",[])
	var pages=maxi(1,ceili(float(history.size())/PAGE));actor_page=clampi(actor_page,0,pages-1)
	var nav=ui._h(ui.center,6);var previous=ui._button(nav,"‹ Новые",func():actor_page-=1;ui._render_center(),104,34);previous.disabled=actor_page==0
	var label=ui._text(nav,"Страница %d / %d · %d боёв" % [actor_page+1,pages,history.size()],16,MUTED);label.size_flags_horizontal=Control.SIZE_EXPAND_FILL;label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var next=ui._button(nav,"Старые ›",func():actor_page+=1;ui._render_center(),104,34);next.disabled=actor_page>=pages-1
	var end=maxi(0,history.size()-actor_page*PAGE)
	for i in range(end-1,maxi(-1,end-PAGE-1),-1):
		var entry=history[i]
		var card=ui._panel(ui.center,PANEL,EDGE,6);var v=ui._v(card,3)
		var won=bool(entry.get("won",false));ui._text(v,"%s · %s · %s" % [ui._short_time(float(entry.get("time",0))),entry.get("title",entry.get("opponent","Бой")),"ПОБЕДА" if won else "ПОРАЖЕНИЕ"],18,GREEN if won else RED,true)
		var r=ui._h(v,7)
		for metric in ["damage","damage_taken","shield_absorbed","healing","crits","cc_applied","turns"]:ui._text(r,METRICS[metric]+": "+_number(entry,metric),15,IVORY,true)
		var key=str(entry.get("receipt",str(i)))
		ui._button(r,"Скрыть" if actor_expanded==key else "Подробнее",func():actor_expanded="" if actor_expanded==key else key;ui._render_center(true),115,33,TEAL)
		if actor_expanded==key:
			var details=GridContainer.new();details.columns=4;details.add_theme_constant_override("h_separation",8);v.add_child(details)
			for metric in METRICS:
				if not entry.has(metric):continue
				var detail=ui._h(details,6);detail.size_flags_horizontal=Control.SIZE_EXPAND_FILL
				ui._text(detail,METRICS[metric],15,MUTED).size_flags_horizontal=Control.SIZE_EXPAND_FILL
				ui._text(detail,_number(entry,metric),16,IVORY)
			if bool(entry.get("forfeit",false)):ui._text(v,"Сражение завершено сдачей.",15,MUTED)
