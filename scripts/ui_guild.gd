extends RefCounted

# Guild interface exclusively presents and invokes the persistent Guild/Game API.
const GOLD = Color("f6d590")
const IVORY = Color("f1f8fb")
const MUTED = Color("bfd2df")
const GREEN = Color("a0dc8b")
const RED = Color("f29685")
const PANEL = Color("132c3b")
const EDGE = Color("4a8296")
var ui
var Guild
var section = "members"
var selected_raid = 0
var selected_members: Array[String] = []
var selected_war_members: Array[String] = []
var mass_mode=false
var mass_members:Array[String]=[]
var mass_page=0
const MASS_PAGE=12
var search_query = ""
var selected_rival = ""
var catalog_page = 0
const PAGE_SIZE = 8

func render(owner) -> void:
	ui=owner
	Guild=load("res://scripts/guilds.gd")
	if Guild==null: return
	var actor=ui._actor()
	var guild=Guild.guild_of(ui.game,actor)
	if guild.is_empty():
		_render_catalog(actor)
		return
	ui._scene_banner("city",str(guild.get("name","Гильдия")),"Братство героев · совместные рейды, войны, казна и настоящая добыча",176)
	var card=ui._panel(ui.center,PANEL,EDGE,10)
	var v=ui._v(card,5)
	var row=ui._h(v,13)
	var emblem=ui._texture(row,ui.Art.icon("amulet","legendary",78) if ui.Art!=null else null,78,78)
	var info=ui._v(row,4)
	info.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var leader=ui._find_actor(str(guild.get("leader_id","")))
	ui._text(info,"Гильдия %d уровня · глава: %s" % [guild.get("level",1),leader.get("nick","?")],23,GOLD,true)
	ui._text(info,"%d / %d участников · рейтинг %d · победы %d / поражения %d" % [guild.get("members",[]).size(),Guild.capacity(guild),guild.get("rating",1000),guild.get("wins",0),guild.get("losses",0)],16,IVORY,true)
	ui._text(info,"Казна %s зол. · ваше звание: %s · взнос: %s зол." % [ui._fmt(guild.get("treasury",0)),Guild.rank_name(str(actor.get("guild_rank","member"))),ui._fmt(actor.get("guild_contrib",0))],17,GOLD,true)
	ui._button(row,"Обновить",ui._render_center,125,43)
	ui._button(row,"Выйти",func():_confirm_leave(),89,43,RED)
	ui._text(info,"Цель состава: %d / %d · стратегия: %s" % [guild.get("recruit_target",Guild.capacity(guild)),Guild.capacity(guild),{"elite":"Элита","balanced":"Баланс","mass":"Массовый набор"}.get(str(guild.get("strategy","balanced")),"Баланс")],15,MUTED,true)
	var bar=ProgressBar.new()
	var level=int(guild.get("level",1))
	bar.max_value=maxi(1,int(Guild.xp_needed(level)))
	bar.value=guild.get("xp",0)
	bar.show_percentage=false
	bar.custom_minimum_size.y=12
	v.add_child(bar)
	ui._text(v,"Опыт гильдии %s / %s" % [ui._fmt(guild.get("xp",0)),ui._fmt(bar.max_value)],13,MUTED)
	var tabs=ui._h(ui.center,5)
	for pair in [["members","Состав"],["recruit","Набор"],["raid","Рейды"],["war","Войны"],["treasury","Казна и трофеи"],["log","Хроника"]]:
		var button=ui._button(tabs,pair[1],func():section=pair[0];ui._render_center(),0,43)
		button.toggle_mode=true
		button.set_pressed_no_signal(section==pair[0])
		button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	match section:
		"members": _render_members(guild,actor)
		"recruit": _render_recruit(guild,actor)
		"raid": _render_raid(guild,actor)
		"war": _render_war(guild,actor)
		"treasury": _render_treasury(guild,actor)
		"log": _render_log(guild,actor)
		_: section="members";_render_members(guild,actor)

func _is_leader(actor:Dictionary)->bool:
	return str(actor.get("guild_rank",""))=="leader"

func _is_manager(actor:Dictionary)->bool:
	return str(actor.get("guild_rank","")) in ["leader","officer"]

func _available()->bool:
	return not ui._catching_up()

