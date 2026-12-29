extends RefCounted
## Local conversational intents. Every claimed achievement is grounded in an
## actual action or stored event. Ordinary plans/opinions are not achievements.
const Combat=preload("res://scripts/combat.gd")
const Economy=preload("res://scripts/economy.gd")
const Relations=preload("res://scripts/world_relations.gd")
const CHANNELS=["Мир","Торговля","Гильдия","Система"]
const REPLY_GAP=0.25
const RELATION_GAP=12.0

static func _peer_human(game,id:String)->bool:
	return game.has_method("coop_real_human") and game.coop_real_human(id)

static func _online(game,a:Dictionary,channel:String="Мир")->bool:
	if a.is_empty() or str(a.get("id",""))=="player" or _peer_human(game,str(a.get("id",""))) or not bool(a.get("online",false)):return false
	if channel=="Гильдия":
		var own:Dictionary=_guild(game,game.player)
		return not own.is_empty() and _guild(game,a)==own
	return true

static func _style(a:Dictionary,text:String)->String:
	var style=str(a.get("identity",{}).get("chat_style","Спокойный"))
	if style=="Дружелюбный" and ("Привет" in text or "выпало" in text):return text+" Удачи всем!"
	if style=="Хвастливый" and ("Победил" in text or "выпало" in text or "Прошёл" in text):return "Вот это результат! "+text
	if style=="Саркастичный" and ("Проиграл" in text or "Не прошёл" in text):return "Ну конечно. "+text
	if style=="Лаконичный":return text.replace("Хороший бой с ","Бой с ").replace(", продолжаю собирать билд.",".")
	return text

static func _kind(text:String)->String:
	var lower=text.to_lower()
	if "выпало" in lower or "пак" in lower or "сундук" in lower:return "loot"
	if "проиграл" in lower or "не прошёл" in lower:return "defeat"
	if "победил" in lower or "бой с" in lower or "рейтинг" in lower:return "arena"
	if "vip" in lower or "кристалл" in lower:return "vip"
	if "рейд" in lower or "гильд" in lower:return "guild"
	if "привет" in lower or "увидимся" in lower:return "session"
	if "прошёл" in lower:return "dungeon"
	return "plan"

static func _last_channel_time(game,channel:String,guild_id:String="")->float:
	for i in range(game.chat.size()-1,-1,-1):
		var entry:Dictionary=game.chat[i]
		if str(entry.get("channel","Мир"))!=channel:continue
		if channel=="Гильдия" and str(entry.get("guild_id",""))!=guild_id:continue
		return float(entry.get("time",-10000.0))
	return -10000.0

static func _can_speak(game,a:Dictionary,channel:String)->bool:
	if _peer_human(game,str(a.get("id",""))) or not bool(a.get("online",false)):return false
	if channel=="Гильдия" and _guild(game,a).is_empty():return false
	var style=str(a.get("identity",{}).get("chat_style","Спокойный"))
	if game.time_min-float(a.get("last_chat",-10000.0))<(32.0 if style=="Молчаливый" else 12.0):return false
	var gap=0.14 if channel=="Мир" else (0.32 if channel=="Торговля" else 0.20)
	return game.time_min-_last_channel_time(game,channel,str(a.get("guild_id","")))>=gap

# The old recharge announcement is emitted immediately after the actual
# Economy VIP-promotion memory. Do not infer purchases from generic chatter.
static func _confirmed_vip_announcement(game,a:Dictionary,message:String,channel:String,context:Dictionary)->bool:
	var vip:int=int(a.get("vip",0))
	if channel!="Мир" or not context.is_empty() or vip<=0 or int(a.get("donated",0))<=0 or message!="VIP %d, теперь проверим паки."%vip:return false
	var memory:Array=a.get("memory",[])
	if memory.is_empty():return false
	var receipt:Dictionary=memory.back()
	return receipt.get("category")=="VIP" and receipt.get("text")=="%s повысил VIP до %d!"%[a.get("nick",""),vip] and is_equal_approx(float(receipt.get("time_min",-1)),float(game.time_min))

static func _vip_announcement_text(a:Dictionary)->String:
	# Pure presentation of an already committed recharge: no random draw,
	# pack opening, promises of wins, or new spending decision.
	var vip:int=int(a.get("vip",0));var crystals:int=int(a.get("crystals",0));var total:int=int(a.get("donated",0))
	var identity:Dictionary=a.get("identity",{})
	var focus:String=str(a.get("season",{}).get("focus",identity.get("preferred_activity","Подземелья")))
	match str(identity.get("chat_style","Спокойный")):
		"Лаконичный":return "VIP %d. Кристаллов: %d."%[vip,crystals]
		"Дружелюбный":return "Теперь VIP %d! Кристаллов на руках %d. Удачи всем!"%[vip,crystals]
		"Саркастичный":return "Ну вот, VIP %d. Кристаллы пополнил, а сборку ещё делать самому."%vip
		"Хвастливый":return "Добрался до VIP %d! На кристаллы всего ушло %d виртуальных ₽."%[vip,total]
		"Молчаливый":return "Пополнил кристаллы. VIP %d, баланс %d."%[vip,crystals]
	return "VIP %d. Сейчас %d кристаллов, приоритет сезона — %s."%[vip,crystals,focus]

