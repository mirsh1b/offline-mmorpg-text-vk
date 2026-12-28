extends RefCounted
## Actor-specific legal choices only. The client never invents a target,
## roster, dungeon stage, floor, price or energy reservation.
const Personal=preload("res://scripts/coop_personal.gd")
const Shared=preload("res://scripts/coop_shared_battle.gd")
const DIFFICULTY={"normal":"Обычный","elite":"Элитный","heroic":"Героический"}
const FORMATION={"auto":"Авто","front":"Передний ряд","back":"Задний ряд"}
const PAGE:int=10
var ui
var menu
var shared:bool=false
var category:String=""
var page:int=0
var rows:VBoxContainer
var label:Label
var mode_toggle:CheckButton
var manual:bool=false
var rendered:Dictionary={}
var requested_at:int=-10000
var request_revision:int=-1
var chosen:String=""
var own_ids:Array=[]
var enemy_ids:Array=[]
var pick_button:Button

func _init(owner,coop_menu)->void:
	ui=owner;menu=coop_menu

static func _view(s:Dictionary)->Dictionary:
	if not s.get("mode") in ["host","guest"] or not bool(s.get("world_ready",false)) or bool(s.get("pending_save",false)) or bool(s.get("personal_blocked",true)):return {}
	var views:Variant=s.get("views",{});var revisions:Variant=s.get("view_revisions",{})
	var revision:Variant=s.get("personal_revision")
	if not views is Dictionary or not revisions is Dictionary or not revision is int or revision<0 or revisions.get("personal")!=revision:return {}
	var v:Variant=views.get("personal",{})
	if not v is Dictionary or v.get("actor_id")!=s.get("actor_id"):return {}
	return v

static func _busy(s:Dictionary)->bool:
	var a:Dictionary=s.get("activity",{})
	return bool(s.get("pending_save",false)) or bool(s.get("pending_command",false)) or bool(a.get("busy",false)) or not a.get("active",{}).is_empty() or not str(a.get("clock_error","")).is_empty()

func mount(parent:Control,shared_only:bool=false)->void:
	shared=shared_only;category="party" if shared else "dungeon"
	var tabs:HBoxContainer=ui._h(parent,4)
	var definitions:Array=[["party","Группа"],["raid","Рейд"],["war","Гильд. война"],["human_arena","Дуэль"]] if shared else [["dungeon","Подземелья"],["tower","Башня"],["boss","Босс"],["arena","Арена"],["formation","Строй"]]
	for entry in definitions:
		var key:String=entry[0]
		menu._button(tabs,entry[1],"coop_activity_tab_"+key,func():_switch(key),0,34,menu.TEAL)
	var info:HBoxContainer=ui._h(parent,5)
	label=ui._text(info,"Ожидаем выбор хозяина…",15,menu.MUTED,true);label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	mode_toggle=CheckButton.new();mode_toggle.text="Ручной бой";mode_toggle.set_meta("coop_activity_manual",true)
	mode_toggle.toggled.connect(func(value:bool):manual=value)
	info.add_child(mode_toggle)
	var scroll:=ScrollContainer.new();scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal=Control.SIZE_EXPAND_FILL;scroll.custom_minimum_size.y=clampi(roundi(ui.get_viewport_rect().size.y*.36),230,450)
	parent.add_child(scroll);rows=ui._v(scroll,5);rows.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	refresh(menu._status())

func dispose()->void:
	rendered={};own_ids.clear();enemy_ids.clear();chosen="";rows=null;label=null;mode_toggle=null;pick_button=null

func _switch(key:String)->void:
	if category==key:return
	category=key;page=0;chosen="";own_ids.clear();enemy_ids.clear();rendered={};refresh(menu._status())

func _request(s:Dictionary,v:Dictionary)->void:
	if s.get("mode")!="guest" or not bool(s.get("connected",false)) or bool(s.get("pending_save",false)) or bool(s.get("personal_blocked",true)):return
	var rev:int=int(s.get("personal_revision",-1));var now:int=Time.get_ticks_msec()
	if rev<0 or (rev==request_revision and now-requested_at<2200):return
	request_revision=rev;requested_at=now
	menu.session.request_view("personal")

