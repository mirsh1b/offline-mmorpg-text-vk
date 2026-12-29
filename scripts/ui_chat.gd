extends RefCounted

const SocialSkin=preload("res://scripts/ui_social_skin.gd")
const GOLD=Color("e4c28a")
const IVORY=Color("eee9df")
const MUTED=Color("adb8bd")
const TEAL=Color("7dc5c8")
const GREEN=Color("9cd09b")
const RED=Color("ea9b8a")
const CHANNELS=["Мир","Торговля","Гильдия","Личное","Система"]
var ui
var channel="Мир"
var selected_context:Dictionary={}
var selected_target=""
var history_page=0
const HISTORY_PAGE_SIZE=14
var rich:RichTextLabel
var quick:HBoxContainer
var compact_context:Label
var compact_clear:Button
var compact_anchor_paragraph:int=-1
var compact_anchor_generation:int=0
var compact_tabs:Dictionary={}
var full_tabs:Dictionary={}
var context_refs:Dictionary={}
var last_history_key=""
var last_reply_key=""
var center_refresh_pending:bool=false
var last_private_entries:Array=[]
var last_private_channel:String=""
# Full history may render independently of compact refresh, including on an
# older page. Track only actual mounted private raw rows, not display text.
var last_full_private_entries:Array=[]
var last_full_private_channel:String=""

func build_compact(owner,parent:Control)->void:
	ui=owner
	var bar=ui._h(parent,4)
	compact_tabs.clear()
	full_tabs.clear()
	compact_anchor_paragraph=-1;compact_anchor_generation+=1
	last_private_entries.clear();last_private_channel=""
	last_full_private_entries.clear();last_full_private_channel=""
	context_refs.clear()
	for key in CHANNELS:
		var button=ui._button(bar,key,func():_switch(key),0,29,TEAL)
		button.custom_minimum_size.x=76
		button.add_theme_font_size_override("font_size",15)
		ui._nav_skin(button);button.toggle_mode=true
		button.set_pressed_no_signal(key==channel)
		compact_tabs[key]=button
	compact_context=ui._text(bar,"",15,MUTED)
	compact_context.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	compact_context.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	compact_context.mouse_filter=Control.MOUSE_FILTER_PASS
	compact_clear=ui._button(bar,"Сброс",_clear_context,75,29,TEAL)
	compact_clear.tooltip_text="Снять выбор и вернуться к новым сообщениям"
	compact_clear.hide()
	ui._button(bar,"Полная история",func():ui._go("chat"),130,29)
	rich=ui._rich(parent,48,16)
	rich.size_flags_vertical=Control.SIZE_EXPAND_FILL
	rich.visibility_changed.connect(func():
		if is_instance_valid(rich) and rich.is_visible_in_tree():_anchor_compact(compact_anchor_paragraph)
	)
	rich.meta_clicked.connect(func(meta):
		var key=str(meta)
		if context_refs.has(key):select_context(context_refs[key]);refresh(true)
	)
	quick=ui._h(parent,4)
	last_history_key=""
	last_reply_key=""
	refresh(true)

func _restore_channel_tabs()->void:
	for tabs in [compact_tabs,full_tabs]:
		for k in tabs:
			if is_instance_valid(tabs[k]) and tabs[k].is_inside_tree():tabs[k].set_pressed_no_signal(k==channel)

func _pending_freeze()->bool:
	if not bool(ui._timing_status().get("pending_save",false)):return false
	# Must redact while the ORIGINAL channel and rendered row caches still
	# describe the mounted private body. Never retarget during a failed write.
	redact_private_pending()
	_restore_channel_tabs()
	return true

func _switch(key:String)->void:
	if _pending_freeze():return
	channel=key
	history_page=0
	selected_context.clear()
	selected_target=""
	_restore_channel_tabs()
	refresh(true)
	if ui.current_tab=="chat":ui._render_center()

func select_context(entry:Dictionary)->void:
	if _pending_freeze():return
	selected_context=entry.duplicate(true)
	selected_target=str(entry.get("actor_id",entry.get("target_id","")))
	if selected_target==str(ui._actor().get("id","")):selected_target=""
	var ch=str(entry.get("channel","Мир"))
	if ch in CHANNELS:channel=ch
	else:channel="Мир"
	_revalidate_selection(_entries())
	_restore_channel_tabs()
	refresh(true)