# Idle planning already chose this exact primary goal. Keep its original
# source and spam key, merely voice the real goal/progress in the NPC style.
static func _public_goal_plan(a:Dictionary,message:String,channel:String,context:Dictionary)->bool:
	var goals:Array=a.get("goals",[])
	return channel=="Мир" and context.get("kind")=="plan" and not goals.is_empty() and not str(goals[0]).is_empty() and message=="Моя текущая цель: %s."%str(goals[0]).to_lower()

static func _goal_plan_text(a:Dictionary,context:Dictionary)->String:
	var goal:String=str(a["goals"][0]).to_lower()
	var level:int=int(a.get("level",1))
	var progress:String="ур. %d, опыт %d/%d"%[level,int(a.get("xp",0)),Economy.xp_needed(level)] if level<Economy.MAX_LEVEL else "ур. %d, максимум"%level
	var identity:Dictionary=a.get("identity",{})
	var focus:String=str(context.get("focus",identity.get("preferred_activity","Подземелья")))
	match str(identity.get("chat_style","Спокойный")):
		"Лаконичный":return "Цель: %s. Сейчас %s."%[goal,progress]
		"Дружелюбный":return "Хочу %s. Пока %s. Удачи всем!"%[goal,progress]
		"Саркастичный":return "Ну что, пока %s. До цели «%s» ещё работать."%[progress,goal]
		"Хвастливый":return "Следующая отметка — %s. Сейчас %s; приоритет — %s."%[goal,progress,focus]
		"Молчаливый":return "Пока %s; цель — %s."%[progress,goal]
	return "Ближайшая цель — %s. Сейчас %s; сезонный приоритет — %s."%[goal,progress,focus]

static func _loot_dialogue(nick:String)->Array:
	return ["%s, поздравляю! Такие находки хочется увидеть в профиле."%nick,"Удачное открытие, %s. Я пока собираю свою экипировку."%nick,"О, %s! Теперь интересно, какой билд получится."%nick]

static func _emit(game,a:Dictionary,text:String,channel:String,context:Dictionary,thread_id:String="",canonical_repeat_text:String="")->void:
	if _peer_human(game,str(a.get("id",""))):return # No automated speech on behalf of a real peer.
	var meta={"actor_id":str(a.get("id","")),"context":context.duplicate(true),"guild_id":str(a.get("guild_id",""))}
	if not thread_id.is_empty():meta["thread_id"]=thread_id
	game.add_chat(str(a.get("nick","Герой")),text,channel,meta)
	a["last_chat"]=float(game.time_min)
	# Keep the existing repetition key for localized public wording;
	# it is used only by the original spam/dedupe gate, never displayed.
	a["last_chat_text"]=text if canonical_repeat_text.is_empty() else canonical_repeat_text

static func say(game,a:Dictionary,message:String,chance:float=1.0,channel:String="Мир",context:Dictionary={})->void:
	if not _can_speak(game,a,channel):return
	var style=str(a.get("identity",{}).get("chat_style","Спокойный"))
	var factor=0.25 if style=="Молчаливый" else (1.3 if style in ["Дружелюбный","Хвастливый"] else 1.0)
	if game.rng.randf()>chance*float(a.get("profile",{}).get("sociability",0.5))*factor:return
	var text=_style(a,message)
	if text==str(a.get("last_chat_text","")):return
	# The original chance draw and exact canonical duplicate cutoff remain
	# ABOVE the presentation-only choice, including the old save key.
	var recharge:bool=_confirmed_vip_announcement(game,a,message,channel,context)
	var goal_plan:bool=_public_goal_plan(a,message,channel,context)
	var source=context.duplicate(true)
	source["kind"]="vip" if recharge else str(source.get("kind",_kind(message)))
	source["actor_id"]=str(a["id"])
	source["source_time"]=float(game.time_min)
	var thread="chat_%s_%d" % [a["id"],roundi(float(game.time_min)*1000.0)]
	var wording:String=_vip_announcement_text(a) if recharge else (_goal_plan_text(a,context) if goal_plan else text)
	_emit(game,a,wording,channel,source,thread,text if recharge or goal_plan else "")
	# Short, actual conversations. Other online residents respond to what was
	# just said, not to an invented achievement or nonexistent participant.
	if source["kind"] in ["loot","arena","defeat","guild","session","trade","vip"] and game.rng.randf()<0.20*float(a.get("profile",{}).get("sociability",0.5)):
		_dialogue(game,a,source,channel,thread,recharge)