func revoke_if_needed(s:Dictionary)->void:
	if not is_instance_valid(rows):return
	var v:Dictionary=_view(s)
	if v.is_empty() or (shared and v.get("shared",{}).is_empty()):
		rendered={};chosen="";own_ids.clear();enemy_ids.clear();pick_button=null
		ui._clear(rows)

func refresh(s:Dictionary)->void:
	if not is_instance_valid(rows):return
	revoke_if_needed(s)
	var v:Dictionary=_view(s)
	_request(s,v)
	if v.is_empty() or (shared and v.get("shared",{}).is_empty()):
		label.text="Ожидаем подтверждённые доступные действия хозяина."
		mode_toggle.disabled=true
		return
	mode_toggle.disabled=false;mode_toggle.visible=category!="formation"
	label.text="Выбор настоящего состава. Резерв только после явных согласий." if shared else ("Герой занят; можно изучать доступные действия." if _busy(s) else "Выберите доступное действие и режим боя.")
	var key:Dictionary={"actor":v.get("actor_id"),"category":category,"page":page,"busy":_busy(s),"items":v.get("shared",{}) if shared else v.get(category if category in ["tower","boss","arena","formation"] else "dungeons"),"choice":chosen,"own":own_ids,"enemy":enemy_ids}
	if rendered!=key or rows.get_child_count()==0:
		# Never replace a held control merely because another world tick
		# changed an unrelated readiness row. All clicks re-read the view.
		if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or rendered.is_empty():
			rendered=key.duplicate(true);ui._clear(rows);pick_button=null
			if shared:_render_shared(s,v)
			else:_render_personal(s,v)
	if is_instance_valid(pick_button):
		pick_button.disabled=not _shared_allowed(s,_plan(v))

func _card(parent:Control)->VBoxContainer:
	var panel:PanelContainer=ui._panel(parent,Color("17242b"),Color("4e605f"),4)
	return ui._v(panel,4)

func _option(parent:Control,options:Array,active:String,handler:Callable)->void:
	var select:=OptionButton.new();select.custom_minimum_size.y=36;select.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	for option in options:
		select.add_item(str(option["title"]));select.set_item_metadata(select.item_count-1,option["key"])
		if option["key"]==active:select.select(select.item_count-1)
	select.item_selected.connect(func(idx:int):
		var value:Variant=select.get_item_metadata(idx)
		if value is String:handler.call(value)
	)
	parent.add_child(select)

func _personal_rows(v:Dictionary,c:String)->Array:
	var raw:Variant=v.get("dungeons" if c=="dungeon" else c,[])
	if c=="boss":return [raw] if raw is Dictionary and not raw.is_empty() else []
	return raw if raw is Array else []

func _personal_args(c:String,row:Dictionary)->Dictionary:
	match c:
		"dungeon":
			if row.get("dungeon_id") is int and row.get("stage") is int and row.get("difficulty") in DIFFICULTY:return {"dungeon_id":row["dungeon_id"],"stage":row["stage"],"difficulty":row["difficulty"]}
		"tower":
			if row.get("floor") is int:return {"floor":row["floor"]}
		"arena":
			if row.get("id") is String and not row["id"].is_empty():return {"target_id":row["id"]}
	return {}

func _personal_current(v:Dictionary,c:String,args:Dictionary)->Dictionary:
	for row in _personal_rows(v,c):
		if row is Dictionary and _personal_args(c,row)==args and row.get("can_start",false)==true:return row
	return {}

func _send_personal(c:String,base_args:Dictionary)->void:
	var s:Dictionary=menu._status();var v:Dictionary=_view(s)
	if s.get("mode")!="guest" or v.is_empty() or _busy(s) or not c in s.get("supported_actions",[]):return
	var args:Dictionary=base_args.duplicate(true)
	if c=="formation":
		if not args.get("value") in v.get("formation_options",[]):return
	else:
		if _personal_current(v,c,args).is_empty():
			menu._error({"error":"Действие изменилось. Обновите подтверждённый выбор."},"Действие недоступно.");return
		args["manual"]=manual
	if not Personal.valid_command(c,args):return
	var result:Dictionary=menu.session.submit(c,args)
	if not result.get("ok",false):menu._error(result,"Действие не принято.")
	elif manual and c!="formation":menu.open_guest_manual()
	else:menu.refresh()