func _private_channel(value:String)->bool:
	return value in ["Гильдия","Личное"]

func _revalidate_selection(entries:Array)->bool:
	# A private selected row is a cached display value, not authority. Match
	# the exact currently visible source (including a receipt-confirmed row),
	# never just its time, actor, guild string or stable-looking text.
	if selected_context.is_empty():return false
	for row in entries:
		if row==selected_context:return false
	selected_context.clear();selected_target=""
	return true

func _entries()->Array:return _entries_for(channel)

func _entries_for(requested_channel:String)->Array:
	var entries:Array=[]
	for msg in ui.game.chat:
		var ch=str(msg.get("channel","Мир"))
		if requested_channel=="Система" and ch in ["Системные","Системный"]:ch="Система"
		if ch==requested_channel:
			if ui.game.has_method("chat_entry_visible"):
				if not ui.game.chat_entry_visible(msg,requested_channel):continue
			elif requested_channel=="Гильдия" and (str(ui._actor().get("guild_id","")).is_empty() or str(msg.get("guild_id",""))!=str(ui._actor().get("guild_id",""))):continue
			entries.append(msg)
	# Receipt-confirmed typed messages are not copied into the global chat.
	# The Game view already enforces both source and current private audience.
	var appended:bool=false
	if ui.game.has_method("dialogue_messages"):
		for msg in ui.game.dialogue_messages():
			if msg.get("channel")==requested_channel:entries.append(msg);appended=true
	if not appended:return entries
	# Stable chronology, preserving source row order for equal timestamps.
	var ordered:Array=[]
	for i in entries.size():ordered.append({"index":i,"entry":entries[i]})
	ordered.sort_custom(func(a,b):
		var x:float=float(a["entry"].get("time",0));var y:float=float(b["entry"].get("time",0))
		return x<y if x!=y else int(a["index"])<int(b["index"]))
	return ordered.map(func(row):return row["entry"])

func _context_kind(entry:Dictionary)->String:
	var value:Variant=entry.get("context",{})
	return str(value.get("kind","")) if value is Dictionary else str(value)

func _options(entries:Variant=null)->Array:
	# No anonymous replies to a fallback NPC. Only the exact live message
	# selected by the player may supply an interlocutor and context.
	if not ui.game.has_method("chat_replies") or channel=="Система":return []
	_revalidate_selection(_entries() if entries==null else entries)
	if selected_context.is_empty() or selected_target.is_empty() or ui._find_actor(selected_target).is_empty():return []
	var actual:Array=ui.game.chat_replies(channel,selected_target,selected_context)
	var kind:String=_context_kind(selected_context)
	var result:Array=[]
	for option in actual:
		if not option is Dictionary:continue
		var id:String=str(option.get("id",""))
		if id=="none":result.append(option);continue
		if option.get("target_id")!=selected_target or option.get("channel")!=channel:continue
		# Keep actual sourced actions first, then actions that affect a party,
		# guild, loot dispute, or current event. Don't bury them beneath
		# generic build chatter unrelated to the selected line.
		if id.begins_with("typed:") or id in ["party_help","apply","loot_reconcile","greet"]:result.append(option)
		elif id=="raid" and channel=="Гильдия" or id=="trade" and channel=="Торговля":result.append(option)
		elif id in ["arena","congrats","tease"] and kind in ["arena","defeat","combat_report"]:result.append(option)
		elif id in ["loot","combat_report","vip"] and kind==id:result.append(option)
		elif id=="achievement" and kind in ["heroic_completion","league","return"]:result.append(option)
		elif id=="season" and kind=="plan":result.append(option)
	result.sort_custom(func(a,b):return _priority(a)<_priority(b))
	return result

func _priority(option:Dictionary)->int:
	var id:String=str(option.get("id",""))
	if id.begins_with("typed:"):return 0
	if id in ["party_help","apply","loot_reconcile"]:return 1
	if id in ["combat_report","trade","raid","arena"]:return 2
	if id in ["loot","achievement","congrats","tease"]:return 3
	if id=="greet":return 5
	return 4