static func _dialogue(game,a:Dictionary,source:Dictionary,channel:String,thread:String,legacy_recharge:bool=false)->void:
	var others:Array=[]
	for id in a.get("relations",{}):
		var b:Dictionary=game.get_actor(str(id))
		if not b.is_empty() and str(b.get("id",""))!="player" and not _peer_human(game,str(b.get("id",""))) and bool(b.get("online",false)):others.append(b)
	for i in range(10):
		if not game.npcs.is_empty():
			var b:Dictionary=game.npcs[game.rng.randi_range(0,game.npcs.size()-1)]
			if str(b.get("id",""))!=str(a["id"]) and bool(b.get("online",false)):others.append(b)
	var chosen:Dictionary={}
	for b in others:
		if str(b.get("id",""))==str(a["id"]) or _peer_human(game,str(b.get("id",""))) or game.time_min-float(b.get("last_chat",-10000.0))<12.0:continue
		if game.has_method("actor_in_manual_battle") and game.actor_in_manual_battle(str(b["id"])):continue
		if channel=="Гильдия" and (_guild(game,a).is_empty() or _guild(game,b)!=_guild(game,a)):continue
		if float(b.get("profile",{}).get("sociability",0.0))<0.25:continue
		chosen=b
		break
	if chosen.is_empty():return
	var nick=str(a["nick"])
	var replies:Array=[]
	match str(source["kind"]):
		"loot":replies=_loot_dialogue(nick)
		"arena":replies=["%s, рейтинг растёт только от боёв. Удачи в следующем!"%nick,"Неплохо, %s. Мощь не всегда решает исход."%nick,"%s, посмотрю твою сборку перед нашей встречей."%nick]
		"defeat":replies=["%s, бывает. Попробуй другую экипировку."%nick,"Не один бой определяет результат, %s."%nick,"%s, я бы сначала накопил ресурсы на улучшение."%nick]
		"vip":replies=["%s, посмотрим, как новая сборка покажет себя."%nick,"У каждого свой путь: я пока придерживаюсь своего бюджета.","%s, не забудь про фарм и уровни."%nick]
		"guild":replies=["%s, командные бои требуют подходящей группы."%nick,"Хорошо, %s. У меня сейчас энергия %d/100."%[nick,int(game.energy_of(chosen))],"%s, стоит проверить требования рейда."%nick]
		"trade":replies=["%s, цена и характеристики важнее одного цвета редкости."%nick,"Сравню лоты, прежде чем тратить золото.","%s, хороший предмет может подойти не каждому классу."%nick]
		_:replies=["Привет, %s!"%nick,"%s, удачного игрового вечера!"%nick,"До встречи, %s!"%nick]
	# A recharge was previously (incorrectly) classified as loot. Both old
	# and correct reply sets have exactly three choices. Use the same one
	# RNG draw and keep the old canonical repeat key for the same index.
	if legacy_recharge:
		replies=["%s, поздравляю с новым VIP. Дальше — реальные сражения."%nick,"У каждого свой бюджет. Я сначала проверю, что нужно герою.","%s, кристаллы ещё надо потратить с умом."%nick]
	var reply_index:int=game.rng.randi_range(0,replies.size()-1)
	var reply:String=str(replies[reply_index])
	var repeat_key:String=str(_loot_dialogue(nick)[reply_index]) if legacy_recharge else ""
	_emit(game,chosen,reply,channel,{"kind":"reaction","actor_id":str(chosen["id"]),"target_id":str(a["id"]),"source":source},thread,repeat_key)
	_npc_dialogue_bond(game,a,chosen)
	if game.rng.randf()<0.22:
		var goal:Array=a.get("goals",[])
		var acknowledgement="Спасибо!" if goal.is_empty() else "Спасибо. Сейчас цель: %s."%str(goal[0]).to_lower()
		_emit(game,a,acknowledgement,channel,{"kind":"reaction","target_id":str(chosen["id"]),"source":source},thread)

static func _npc_dialogue_bond(game,a:Dictionary,b:Dictionary)->void:
	Relations.interaction(game,a,b,"npc_dialogue",0.018,0.0)

static func idle(game,a:Dictionary)->void:
	if game.rng.randf()>0.065:return
	var identity:Dictionary=a.get("identity",{})
	var focus=str(a.get("season",{}).get("focus",identity.get("preferred_activity","Подземелья")))
	var goals:Array=a.get("goals",[])
	var messages:Array=[]
	match focus:
		"Арена":
			messages=["На арене хочу проверить свою сборку. Рейтинг сейчас %d."%int(a.get("rating",1000)),"Мой билд — %s. Интересно, как он сыграет против других."%str(identity.get("build_focus","Баланс"))]
			var h=_last_arena(a)
			if not h.is_empty():
				if bool(h.get("won",false)):messages.append("Последний бой с %s выиграл. Хочу проверить, был ли билд удачным."%str(h.get("opponent","")))
				else:messages.append("После поражения от %s хочу реванш, но сперва восстановлю энергию."%str(h.get("opponent","")))
			else:messages.append("Хочу выбрать первого соперника и проверить сборку.")
		"Экономика":
			messages=["Коплю золото. Сейчас %d, тратить буду на полезное."%int(a.get("gold",0)),"Люблю сравнивать цену предмета с его реальной пользой.","Не хочу сливать весь бюджет в один пак."]
			var lot=_listing(game,a)
			if not lot.is_empty():messages.append("Выставил «%s»: старт %d золота. Посмотрим, найдётся ли покупатель."%[str(lot.get("item",{}).get("name","Предмет")),int(lot.get("start_price",0))])
		"Коллекция":messages=["Хочу собрать редкую экипировку, а не только поднять мощь.","Буду искать предметы в «%s»."%str(identity.get("favorite_dungeon_name","Лес гоблинов")),"Интересно, какие трофеи ещё появятся на сервере."]
		"Башня":messages=["Текущий этаж Башни: %d. Хочу продвинуться дальше."%int(a.get("tower",0)),"Сначала усилю экипировку, потом пойду в Башню.","На высоких этажах важна выживаемость."]
		"Гильдия":
			messages=["Хочу найти хорошую команду.","Совместный рейд требует подготовки, не только доната."]
			var guild=_guild(game,a)
			if not guild.is_empty():
				messages.append("В «%s» сейчас %d участников. Интересно, кого возьмут в следующий рейд."%[str(guild.get("name","Гильдия")),guild.get("members",[]).size()])
				var raid:Dictionary=guild.get("last_raid",{})
				if str(a["id"]) in raid.get("participants",[]):messages.append("В нашем последнем рейде — %s. Надо обсудить сборку команды."%("победа" if bool(raid.get("won",false)) else "поражение"))
			else:messages.append("Пока выбираю гильдию.")
		_:messages=["Люблю подземелье «%s»."%str(identity.get("favorite_dungeon_name","Лес гоблинов")),"Хочу пройти следующий этап, но сперва укреплю билд.","Сейчас %d уровень, дальше — честный фарм."%int(a.get("level",1))]
	var rep:Dictionary=a.get("social_reputation",{})
	if int(rep.get("help_given",0))>0 and float(a.get("profile",{}).get("sociability",0.0))>0.6:messages.append("Люблю ходить с товарищами, которым нужна помощь. Одиночный фарм надоедает.")
	if float(a.get("burnout",0.0))>0.55:messages.append("Накопилась усталость после долгих сессий. Сегодня буду играть спокойнее.")
	if int(game.energy_of(a))<20:messages.append("У меня осталось %d энергии. Перед следующим боем надо отдохнуть."%game.energy_of(a))
	if not goals.is_empty():messages.append("Моя текущая цель: %s."%str(goals[0]).to_lower())
	var channel="Торговля" if focus=="Экономика" and game.rng.randf()<0.45 else ("Гильдия" if focus=="Гильдия" and not str(a.get("guild_id","")).is_empty() else "Мир")
	say(game,a,str(messages[game.rng.randi_range(0,messages.size()-1)]),0.60,channel,{"kind":"plan","focus":focus})