func _pager(parent:Control,total:int)->void:
	if total<=1:return
	var p:HBoxContainer=ui._h(parent,5)
	menu._button(p,"‹","coop_activity_previous",func():page=maxi(0,page-1);rendered={};refresh(menu._status()),48,32,menu.MUTED).disabled=page<=0
	var l:Label=ui._text(p,"%d / %d"%[page+1,total],15,menu.MUTED,true)
	l.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	menu._button(p,"›","coop_activity_next",func():page=mini(total-1,page+1);rendered={};refresh(menu._status()),48,32,menu.MUTED).disabled=page+1>=total

func _render_personal(s:Dictionary,v:Dictionary)->void:
	if category=="formation":
		ui._text(rows,"Текущий строй: "+str(FORMATION.get(v.get("formation"),"—")),18,menu.GOLD,true)
		var bar:HBoxContainer=ui._h(rows,5)
		for value in v.get("formation_options",[]):
			if not value in FORMATION:continue
			var key:String=value
			menu._button(bar,FORMATION[key],"coop_formation_"+key,func():_send_personal("formation",{"value":key}),0,40,menu.TEAL).disabled=_busy(s) or key==v.get("formation")
		return
	var entries:Array=_personal_rows(v,category)
	if category=="dungeon":
		var options:Array=[]
		for row in entries:
			if not row is Dictionary or not row.get("dungeon_id") is int or not row.get("difficulty") in DIFFICULTY:continue
			var key:String="%s:%s"%[row["difficulty"],row["dungeon_id"]]
			if not options.any(func(o):return o["key"]==key):
				options.append({"key":key,"title":"%s · %s"%[DIFFICULTY[row["difficulty"]],row.get("name",row.get("title",""))]})
		if not options.is_empty():
			if not options.any(func(o):return o["key"]==chosen):chosen=options[0]["key"]
			_option(rows,options,chosen,func(key:String):chosen=key;page=0;rendered={};refresh(menu._status()))
			entries=entries.filter(func(row):return row is Dictionary and "%s:%s"%[row.get("difficulty"),row.get("dungeon_id")]==chosen)
	var total:int=maxi(1,ceili(float(entries.size())/PAGE))
	page=clampi(page,0,total-1)
	_pager(rows,total)
	for row in entries.slice(page*PAGE,mini(entries.size(),(page+1)*PAGE)):
		if not row is Dictionary or not row.get("title") is String or not row.get("can_start") is bool:continue
		var kind:String=category;var args:Dictionary=_personal_args(kind,row)
		if kind!="boss" and args.is_empty():continue
		var card:HBoxContainer=ui._h(_card(rows),8)
		var text:VBoxContainer=ui._v(card,2);text.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(text,str(row["title"])+(" · ELO %s"%row.get("rating","") if kind=="arena" else ""),17,menu.IVORY,true)
		ui._text(text,"%s энергии · %s"%[row.get("cost","—"),"Доступно" if row["can_start"] else str(row.get("reason","Недоступно"))],15,menu.MUTED,true)
		menu._button(card,"Начать","coop_activity_"+kind,func():_send_personal(kind,args),115,38,menu.GOLD).disabled=_busy(s) or not row["can_start"]
	if entries.is_empty():ui._text(rows,"Сейчас нет подтверждённых вариантов.",16,menu.MUTED,true)

func _shared_data(v:Dictionary)->Dictionary:
	var value:Variant=v.get("shared",{})
	return value if value is Dictionary and value.get("actor_id")==v.get("actor_id") else {}

func _configurations(v:Dictionary)->Array:
	var data:Dictionary=_shared_data(v);var options:Array=[]
	if category=="raid":
		for raid in data.get("guild",{}).get("raids",[]):
			if raid is Dictionary and raid.get("raid_id") is int:options.append({"key":"raid:%d"%raid["raid_id"],"title":str(raid.get("name","Рейд")),"entry":raid})
	elif category=="war":
		for war in data.get("guild",{}).get("wars",[]):
			if not war is Dictionary or not war.get("kind") in ["guild_war","guild_mass_war"]:continue
			for enemy in war.get("targets",[]):
				if not enemy is Dictionary or not enemy.get("id") is String:continue
				options.append({"key":str(war["kind"])+":"+enemy["id"],"title":("30×30" if war["kind"]=="guild_mass_war" else "Война")+" · "+str(enemy.get("name","")),"entry":war,"enemy":enemy})
	return options