func _purpose(option:Dictionary)->String:
	var id:String=str(option.get("id",""))
	match id:
		"typed:ask_lot":return "Точные сведения о действующем лоте"
		"typed:recognize_loot":return "Подтверждённая находка · общение"
		"typed:review_battle":return "Статистика сохранённого боя"
		"typed:ask_guild_plan":return "Текущее окно гильдии"
		"party_help":return "Друг примет самостоятельное решение о помощи"
		"apply":return "Настоящая заявка; решает руководство"
		"loot_reconcile":return "Разбор спора и действительных отношений"
		"trade":return "Реальные цены / лоты"
		"raid":return "Доступность рейда и энергия"
		"arena","combat_report":return "Фактические результаты боёв"
		"season":return "Текущая цель собеседника"
		"none":return "Собеседник сейчас недоступен"
	return "Общение · отношения могут измениться"

func _current_option(chosen:Dictionary)->Dictionary:
	for option in _options():
		if option.get("id")==chosen.get("id") and option.get("target_id")==chosen.get("target_id") and option.get("channel")==chosen.get("channel") and option.get("context")==chosen.get("context") and bool(option.get("enabled",false)):return option
	return {}

func _context_label()->String:
	if selected_context.is_empty() or selected_target.is_empty():return "Выберите сообщение NPC, чтобы увидеть действия"
	return "Ответ: %s · %s · %s" % [selected_context.get("nick",str(ui._find_actor(selected_target).get("nick","Событие"))),channel,ui._short_time(float(selected_context.get("time",0)))]

func _sync_compact_context()->void:
	if not is_instance_valid(compact_context):return
	var chosen:bool=not selected_context.is_empty() and not selected_target.is_empty()
	compact_context.text=_context_label()
	compact_context.tooltip_text=""
	compact_context.add_theme_color_override("font_color",TEAL if chosen else MUTED)
	if chosen:
		var words:String=str(selected_context.get("text",""))
		compact_context.text+=" · "+words.replace("\r"," ").replace("\n"," ")
		# Private text is shown only in the already-authorized mounted label
		# and history, never in an additional cached native tooltip window.
		if not _private_channel(channel):compact_context.tooltip_text=_context_label()+"\n"+words
	if is_instance_valid(compact_clear):compact_clear.visible=chosen

func _clear_context()->void:
	if _pending_freeze():return
	selected_context.clear();selected_target=""
	refresh(true)
	if ui.current_tab=="chat":ui._render_center(true)

func _anchor_compact(paragraph:int)->void:
	compact_anchor_paragraph=paragraph
	compact_anchor_generation+=1
	var generation:int=compact_anchor_generation
	var widget:=rich
	# The RichTextLabel has to finish its new BBCode/layout before its range
	# and paragraph offsets agree. Guard against stale callbacks on another
	# channel, a rebuilt shell, or private revocation meanwhile.
	await ui.get_tree().process_frame
	await ui.get_tree().process_frame
	if generation!=compact_anchor_generation or not is_instance_valid(widget) or widget!=rich or not widget.is_visible_in_tree():return
	var scroll:VScrollBar=widget.get_v_scroll_bar()
	var upper:float=maxf(scroll.min_value,scroll.max_value-scroll.page)
	var target:float=widget.get_paragraph_offset(paragraph) if paragraph>=0 and paragraph<widget.get_paragraph_count() else upper
	scroll.value=clampf(target,scroll.min_value,upper)

