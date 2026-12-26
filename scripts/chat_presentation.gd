extends RefCounted
## Future presentation-only prototype. Caller must FIRST verify that the exact
## raw row is currently readable. No Game, WorldChat, RNG, storage, timer,
## relation, target, private source, or action mutation, no automatic consent.
## Unknown/typed/factual rows remain their exact raw text. Do not feed the
## displayed variant into Game chat_replies/context equality or into history.

# First variant is the already-existing canonical source phrase; the rest are
# mutually equivalent curated wording, not extra utterances or event claims.
const VARIANTS={
	"trade_generic":[
		"Участвую в аукционе: сравниваю реальные лоты и цены.",
		"Сравниваю цены и предложения на аукционе.",
		"Проверяю лоты и их условия.",
		"Сопоставляю предложения с ценами на аукционе.",
		"Смотрю доступные предложения, оцениваю цены.",
		"На аукционе сравниваю варианты перед выбором.",
		"Проверяю цены на реальные предложения.",
		"Разбираюсь в лотах: сравниваю условия и цены.",
		"Просматриваю аукционные предложения и цены."
	],
	"session_login":[
		"Всем привет, снова в игре.",
		"Зашёл в игру. Всем привет!",
		"Снова на связи, привет!",
		"Начинаю сессию. Доброй игры всем!",
		"Я снова в игре. Привет!",
		"Приветствую всех, кто в игре!",
		"Вернулся в игру. Всем привет!",
		"Снова в мире. Всем доброй игры!"
	],
	"session_logout":[
		"Устал, сделаю перерыв. Ещё увидимся!",
		"Пора сделать перерыв. До встречи!",
		"Сделаю паузу в игре. Увидимся!",
		"Отдохну от игры. До встречи!",
		"Устал, выйду на перерыв. Пока!",
		"Нужен отдых от игры. Ещё увидимся!",
		"На время отключаюсь, отдохну.",
		"Пора отдохнуть. Увидимся позже!"
	],
	"guild_team_plan":[
		"Хочу найти хорошую команду.",
		"Хочется найти слаженную команду.",
		"Хочу подобрать подходящую группу.",
		"Надеюсь найти хорошую компанию для игры.",
		"Хочется собрать подходящую команду.",
		"Хотелось бы найти напарников для совместной игры.",
		"Хочу найти команду для совместных походов.",
		"Хорошая команда — моя цель."
	],
	"guild_preparation_plan":[
		"Совместный рейд требует подготовки, не только доната.",
		"Для совместного рейда важна подготовка команды, а не только донат.",
		"Рейд требует подготовленного состава; один донат не заменит подготовку.",
		"Перед общим рейдом нужна подготовка, не только донат.",
		"Донат сам по себе не подготовит весь отряд к рейду.",
		"К рейду нужно подготовиться вместе; одной оплаты мало.",
		"Для общего рейда надо готовиться всем, а не только тратить ресурсы.",
		"Рейд — командная подготовка, не просто покупки."
	],
	"ordinary_ack":[
		"Спасибо!",
		"Спасибо за ответ.",
		"Благодарю.",
		"Спасибо, приятно.",
		"Благодарю за реплику.",
		"Спасибо большое.",
		"Спасибо, ценю ответ.",
		"Очень приятно, спасибо."
	]
}

static func _exact_keys(value:Dictionary, keys:Array)->bool:
	if value.size()!=keys.size():return false
	for key in keys:
		if not value.has(key):return false
	return true

static func _clock(value:Variant)->bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value)>=0.0

static func _ordinary_row(row:Dictionary,channel:String)->bool:
	# Exact fields emitted by Game.add_chat/WorldChat._emit. Legacy guild
	# rows omit captured tenure; newer ordinary guild rows may carry it.
	# Unknown top-level facts are never silently reworded, even if the raw
	# wording happens to match a generic template. Visibility/tenure
	# authorization itself remains the caller's independent Game check.
	var keys:Array=["time","nick","text","channel","actor_id","context","guild_id","thread_id"]
	if channel=="Гильдия" and row.has("guild_audience_tenure"):
		if not row["guild_audience_tenure"] is Dictionary:return false
		keys.append("guild_audience_tenure")
	return _exact_keys(row,keys) and row.get("nick") is String and row.get("guild_id") is String