func _plan(v:Dictionary)->Dictionary:
	var data:Dictionary=_shared_data(v)
	if category=="party":
		var p:Dictionary=data.get("party",{})
		if p.is_empty() or not p.get("dungeon_id") is int or not p.get("stage") is int or not p.get("difficulty") in DIFFICULTY:return {}
		return {"key":"party:"+str(p.get("id","")),"title":str(p.get("name","Группа"))+" · этап %d"%p["stage"],"kind":"party_dungeon","args":{"dungeon_id":p["dungeon_id"],"stage":p["stage"],"difficulty":p["difficulty"]},"ready":bool(p.get("can_offer",false)),"own":p.get("members",[]),"enemy":[],"min":int(p.get("min_members",0)),"max":int(p.get("max_members",0)),"cost":int(p.get("cost",0))}
	for option in _configurations(v):
		if option["key"]!=chosen:continue
		var e:Dictionary=option["entry"];var enemy:Dictionary=option.get("enemy",{})
		var kind:String="guild_raid" if category=="raid" else e["kind"]
		var args:Dictionary={"raid_id":e["raid_id"]} if category=="raid" else {"target_guild_id":enemy["id"]}
		return {"key":chosen,"title":option["title"],"kind":kind,"args":args,"ready":bool(e.get("can_offer",false)) if category=="raid" else bool(enemy.get("can_offer",false)),"own":e.get("members",[]),"enemy":enemy.get("members",[]),"min":int(e.get("min_members",0)),"max":int(e.get("max_members",0)),"cost":int(e.get("cost",0))}
	return {}

func _ready_ids(roster:Array)->Array:
	var ids:Array=[]
	for actor in roster:
		if actor is Dictionary and actor.get("ready")==true and actor.get("id") is String and not actor["id"].is_empty() and not actor["id"] in ids:ids.append(actor["id"])
	return ids

func _shared_allowed(s:Dictionary,plan:Dictionary)->bool:
	if plan.is_empty() or _busy(s) or not plan["ready"] or s.get("battle_offer",{}).get("state")=="waiting":return false
	var own:Array=_ready_ids(plan["own"]);var enemy:Array=_ready_ids(plan["enemy"]);var min_count:int=plan["min"];var max_count:int=plan["max"]
	if min_count<1 or max_count<min_count or own_ids.size()<min_count or own_ids.size()>max_count or not s.get("actor_id") in own_ids or not own_ids.all(func(id):return id in own):return false
	if plan["kind"] in ["guild_war","guild_mass_war"] and (enemy_ids.size()<min_count or enemy_ids.size()>max_count or not enemy_ids.all(func(id):return id in enemy)):return false
	# Shared authority accepts the actual guest, not counterfeit NPCs.
	for actor in plan["own"]+plan["enemy"]:
		if actor is Dictionary and actor.get("human")==true and actor.get("id")!="player" and actor.get("id") in own_ids+enemy_ids:return true
	return false

func _roster(parent:Control,title:String,actors:Array,selected:Array,max_count:int)->void:
	var box:VBoxContainer=_card(parent);box.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var chosen_label:Label=ui._text(box,"%s · %d/%d"%[title,selected.size(),max_count],16,menu.GOLD,true)
	var buttons:HBoxContainer=ui._h(box,5)
	menu._button(buttons,"Готовые","coop_roster_ready",func():
		selected.assign(_ready_ids(actors).slice(0,max_count));rendered={};refresh(menu._status())
	,0,30,menu.TEAL)
	menu._button(buttons,"Очистить","coop_roster_clear",func():selected.clear();rendered={};refresh(menu._status()),0,30,menu.MUTED)
	for actor in actors:
		if not actor is Dictionary or not actor.get("id") is String or not actor.get("nick") is String:continue
		var id:String=actor["id"]
		var check:=CheckBox.new();check.text="%s · ур. %s%s"%[actor["nick"],actor.get("level","—")," · игрок" if actor.get("human",false) else ""]
		check.set_meta("coop_roster_actor_id",id);check.button_pressed=id in selected;check.disabled=not bool(actor.get("ready",false))
		check.tooltip_text=str(actor.get("reason","")) if check.disabled else str(actor.get("class_id",""))
		check.toggled.connect(func(on:bool):
			if on and not id in selected:
				if selected.size()>=max_count:check.set_pressed_no_signal(false);return
				selected.append(id)
			elif not on:selected.erase(id)
			chosen_label.text="%s · %d/%d"%[title,selected.size(),max_count]
			if is_instance_valid(pick_button):pick_button.disabled=not _shared_allowed(menu._status(),_plan(_view(menu._status())))
		)
		box.add_child(check)