static func _clock(value:Variant)->bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value)>=0.0

static func _channel(value:String)->String:
	return "Система" if value in ["Системные","Системный"] else value

static func capture_guild_audience(game,guild_id:String,speaker_id:String)->Dictionary:
	# New private row: actual roster and each member's current continuous
	# tenure at the emission instant. No random draw or extra conversation.
	var speaker:Dictionary=game.get_actor(speaker_id)
	var guild:Dictionary=_guild(game,speaker)
	if guild_id.is_empty() or guild.get("id")!=guild_id or not speaker_id in guild.get("members",[]):return {}
	var audience:Dictionary={}
	for id in guild.get("members",[]):
		var member:Dictionary=game.get_actor(str(id))
		var joined:Variant=member.get("guild_joined_at")
		if member.get("guild_id")!=guild_id or not _clock(joined) or float(joined)>float(game.time_min):continue
		audience[str(id)]=float(joined)
	return audience if audience.has(speaker_id) else {}

static func legacy_visible(game,entry:Dictionary,viewer_id:String,channel:String)->bool:
	# Read policy for actual legacy chat/event rows. Source channel never
	# changes just because a caller requests it in a different UI tab.
	var stored:String=_channel(str(entry.get("channel","Мир")))
	if _channel(channel)!=stored:return false
	if stored!="Гильдия":return stored in ["Мир","Торговля","Система"]
	var id:Variant=entry.get("guild_id");var at:Variant=entry.get("time")
	var viewer:Dictionary=game.get_actor(viewer_id);var guild:Dictionary=_guild(game,viewer)
	var tenure:Variant=viewer.get("guild_joined_at")
	if not id is String or id.is_empty() or guild.get("id")!=id or not viewer_id in guild.get("members",[]) or not _clock(at) or not _clock(tenure) or float(tenure)>float(at):return false
	var speaker_id:String=str(entry.get("actor_id",""))
	if entry.has("guild_audience_tenure"):
		var captured:Variant=entry["guild_audience_tenure"]
		return captured is Dictionary and captured.has(viewer_id) and captured.has(speaker_id) and _clock(captured[viewer_id]) and _clock(captured[speaker_id]) and float(captured[viewer_id])==float(tenure) and float(captured[speaker_id])<=float(at)
	# Old v4 row has no exact source audience. Never backfill one. Only
	# current uninterrupted membership of both the reader and author strictly
	# before the row can justify visibility, not an ambiguous same-time join.
	var speaker:Dictionary=game.get_actor(speaker_id)
	var speaker_tenure:Variant=speaker.get("guild_joined_at")
	return speaker.get("guild_id")==id and speaker_id in guild.get("members",[]) and _clock(speaker_tenure) and float(speaker_tenure)<float(at) and float(tenure)<float(at)

static func validate_guild_chat_rows(rows:Array,actor_ids:Dictionary,clock:float,actors:Dictionary={})->bool:
	# Staged save load, before any live data replacement. Historical guilds
	# may have disbanded; their old messages are simply inaccessible.
	for row in rows:
		if not row is Dictionary:return false
		if not row.has("guild_audience_tenure"):continue
		var audience:Variant=row["guild_audience_tenure"]
		if row.get("channel")!="Гильдия" or not row.get("guild_id") is String or str(row["guild_id"]).is_empty() or not _clock(row.get("time")) or float(row["time"])>clock or not audience is Dictionary or audience.is_empty() or audience.size()>actor_ids.size() or not audience.has(row.get("actor_id","")):return false
		for id in audience:
			if not id is String or not actor_ids.has(id) or not _clock(audience[id]) or float(audience[id])>float(row["time"]):return false
			if not actors.is_empty():
				var current:Dictionary=actors.get(id,{})
				var joined:Variant=current.get("guild_joined_at")
				# An unbroken current membership at this source instant must
				# agree with the captured guild and tenure. Departed historical
				# members do not gain retroactive current authority.
				if not str(current.get("guild_id","" )).is_empty() and _clock(joined) and float(joined)<float(row["time"]):
					if current.get("guild_id")!=row["guild_id"] or float(joined)!=float(audience[id]):return false
	return true