func _render_catalog(actor:Dictionary)->void:
	ui._scene_banner("city","Братства Рубежа","Сотни жителей объединяются в гильдии. Вступите в живое братство или создайте своё.",195)
	var split=ui._h(ui.center,10)
	var create_box=ui._panel(split,PANEL,EDGE,12)
	create_box.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var v=ui._v(create_box,8)
	ui._text(v,"Создать гильдию",27,GOLD)
	ui._text(v,"Стоимость: 200 золота. Вы станете главой и сможете распределять добычу, управлять казной и собирать отряды.",16,MUTED,true)
	var input=LineEdit.new()
	input.placeholder_text="Название братства"
	input.max_length=28
	input.custom_minimum_size.y=45
	v.add_child(input)
	var open=CheckButton.new()
	open.text="Открытый набор"
	open.button_pressed=true
	v.add_child(open)
	var create=ui._button(v,"Основать · 200 зол.",func():
		if input.text.strip_edges().is_empty():ui._show_notice("Введите название гильдии.")
		else:section="members";ui._action("guild_create",[input.text.strip_edges(),open.button_pressed])
	,0,45,GOLD)
	create.disabled=actor.get("gold",0)<200 or not _available()
	var invites_card=ui._panel(split,PANEL,EDGE,12)
	invites_card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var invv=ui._v(invites_card,6)
	ui._text(invv,"Приглашения",27,GOLD)
	var found=0
	for g in ui.game.guilds:
		for invitation in g.get("invitations",[]):
			if str(invitation.get("actor_id",""))!=str(actor.get("id","")):continue
			found+=1
			var row=ui._h(invv,6)
			ui._text(row,str(g.get("name","Гильдия")),18,IVORY,true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
			var accept=ui._button(row,"Принять",func():section="members";ui._action("guild_accept_invite",[str(g.get("id",""))]),105,36,GREEN)
			accept.disabled=not _available()
	if found==0:ui._text(invv,"Приглашений пока нет. Можно вступить в открытое братство или отправить заявку в закрытое.",17,MUTED,true)
	var title=ui._h(ui.center,8)
	ui._text(title,"Реестр гильдий",26,GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ui._button(title,"Обновить",ui._render_center,118,36)
	var guilds: Array=ui.game.guilds.duplicate()
	guilds.sort_custom(func(a,b):return int(a.get("rating",1000))>int(b.get("rating",1000)))
	var pages=maxi(1,ceili(float(guilds.size())/PAGE_SIZE))
	catalog_page=clampi(catalog_page,0,pages-1)
	for idx in range(catalog_page*PAGE_SIZE,mini(guilds.size(),(catalog_page+1)*PAGE_SIZE)):
		var g=guilds[idx]
		var card=ui._panel(ui.center,PANEL,EDGE,8)
		var row=ui._h(card,11)
		ui._texture(row,ui.Art.icon("amulet","epic",55) if ui.Art!=null else null,55,55)
		var info=ui._v(row,3)
		info.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(info,"#%d · %s" % [idx+1,g.get("name","Гильдия")],21,GOLD,true)
		var leader=ui._find_actor(str(g.get("leader_id","")))
		ui._text(info,"Глава: %s · Ур. %d · %d/%d · рейтинг %d · мин. ур. %d" % [leader.get("nick","?"),g.get("level",1),g.get("members",[]).size(),Guild.capacity(g),g.get("rating",1000),g.get("min_level",1)],15,MUTED,true)
		var pending=false
		for application in g.get("applications",[]):
			if str(application.get("actor_id",""))==str(actor.get("id","")):pending=true;break
		var btn=ui._button(row,"Заявка отправлена" if pending else ("Вступить" if g.get("open",false) else "Подать заявку"),func():section="members";ui._action("guild_apply",[str(g.get("id",""))]),165,42,GREEN)
		btn.disabled=pending or g.get("members",[]).size()>=Guild.capacity(g) or actor.get("level",1)<g.get("min_level",1) or not _available()
	if guilds.is_empty():ui._text(ui.center,"В мире пока нет гильдий. Вы можете основать первую.",18,MUTED,true)
	var nav=ui._h(ui.center,8)
	var prev=ui._button(nav,"‹ Назад",func():catalog_page-=1;ui._render_center(),100,34)
	prev.disabled=catalog_page<=0
	var page=ui._text(nav,"Страница %d / %d · %d гильдий" % [catalog_page+1,pages,guilds.size()],16,MUTED)
	page.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	page.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var next=ui._button(nav,"Далее ›",func():catalog_page+=1;ui._render_center(),100,34)
	next.disabled=catalog_page>=pages-1

func _confirm_leave()->void:
	var dialog=ConfirmationDialog.new()
	dialog.title="Покинуть гильдию?"
	dialog.dialog_text="Вы потеряете членство и право на общие рейды. Внесённое золото останется в казне."
	dialog.ok_button_text="Покинуть"
	dialog.cancel_button_text="Остаться"
	dialog.confirmed.connect(func():ui._action("guild_leave");dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	ui.add_child(dialog)
	dialog.popup_centered(Vector2i(530,200))

func _render_members(guild:Dictionary,actor:Dictionary)->void:
	ui._heading(ui.center,"Состав братства","Глава назначает ранги; офицеры принимают заявки и созывают совместные активности, ветераны и участники помогают в рейдах.")
	var members=Guild.members(ui.game,str(guild.get("id","")))
	for a in members:
		var card=ui._panel(ui.center,PANEL,EDGE,7)
		var row=ui._h(card,8)
		ui._portrait(row,a,45)
		var info=ui._v(row,2)
		info.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var id=str(a.get("id",""))
		ui._text(info,"%s%s · %s" % [a.get("nick","?")," (вы)" if id==str(actor.get("id","")) else "",Guild.rank_name(str(a.get("guild_rank","member")))],19,ui._nick_color(a),true)
		ui._text(info,"%s · ур. %d · %s · энергия %d · взнос %s" % ["В сети" if a.get("online",id=="player") else "Не в сети",a.get("level",1),ui._power_line(a),ui._energy(a),ui._fmt(a.get("guild_contrib",0))],15,MUTED,true)
		ui._button(row,"Профиль",func():ui._profile(id),96,36)
		if _is_leader(actor) and id!=str(actor.get("id","")):
			var option=OptionButton.new()
			var ranks=["recruit","member","veteran","officer"]
			for rank in ranks: option.add_item(Guild.rank_name(rank))
			option.select(maxi(0,ranks.find(str(a.get("guild_rank","member")))))
			option.custom_minimum_size=Vector2(120,36)
			row.add_child(option)
			var assign=ui._button(row,"Назначить",func():ui._action("guild_set_rank",[id,ranks[option.selected]]),105,36)
			assign.disabled=not _available()
		var rank=str(a.get("guild_rank",""))
		if ui.game.has_method("guild_kick") and id!=str(actor.get("id","")) and rank!="leader" and (_is_leader(actor) or (str(actor.get("guild_rank",""))=="officer" and rank in ["recruit","member"])):
			var kick=ui._button(row,"Исключить",func():_confirm_kick(id,str(a.get("nick","?"))),99,36,RED)
			kick.disabled=not _available()

func _confirm_kick(id:String,nick:String)->void:
	var d=ConfirmationDialog.new()
	d.title="Исключить участника?"
	d.dialog_text="%s покинет гильдию. Его предыдущие взносы и история останутся в хронике." % nick
	d.ok_button_text="Исключить"
	d.cancel_button_text="Отмена"
	d.confirmed.connect(func():ui._action("guild_kick",[id]);d.queue_free())
	d.canceled.connect(d.queue_free)
	ui.add_child(d)
	d.popup_centered(Vector2i(530,210))

func _render_recruit(guild:Dictionary,actor:Dictionary)->void:
	ui._heading(ui.center,"Набор в братство","Заявки и приглашения принадлежат конкретным живым игрокам сервера.")
	if not _is_manager(actor):
		ui._text(ui.center,"Принимать новых членов могут глава и офицеры. Ваша текущая роль: "+Guild.rank_name(str(actor.get("guild_rank","member"))),18,MUTED,true)
		return
	if _is_leader(actor) and ui.game.has_method("guild_set_recruit_policy"):
		var policy=ui._panel(ui.center,PANEL,EDGE,8)
		var v=ui._v(policy,5)
		ui._text(v,"Политика набора",22,GOLD)
		ui._text(v,"Вместимость растёт с уровнем. Следующий уровень: %d мест. Снижение цели не исключает действующих членов." % Guild.capacity({"level":int(guild.get("level",1))+1}),16,MUTED,true)
		var row=ui._h(v,7)
		var count=SpinBox.new();count.min_value=1;count.max_value=Guild.capacity(guild);count.value=clampi(int(guild.get("recruit_target",Guild.capacity(guild))),1,int(count.max_value));count.custom_minimum_size.x=96;row.add_child(count)
		var strategy=OptionButton.new()
		var strategies=["elite","balanced","mass"]
		for name in ["Элита","Баланс","Массовый набор"]:strategy.add_item(name)
		strategy.select(maxi(0,strategies.find(str(guild.get("strategy","balanced")))))
		row.add_child(strategy)
		var open=CheckButton.new();open.text="Открытый";open.button_pressed=guild.get("open",true);row.add_child(open)
		var minlevel=SpinBox.new();minlevel.min_value=1;minlevel.max_value=100;minlevel.value=guild.get("min_level",1);minlevel.custom_minimum_size.x=85;minlevel.tooltip_text="Минимальный уровень участника";row.add_child(minlevel)
		var apply=ui._button(row,"Применить",func():ui._action("guild_set_recruit_policy",[int(count.value),strategies[strategy.selected],open.button_pressed,int(minlevel.value)]),112,39,GREEN)
		apply.disabled=not _available()
	ui._text(ui.center,"Заявки на вступление",22,GOLD)
	var applications: Array=guild.get("applications",[])
	if applications.is_empty():ui._text(ui.center,"Нет ожидающих заявок.",16,MUTED)
	for application in applications:
		var id=str(application.get("actor_id",""))
		var a=ui._find_actor(id)
		if a.is_empty():continue
		var row=ui._h(ui.center,7)
		ui._portrait(row,a,38)
		ui._text(row,"%s · ур. %d · %s" % [a.get("nick","?"),a.get("level",1),ui._power_line(a)],17,IVORY,true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var yes=ui._button(row,"Принять",func():ui._action("guild_decide_application",[id,true]),105,35,GREEN)
		var no=ui._button(row,"Отклонить",func():ui._action("guild_decide_application",[id,false]),110,35,RED)
		yes.disabled=not _available() or guild.get("members",[]).size()>=Guild.capacity(guild)
		no.disabled=not _available()
	ui._line(ui.center)
	ui._text(ui.center,"Свободные игроки",22,GOLD)
	var search=ui._h(ui.center,7)
	var input=LineEdit.new()
	input.placeholder_text="Ник игрока"
	input.text=search_query
	input.custom_minimum_size=Vector2(240,40)
	input.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	input.text_submitted.connect(func(value):search_query=value.strip_edges();ui._render_center())
	search.add_child(input)
	ui._button(search,"Найти",func():search_query=input.text.strip_edges();ui._render_center(),93,40)
	var candidates:Array=[]
	for a in ui.game.npcs:
		if not str(a.get("guild_id","")).is_empty():continue
		if not search_query.is_empty() and not str(a.get("nick","")).to_lower().contains(search_query.to_lower()):continue
		candidates.append(a)
	candidates.sort_custom(func(a,b):
		if bool(a.get("online",false))!=bool(b.get("online",false)):return bool(a.get("online",false))
		return int(a.get("level",1))>int(b.get("level",1))
	)
	for a in candidates.slice(0,12):
		var id=str(a.get("id",""))
		var row=ui._h(ui.center,8)
		ui._portrait(row,a,35)
		ui._text(row,"%s · ур. %d · %s" % [a.get("nick","?"),a.get("level",1),"В сети" if a.get("online",false) else "Не в сети"],16,IVORY,true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var pending=false
		for invite in guild.get("invitations",[]):
			if str(invite.get("actor_id",""))==id:pending=true;break
		var invite=ui._button(row,"Приглашён" if pending else "Пригласить",func():ui._action("guild_invite",[id]),135,35,GREEN)
		invite.disabled=pending or not _available() or guild.get("members",[]).size()>=Guild.capacity(guild)
	if candidates.is_empty():ui._text(ui.center,"Свободных игроков по запросу нет.",16,MUTED)
	elif candidates.size()>12:ui._text(ui.center,"Показаны 12 из %d. Используйте поиск по нику." % candidates.size(),14,MUTED)

func _render_raid(guild:Dictionary,actor:Dictionary)->void:
	ui._heading(ui.center,"Совместные рейды","Участники используют свои настоящие характеристики и энергию. Групповая добыча попадает в гильдейский банк.")
	ui._formation_selector(ui.center)
	var catalog=Guild.raid_catalog()
	var raid: Dictionary={}
	for data in catalog:
		if int(data.get("id",0))==selected_raid:raid=data
		var card=ui._panel(ui.center,PANEL,GOLD if int(data.get("id",0))==selected_raid else EDGE,8)
		var row=ui._h(card,8)
		ui._texture(row,ui.Art.background("dungeon") if ui.Art!=null else null,90,64,TextureRect.STRETCH_KEEP_ASPECT_COVERED)
		var v=ui._v(row,3)
		v.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(v,str(data.get("name","Рейд")),21,GOLD,true)
		ui._text(v,str(data.get("description","")),15,IVORY,true)
		if not str(data.get("trait_description","")).is_empty():ui._text(v,"Особенность: "+str(data.get("trait_description","")),14,Color("5ce4ed"),true)
		if int(data.get("boss_power",0))>0:ui._text(v,"Мощь босса: "+ui._fmt(data.get("boss_power",0)),15,GOLD)
		ui._text(v,"Ур. героя %d · гильдия ур. %d · участников %d–%d · энергия %d" % [data.get("min_level",1),data.get("min_guild_level",1),data.get("min_members",2),data.get("max_members",5),data.get("energy",20)],14,MUTED,true)
		var b=ui._button(row,"Выбран" if int(data.get("id",0))==selected_raid else "Выбрать",func():selected_raid=int(data.get("id",0));selected_members.clear();ui._render_center(),110,40)
		b.toggle_mode=true
		b.set_pressed_no_signal(int(data.get("id",0))==selected_raid)
	if raid.is_empty() and not catalog.is_empty():
		raid=catalog[0]
		selected_raid=int(raid.get("id",0))
	if raid.is_empty():return
	var remaining=maxi(0,ceili(float(guild.get("next_raid_at",0))-float(ui.game.time_min)))
	if remaining>0:ui._text(ui.center,"Следующий рейд через %d игровых мин." % remaining,16,GOLD)
	if _is_manager(actor):
		var members=Guild.members(ui.game,str(guild.get("id","")))
		ui._text(ui.center,"Сформировать отряд",22,GOLD)
		ui._text(ui.center,"Отметьте участников вручную либо оставьте список пустым для автоматического подбора подходящих членов.",16,MUTED,true)
		var grid=GridContainer.new()
		grid.columns=3
		grid.add_theme_constant_override("h_separation",7)
		ui.center.add_child(grid)
		var eligible=0
		for a in members:
			var id=str(a.get("id",""))
			var online=bool(a.get("online",id=="player"))
			var able=online and int(a.get("level",1))>=int(raid.get("min_level",1)) and ui._energy(a)>=int(raid.get("energy",20))
			if able:eligible+=1
			else:selected_members.erase(id)
			if id==str(actor.get("id","")):continue
			var check=CheckButton.new()
			check.text="%s · ур.%d · %d эн." % [a.get("nick","?"),a.get("level",1),ui._energy(a)]
			check.add_theme_font_size_override("font_size",14)
			check.set_pressed_no_signal(id in selected_members)
			check.disabled=not able
			check.toggled.connect(func(on):
				if on and selected_members.size()<int(raid.get("max_members",5))-1:selected_members.append(id)
				elif on:check.set_pressed_no_signal(false);ui._show_notice("Отряд уже полон.")
				else:selected_members.erase(id)
			)
			grid.add_child(check)
		var run=ui._button(ui.center,"Начать ручной рейд" if ui.manual_mode else "Собрать отряд и начать рейд",func():ui._battle_action("guild_raid",[selected_raid,selected_members.duplicate()]),0,47,GREEN)
		run.disabled=not _available() or remaining>0 or eligible<int(raid.get("min_members",2)) or int(guild.get("level",1))<int(raid.get("min_guild_level",1))
	else:ui._text(ui.center,"Созвать рейд могут глава или офицеры. Вы сможете участвовать, когда вас включат в отряд.",17,MUTED,true)
	_render_result(guild.get("last_raid",{}),"Последний рейд")

func _render_war(guild:Dictionary,actor:Dictionary)->void:
	ui._heading(ui.center,"Войны гильдий","Здесь сталкиваются реальные составы братств. Рейтинг и взносы меняются после честных боёв.")
	ui._formation_selector(ui.center)
	if ui.game.has_method("guild_mass_war") and Guild.has_method("mass_war"):
		var choice=ui._h(ui.center,8)
		for mode in [false,true]:
			var button=ui._button(choice,"3–5 бойцов · Малая война" if not mode else "30 × 30 · Массовая война",func():mass_mode=mode;mass_page=0;ui._render_center(),260,44,GOLD)
			button.toggle_mode=true;button.set_pressed_no_signal(mass_mode==mode)
		if mass_mode:_render_mass_war(guild,actor);return
	var remaining=maxi(0,ceili(float(guild.get("next_war_at",0))-float(ui.game.time_min)))
	if remaining>0:ui._text(ui.center,"Следующая война через %d игровых мин." % remaining,17,GOLD)
	if _is_manager(actor):
		ui._text(ui.center,"Отряд войны · 3–5 бойцов · 15 энергии",21,GOLD)
		ui._text(ui.center,"Вы можете выбрать союзников или оставить список пустым для автоматического подбора. Ваш герой входит в отряд как инициатор.",15,MUTED,true)
		var team=GridContainer.new();team.columns=3;team.add_theme_constant_override("h_separation",6);ui.center.add_child(team)
		for a in Guild.members(ui.game,str(guild.get("id",""))):
			var member_id=str(a.get("id",""))
			if member_id==str(actor.get("id","")):continue
			var able=bool(a.get("online",false)) and ui._energy(a)>=15
			if not able:selected_war_members.erase(member_id)
			var check=CheckButton.new();check.text="%s · %d эн." % [a.get("nick","?"),ui._energy(a)];check.add_theme_font_size_override("font_size",14);check.set_pressed_no_signal(member_id in selected_war_members);check.disabled=not able;team.add_child(check)
			check.toggled.connect(func(on):
				if on and selected_war_members.size()<4:selected_war_members.append(member_id)
				elif on:check.set_pressed_no_signal(false);ui._show_notice("Отряд уже полон.")
				else:selected_war_members.erase(member_id)
			)
	var rivals:Array=ui.game.guilds.duplicate()
	rivals.sort_custom(func(a,b):return int(a.get("rating",1000))>int(b.get("rating",1000)))
	var count=0
	for rival in rivals:
		var id=str(rival.get("id",""))
		if id==str(guild.get("id","")):continue
		count+=1
		if count>24:break
		var card=ui._panel(ui.center,PANEL,EDGE,6)
		var row=ui._h(card,8)
		ui._texture(row,ui.Art.icon("amulet","rare",48) if ui.Art!=null else null,48,48)
		var v=ui._v(row,2)
		v.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(v,str(rival.get("name","Братство")),20,GOLD,true)
		ui._text(v,"Ур. %d · %d участников · рейтинг %d · побед %d" % [rival.get("level",1),rival.get("members",[]).size(),rival.get("rating",1000),rival.get("wins",0)],15,MUTED,true)
		if _is_manager(actor):
			var attack=ui._button(row,"Ручная война" if ui.manual_mode else "Объявить войну",func():ui._battle_action("guild_war",[id,selected_war_members.duplicate()]),172,42,RED)
			attack.disabled=remaining>0 or not _available() or ui._energy(actor)<15 or float(rival.get("next_war_at",0))>float(ui.game.time_min)
	if not _is_manager(actor):ui._text(ui.center,"Объявлять войны могут глава и офицеры. Участники помогают в битвах.",16,MUTED,true)
	_render_result(guild.get("last_war",{}),"Последняя война")

func _mass_ready(guild:Dictionary,allow_player:bool)->Array:
	var roster:Array=[]
	for member in Guild.members(ui.game,str(guild.get("id",""))):
		if Guild._available(ui.game,member,20,25,allow_player):roster.append(member)
	return roster

func _render_mass_war(guild:Dictionary,actor:Dictionary)->void:
	var own=_mass_ready(guild,true)
	var remaining=maxi(0,ceili(float(guild.get("next_mass_war_at",0))-float(ui.game.time_min)))
	var actor_ready=Guild._available(ui.game,actor,20,25,true)
	var own_status=Guild.mass_ready(ui.game,str(guild.get("id","")),true)
	var qualified=bool(own_status.get("ready",false)) and actor_ready
	var summary=ui._panel(ui.center,Color("193948"),Color("4caec3"),10);var v=ui._v(summary,5)
	ui._text(v,"ВЕЛИКАЯ ВОЙНА · 30 : 30",29,GOLD)
	ui._text(v,"Массовый рейтинг %s · победы %d · поражения %d" % [ui._fmt(guild.get("mass_rating",1000)),guild.get("mass_wins",0),guild.get("mass_losses",0)],20,IVORY)
	ui._text(v,"Требования: гильдия уровня 9+, герой уровня 20+, на каждой стороне 30 реальных онлайн-бойцов с 25 энергией. Интервал между войнами 6 игровых часов.",16,MUTED,true)
	ui._text(v,"Гильдия %d/9 · готовых бойцов %d/30 · ваша энергия %d/25" % [guild.get("level",1),own.size(),ui._energy(actor)],22,GREEN if qualified else RED,true)
	if remaining>0:ui._text(v,"Перезарядка: %d игровых мин." % remaining,16,GOLD)
	if not _is_manager(actor):ui._text(v,"Массовую войну объявляет глава или офицер.",17,MUTED)
	if _is_manager(actor):
		var controls=ui._h(v,6)
		ui._text(controls,"Состав: автоматический подбор" if mass_members.is_empty() else "Выбрано %d/29 союзников + вы" % mass_members.size(),18,IVORY).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._button(controls,"Автоподбор",func():mass_members.clear();ui._render_center(true),130,37,GREEN)
		var grid=GridContainer.new();grid.columns=5;grid.add_theme_constant_override("h_separation",6);grid.add_theme_constant_override("v_separation",4);v.add_child(grid)
		var ready_ids=own.map(func(a):return str(a.get("id","")))
		for member_id in mass_members.duplicate():
			if member_id not in ready_ids:mass_members.erase(member_id)
		for a in Guild.members(ui.game,str(guild.get("id",""))):
			var id=str(a.get("id",""))
			if id==str(actor.get("id","")):continue
			var able=id in ready_ids
			var check=CheckButton.new();check.text="%s · %d" % [a.get("nick","?"),a.get("level",1)];check.add_theme_font_size_override("font_size",14);check.set_pressed_no_signal(id in mass_members);check.disabled=not able;check.tooltip_text="Уровень %d · энергия %d · %s" % [a.get("level",1),ui._energy(a),"готов" if able else "не готов"];grid.add_child(check)
			check.toggled.connect(func(on):
				if on and mass_members.size()<29:mass_members.append(id)
				elif not on:mass_members.erase(id)
				ui._render_center(true)
			)
		ui._text(v,"Пустой список использует существующий алгоритм подбора. В ручной состав требуется ровно 29 готовых союзников.",15,MUTED,true)
	var rivals:Array=[]
	for rival in ui.game.guilds:
		if str(rival.get("id",""))==str(guild.get("id","")):continue
		if int(rival.get("level",1))<9:continue
		var status=Guild.mass_ready(ui.game,str(rival.get("id","")),false)
		rivals.append({"guild":rival,"ready":int(status.get("count",0)),"can_attack":bool(status.get("ready",false))})
	rivals.sort_custom(func(a,b):
		if int(a.ready)!=int(b.ready):return int(a.ready)>int(b.ready)
		return int(a.guild.get("mass_rating",1000))>int(b.guild.get("mass_rating",1000))
	)
	if rivals.is_empty():ui._text(ui.center,"Пока нет других гильдий уровня 9. Участники развивают реальные братства, противники появятся по мере их роста.",18,MUTED,true)
	else:
		var pages=maxi(1,ceili(float(rivals.size())/MASS_PAGE));mass_page=clampi(mass_page,0,pages-1)
		var h=ui._h(ui.center,6)
		var prev=ui._button(h,"‹",func():mass_page-=1;ui._render_center(),50,37);prev.disabled=mass_page==0
		ui._text(h,"Соперники · %d/%d · %d гильдий" % [mass_page+1,pages,rivals.size()],19,GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var next=ui._button(h,"›",func():mass_page+=1;ui._render_center(),50,37);next.disabled=mass_page+1>=pages
		for entry in rivals.slice(mass_page*MASS_PAGE,mini((mass_page+1)*MASS_PAGE,rivals.size())):
			var rival=entry.guild;var id=str(rival.get("id",""));var ready=int(entry.ready)
			var card=ui._panel(ui.center,PANEL,EDGE,7);var row=ui._h(card,7)
			var col=ui._v(row,2);col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			ui._text(col,str(rival.get("name","Гильдия")),22,GOLD)
			ui._text(col,"Уровень %d · участники %d · готовы %d/30 · рейтинг %d" % [rival.get("level",1),rival.get("members",[]).size(),ready,rival.get("mass_rating",1000)],16,GREEN if ready>=30 else MUTED,true)
			var rival_cooldown=maxi(0,ceili(float(rival.get("next_mass_war_at",0))-float(ui.game.time_min)))
			if rival_cooldown>0:ui._text(col,"Перезарядка соперника: %d мин." % rival_cooldown,14,MUTED)
			if _is_manager(actor):
				var start=ui._button(row,"Ручная война" if ui.manual_mode else "Война 30×30",func():ui._battle_action("guild_mass_war",[id,mass_members.duplicate()]),190,45,RED)
				start.disabled=not qualified or not entry.get("can_attack",false) or ready<30 or remaining>0 or rival_cooldown>0 or not _available() or (not mass_members.is_empty() and mass_members.size()!=29)
	_render_result(guild.get("last_mass_war",{}),"Последняя массовая война")

func _render_treasury(guild:Dictionary,actor:Dictionary)->void:
	ui._heading(ui.center,"Казна и банк трофеев","Только реальные взносы участников, заработанное золото и награды совместных активностей.")
	var split=ui._h(ui.center,8)
	var p=ui._panel(split,PANEL,EDGE,9)
	p.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var pv=ui._v(p,5)
	ui._text(pv,"Казна: %s зол." % ui._fmt(guild.get("treasury",0)),24,GOLD)
	ui._text(pv,"Ваш кошелёк: %s золота" % ui._fmt(actor.get("gold",0)),16,MUTED)
	var amount=SpinBox.new()
	amount.min_value=1
	amount.max_value=maxi(1,int(actor.get("gold",0)))
	amount.value=mini(100,amount.max_value)
	amount.custom_minimum_size.y=40
	pv.add_child(amount)
	var contribute=ui._button(pv,"Внести в казну",func():ui._action("guild_contribute",[int(amount.value)]),0,40,GREEN)
	contribute.disabled=actor.get("gold",0)<=0 or not _available()
	var members=Guild.members(ui.game,str(guild.get("id","")))
	if _is_leader(actor) and not members.is_empty():
		var grants=ui._panel(split,PANEL,EDGE,9)
		grants.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var gv=ui._v(grants,5)
		ui._text(gv,"Выдать из казны",24,GOLD)
		var target=OptionButton.new()
		for a in members:target.add_item(str(a.get("nick","?")))
		gv.add_child(target)
		var gold=SpinBox.new()
		gold.min_value=1
		gold.max_value=maxi(1,int(guild.get("treasury",0)))
		gold.value=mini(100,gold.max_value)
		gv.add_child(gold)
		var grant=ui._button(gv,"Выдать золото",func():ui._action("guild_grant_treasury",[str(members[target.selected].get("id","")),int(gold.value)]),0,40)
		grant.disabled=guild.get("treasury",0)<=0 or not _available()
		if ui.game.has_method("guild_invest"):
			ui._line(gv)
			ui._text(gv,"Развитие братства",20,GOLD)
			var investment=SpinBox.new();investment.min_value=100;investment.max_value=maxi(100,mini(5000,int(guild.get("treasury",0))));investment.value=100;gv.add_child(investment)
			var invest=ui._button(gv,"Вложить золото в опыт",func():ui._action("guild_invest",[int(investment.value)]),0,40,GREEN)
			invest.disabled=guild.get("treasury",0)<100 or int(guild.get("level",1))>=20 or not _available()
			invest.tooltip_text="Безвозвратное вложение 100–5000 золота из казны. Каждые 8 золота дают 1 XP гильдии."
	ui._text(ui.center,"Банк добычи · %d предметов" % guild.get("bank",[]).size(),24,GOLD)
	if guild.get("bank",[]).is_empty():ui._text(ui.center,"Банк пуст. Рейды и другие гильдейские победы принесут настоящую добычу.",17,MUTED,true)
	for item in guild.get("bank",[]):
		var card=ui._panel(ui.center,PANEL,ui._rarity_color(ui._rarity(item)),6)
		var row=ui._h(card,7)
		ui._item_icon(row,item,43)
		var v=ui._v(row,2)
		v.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var title=ui._text(v,str(item.get("name","Предмет")),18,ui._rarity_color(ui._rarity(item)),true)
		title.tooltip_text=ui._item_details(item)
		ui._text(v,"Ур. %d · %s" % [item.get("level",1),ui._rarity_name(ui._rarity(item))],14,MUTED,true)
		if _is_leader(actor) and not members.is_empty():
			var target=OptionButton.new()
			for a in members:target.add_item(str(a.get("nick","?")))
			target.custom_minimum_size.x=150
			row.add_child(target)
			var give=ui._button(row,"Выдать",func():ui._action("guild_allocate_loot",[str(item.get("id","")),str(members[target.selected].get("id",""))]),105,36,GREEN)
			give.disabled=not _available()
	if not _is_leader(actor):ui._text(ui.center,"Трофеи и золото из банка распределяет глава гильдии. Все выдачи записываются в хронику.",16,MUTED,true)

func _render_result(result, title:String)->void:
	if not result is Dictionary or result.is_empty():return
	var card=ui._panel(ui.center,PANEL,GREEN if result.get("won",false) else RED,8)
	var v=ui._v(card,4)
	ui._text(v,title+" · "+("ПОБЕДА" if result.get("won",false) else "ПОРАЖЕНИЕ"),22,GREEN if result.get("won",false) else RED)
	ui._text(v,str(result.get("summary",result.get("title",""))),16,IVORY,true)
	var participants=result.get("participants",[])
	var contributions=result.get("contributions",{})
	if ui._has_scoreboard(result):
		var report=result.duplicate(true);report["title"]=str(report.get("title",title));report["winner"]=int(report.get("winner",0 if result.get("won",false) else 1))
		ui._button(v,"Итоговая таблица боя · все участники",func():ui._show_scoreboard(report),0,40,GOLD)
	for id in participants.slice(0,10):
		var a=ui._find_actor(str(id))
		if a.is_empty():continue
		var value=contributions.get(str(id),0) if contributions is Dictionary else 0
		var details="Урон %s · лечение %s" % [ui._fmt(value.get("damage",0)),ui._fmt(value.get("healing",0))] if value is Dictionary else str(value)
		ui._text(v,"%s · %s" % [a.get("nick","?"),details],15,MUTED,true)
	if participants.size()>10:ui._text(v,"И ещё %d участников в таблице." % (participants.size()-10),15,MUTED)

func _render_log(guild:Dictionary,_actor:Dictionary)->void:
	ui._heading(ui.center,"Хроника братства","Все записи основаны на настоящих действиях членов гильдии.")
	var log: Array=guild.get("log",[])
	if log.is_empty():ui._text(ui.center,"Хроника только начинается.",17,MUTED)
	for i in range(log.size()-1,maxi(-1,log.size()-50),-1):
		var event=log[i]
		var row=ui._h(ui.center,9)
		ui._text(row,ui._short_time(float(event.get("time",0))),14,MUTED)
		var label=ui._text(row,str(event.get("text","")),17,IVORY,true)
		label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_render_result(guild.get("last_raid",{}),"Последний рейд")
	_render_result(guild.get("last_war",{}),"Последняя война")
	_render_result(guild.get("last_mass_war",{}),"Последняя массовая война")