func refresh(force:bool=false)->void:
	if not is_instance_valid(rich) or not is_instance_valid(quick):return
	if bool(ui._timing_status().get("pending_save",false)):
		redact_private_pending();return
	var entries=_entries()
	var invalidated:bool=_revalidate_selection(entries)
	# Full comparison protects older pages too; same count/newest row does
	# not establish that an earlier private row is still authorized.
	var private_changed:bool=_private_channel(channel) and last_private_entries!=entries
	if _private_channel(channel):
		last_private_channel=channel
		if private_changed:last_private_entries=entries.duplicate(true)
	else:
		last_private_entries.clear();last_private_channel=""
	var key=str([channel,entries.size(),entries.back() if not entries.is_empty() else {},selected_target,selected_context])
	var changed:bool=key!=last_history_key or private_changed or invalidated
	if ui.current_tab=="chat" and not force and (invalidated or private_changed or (changed and history_page==0)):center_refresh_pending=true
	var refresh_center:bool=center_refresh_pending and ui.current_tab=="chat" and not force and (private_changed or invalidated or not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT))
	if refresh_center:center_refresh_pending=false
	if changed or force:
		last_history_key=key
		context_refs.clear()
		var lines:PackedStringArray=[]
		var index=0
		var chosen_paragraph:int=-1
		var paragraph:int=0
		for msg in entries.slice(maxi(0,entries.size()-35)):
			var ref="msg_%d" % index
			index+=1
			context_refs[ref]=msg.duplicate(true)
			var stamp=ui._short_time(float(msg.get("time",0)))
			var nick=ui._escape(str(msg.get("nick","Мир")))
			var words=ui._escape(str(msg.get("text","")))
			var color="#f6d590"
			if str(msg.get("actor_id",""))==str(ui._actor().get("id","")):color="#a2dfae"
			var line:String="[color=#93aab6]%s[/color] [url=%s][color=%s]%s[/color][/url]: [url=%s]%s[/url]" % [stamp,ref,color,nick,ref,words]
			if not selected_target.is_empty() and selected_context==msg:
				chosen_paragraph=paragraph
				line="[bgcolor=#263b45][color=#e4c28a]›[/color] "+line+"[/bgcolor]"
			lines.append(line)
			paragraph+=line.count("\n")+1
		rich.text="\n".join(lines) if not lines.is_empty() else "[color=#a0b7c4]В этом канале пока тихо.[/color]"
		# Keep the selected exact source in sight instead of jumping to a
		# newer message after a reply selection. Clearing resumes the tail.
		_anchor_compact(chosen_paragraph)
	_sync_compact_context()
	var options=_options(entries)
	var reply_key=str([channel,selected_target,selected_context,options])
	if reply_key==last_reply_key and not force:
		if refresh_center:_refresh_center_private(invalidated or private_changed)
		return
	last_reply_key=reply_key
	ui._clear(quick)
	if not selected_target.is_empty() and not ui._find_actor(selected_target).is_empty():
		ui._button(quick,"Профиль",func():ui._profile(selected_target),86,34)
	if options.is_empty():
		ui._text(quick,"Выберите реплику" if channel!="Система" else "Системный канал · только сообщения мира",15,MUTED,true)
	else:
		for option in options.slice(0,3):_reply_button(quick,option,15)
		if options.size()>3:ui._button(quick,"Все действия",func():ui._go("chat"),126,34,TEAL)
	if refresh_center:_refresh_center_private(invalidated or private_changed)

func _refresh_center_private(privacy_changed:bool)->void:
	# A failed save may freeze normal navigation. Removing stale private
	# controls must not be blocked by that freeze, regardless of history page.
	if bool(ui._timing_status().get("pending_save",false)):
		if privacy_changed:redact_private_pending()
		return
	ui._render_center(true)