static func _context(game,entry:Dictionary,channel:String)->Dictionary:
	if entry.is_empty():return {"row":{},"denied":false}
	var private_claim:bool=_channel(str(entry.get("channel","Мир"))) in ["Гильдия","Личное"]
	for source in [game.chat,game.events]:
		for i in range(source.size()-1,-1,-1):
			var actual:Dictionary=source[i]
			if float(actual.get("time",-1))!=float(entry.get("time",-2)) or str(actual.get("text",""))!=str(entry.get("text","_")) or str(actual.get("actor_id",""))!=str(entry.get("actor_id","")):continue
			if actual==entry:
				if not legacy_visible(game,actual,"player",channel):return {"row":{},"denied":true}
				return {"row":actual,"denied":false}
			# A modified/stripped private row must not become a generic
			# public reply. Identify its actual stored source, not a spoofed
			# channel supplied by the UI/caller.
			if _channel(str(actual.get("channel","Мир")))=="Гильдия":
				private_claim=true
	return {"row":{},"denied":private_claim}

static func context_access(game,entry:Dictionary,channel:String)->bool:
	return not _context(game,entry,channel)["denied"]

static func _context_kind(entry:Dictionary)->String:
	var payload:Variant=entry.get("context",{})
	return str(payload.get("kind","")) if payload is Dictionary else str(payload)

static func _target(game,channel:String,target_id:String,context:Dictionary)->Dictionary:
	var payload:Variant=context.get("context",{})
	var nested_id=str(payload.get("actor_id","")) if payload is Dictionary else ""
	var id=target_id if not target_id.is_empty() else str(context.get("actor_id",nested_id))
	if not id.is_empty():
		var a:Dictionary=game.get_actor(id)
		return a if _online(game,a,channel) else {}
	# Read-only choice is deterministic: querying the UI never consumes RNG.
	for i in range(game.chat.size()-1,-1,-1):
		var entry:Dictionary=game.chat[i]
		if str(entry.get("channel","Мир"))!=channel or not legacy_visible(game,entry,"player",channel):continue
		var a:Dictionary=game.get_actor(str(entry.get("actor_id","")))
		if _online(game,a,channel):return a
	var best:Dictionary={}
	for a in game.npcs:
		if _online(game,a,channel) and (best.is_empty() or float(a.get("profile",{}).get("sociability",0))>float(best.get("profile",{}).get("sociability",0))):best=a
	return best

static func _option(id:String,label:String,a:Dictionary,channel:String,context:Dictionary,cooldown:float)->Dictionary:
	return {"id":id,"label":label,"target_id":str(a.get("id","")),"channel":channel,"context":context,"enabled":cooldown<=0.0,"cooldown_remaining":maxf(0.0,cooldown)}

static func _last_arena(a:Dictionary)->Dictionary:
	var history:Array=a.get("history",[])
	for i in range(history.size()-1,-1,-1):
		var h:Dictionary=history[i]
		if str(h.get("kind",""))=="arena":return h
	return {}

static func _guild(game,a:Dictionary)->Dictionary:
	var id=str(a.get("guild_id",""))
	var actor_id:String=str(a.get("id",""))
	if id.is_empty() or actor_id.is_empty() or not is_same(game.get_actor(actor_id),a):return {}
	for g in game.guilds:
		if str(g.get("id",""))==id and actor_id in g.get("members",[]):return g
	return {}

static func _listing(game,a:Dictionary)->Dictionary:
	for lot in game.auction_state.get("listings",[]):
		if str(lot.get("seller_id",""))==str(a.get("id","")) and str(lot.get("status","active"))=="active" and float(lot.get("expires_at",0))>float(game.time_min):return lot
	return {}