static func _actual_primary(row:Dictionary,ctx:Dictionary,keys:Array)->bool:
	return _exact_keys(ctx,keys) and ctx.get("actor_id")==row.get("actor_id") and _clock(ctx.get("source_time")) and float(ctx["source_time"])==float(row["time"])

static func family(row:Dictionary)->String:
	# Only exact source templates from ordinary World/WorldChat source. An
	# unfamiliar or richer context fails back to raw rather than guessed facts.
	if not row.get("text") is String or not row.get("actor_id") is String or not row.get("thread_id") is String or not row.get("channel") is String or not _clock(row.get("time")):return ""
	var actor:String=row["actor_id"];var thread:String=row["thread_id"]
	if actor.is_empty() or actor=="player" or not thread.begins_with("chat_") or actor.contains("\u001f") or thread.contains("\u001f"):return ""
	var channel:String=row["channel"]
	if not channel in ["Мир","Торговля","Гильдия"] or not _ordinary_row(row,channel):return ""
	if channel=="Гильдия" and (not row.get("guild_id") is String or str(row.get("guild_id","" )).is_empty()):return ""
	var context:Variant=row.get("context")
	if not context is Dictionary:return ""
	var ctx:Dictionary=context;var raw:String=row["text"]
	if channel=="Торговля" and ctx.get("kind")=="trade" and raw==VARIANTS["trade_generic"][0] and _actual_primary(row,ctx,["kind","actor_id","source_time"]):return "trade_generic"
	if channel=="Мир" and ctx.get("kind")=="session" and _actual_primary(row,ctx,["kind","actor_id","source_time"]):
		if raw==VARIANTS["session_login"][0]:return "session_login"
		if raw==VARIANTS["session_logout"][0]:return "session_logout"
	if channel=="Гильдия" and ctx.get("kind")=="plan" and ctx.get("focus")=="Гильдия" and _actual_primary(row,ctx,["kind","focus","actor_id","source_time"]):
		if raw==VARIANTS["guild_team_plan"][0]:return "guild_team_plan"
		if raw==VARIANTS["guild_preparation_plan"][0]:return "guild_preparation_plan"
	# Only the original speaker's plain gratitude after an ordinary exchange.
	# Goal-bearing acknowledgements, loot/combat/typed and actual report facts
	# remain exact; no new acknowledgment, relation or source is created.
	if raw==VARIANTS["ordinary_ack"][0] and ctx.get("kind")=="reaction" and _exact_keys(ctx,["kind","target_id","source"]) and ctx.get("target_id") is String and not str(ctx["target_id"]).is_empty() and ctx["target_id"]!=actor and ctx.get("source") is Dictionary:
		var source:Dictionary=ctx["source"]
		# Ordinary WorldChat.say supplies these three fields for generic
		# session/trade source. Richer nested sources (including actual guild
		# ID, plan/item/lot IDs, focus, unknown future metadata) stay exact.
		if _actual_primary(row,source,["kind","actor_id","source_time"]) and source.get("kind") in ["session","trade","guild"]:return "ordinary_ack"
	return ""

static func ordinal(family_id:String,actor:String,thread:String,amount:int)->int:
	# A stable selector, not RNG. UTF-8 SHA-256 first four bytes in network
	# order, deterministic across repeated display/reload/OS/platform.
	if amount<=1:return 0
	var digest:PackedByteArray=(family_id+"\u001f"+actor+"\u001f"+thread).sha256_buffer()
	var number:int=0
	for i in range(4):number=(number<<8)|int(digest[i])
	return posmod(number,amount)

static func project_visible(raw_row:Dictionary, currently_visible:bool)->Dictionary:
	# No raw private text even in fallback if the caller did not establish
	# current visibility using the real exact raw Game row. A true argument
	# does not itself grant authority: eventual UI integration owns the check.
	if not currently_visible:return {"ok":false,"text":"","changed":false,"family":""}
	if not raw_row.get("text") is String:return {"ok":false,"text":"","changed":false,"family":""}
	var raw:String=raw_row["text"];var f:String=family(raw_row)
	if f.is_empty():return {"ok":true,"text":raw,"changed":false,"family":""}
	var options:Array=VARIANTS[f]
	var display:String=options[ordinal(f,str(raw_row["actor_id"]),str(raw_row["thread_id"]),options.size())]
	return {"ok":true,"text":display,"changed":display!=raw,"family":f}