func redact_private_pending()->void:
	# Persistence failure normally freezes presentation. Redact revoked
	# private rows even then; do NOT render new, possibly unconfirmed chat.
	var full_mounted:bool=ui.current_tab=="chat" and is_instance_valid(ui.center) and ui.center.get_child_count()>0
	if not (_private_channel(channel) or _private_channel(last_private_channel) or (full_mounted and _private_channel(last_full_private_channel)) or _private_channel(str(selected_context.get("channel","")))):return
	var entries:=_entries()
	var revoke:bool=_revalidate_selection(entries)
	if _private_channel(last_private_channel):
		if last_private_channel!=channel:revoke=true
		var compact_visible:Array=entries if last_private_channel==channel else _entries_for(last_private_channel)
		for prior in last_private_entries:
			if not prior in compact_visible:revoke=true;break
	if full_mounted and _private_channel(last_full_private_channel):
		if last_full_private_channel!=channel:revoke=true
		var full_visible:Array=entries if last_full_private_channel==channel else _entries_for(last_full_private_channel)
		for prior in last_full_private_entries:
			if not prior in full_visible:revoke=true;break
	if not revoke:return
	history_page=0 # Invalidated older page must not keep the pending placeholder after a durable retry.
	selected_context.clear();selected_target=""
	last_private_entries.clear();last_private_channel=""
	last_full_private_entries.clear();last_full_private_channel="";full_tabs.clear()
	context_refs.clear();last_history_key="";last_reply_key=""
	compact_anchor_paragraph=-1;compact_anchor_generation+=1
	if is_instance_valid(rich):rich.text=""
	if is_instance_valid(compact_context):
		compact_context.text="Личные сообщения обновятся после сохранения."
		compact_context.tooltip_text=""
		compact_context.add_theme_color_override("font_color",MUTED)
	if is_instance_valid(compact_clear):compact_clear.hide()
	if is_instance_valid(quick):ui._clear(quick)
	if ui.current_tab=="chat" and is_instance_valid(ui.center):
		ui._clear(ui.center)
		ui._text(ui.center,"Личные сообщения обновятся после сохранения.",18,MUTED,true)

func _full_refresh()->void:
	if _pending_freeze():return
	ui._render_center()

func _page_to(page:int)->void:
	if _pending_freeze():return
	history_page=page
	ui._render_center()

func _reply_button(parent:Control,option:Dictionary,font_size:int)->void:
	var b=ui._button(parent,str(option.get("label","Ответить")),func():_reply(option),0,34,GOLD if str(option.get("id","")).begins_with("typed:") else TEAL)
	if parent is HBoxContainer:b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size",font_size)
	b.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	b.disabled=not bool(option.get("enabled",true)) or ui._catching_up()
	var cooldown=float(option.get("cooldown_remaining",0))
	b.tooltip_text=str(option.get("label",""))+" · "+_purpose(option)
	if not str(option.get("error","")).is_empty():b.tooltip_text+=" · "+str(option["error"])
	if int(option.get("cooldown_remaining_ms",0))>0:b.tooltip_text+=" · %d игровых сек."%ceili(float(option["cooldown_remaining_ms"])/1000.0)
	elif cooldown>0:b.tooltip_text+=" · доступно через %d мин." % ceili(cooldown)

func _reply(option:Dictionary)->void:
	if _pending_freeze():return
	if ui._catching_up():ui._show_notice("Дождитесь восстановления мира.");return
	if _revalidate_selection(_entries()) or selected_context.is_empty():
		refresh(true)
		if ui.current_tab=="chat":_refresh_center_private(true)
		return
	var actual:Dictionary=_current_option(option)
	if actual.is_empty():
		ui._show_notice("Доступность или содержание реплики изменились. Выберите актуальное действие.")
		refresh(true)
		if ui.current_tab=="chat":_refresh_center_private(_private_channel(channel))
		return
	var result=ui.game.chat_reply(str(actual.get("id","")),str(actual.get("target_id",selected_target)),str(actual.get("channel",channel)),actual.get("context",selected_context))
	if not result is Dictionary:return
	if not result.get("ok",false):ui._show_notice(str(result.get("error","Ответ недоступен")))
	else:
		var feedback="Реплика принята. Ответ после завершения и сохранения." if result.get("pending",false) else "Ответ отправлен."
		if result.get("relation_changed",false):feedback+=" Доверие %+.2f · соперничество %+.2f" % [float(result.get("trust_delta",0)),float(result.get("rivalry_delta",0))]
		ui._show_notice(feedback)
		var target=str(result.get("target_id",selected_target))
		var action=str(result.get("action",""))
		if action in ["arena","auction","guilds","ranking","party"]:ui._go(action)
		elif action=="profile" and not target.is_empty() and not ui._find_actor(target).is_empty():ui._profile(target)
		# An actual context response updates the message history; do not generate dialogue here.
	refresh(true)
	if ui.current_tab=="chat":ui._render_center(true)