static func replies(game,channel:String="Мир",target_id:String="",entry:Dictionary={})->Array:
	if game.player.is_empty() or channel not in CHANNELS or channel=="Система" or game.offline_catchup_active:return []
	var resolved:Dictionary=_context(game,entry,channel)
	if resolved["denied"]:return []
	var actual:Dictionary=resolved["row"]
	var payload:Variant=actual.get("context",{})
	var nested_id:String=str(payload.get("actor_id","")) if payload is Dictionary else ""
	var requested:String=target_id if not target_id.is_empty() else str(actual.get("actor_id",nested_id))
	if _peer_human(game,requested):return []
	var target=_target(game,channel,target_id,actual)
	if target.is_empty():return [{"id":"none","label":"Игрок не в сети","target_id":"","channel":channel,"context":{},"enabled":false,"cooldown_remaining":0.0}]
	var context_actor=str(actual.get("actor_id",""))
	if not context_actor.is_empty() and context_actor!=str(target["id"]):actual={}
	var cooldown=REPLY_GAP-(float(game.time_min)-float(game.player.get("last_quick_reply",-10000.0)))
	var options:Array=[]
	var nick=str(target["nick"])
	options.append(_option("greet","Привет, %s!"%nick,target,channel,actual,cooldown))
	options.append(_option("build","Какой билд собираешь?",target,channel,actual,cooldown))
	options.append(_option("season","Какая цель на сезон?",target,channel,actual,cooldown))
	if maxf(Relations.guild_grievance(game.player,target),Relations.guild_grievance(target,game.player))>0.0:
		options.append(_option("loot_reconcile","Обсудить спор о трофеях или казне",target,channel,actual,cooldown))
	if Relations.friendship(game.player,target)>=0.45 and ResourceLoader.exists("res://scripts/parties.gd"):
		options.append(_option("party_help","Попросить друга помочь в пати",target,channel,actual,cooldown))
	var arena=_last_arena(target)
	if not arena.is_empty():
		options.append(_option("arena","Обсудить последний бой",target,channel,actual,cooldown))
		if bool(arena.get("won",false)):options.append(_option("congrats","Поздравить с победой",target,channel,actual,cooldown))
		else:options.append(_option("tease","В следующий раз повезёт!",target,channel,actual,cooldown))
	var kind=_context_kind(actual)
	if kind=="combat_report" and not target.get("combat_stats_history",[]).is_empty():options.append(_option("combat_report","Обсудить реальные показатели боя",target,channel,actual,cooldown))
	if kind=="loot" or str(actual.get("category",""))=="Лут":options.append(_option("loot","Поздравить с находкой",target,channel,actual,cooldown))
	if kind=="heroic_completion" and bool(target.get("heroic_completion_announced",false)):options.append(_option("achievement","Поздравить с полным прохождением героики",target,channel,actual,cooldown))
	elif kind=="league":options.append(_option("achievement","Поздравить с новой лигой",target,channel,actual,cooldown))
	elif kind=="return":options.append(_option("achievement","Порадоваться возвращению",target,channel,actual,cooldown))
	if kind=="vip" or int(target.get("donated",0))>0:options.append(_option("vip","Обсудить виртуальный донат",target,channel,actual,cooldown))
	if channel=="Торговля":
		var lot=_listing(game,target)
		options.append(_option("trade","Спросить о лоте «%s»"%str(lot.get("item",{}).get("name","")) if not lot.is_empty() else "Обсудить реальные цены и лоты",target,channel,actual,cooldown))
	var g=_guild(game,target)
	if not g.is_empty():
		if _guild(game,game.player)==g:options.append(_option("raid","Предложить обсудить рейд",target,channel,actual,cooldown))
		elif str(game.player.get("guild_id","" )).is_empty():options.append(_option("apply","Подать заявку в «%s»"%str(g["name"]),target,channel,actual,cooldown))
	return options

static func _relationship(game,target:Dictionary,kind:String,trust:float,rivalry:float)->bool:
	var history:Dictionary=game.player.get("chat_relation_cooldowns",{})
	var id=str(target["id"])
	if game.time_min-float(history.get(id,-10000.0))<RELATION_GAP:return false
	history[id]=float(game.time_min)
	game.player["chat_relation_cooldowns"]=history
	return Relations.interaction(game,game.player,target,kind,trust,rivalry)

