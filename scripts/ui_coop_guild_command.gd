extends RefCounted
## Compact shared presentation of actor-owned guild titles and official fixtures.
## A click only requests the exact advertised mutation/offer; host revalidates.
const GOLD=Color("e4c28a")
const IVORY=Color("eee9df")
const MUTED=Color("adb8bd")
const GREEN=Color("9cd09b")
const RED=Color("ea9b8a")
const TEAL=Color("7dc5c8")
const Command=preload("res://scripts/coop_guild_command.gd")
const KIND_LABEL={"guild_war":"Турнир 5×5","guild_mass_war":"Турнир 30×30"}

static func _with_revision(args:Dictionary,revision:int)->Dictionary:
	return args.merged({"view_revision":revision},true)

static func _name(record:Dictionary)->String:
	return "%s · %s · тактик ур. %d"%[str(record.get("name","")), "Игрок" if record.get("kind")=="human" else "NPC",int(record.get("level",1))]

static func _time(ms:int)->String:
	var min_total:int=floori(float(ms)/60000.0)
	return "%d д. %02d:%02d" % [floori(float(min_total)/1440.0)+1,floori(float(min_total%1440)/60.0),min_total%60]

static func _act(ui,parent:Control,label:String,action:String,args:Dictionary,revision:int,send:Callable,busy:bool,accent:Color=GOLD)->Button:
	var payload:=_with_revision(args,revision)
	var button:Button=ui._button(parent,label,func():send.call(action,payload),0,34,accent)
	button.disabled=busy
	return button

