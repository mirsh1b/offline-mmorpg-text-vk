extends RefCounted
## Compact future-role presentation only. All mutations enter Game's
## existing canonical guild APIs; never synthesize consent, XP or rewards.
const Experience=preload("res://scripts/tactics_experience.gd")
const Guild=preload("res://scripts/guilds.gd")
const GOLD=Color("e4c28a")
const TEAL=Color("7dc5c8")
const IVORY=Color("eee9df")
const MUTED=Color("adb8bd")
const GREEN=Color("9cd09b")
const RED=Color("ea9b8a")
const PANEL=Color("1b2931")
const EDGE=Color("426267")
const REASONS={"earned":"Заслуженный опыт","forfeit":"Сдача боя","inactive_issuer":"Мало активного участия","weak_or_passive":"Недостаточное противостояние","no_effective_distinct_choice":"Нет отдельных значимых решений","cap":"Достигнут предел","repeat":"Повтор цели","no_credit":"Опыт не начислен"}
const ROLE_DECISIONS={"offered":"Предложение отправлено","accepted":"NPC принял должность","declined":"NPC отказался","resigned":"Командир сложил должность","revoked":"Назначение отозвано"}
var ui

func _init(owner)->void:
	ui=owner

func _bar(parent:Control,view:Dictionary)->void:
	var bar=ProgressBar.new()
	bar.max_value=maxi(1,int(view["level_span"]))
	bar.value=mini(int(bar.max_value),maxi(0,int(view["since_level"])))
	bar.show_percentage=false;bar.custom_minimum_size=Vector2(110,9)
	bar.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var bg:=StyleBoxFlat.new();bg.bg_color=Color("101d25");bg.corner_radius_top_left=4;bg.corner_radius_top_right=4;bg.corner_radius_bottom_left=4;bg.corner_radius_bottom_right=4
	var fill:=bg.duplicate() as StyleBoxFlat;fill.bg_color=Color("72aeb0")
	bar.add_theme_stylebox_override("background",bg);bar.add_theme_stylebox_override("fill",fill)
	bar.tooltip_text="Отдельный опыт тактического командования. Без бонуса к ГС, боевым параметрам и наградам."
	bar.set_meta("tactics_xp_bar",true);parent.add_child(bar)

func _trim(label:Label)->void:
	label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS

func _xp_label(view:Dictionary)->String:
	return "Тактика · ур. %d · %d/%d XP"%[view["level"],view["xp"],view["next_xp"]]

func mount_progress(parent:Control,actor:Dictionary)->void:
	var view:Dictionary=Experience.view(actor)
	var panel=ui._panel(parent,PANEL,EDGE,6);panel.set_meta("tactics_progress_card",true)
	var body=ui._v(panel,4);var row=ui._h(body,6)
	var label=ui._text(row,_xp_label(view),18,TEAL);label.size_flags_horizontal=Control.SIZE_EXPAND_FILL;_trim(label)
	var more=ui._button(row,"Портфель",func():show_portfolio(actor),108,31,GOLD);more.set_meta("tactics_portfolio_open",true)
	_bar(body,view)
	ui._text(body,"Подтверждённые решения · учтено боёв %d"%view["qualified_battles"],15,MUTED,true)

func _latest_summary(guild:Dictionary)->Dictionary:
	var latest:Dictionary={};var at:float=-INF
	for key in ["last_raid","last_war","last_mass_war"]:
		var battle:Dictionary=guild.get(key,{})
		if battle.get("tactic_command",{}).is_empty():continue
		if float(battle.get("time",0.0))>=at:at=float(battle.get("time",0.0));latest=battle["tactic_command"]
	return latest

func _clock_ready()->bool:
	return str(ui.game.activity_status().get("clock_error","")).is_empty()