static func reply(game,reply_id:String,target_id:String="",channel:String="Мир",entry:Dictionary={})->Dictionary:
	if game.offline_catchup_active or not game.manual_pending.is_empty():return {"ok":false,"error":"Действие пока недоступно."}
	var options=replies(game,channel,target_id,entry)
	var selected:Dictionary={}
	for option in options:
		if str(option["id"])==reply_id and bool(option["enabled"]):selected=option;break
	if selected.is_empty():return {"ok":false,"error":"Реплика больше не подходит или требуется пауза."}
	var a:Dictionary=game.get_actor(str(selected["target_id"]))
	if not _online(game,a,channel):return {"ok":false,"error":"Игрок вышел из сети."}
	var identity:Dictionary=a.get("identity",{})
	var arena=_last_arena(a)
	var text=str(selected["label"])
	var response=""
	var trust=0.024
	var rivalry=0.0
	var action=""
	var guild_id=""
	var player_name=str(game.player["nick"])
	match reply_id:
		"greet":response="Привет, %s!"%player_name;trust=0.012
		"build":response="Собираю билд «%s». Любимый слот: %s. Сейчас мощь %d."%[identity.get("build_focus","Баланс"),Economy.slot_name(str(identity.get("favorite_slot","weapon"))),Combat.power(a)]
		"season":response="Приоритет этого сезона: %s. %s"%[str(a.get("season",{}).get("focus",identity.get("preferred_activity","Подземелья"))),str(a.get("season",{}).get("note",""))]
		"arena":response="Последний бой с %s: %s, %d Elo. Думаю, стоит ли менять сборку."%[arena.get("opponent",""),"победа" if bool(arena.get("won",false)) else "поражение",int(arena.get("rating_delta",0))]
		"combat_report":
			var history:Array=a.get("combat_stats_history",[])
			if history.is_empty():return {"ok":false,"error":"Статистика боя уже недоступна."}
			var source:Dictionary=selected.get("context",{}).get("context",{})
			var receipt=str(source.get("receipt",""))
			var stats:Dictionary={}
			for h in history:
				if str(h.get("receipt",""))==receipt:stats=h;break
			if stats.is_empty():return {"ok":false,"error":"Этот отчёт уже не хранится в истории."}
			response="В том бою: %d урона, %d получено, %d поглощено щитом, %d лечения, %d контроля. %s."%[int(stats.get("damage",0)),int(stats.get("damage_taken",0)),int(stats.get("shield_absorbed",0)),int(stats.get("healing",0)),int(stats.get("cc_applied",0)),"Победа" if bool(stats.get("won",false)) else "Поражение"]
			trust=0.025
		"congrats":response="Спасибо, %s! Бой был с %s, теперь рейтинг %d."%[player_name,arena.get("opponent",""),int(a.get("rating",1000))];trust=0.055
		"tease":
			var aggressive=float(a.get("profile",{}).get("aggression",0.5))>0.65
			response="Посмотрим, %s. На арене ещё встретимся!"%player_name if aggressive else "Спасибо. Соберу билд получше."
			rivalry=0.055 if aggressive else 0.015
			trust=0.005 if aggressive else 0.025
		"loot":response="Спасибо! Теперь сравню находку с текущей экипировкой.";trust=0.045
		"loot_reconcile":
			var discussion:Dictionary=Relations.reconcile_loot(game,game.player,a)
			if not discussion["ok"]:return {"ok":false,"error":discussion["message"]}
			response=str(discussion["message"]);trust=0.0
		"achievement":
			var kind=_context_kind(selected.get("context",{}))
			match kind:
				"heroic_completion":response="Спасибо. Пять героических подземелий действительно позади; теперь займусь коллекциями и сетами."
				"league":response="Спасибо! Тогда я действительно поднялся в новую лигу. Сейчас мой рейтинг %d."%int(a.get("rating",1000))
				"return":response="Спасибо, приятно вернуться после перерыва."
				_:return {"ok":false,"error":"Это событие уже недоступно."}
			trust=0.045
		"vip":response="Мой VIP %d, потрачено %d виртуальных ₽. Остальное — по моим планам и бюджету."%[int(a.get("vip",0)),int(a.get("donated",0))]
		"trade":
			var lot=_listing(game,a)
			if lot.is_empty():response="Смотрю на характеристики и реальные цены на аукционе. Мой баланс золота: %d."%int(a.get("gold",0))
			else:response="Мой лот «%s»: старт %d золота, выкуп %d, осталось %d мин."%[lot["item"].get("name","Предмет"),lot.get("start_price",0),lot.get("buy_now",0),ceili(float(lot["expires_at"])-float(game.time_min))]
			action="auction"
		"raid":
			var guild=_guild(game,a)
			var wait=maxf(0.0,float(guild.get("next_raid_at",0.0))-float(game.time_min))
			response="Рейд ещё на перезарядке %d мин. У меня энергия %d."%[ceili(wait),game.energy_of(a)] if wait>0.0 else "Рейд можно планировать: проверь состав, уровень и энергию. У меня %d энергии."%game.energy_of(a)
			action="guilds";guild_id=str(guild.get("id",""));trust=0.045
		"party_help":
			var party_module:Variant=null
			if game.has_method("_party_script"):party_module=game._party_script()
			elif ResourceLoader.exists("res://scripts/parties.gd"):party_module=load("res://scripts/parties.gd")
			if party_module==null:return {"ok":false,"error":"Пати пока недоступны."}
			if party_module.has_method("offer_help"):
				var offered:Dictionary=party_module.offer_help(game,a,game.player)
				response=str(offered.get("message",offered.get("error","Сейчас не могу собрать подходящую группу.")))
				if bool(offered.get("accepted",false)):action="party";trust=0.015
				else:trust=0.0
			else:
				response="Давай проверим, есть ли подходящее подземелье и энергия. Открой поиск группы."
				action="party";trust=0.005
		"apply":
			var guild=_guild(game,a)
			var module:Variant=game._guild_script()
			if guild.is_empty() or module==null:return {"ok":false,"error":"Гильдия недоступна."}
			var applied:Dictionary=module.apply(game,game.player,str(guild["id"]))
			if not bool(applied.get("ok",false)):return applied
			guild_id=str(guild["id"])
			response="Заявка отправлена. Решение принимает руководство гильдии." if str(game.player.get("guild_id",""))!=guild_id else "Добро пожаловать в нашу гильдию!"
			trust=0.045;action="guilds"
	var now=float(game.time_min)
	var thread="quick_%d_%s"%[roundi(now*1000),a["id"]]
	game.player["last_quick_reply"]=now
	game.add_chat(player_name,text,channel,{"actor_id":"player","guild_id":str(game.player.get("guild_id","")),"thread_id":thread,"context":{"kind":"quick_reply","target_id":a["id"],"reply_id":reply_id}})
	_emit(game,a,response,channel,{"kind":"quick_response","target_id":"player","reply_id":reply_id,"source":{"kind":_context_kind(selected.get("context",{})),"time":selected.get("context",{}).get("time",now),"text":str(selected.get("context",{}).get("text",""))}},thread)
	var prior:Dictionary=a.get("relations",{}).get("player",{})
	var trust_before=float(prior.get("trust",0.0));var rivalry_before=float(prior.get("rivalry",0.0))
	var effect=_relationship(game,a,reply_id,trust,rivalry)
	var actual:Dictionary=a.get("relations",{}).get("player",{})
	return {"ok":true,"reply":response,"action":action,"guild_id":guild_id,"target_id":str(a["id"]),"relation_changed":effect,"trust_delta":float(actual.get("trust",0.0))-trust_before,"rivalry_delta":float(actual.get("rivalry",0.0))-rivalry_before}


static func _remember_report(a:Dictionary,now:float,message:String)->void:
	var memory:Array=a.get("memory",[])
	memory.append({"time":now,"time_min":now,"category":"Команда","text":message})
	while memory.size()>60:memory.pop_front()
	a["memory"]=memory