func _render_empty_channel()->void:
	var card=SocialSkin.surface(ui,ui.center,TEAL,12)
	card.set_meta("social_chat_empty",channel)
	var v=ui._v(card,5)
	SocialSkin.chapter(ui,v,channel,"0 сообщений")
	ui._text(v,"Нет сообщений в этом канале.",20,IVORY)
	var detail:String="Когда появятся настоящие сообщения, выберите реплику NPC, чтобы увидеть доступные действия."
	if channel=="Гильдия" and str(ui._actor().get("guild_id","")).is_empty():
		detail="У героя пока нет гильдии. Гильдейские сообщения доступны только при действительном членстве."
	elif channel=="Личное":
		detail="Здесь появятся только личные сообщения, доступные вашему герою."
	elif channel=="Система":
		detail="Здесь отображаются только настоящие системные сообщения мира."
	ui._text(v,detail,16,MUTED,true)
	if int(ui.game.time_scale)==0 and channel in ["Мир","Торговля"]:
		ui._text(v,"Игровое время на паузе. Включите ×1, когда будете готовы продолжить.",15,TEAL,true)

func render(owner)->void:
	ui=owner
	if _pending_freeze():
		# Even an initially empty mount must not render a new raw confirmed
		# snapshot until Game clears its newest write barrier.
		if is_instance_valid(ui.center) and ui.center.get_child_count()==0:ui._text(ui.center,"Сообщения обновятся после сохранения.",18,MUTED,true)
		return
	center_refresh_pending=false;full_tabs.clear();last_full_private_entries.clear();last_full_private_channel=""
	var entries=_entries()
	_revalidate_selection(entries)
	ui._heading(ui.center,"Общение сервера","Выберите сообщение жителя. Действия связаны с реальными боями, сделками, членством и отношениями.")
	var tabs=ui._h(ui.center,6)
	for key in CHANNELS:
		var b=ui._button(tabs,key,func():_switch(key),0,36,TEAL)
		ui._nav_skin(b);b.size_flags_horizontal=Control.SIZE_EXPAND_FILL;b.toggle_mode=true;b.set_pressed_no_signal(channel==key)
		full_tabs[key]=b
	ui._button(tabs,"Обновить",_full_refresh,114,34)
	if entries.is_empty():
		# A fresh or genuinely empty channel needs one truthful state, not
		# phantom dialogue, an inactive history pager and two empty reply
		# sections. Keep exact private cache/audience handling unchanged.
		history_page=0
		if _private_channel(channel):last_full_private_channel=channel
		_render_empty_channel()
		return
	var body=ui._h(ui.center,12)
	var timeline=ui._v(body,5);SocialSkin.cols(timeline,460,2.75)
	var context=SocialSkin.surface(ui,body,GOLD,9)
	SocialSkin.cols(context,300,1.0)
	context.size_flags_vertical=Control.SIZE_SHRINK_BEGIN
	var v=ui._v(context,6)
	SocialSkin.chapter(ui,v,"Действия собеседника")
	ui._text(v,_context_label(),17,TEAL,true)
	if not selected_context.is_empty() and not selected_target.is_empty():
		ui._button(v,"Сбросить выбор",_clear_context,0,30,TEAL)
	if not selected_context.is_empty():
		var a=ui._find_actor(selected_target)
		if not a.is_empty():
			var who=ui._h(v,7);ui._portrait(who,a,45)
			ui._text(who,str(a.get("nick","?")),18,ui._nick_color(a),true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
			ui._button(who,"Профиль",func():ui._profile(selected_target),90,30)
		var message=SocialSkin.surface(ui,v,TEAL,7)
		ui._text(message,str(selected_context.get("text","")),16,IVORY,true)
	var report_context=selected_context.get("context",{})
	if report_context is Dictionary and str(report_context.get("kind",""))=="combat_report":
		var stats=report_context.get("stats",{})
		if stats is Dictionary:
			var words:PackedStringArray=[]
			for key in ["damage","damage_taken","shield_absorbed","healing","crits","cc_applied","turns"]:
				if stats.has(key):words.append({"damage":"Урон","damage_taken":"Получено","shield_absorbed":"Щит","healing":"Лечение","crits":"Криты","cc_applied":"Контроль","turns":"Ходы"}[key]+" "+ui._fmt(stats[key]))
			if not words.is_empty():ui._text(v," · ".join(words),16,TEAL,true)
		var target=str(report_context.get("target_id",""))
		if not target.is_empty() and not ui._find_actor(target).is_empty():ui._button(v,"Статистика бойца",func():ui._show_actor_stats(target),166,34,TEAL)
		var receipt=str(report_context.get("receipt",""))
		if not receipt.is_empty():
			for board in ui._actor().get("combat_scoreboards",[]):
				if str(board.get("receipt",""))==receipt:
					ui._button(v,"Таблица боя",func():ui._show_scoreboard(board),134,34,GOLD);break
	ui._line(v)
	SocialSkin.chapter(ui,v,"Доступные реплики")
	var options=_options(entries)
	if options.is_empty():ui._text(v,"Выберите сообщение живого NPC. Если действие недоступно, игра не создаёт фиктивный ответ." if channel!="Система" else "Системный канал · только сообщения мира",16,MUTED,true)
	for option in options:
		var box=SocialSkin.surface(ui,v,TEAL if option.get("enabled",true) else MUTED,3);var choice=ui._v(box,2)
		ui._text(choice,_purpose(option),14,MUTED,true)
		_reply_button(choice,option,16)
		if not bool(option.get("enabled",true)) and not str(option.get("error","")).is_empty():ui._text(choice,str(option["error"]),14,RED,true)
	ui._text(v,"Реплика выполняется и появляется после подтверждения сохранения. Отношения и помощь остаются добровольными.",14,MUTED,true)
	var pages=maxi(1,ceili(float(entries.size())/HISTORY_PAGE_SIZE));history_page=clampi(history_page,0,pages-1)
	var nav=ui._h(timeline,6)
	var newer=ui._button(nav,"‹ Новые",func():_page_to(maxi(0,history_page-1)),104,32);newer.disabled=history_page==0
	var page_label=ui._text(nav,"%s · %d/%d · %d сообщений" % [channel,history_page+1,pages,entries.size()],16,MUTED);page_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL;page_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var older=ui._button(nav,"Старые ›",func():_page_to(mini(pages-1,history_page+1)),104,32);older.disabled=history_page>=pages-1
	var history_panel=SocialSkin.surface(ui,timeline,Color("41505a"),0)
	var list=ui._v(history_panel,0)
	var end=maxi(0,entries.size()-history_page*HISTORY_PAGE_SIZE)
	var mounted_rows:Array=entries.slice(maxi(0,end-HISTORY_PAGE_SIZE),end)
	if _private_channel(channel):
		last_full_private_channel=channel
		last_full_private_entries=mounted_rows.duplicate(true)
	for i in mounted_rows.size():
		var msg=mounted_rows[i]
		var actor_id=str(msg.get("actor_id",""));var selected=selected_context==msg
		var row=SocialSkin.row(ui,list,i,false,GOLD if selected else (GREEN if actor_id==str(ui._actor().get("id","")) else Color(0,0,0,0)))
		row.set_meta("social_chat_row",actor_id)
		var actor=ui._find_actor(actor_id)
		if not actor.is_empty():ui._portrait(row,actor,32)
		var info=ui._v(row,2);info.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var identity=ui._h(info,6)
		var speaker=ui._text(identity,str(msg.get("nick","Мир")),16,ui._nick_color(actor) if not actor.is_empty() else GOLD)
		speaker.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		if selected and not selected_target.is_empty():ui._text(identity,"ВЫБРАНО",13,TEAL)
		ui._text(identity,ui._short_time(float(msg.get("time",0))),14,MUTED)
		ui._text(info,str(msg.get("text","")),16,IVORY,true)
		if channel!="Система" and actor_id!="player" and not actor.is_empty():
			var action=ui._button(row,"Действия",func():select_context(msg);ui._render_center(true),96,31,GOLD if selected else TEAL)
			action.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		if not actor.is_empty():ui._button(row,"Профиль",func():ui._profile(actor_id),96,30).size_flags_vertical=Control.SIZE_SHRINK_CENTER
