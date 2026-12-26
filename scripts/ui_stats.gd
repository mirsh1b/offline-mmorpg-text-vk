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
const METRICS={"damage":"Урон нанесён","damage_taken":"Урон получен","shield_absorbed":"Поглощено щитом","shield_damage":"Урон по щиту","shield_granted":"Создано щитов","armor_prevented":"Предотвращено бронёй","overkill":"Избыточный урон","healing":"Исцеление","lifesteal_healed":"Вампиризм","heals":"Исцелений","attacks":"Атак","hits":"Попаданий","misses":"Промахов","dodges":"Уклонений","crits":"Критов","crit_damage":"Крит. урон","cc_applied":"Контроль наложен","cc_turns":"Ходы контроля","cc_received":"Контроль получен","bleeds":"Кровотечения","burns":"Горение","withers":"Истощение","turns":"Ходов","turns_skipped":"Пропущено ходов","kills":"Убийств","deaths":"Смертей","max_hp":"Макс. HP","final_hp":"HP в конце","rage_gained":"Ярость накоплена","rage_spent":"Ярость потрачена","cleave_hits":"Попадания рассечения","cleave_damage":"Урон рассечения","marks_applied":"Прицелы установлены","marks_consumed":"Прицелы израсходованы","volley_hits":"Попадания града стрел","volley_damage":"Урон града стрел"}
const CLASS_METRICS=["rage_gained","rage_spent","cleave_hits","cleave_damage","marks_applied","marks_consumed","volley_hits","volley_damage"]
const SORTS=["damage","damage_taken","shield_absorbed","healing","crits","cc_applied","turns","kills"]
var ui
var sort_key="damage"
var page=0
var side_filter=-1
var expanded=""
var actor_page=0
var actor_expanded=""

func render_scoreboard(owner,record:Dictionary)->void:
	ui=owner
	ui._heading(ui.center,"Статистика боя · "+str(record.get("title","Сражение")),"Все значения рассчитаны самим боевым движком из состоявшихся действий. Никаких оценочных или случайных показателей.")
	var rows=_rows(record)
	if rows.is_empty():ui._text(ui.center,"Подробная статистика для этой сохранённой записи недоступна.",18,MUTED,true);return
	var winner=int(record.get("winner",-1))
	var status="Победа стороны I" if winner==0 else ("Победа стороны II" if winner==1 else "Вклад участников")
	for row in rows:
		if str(row.get("id",""))==str(ui._actor().get("id","player")) and winner>=0 and int(row.get("side",-1))>=0:status="Ваша победа" if int(row.side)==winner else "Ваше поражение";break
	ui._text(ui.center,"%s · %d бойцов с реальными показателями" % [status,rows.size()],23,GREEN if winner==0 else (RED if winner==1 else GOLD),true)
	_mvp(ui.center,record.get("mvp",{}),rows)
	var filter=ui._h(ui.center,7)
	var sort=OptionButton.new()
	for key in SORTS:sort.add_item(METRICS[key])
	sort.select(maxi(0,SORTS.find(sort_key)))
	sort.item_selected.connect(func(idx):sort_key=SORTS[idx];page=0;ui._render_center())
	filter.add_child(sort)
	var side=OptionButton.new();side.add_item("Все бойцы");side.add_item("Сторона I");side.add_item("Сторона II");side.select(side_filter+1)
	side.item_selected.connect(func(idx):side_filter=idx-1;page=0;ui._render_center());filter.add_child(side)
	ui._button(filter,"‹ К результату",func():ui._go(ui.score_return),130,39,TEAL)
	ui._button(filter,"В историю боёв",func():ui.stats_actor_id=str(ui._actor().get("id",""));ui._go("stats"),157,39)
	var filtered:Array=[]
	for row in rows:
		if side_filter<0 or int(row.get("side",-1))==side_filter:filtered.append(row)
	filtered.sort_custom(func(a,b):
		if float(a.get(sort_key,-1))!=float(b.get(sort_key,-1)):return float(a.get(sort_key,-1))>float(b.get(sort_key,-1))
		return int(a.get("index",0))<int(b.get("index",0))
	)
	var pages=maxi(1,ceili(float(filtered.size())/PAGE));page=clampi(page,0,pages-1)
	_pager(pages,filtered.size())
	var headers=ui._h(ui.center,8)
	for pair in [["Боец",300],["Сторона",100],["Урон",115],["Получено",115],["Щит",100],["Лечение",100],["Крит",75],["Контроль",85],["Ходы",75],["Исход",105]]:
		var label=ui._text(headers,pair[0],14,MUTED);label.custom_minimum_size.x=pair[1]
	for row in filtered.slice(page*PAGE,mini(filtered.size(),(page+1)*PAGE)):_row(ui.center,row)
	_pager(pages,filtered.size())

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