static func discuss_battle(game,result:Dictionary,kind:String,receipt:String)->void:
	# Called only from Game.record_battle_stats after actual valid settlement.
	# Every statement below uses the resolved participant's authoritative
	# scoreboard; no estimated power is presented as damage, tank or healing.
	if not bool(result.get("stats_recorded",false)) or bool(result.get("forfeit",false)) or receipt.is_empty():return
	if kind not in ["guild_raid","guild_war","guild_mass_war","party_dungeon","raid","war","party"]:return
	var rows:Array=result.get("scoreboard",[])
	if rows.size()<2:return
	var side_groups:Array=[[],[]]
	for row in rows:
		var a:Dictionary=game.get_actor(str(row.get("id","")))
		var side=int(row.get("side",-1))
		if a.is_empty() or side not in [0,1] or not row.has("damage_taken"):continue
		side_groups[side].append({"actor":a,"row":row})
	var random=RandomNumberGenerator.new()
	random.seed=int(hash(receipt+":discussion"))
	for side in 2:
		var peers:Array=side_groups[side]
		if peers.size()<2:continue
		var label="рейд" if kind in ["guild_raid","raid"] else ("война" if kind in ["guild_war","guild_mass_war","war"] else "бой пати")
		var won=int(result.get("winner",-1))==side
		var speakers:Array=[]
		for peer in peers:
			var a:Dictionary=peer["actor"]
			if str(a["id"])=="player" or not bool(a.get("online",false)):continue
			var guild_id=str(a.get("guild_id",""))
			var channel="Гильдия" if kind.begins_with("guild_") and not guild_id.is_empty() else "Мир"
			if not _can_speak(game,a,channel):continue
			speakers.append({"actor":a,"channel":channel})
		if speakers.is_empty():continue
		var selected:Dictionary=speakers[random.randi_range(0,speakers.size()-1)]
		var speaker:Dictionary=selected["actor"];var channel=str(selected["channel"])
		var includes_player=false
		for peer in peers:
			if str(peer["actor"]["id"])=="player":includes_player=true
		var chance=0.65 if includes_player else (0.50 if kind=="guild_mass_war" else 0.30)
		if random.randf()>chance*(0.5+0.5*float(speaker.get("profile",{}).get("sociability",0.5))):continue
		var facts:Array=[]
		for metric in ["damage","tanking","shield_absorbed","healing","cc_applied"]:
			var best:Dictionary={};var value=0
			for peer in peers:
				var a:Dictionary=peer["actor"];var row:Dictionary=peer["row"]
				if str(a["id"])==str(speaker["id"]):continue
				var count=int(row.get(metric,0))
				# Tiny incidental lifesteal/shields are real but not news. Discuss
				# substantial contributions or actual control, not 1 HP noise.
				var threshold=1 if metric=="cc_applied" else (2 if metric=="damage" else maxi(5,roundi(float(row.get("max_hp",1))*0.03)))
				if count>=threshold and count>value:value=count;best=peer
			if not best.is_empty():facts.append({"peer":best,"metric":metric,"value":value})
		if facts.is_empty():continue
		var fact:Dictionary=facts[random.randi_range(0,facts.size()-1)]
		var recipient:Dictionary=fact["peer"]["actor"];var row:Dictionary=fact["peer"]["row"]
		var metric=str(fact["metric"]);var value=int(fact["value"]);var nick=str(recipient["nick"])
		var statements={"damage":"%s нанёс %d урона.","tanking":"%s принял и поглотил %d урона.","shield_absorbed":"Щиты %s поглотили %d урона.","healing":"%s восстановил %d ед. здоровья.","cc_applied":"%s применил контроль %d раз."}
		var text="%s: %s %s"%[label.capitalize(),"победа." if won else "поражение.",str(statements[metric])%[nick,value]]
		var actual_top=true
		for peer in peers:
			if int(peer["row"].get(metric,0))>value:actual_top=false;break
		if actual_top:
			var role={"damage":"по урону","tanking":"по танкованию","shield_absorbed":"по поглощению щитом","healing":"по лечению","cc_applied":"по контролю"}
			text+=" Максимум команды %s."%str(role[metric])
		var context={"kind":"combat_report","receipt":receipt,"battle_kind":kind,"side":side,"won":won,"target_id":str(recipient["id"]),"metric":metric,"value":value,"actor_id":str(speaker["id"]),"stats":{"damage":int(row.get("damage",0)),"damage_taken":int(row.get("damage_taken",0)),"shield_absorbed":int(row.get("shield_absorbed",0)),"healing":int(row.get("healing",0)),"cc_applied":int(row.get("cc_applied",0))}}
		var thread="combat_%s_%d"%[receipt,side]
		_emit(game,speaker,text,channel,context,thread)
		_remember_report(recipient,float(game.time_min),"%s отметил мой результат: %s"%[speaker["nick"],str(statements[metric])%[nick,value]])
		# Only the actual peer responds, and only if online/in the same guild
		# channel and not already recently speaking. A player never auto-speaks.
		if str(recipient["id"])!="player" and not _peer_human(game,str(recipient["id"])) and bool(recipient.get("online",false)) and (channel!="Гильдия" or str(recipient.get("guild_id",""))==str(speaker.get("guild_id",""))) and float(game.time_min)-float(recipient.get("last_chat",-10000.0))>=12.0 and random.randf()<0.65:
			var reply="Спасибо. В этом бою у меня %d нанесённого урона и %d лечения."%[int(row.get("damage",0)),int(row.get("healing",0))]
			if not won:reply="Надо пересмотреть сборки. Мой фактический урон %d, полученный %d."%[int(row.get("damage",0)),int(row.get("damage_taken",0))]
			var reaction=context.duplicate(true);reaction["actor_id"]=str(recipient["id"]);reaction["responds_to"]=str(speaker["id"])
			_emit(game,recipient,reply,channel,reaction,thread)
			Relations.interaction(game,speaker,recipient,"combat_report",0.025 if won else 0.012,0.0)
