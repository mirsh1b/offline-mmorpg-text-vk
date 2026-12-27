extends RefCounted
const TacticExperience=preload("res://scripts/tactics_experience.gd")
const GuildTactics=preload("res://scripts/guild_tactics.gd")
const GuildAuthority=preload("res://scripts/guild_authority.gd")
## Validation of authoritative ownership, before any loaded world is installed.
## Historical snapshots (manual fighters, combat/career reports, loot news,
## collection and receipt ledgers) intentionally repeat item IDs and are not
## ownership containers. The v4 codec and valid legacy records stay unchanged.

static func _remember_item(item:Variant,place:String,seen:Dictionary,empty_slot:bool=false)->String:
	if not item is Dictionary:
		return "Повреждён предмет в сохранении (%s)."%place
	if item.is_empty() and empty_slot:return ""
	var uid:Variant=item.get("id","")
	if not uid is String or uid.is_empty():return "Предмет без идентификатора в сохранении (%s)."%place
	if seen.has(uid):return "Повторяющийся идентификатор предмета в сохранении (%s и %s)."%[seen[uid],place]
	seen[uid]=place
	return ""

static func _inventory(items:Variant,place:String,seen:Dictionary)->String:
	if not items is Array:return "Повреждён список предметов в сохранении (%s)."%place
	for item in items:
		var error:=_remember_item(item,place,seen)
		if not error.is_empty():return error
	return ""

static func _actor(actor:Dictionary,seen:Dictionary)->String:
	var who:=str(actor.get("id",""))
	if not TacticExperience.valid_state(actor):return "Повреждён опыт тактики (%s)."%who
	var error:=_inventory(actor.get("inventory",[]),who+"/inventory",seen)
	if not error.is_empty():return error
	var gear:Variant=actor.get("equipment",{})
	if not gear is Dictionary:return "Повреждена экипировка в сохранении (%s)."%who
	for slot in gear:
		error=_remember_item(gear[slot],who+"/equipment/"+str(slot),seen,true)
		if not error.is_empty():return error
	return ""

static func validate(data:Dictionary)->String:
	# A typed Array[Dictionary].assign() can emit an engine error and continue
	# instead of rejecting an incompatible element. Validate before assignment.
	for key in ["guilds","parties","events","chat","rare_drops"]:
		var rows:Variant=data.get(key,[])
		if not rows is Array:return "Повреждён список в сохранении (%s)."%key
		for row in rows:
			if not row is Dictionary:return "Повреждена запись в сохранении (%s)."%key
	var seen:Dictionary={}
	var hero:Variant=data.get("player")
	var npcs:Variant=data.get("npcs")
	if not hero is Dictionary or not npcs is Array:return "Повреждён список владельцев предметов."
	var error:=_actor(hero,seen)
	if not error.is_empty():return error
	for npc in npcs:
		if not npc is Dictionary:return "Повреждён виртуальный игрок."
		error=_actor(npc,seen)
		if not error.is_empty():return error
	var peers:Array=[]
	if int(data.get("version",0)) in [5,6]:
		var loaded_peers:Variant=data.get("peer_actors")
		if not loaded_peers is Array:return "Повреждён список реальных героев совместного мира."
		peers=loaded_peers
		for peer in peers:
			if not peer is Dictionary:return "Повреждён герой совместного мира."
			error=_actor(peer,seen)
			if not error.is_empty():return error
			for item in peer.get("inventory",[])+peer.get("equipment",{}).values():
				if item is Dictionary and not item.is_empty() and (item.get("owner_id")!=peer.get("id") or not item.get("ownership_assigned",false)):return "Предмет совместного героя имеет неверного владельца."
	var all_actors:Array=[hero]+npcs+peers
	if not TacticExperience.valid_receipt_links(all_actors,data.get("activity_data",{})):return "Квитанции опыта тактики не соответствуют завершённым боям."
	var actors_by_id:Dictionary={}
	for a in all_actors:actors_by_id[a.get("id","")]=a
	var peer_ids:Dictionary={}
	for a in peers:peer_ids[a.get("id","")]=true
	for guild:Dictionary in data.get("guilds",[]):
		if not GuildAuthority.valid_state(guild,actors_by_id,data.get("time_min",0.0)):return "Повреждены полномочия заместителя (%s)."%guild.get("id","")
		if guild.has("deputy_revision"):
			if not GuildAuthority.is_leader(guild,actors_by_id.get(guild.get("leader_id",""),{})):return "Повреждён глава гильдии (%s)."%guild.get("id","")
			for member_id in guild.get("members",[]):
				if member_id!=guild.get("leader_id") and actors_by_id.get(member_id,{}).get("guild_rank")=="leader":return "Повторный глава гильдии (%s)."%guild.get("id","")
		if not GuildTactics.valid_state(guild,actors_by_id,peer_ids):return "Повреждено назначение командира (%s)."%guild.get("id","")
		error=_inventory(guild.get("bank",[]),str(guild.get("id",""))+"/bank",seen)
		if not error.is_empty():return error
	var auction:Variant=data.get("auction_state",{})
	if not auction is Dictionary:return "Повреждён аукцион в сохранении."
	var listings:Variant=auction.get("listings",[])
	if not listings is Array:return "Повреждён список лотов в сохранении."
	for listing in listings:
		if not listing is Dictionary:return "Повреждён лот в сохранении."
		# An active listing owns escrow. Completed sales are historical records.
		if str(listing.get("status","active"))!="active":continue
		error=_remember_item(listing.get("item"),"auction/"+str(listing.get("id","")),seen)
		if not error.is_empty():return error
	return ""