func _dispatch_shared(kind:String,args:Dictionary)->void:
	var s:Dictionary=menu._status()
	var packet:Dictionary={"kind":kind,"parameters":args,"manual":manual}
	if _busy(s) or not "battle_offer" in s.get("battle_actions",[]) or not Shared.valid_command("battle_offer",packet):return
	var r:Dictionary=menu.session.host_battle("battle_offer",packet) if s.get("mode")=="host" else menu.session.submit("battle_offer",packet)
	if not r.get("ok",false):menu._error(r,"Предложение не принято.")
	else:menu.open_battle_consent()

func _send_plan()->void:
	var s:Dictionary=menu._status();var p:Dictionary=_plan(_view(s))
	if not _shared_allowed(s,p):
		menu._error({"error":"Состав или доступ изменился. Выберите готовых участников заново."},"Предложение недоступно.");return
	var args:Dictionary=p["args"].duplicate(true);args["member_ids"]=own_ids.duplicate()
	if p["kind"] in ["guild_war","guild_mass_war"]:args["enemy_ids"]=enemy_ids.duplicate()
	_dispatch_shared(p["kind"],args)

func _duel(target:String)->void:
	var s:Dictionary=menu._status()
	if _busy(s) or s.get("battle_offer",{}).get("state")=="waiting":return
	for other in _shared_data(_view(s)).get("human_arena",[]):
		if other.get("id")==target and other.get("ready")==true:
			_dispatch_shared("arena",{"target_id":target});return
	menu._error({"error":"Игрок больше не готов к дуэли."},"Предложение недоступно.")

func _render_shared(s:Dictionary,v:Dictionary)->void:
	if category=="human_arena":
		var list:Array=_shared_data(v).get("human_arena",[])
		for other in list:
			if not other is Dictionary or not other.get("id") is String:continue
			var id:String=other["id"]
			var row:HBoxContainer=ui._h(_card(rows),5)
			ui._text(row,"%s · ур. %s"%[other.get("nick","Игрок"),other.get("level","—")],17,menu.IVORY,true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
			menu._button(row,"Предложить дуэль","coop_shared_duel",func():_duel(id),165,40,menu.GOLD).disabled=_busy(s) or not bool(other.get("ready",false))
		if list.is_empty():ui._text(rows,"Нет другого подключённого реального игрока.",16,menu.MUTED,true)
		return
	if category in ["raid","war"]:
		var options:Array=_configurations(v)
		if not options.is_empty():
			if not options.any(func(o):return o["key"]==chosen):chosen=options[0]["key"];own_ids.clear();enemy_ids.clear()
			_option(rows,options,chosen,func(key:String):chosen=key;own_ids.clear();enemy_ids.clear();rendered={};refresh(menu._status()))
	var p:Dictionary=_plan(v)
	if p.is_empty():
		ui._text(rows,"Нет подтверждённого состава или необходимых полномочий.",16,menu.MUTED,true);return
	if category=="party" and chosen!=p["key"]:chosen=p["key"];own_ids.clear();enemy_ids.clear()
	own_ids.assign(own_ids.filter(func(id):return id in _ready_ids(p["own"])))
	enemy_ids.assign(enemy_ids.filter(func(id):return id in _ready_ids(p["enemy"])))
	ui._text(rows,"%s · %d–%d участников · %d энергии"%[p["title"],p["min"],p["max"],p["cost"]],18,menu.IVORY,true)
	pick_button=menu._button(rows,"Подготовить предложение (не согласие)","coop_shared_offer",_send_plan,0,44,menu.GOLD)
	pick_button.disabled=not _shared_allowed(s,p)
	var teams:HBoxContainer=ui._h(rows,6)
	_roster(teams,"Своя сторона",p["own"],own_ids,p["max"])
	if not p["enemy"].is_empty():_roster(teams,"Соперники",p["enemy"],enemy_ids,p["max"])
	if not p["ready"]:ui._text(rows,"Этот бой пока недоступен: ожидание готовности / уровня / календаря. Хозяин проверит точный состав.",15,menu.MUTED,true)