func mount_role(parent:Control,actor:Dictionary,available:bool)->void:
	available=available and _clock_ready()
	var guild:Dictionary=Guild.guild_of(ui.game,actor)
	var state:Dictionary=Guild.tactics_status(ui.game,actor)
	var active:Dictionary=state.get("active",{});var offer:Dictionary=state.get("offer",{});var last:Dictionary=state.get("last",{})
	var commander:Dictionary=ui._find_actor(str(active.get("npc_id","")))
	var candidate:Dictionary=ui._find_actor(str(offer.get("npc_id","")))
	var panel=ui._panel(parent,Color("192c35"),EDGE,7);panel.set_meta("tactics_role_card",true)
	var body=ui._v(panel,5);var head=ui._h(body,8)
	ui._text(head,"Командование боя",22,GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var status=ui._panel(head,Color("203839"),EDGE,3)
	ui._text(status,"НАЗНАЧЕН" if not active.is_empty() else ("ОЖИДАЕТ ОТВЕТА" if not offer.is_empty() else "НЕ НАЗНАЧЕН"),15,GREEN if not active.is_empty() else TEAL)
	var row=ui._h(body,8);var details=ui._v(row,2);details.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if not commander.is_empty():
		var who=ui._h(details,7);ui._portrait(who,commander,36)
		var field=ui._v(who,2);field.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var name=ui._text(field,str(commander.get("nick","Командир")),19,ui._nick_color(commander));_trim(name)
		var progress:Dictionary=Experience.view(commander)
		ui._text(field,_xp_label(progress)+" · боёв %d"%progress["qualified_battles"],16,TEAL,true)
		_bar(details,progress)
	else:ui._text(details,"Глава может предложить роль реальному NPC. Назначение требует ответа кандидата.",16,IVORY,true)
	if not offer.is_empty():
		ui._text(details,"Предложение: "+str(candidate.get("nick",offer["npc_id"]))+" · ожидается решение самого NPC.",15,TEAL,true)
	if not last.is_empty():
		var last_npc:Dictionary=ui._find_actor(str(last.get("npc_id","")))
		ui._text(details,str(ROLE_DECISIONS.get(last["kind"],last["kind"]))+" · "+str(last_npc.get("nick",last.get("npc_id",""))),15,MUTED,true)
	var actions=ui._v(row,4)
	var leader:bool=actor.get("id")==guild.get("leader_id") and actor.get("guild_rank")=="leader"
	if leader:
		var choose=ui._button(actions,"Кандидаты",func():show_candidates(actor),140,36,GOLD);choose.disabled=not available;choose.set_meta("tactics_role_offer",true)
		if not active.is_empty() or not offer.is_empty():
			var revoke=ui._button(actions,"Отозвать",func():confirm_revoke(),140,34,RED);revoke.disabled=not available;revoke.set_meta("tactics_role_revoke",true)
	var portfolio_actor:Dictionary=actor if commander.is_empty() else commander
	var portfolio=ui._button(actions,"Портфель",func():show_portfolio(portfolio_actor),140,34,TEAL);portfolio.set_meta("tactics_role_portfolio",true)
	var latest:Dictionary=_latest_summary(guild)
	if not latest.is_empty():
		var issuer:Dictionary=ui._find_actor(str(latest.get("issuer_id","")))
		ui._text(body,"Последний бой · %s · %d исполнено · +%d XP · %s"%[issuer.get("nick",latest.get("issuer_id","")),latest.get("executed_count",0),latest.get("xp",0),REASONS.get(latest.get("reason",""),"Без опыта")],15,TEAL,true)
	ui._text(body,"Отдельная роль. Нет прав казны, набора, исключения или созыва боёв. Отзыв действует только на будущие планы.",15,MUTED,true)

# In-tree modal, not a resizable embedded OS Window. The former AcceptDialog
# could negotiate an oversized minimum height with wrapping labels at 720p,
# placing its OK footer outside the actual viewport. This panel has a bounded
# scrolling body and a fixed visible header/footer on the same logical canvas.
func _role_snapshot(actor:Dictionary)->Dictionary:
	var guild:Dictionary=Guild.guild_of(ui.game,actor)
	var state:Dictionary=Guild.tactics_status(ui.game,actor)
	return {"guild_id":str(guild.get("id","")),"leader_id":str(guild.get("leader_id","")),"active":state.get("active",{}).duplicate(true),"offer":state.get("offer",{}).duplicate(true)}

func _focus_nodes(node:Node,out:Array)->void:
	for child in node.get_children():
		if child is Control and child.focus_mode!=Control.FOCUS_NONE and child.is_visible_in_tree() and (not child is BaseButton or not child.disabled):out.append(child)
		_focus_nodes(child,out)

func _trap_focus(shade:Control)->void:
	if not is_instance_valid(shade):return
	var nodes:Array=[shade];_focus_nodes(shade,nodes)
	for i in nodes.size():
		var c:Control=nodes[i]
		var previous:Control=nodes[posmod(i-1,nodes.size())];var next:Control=nodes[(i+1)%nodes.size()]
		c.focus_previous=c.get_path_to(previous);c.focus_next=c.get_path_to(next)
		c.focus_neighbor_left=c.focus_previous;c.focus_neighbor_top=c.focus_previous;c.focus_neighbor_right=c.focus_next;c.focus_neighbor_bottom=c.focus_next
		if not c.has_meta("tactics_escape_bound"):
			c.set_meta("tactics_escape_bound",true)
			c.gui_input.connect(func(event):
				if event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:
					c.accept_event();shade.queue_free()
			)

func _modal_focus_context()->Dictionary:
	var actor:Dictionary=ui._actor()
	return {"tab":ui.current_tab,"profile":ui.selected_profile,"actor_id":str(actor.get("id","")),"guild_section":ui.guild_ui.section if ui.current_tab=="guilds" and ui.guild_ui!=null else "","role":_role_snapshot(actor)}

func _restore_modal_focus(prior_ref:WeakRef,context:Dictionary,caption:String,identity:Dictionary)->void:
	if not is_instance_valid(ui) or not ui.is_inside_tree() or _modal_focus_context()!=context or is_instance_valid(ui.modal):return
	for child in ui.get_children():
		if child is Control and child.is_visible_in_tree() and child.has_meta("tactics_modal_overlay"):return
	var previous:Control=prior_ref.get_ref() as Control if prior_ref!=null else null
	if is_instance_valid(previous) and previous.is_inside_tree() and previous.is_visible_in_tree() and previous.focus_mode!=Control.FOCUS_NONE and (not previous is BaseButton or not previous.disabled):
		previous.grab_focus();return
	# A live refresh may have replaced the old button. Restore focus only
	# when the same context still has exactly one matching live affordance.
	if identity.is_empty() or not is_instance_valid(ui.center):return
	var nodes:Array=[];_focus_nodes(ui.center,nodes)
	var matches:Array=[]
	for node in nodes:
		if not node is BaseButton or str(node.get("text"))!=caption:continue
		var same:bool=true
		for k in identity:
			if not node.has_meta(k) or node.get_meta(k)!=identity[k]:same=false;break
		if same:matches.append(node)
	if matches.size()==1:matches[0].grab_focus()

func _modal(title:String,tag:String,confirm_text:String,confirm_meta:String,height:int=470,allow_cancel:bool=true)->Dictionary:
	var prior:Control=ui.get_viewport().gui_get_focus_owner()
	# The live guild refresh may free the focus owner while this modal is open.
	# Capture a WeakRef rather than a freed Object in the deferred tree signal.
	var prior_ref:WeakRef=weakref(prior) if is_instance_valid(prior) else null
	var focus_context:Dictionary=_modal_focus_context()
	var prior_caption:String=str(prior.get("text")) if prior is BaseButton else ""
	var focus_identity:Dictionary={}
	if is_instance_valid(prior):
		for k in prior.get_meta_list():
			if str(k).begins_with("tactics_"):focus_identity[k]=prior.get_meta(k)
	var shade=ColorRect.new();shade.color=Color(0.03,0.07,0.10,0.77);shade.mouse_filter=Control.MOUSE_FILTER_STOP;shade.focus_mode=Control.FOCUS_ALL;shade.z_index=100;shade.set_meta(tag,true);shade.set_meta("tactics_modal_overlay",true)
	ui.add_child(shade);shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center=CenterContainer.new();center.mouse_filter=Control.MOUSE_FILTER_IGNORE;shade.add_child(center);center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel=ui._panel(center,Color("192a32"),Color("7c9b9b"),10);panel.custom_minimum_size=Vector2(700,height);panel.mouse_filter=Control.MOUSE_FILTER_STOP;panel.set_meta("tactics_modal_panel",true)
	var frame=ui._v(panel,7);var head=ui._h(frame,7)
	ui._text(head,title,24,GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var cross=ui._button(head,"×",shade.queue_free,38,34,TEAL);cross.tooltip_text="Закрыть"
	ui._line(frame)
	var scroll=ScrollContainer.new();scroll.custom_minimum_size=Vector2(650,maxi(85,height-124));scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL;frame.add_child(scroll)
	var body=VBoxContainer.new();body.size_flags_horizontal=Control.SIZE_EXPAND_FILL;body.add_theme_constant_override("separation",7);scroll.add_child(body)
	ui._line(frame)
	var footer=ui._h(frame,7);var spacer=Control.new();spacer.size_flags_horizontal=Control.SIZE_EXPAND_FILL;footer.add_child(spacer)
	if allow_cancel:
		var cancel=ui._button(footer,"Отмена",shade.queue_free,120,40,MUTED);cancel.set_meta("tactics_modal_cancel",true);cancel.add_theme_font_size_override("font_size",18)
	var ok=ui._button(footer,confirm_text,func():pass,220,43,GOLD);ok.set_meta(confirm_meta,true);ok.add_theme_font_size_override("font_size",18)
	shade.tree_exited.connect(func():call_deferred("_restore_modal_focus",prior_ref,focus_context,prior_caption,focus_identity))
	shade.grab_focus()
	_trap_focus(shade)
	return {"overlay":shade,"body":body,"ok":ok}

func show_candidates(actor:Dictionary)->void:
	var candidates:Array=Guild.tactics_candidates(ui.game,actor)
	if candidates.is_empty():ui._show_notice("Нет подходящих участников-NPC.");return
	var expected:Dictionary=_role_snapshot(actor)
	var state:Dictionary=Guild.tactics_status(ui.game,actor)
	var active:String=str(state.get("active",{}).get("npc_id",""));var pending:String=str(state.get("offer",{}).get("npc_id",""))
	var modal:Dictionary=_modal("Предложение командования","tactics_candidate_dialog","Отправить предложение","tactics_offer_confirm",470)
	var overlay:Control=modal["overlay"];var body:Control=modal["body"];var ok:Button=modal["ok"]
	ui._text(body,"Кандидаты · добровольная роль",22,GOLD,true)
	ui._text(body,"В сети → подтверждённый опыт Тактики → качество обычных решений. Донат и ГС не определяют роль.",18,IVORY,true)
	var details=ui._text(body,"Выберите реального кандидата, чтобы увидеть его опыт.",18,TEAL,true)
	var scroll=ScrollContainer.new();scroll.custom_minimum_size=Vector2(620,clampi(candidates.size()*40,84,190));scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;body.add_child(scroll)
	var list=VBoxContainer.new();list.size_flags_horizontal=Control.SIZE_EXPAND_FILL;list.add_theme_constant_override("separation",4);scroll.add_child(list)
	var selected:Dictionary={"id":""};var buttons=ButtonGroup.new();ok.disabled=true
	for i in candidates.size():
		var candidate:Dictionary=candidates[i];var id:String=str(candidate["id"])
		var tag:String=" · назначен" if id==active else (" · ожидает ответа" if id==pending else (" · рекомендация" if i==0 else ""))
		var title:String="%s · Тактика %d · %d XP · %s%s"%[candidate["nick"],candidate["level"],candidate["xp"],"В сети" if candidate["online"] else "Офлайн",tag]
		var button=ui._button(list,title,func():
			selected["id"]=id
			details.text="%s · подтверждённый опыт %d XP · %s · стиль автобоя: %s"%[candidate["nick"],candidate["xp"],"В сети" if candidate["online"] else "Офлайн",candidate["decisions"]]
			ok.disabled=id==active or id==pending
			_trap_focus(overlay)
		,0,40,TEAL if candidate["online"] else MUTED)
		button.toggle_mode=true;button.button_group=buttons;button.size_flags_horizontal=Control.SIZE_EXPAND_FILL;button.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;button.tooltip_text=title;button.set_meta("tactics_candidate_id",id);button.add_theme_font_size_override("font_size",18)
	ui._text(body,"Предложение не является назначением: NPC может принять или отклонить его. Вы по-прежнему распоряжаетесь гильдией.",17,MUTED,true)
	ok.pressed.connect(func():
		if not _clock_ready():ui._show_notice("Игровые часы остановлены из-за ошибки. Дождитесь восстановления.")
		elif _role_snapshot(ui._actor())!=expected:
			ui._show_notice("Назначение или состав полномочий изменились. Откройте список заново.")
		elif not str(selected["id"]).is_empty():ui._action("guild_tactics_offer",[selected["id"]])
		overlay.queue_free()
	)
	_trap_focus(overlay)

func confirm_revoke()->void:
	var expected:Dictionary=_role_snapshot(ui._actor())
	var modal:Dictionary=_modal("Отзыв командования","tactics_revoke_dialog","Отозвать","tactics_revoke_confirm",290)
	var active_id:String=str(expected["active"].get("npc_id",""));var offered_id:String=str(expected["offer"].get("npc_id",""))
	if not active_id.is_empty():ui._text(modal["body"],"Должность: "+str(ui._find_actor(active_id).get("nick",active_id)),20,IVORY,true)
	if not offered_id.is_empty():ui._text(modal["body"],"Ожидающее предложение: "+str(ui._find_actor(offered_id).get("nick",offered_id)),18,TEAL,true)
	ui._text(modal["body"],"Уже забронированный план останется неизменным. Отзыв действует только для будущих боёв.",18,TEAL,true)
	modal["ok"].pressed.connect(func():
		if not _clock_ready():ui._show_notice("Игровые часы остановлены из-за ошибки.")
		elif _role_snapshot(ui._actor())!=expected:ui._show_notice("Назначение изменилось. Откройте отзыв заново.")
		else:ui._action("guild_tactics_revoke")
		modal["overlay"].queue_free()
	)
	_trap_focus(modal["overlay"])

func _target_name(key:String)->String:
	var fields:PackedStringArray=key.split(":",true,1)
	if fields.size()!=2:return key
	if fields[0]=="guild_raid":
		var i:int=int(fields[1]);var catalog:Array=Guild.RAIDS
		return str(catalog[i]["name"]) if i>=0 and i<catalog.size() else "Рейд"
	var opponent:Dictionary=Guild.get_guild(ui.game,fields[1])
	return ("30×30" if fields[0]=="guild_mass_war" else "Война")+" · "+str(opponent.get("name","Соперник"))

func show_portfolio(actor:Dictionary)->void:
	var view:Dictionary=Experience.view(actor)
	var modal:Dictionary=_modal("Тактика · портфель решений","tactics_portfolio_dialog","Закрыть","tactics_modal_close",500,false)
	var body:Control=modal["body"]
	var hero=ui._h(body,8);ui._portrait(hero,actor,48)
	var col=ui._v(hero,2);col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ui._text(col,str(actor.get("nick","Герой")),23,ui._nick_color(actor),true)
	ui._text(col,_xp_label(view)+" · подтверждённых боёв %d"%view["qualified_battles"],18,TEAL,true);_bar(col,view)
	ui._text(body,"Это подтверждённый опыт реального командования. Донат, обычный автобой, тайм-аут, повтор и слабое противостояние XP не дают.",16,MUTED,true)
	ui._text(body,"Последние квитанции",20,GOLD)
	var rows=ui._v(body,4)
	if view["recent"].is_empty():ui._text(rows,"Пока нет подтверждённого опыта. Первый XP возможен только после значимого исполненного выбора.",17,MUTED,true)
	else:
		var recent:Array=view["recent"].duplicate();recent.reverse()
		for r in recent:
			var card=ui._panel(rows,PANEL,Color("475d60"),5);card.set_meta("tactics_receipt_id",r["id"])
			var v=ui._v(card,2);var row=ui._h(v,6)
			ui._text(row,_target_name(str(r["target_key"])),18,IVORY,true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
			ui._text(row,"+%d XP"%r["xp"],19,GREEN)
			ui._text(v,"%s · %d учитываемых решений · %s"%["Командование NPC" if r["source"]=="npc" else "Ручной выбор",r["awards"].size(),r["id"]],15,MUTED,true).tooltip_text="Печать: "+str(r["seal"])+"\nОтчёт: "+str(r["result_digest"])
	modal["ok"].pressed.connect(modal["overlay"].queue_free)
	_trap_focus(modal["overlay"])

func show_plan(kind:String,target:Variant,members:Array,manual:bool)->void:
	if not _clock_ready():ui._show_notice("Игровые часы остановлены из-за ошибки.");return
	var preview:Dictionary=ui.game.guild_tactics_preview(kind,target,members,manual)
	if not preview.get("ok",false):ui._show_notice(str(preview.get("error","План недоступен.")));return
	var plan:Dictionary=preview["plan"]
	var modal:Dictionary=_modal("Запечатанный план командования","tactics_plan_dialog","Согласен, забронировать бой","tactics_plan_confirm",520)
	var body:Control=modal["body"]
	ui._text(body,str(preview["title"]),23,GOLD,true)
	ui._text(body,"Командир: "+str(preview["commander"])+" · Состав и цель требуют согласия на этот бой.",17,IVORY,true)
	var agree:int=plan["consents"].values().count(true)
	ui._text(body,"Союзников %d · командование %d · соперников %d"%[plan["left_ids"].size(),agree,plan["right_ids"].size()],18,TEAL,true)
	if manual:ui._text(body,"Ваши ручные решения сохраняются. Командир выбирает действия только согласившихся союзников.",16,MUTED,true)
	var roster=ui._v(body,4)
	for id in plan["left_ids"]:
		var a:Dictionary=ui._find_actor(str(id));var row=ui._h(roster,6);row.custom_minimum_size.y=34;row.set_meta("tactics_consent_actor",id)
		# 720p native showed wrapping HBox labels negotiating an excessive
		# height/near-zero status width. Use two bounded, readable columns.
		var who=ui._text(row,str(a.get("nick",id)),18,IVORY);who.size_flags_horizontal=Control.SIZE_EXPAND_FILL;who.clip_text=true;who.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;who.vertical_alignment=VERTICAL_ALIGNMENT_CENTER;who.tooltip_text=who.text;who.set_meta("tactics_consent_name",id)
		var state:String="Ваш ручной ход" if id=="player" and manual else ("Ваше подтверждение" if id=="player" else ("Командир согласен" if id==plan["issuer_id"] else ("Согласен" if plan["consents"][id] else "Отказ · обычный авто")))
		var caption=ui._text(row,state,17,TEAL if plan["consents"][id] else MUTED);caption.custom_minimum_size.x=270;caption.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT;caption.vertical_alignment=VERTICAL_ALIGNMENT_CENTER;caption.clip_text=true;caption.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;caption.tooltip_text=state;caption.set_meta("tactics_consent_status",id)
	ui._text(body,"Изменение состава, цели или подготовки требует нового плана. Отказавшийся продолжает обычные действия.",15,MUTED,true).tooltip_text="Печать плана: "+str(plan["seal"])
	modal["ok"].pressed.connect(func():
		if _clock_ready():ui._action("guild_tactics_book",[kind,target,members,manual,plan["seal"]],false)
		else:ui._show_notice("Игровые часы остановлены из-за ошибки.")
		modal["overlay"].queue_free()
	)
	_trap_focus(modal["overlay"])