func _number(row:Dictionary,key:String)->String:
	if not row.has(key):
		var alias={"damage_taken":"damage_received","shield_absorbed":"absorbed","crits":"crit_hits"}.get(key,"")
		if not alias.is_empty() and row.has(alias):return ui._fmt(row[alias])
		return "—"
	return ui._fmt(row[key])

func _mvp(parent:Control,mvp,rows:Array)->void:
	if not mvp is Dictionary or mvp.is_empty():return
	var cards=ui._h(parent,6)
	for key in (["left","right"] if mvp.has("left") and mvp.has("right") else mvp.keys()):
		var side=mvp[key]
		if not side is Dictionary:continue
		var card=ui._panel(cards,PANEL,EDGE,8);card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var v=ui._v(card,3)
		var title="Лидеры стороны I" if str(key) in ["0","a","left","allies"] else ("Лидеры стороны II" if str(key) in ["1","b","right","enemies"] else "Лучшие бойцы")
		ui._text(v,title,19,GOLD)
		var roles=GridContainer.new();roles.columns=2;roles.add_theme_constant_override("h_separation",10);roles.add_theme_constant_override("v_separation",3);v.add_child(roles)
		for role in side:
			var entry=side[role]
			var id="";var name="";var value=""
			if entry is Dictionary:
				id=str(entry.get("id",entry.get("actor_id","")));name=str(entry.get("nick",""));value=str(entry.get("value",entry.get("amount","")))
			else:id=str(entry)
			if name.is_empty():
				for row in rows:
					if str(row.get("id",""))==id or str(row.get("index",""))==id:name=str(row.get("nick","?"));break
			if name.is_empty():continue
			var detail=ui._text(roles,"%s: %s%s" % [{"damage":"Урон","tank":"Защита","heal":"Лечение","healing":"Лечение","cc":"Контроль"}.get(str(role),str(role)),name," · "+value if not value.is_empty() else ""],15,TEAL,true)
			detail.size_flags_horizontal=Control.SIZE_EXPAND_FILL

func _row(parent:Control,row:Dictionary)->void:
	var id=str(row.get("id",""));var key=str([id,row.get("index",0)])
	var card=PanelContainer.new();card.add_theme_stylebox_override("panel",ui._flat_box(PANEL,Color("3c4a4e"),6,2,true));parent.add_child(card)
	var v=ui._v(card,3);var h=ui._h(v,8)
	var who=ui._h(h,5);who.custom_minimum_size.x=294
	var actor=ui._find_actor(id)
	if not actor.is_empty():ui._portrait(who,actor,25)
	var name=ui._text(who,str(row.get("nick",id)),16,IVORY);name.size_flags_horizontal=Control.SIZE_EXPAND_FILL;name.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	name.tooltip_text=str(row.get("nick",id))
	var side=int(row.get("side",-1));var side_label=ui._text(h,"I" if side==0 else ("II" if side==1 else "—"),15,TEAL if side==0 else RED if side==1 else MUTED);side_label.custom_minimum_size.x=100
	for pair in [["damage",115],["damage_taken",115],["shield_absorbed",100],["healing",100],["crits",75],["cc_applied",85],["turns",75]]:
		var label=ui._text(h,_number(row,pair[0]),15,IVORY);label.custom_minimum_size.x=pair[1]
	var res=str(row.get("result",""))
	var result_label=ui._text(h,{"win":"Победа","loss":"Поражение","won":"Победа","lost":"Поражение"}.get(res,res if not res.is_empty() else "—"),15,IVORY);result_label.custom_minimum_size.x=105
	ui._button(h,"Скрыть" if expanded==key else "Детали",func():expanded="" if expanded==key else key;ui._render_center(true),93,32,TEAL)
	if not ui._find_actor(id).is_empty():ui._button(h,"Профиль",func():ui._profile(id),96,32)
	if expanded==key:
		var grid=GridContainer.new();grid.columns=4;grid.add_theme_constant_override("h_separation",6);v.add_child(grid)
		for metric in METRICS:
			if not row.has(metric):continue
			var box=ui._h(grid,5);box.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			ui._text(box,METRICS[metric],14,MUTED).size_flags_horizontal=Control.SIZE_EXPAND_FILL
			ui._text(box,_number(row,metric),16,IVORY)

func _pager(pages:int,count:int)->void:
	var h=ui._h(ui.center,7)
	var prev=ui._button(h,"‹ Назад",func():page-=1;ui._render_center(),104,34);prev.disabled=page<=0
	var note=ui._text(h,"Страница %d / %d · %d бойцов" % [page+1,pages,count],16,MUTED);note.size_flags_horizontal=Control.SIZE_EXPAND_FILL;note.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var next=ui._button(h,"Далее ›",func():page+=1;ui._render_center(),104,34);next.disabled=page>=pages-1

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
			ui._text(c,"Сумма учтённых действий" if metric in CLASS_METRICS else "Среднее: %.1f" % (float(totals[metric])/battles),13,TEAL)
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
