extends RefCounted
## Presentation-only live-world lookup by actual Combat actor identity. Does
## not enrich the immutable Combat result, rewrite reports, mutate actor/guild
## records, or consume RNG. Missing or unmatched metadata stays absent; this
## is deliberately NOT used on historical archived replays.
const Economy=preload("res://scripts/economy.gd")
const Guild=preload("res://scripts/guilds.gd")
const Heraldry=preload("res://scripts/ui_heraldry.gd")
const World=preload("res://scripts/world.gd")
const GUILD_COLORS={"leader":"e4c28a","deputy":"f2cc7d","officer":"9bcecc","veteran":"c1b2dc","member":"d7d1c5","recruit":"a9b5b9"}
const LEAGUE_COLORS=["b78d67","c1cbd2","e0c58d","b8d5d9","b8dcf3","d1bbe8","edd8a5"]
static func build(game,initial:Array)->Dictionary:
	var out:Dictionary={}
	if not is_instance_valid(game) or not game.has_method("get_actor"):return out
	for row in initial:
		if not row is Dictionary or not row.get("id") is String:continue
		var id:String=row["id"]
		if id.is_empty() or out.has(id):continue
		var actor:Dictionary=game.get_actor(id)
		if actor.is_empty() or actor.get("id")!=id or actor.get("class_id")!=row.get("class_id"):continue
		var m:Dictionary={}
		if actor.get("vip") is int and int(actor["vip"]) in range(1,11):
			var vip:int=actor["vip"]
			m["vip"]=vip;m["vip_color"]=Color(Economy.vip_benefits(vip)["nick_color"]);m["vip_icon"]=Heraldry.symbol("vip")
		var g:Dictionary=Guild.guild_of(game,actor)
		if not g.is_empty() and g.get("id") is String and not str(g["id"]).is_empty():
			m["guild_id"]=g["id"];m["guild_name"]=str(g.get("name",""));m["guild_crest"]=Heraldry.crest(g["id"])
			var rank:String=str(actor.get("guild_rank",""))
			# Optional reviewed single-deputy authority in the integrated
			# solo branch. Use its actual role, never infer from a raw name.
			var role:Callable=Callable(Guild,"member_role")
			if role.is_valid():
				var resolved:Variant=role.call(g,actor)
				if resolved is String:rank=resolved
			if rank in GUILD_COLORS:
				m["guild_rank"]=Guild.rank_name(rank);m["guild_rank_color"]=Color(GUILD_COLORS[rank]);m["guild_rank_id"]=rank
		if actor.get("rating") is int and int(actor["rating"])>=0:
			var rating:int=actor["rating"];var league:String=game.league(rating);var tier:int=World.LEAGUES.find(league)
			if tier>=0:m["rating"]=rating;m["league"]=league;m["league_index"]=tier;m["league_color"]=Color(LEAGUE_COLORS[tier])
		if not m.is_empty():out[id]=m
	return out

static func tooltip_lines(meta:Dictionary)->Array[String]:
	var lines:Array[String]=[]
	if meta.has("vip"):lines.append("VIP %d (сейчас)"%meta["vip"])
	if meta.has("guild_id"):
		var guild_text:String=str(meta.get("guild_name",""));var rank:String=str(meta.get("guild_rank",""))
		if not guild_text.is_empty():lines.append("Гильдия сейчас: "+guild_text+(" · "+rank if not rank.is_empty() else ""))
	if meta.has("league") and meta.has("rating"):lines.append("Арена сейчас: %s · %d рейтинга"%[meta["league"],meta["rating"]])
	return lines