static func render(ui,parent:Control,view:Dictionary,busy:bool,revision:int,send:Callable,battle:Callable)->void:
	if view.is_empty():
		ui._text(parent,"Командование и турниры доступны участникам гильдии после подтверждения состава.",16,MUTED,true);return
	var title:Dictionary=view.get("title",{})
	var scope:Dictionary=view.get("scope",{})
	var group:VBoxContainer=ui._v(ui._panel(parent,Color("1b2630"),Color("665942"),8),5)
	ui._heading(group,"Командование","Отдельная роль. Не выдаёт права главы или казны.")
	ui._text(group,"Ваш уровень тактика: %d"%int(title.get("own_level",1)),17,GOLD)
	var active:Dictionary=title.get("active",{})
	var pending:Dictionary=title.get("pending",{})
	ui._text(group,"Действующий командир: "+("не назначен" if active.is_empty() else _name(active)),18,TEAL,true)
	if not active.is_empty() and active.get("kind")=="human":
		ui._text(group,"Опыт начисляется только за реальные принятые игровые решения, не за должность или обычный автобой.",14,MUTED,true)
	if not pending.is_empty():
		ui._text(group,"Открыто персональное предложение: "+_name(pending),16,IVORY,true)
	var stamp:Dictionary={"expected_revision":int(title.get("revision",0))}
	var row:HBoxContainer=ui._h(group,8)
	if title.get("may_respond",false):
		_act(ui,row,"Принять должность","tactic_respond_human",stamp.merged({"accept":true}),revision,send,busy,GREEN)
		_act(ui,row,"Отказаться","tactic_respond_human",stamp.merged({"accept":false}),revision,send,busy,RED)
	if title.get("may_resign",false):_act(ui,row,"Сложить полномочия","tactic_resign_human",stamp,revision,send,busy,RED)
	if title.get("may_revoke",false):_act(ui,row,"Отозвать назначение","tactic_revoke",stamp,revision,send,busy,RED)
	if title.get("may_offer",false):
		var candidates:Array=title.get("candidates",[])
		if not candidates.is_empty():
			var choose_row:HBoxContainer=ui._h(group,8)
			var select:=OptionButton.new();select.size_flags_horizontal=Control.SIZE_EXPAND_FILL;select.custom_minimum_size.y=34
			for candidate in candidates:
				select.add_item(_name(candidate));select.set_item_metadata(select.item_count-1,candidate)
			select.select(0);choose_row.add_child(select)
			var offer:Button=ui._button(choose_row,"Предложить должность",func():
				var target:Dictionary=select.get_selected_metadata()
				var args:Dictionary=stamp.merged({"target_id":target["id"],"joined_ms":target["joined_ms"]})
				send.call("tactic_offer_human" if target["kind"]=="human" else "tactic_offer_npc",_with_revision(args,revision)),0,34,GOLD)
			offer.disabled=busy;select.disabled=busy
		else:ui._text(group,"Нет других действительных участников для назначения.",15,MUTED,true)
	var season:Dictionary=view.get("season",{})
	if season.is_empty():return
	var board:VBoxContainer=ui._v(ui._panel(parent,Color("1b2630"),Color("536f75"),8),6)
	ui._heading(board,"Официальные турниры","Запись по сезону. Общая сетка и реальные составы.")
	ui._text(board,"Закрытие регистрации: "+_time(int(season["registration_end_ms"])),15,MUTED)
	for kind in Command.KINDS:
		var mode:Dictionary=season.get("modes",{}).get(kind,{})
		if mode.is_empty():continue
		var bar:HBoxContainer=ui._h(board,8)
		ui._text(bar,str(KIND_LABEL[kind])+" · "+("гильдия зарегистрирована" if mode["registered"] else "не заявлена")+" · заявок %d"%int(mode["registered_count"]),17,TEAL,true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var base:Dictionary={"kind":kind,"epoch":season["epoch"],"joined_ms":scope["joined_ms"]}
		if mode["can_register"]:_act(ui,bar,"Зарегистрировать","tournament_register",base,revision,send,busy,GREEN)
		for fixture in mode.get("own_rows",[]):
			var card:VBoxContainer=ui._v(ui._panel(board,Color("202b32"),Color("4a565d"),6),4)
			ui._text(card," · ".join(fixture["names"]),17,IVORY,true)
			var status:String=str({"waiting":"Ожидает","running":"Идёт бой","settled":"Завершён","void":"Не состоялся"}.get(fixture["status"],fixture["status"]))
			ui._text(card,"%s · согласились %d / %d · окно %s — %s"%[status,int(fixture["consent"][0]),int(fixture["consent"][1]),_time(int(fixture["open_ms"])),_time(int(fixture["close_ms"]))],14,MUTED,true)
			var outcome:String=str(fixture.get("winner",""))
			if not outcome.is_empty():ui._text(card,"Победитель: "+outcome,15,GREEN)
			if not str(fixture.get("receipt","")).is_empty():ui._text(card,"Квитанция: "+str(fixture["receipt"]),13,MUTED)
			var buttons:HBoxContainer=ui._h(card,6)
			if fixture["can_rsvp"]:
				var personal:Dictionary=base.merged({"match_id":fixture["id"]})
				_act(ui,buttons,"Участвую" if fixture["rsvp"]!="yes" else "Участие подтверждено","tournament_rsvp",personal.merged({"yes":true}),revision,send,busy or fixture["rsvp"]=="yes",GREEN)
				_act(ui,buttons,"Не участвую" if fixture["rsvp"]!="no" else "Отказ подтверждён","tournament_rsvp",personal.merged({"yes":false}),revision,send,busy or fixture["rsvp"]=="no",RED)
			if fixture.get("can_offer_shared",false) and battle.is_valid():
				var params:Dictionary={"tournament":{"epoch":season["epoch"],"match_id":fixture["id"]}}
				ui._button(buttons,"Предложить точный совместный бой",func():battle.call(kind,params),0,35,TEAL).disabled=busy

static func host(ui,parent:Control,busy:bool)->void:
	var game=ui.game
	var current:Dictionary=Command.current(game,"player")
	var view:Dictionary=Command.public_view(game,"player",current)
	var session:Node=game.get_node_or_null("/root/CoopSession")
	var submit:=func(action:String,args:Dictionary):
		var actual:Dictionary=Command.current(game,"player")
		var result:Dictionary=Command.execute(game,"player",action,args,actual)
		ui._show_notice("Сохранено." if result.get("ok",false) else str(result.get("error","Действие недоступно.")))
		ui._render_center()
	var battle:=func(kind:String,params:Dictionary):
		if session==null or session.mode!="host":return
		var result:Dictionary=session.host_battle("battle_offer",{"kind":kind,"parameters":params,"manual":false})
		ui._show_notice("Предложение ожидает отдельного подтверждения." if result.get("ok",false) else str(result.get("error","Матч недоступен.")))
		ui._render_center()
	render(ui,parent,view,busy,0,submit,battle)
