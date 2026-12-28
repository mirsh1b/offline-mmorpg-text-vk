extends RefCounted
## Authoritative appearance-only projection. Keep the equipped item and old
## recorded snapshot formats independent of rendering and combat outcomes.
const Economy = preload("res://scripts/economy.gd")

static func level(actor: Variant) -> int:
	if not actor is Dictionary: return 0
	if actor.has("equipment") or actor.has("equipped"):
		var gear: Variant = actor.get("equipment", actor.get("equipped", {}))
		if not gear is Dictionary: return 0
		var item: Variant = gear.get("weapon", {})
		if not _valid_weapon(actor,item):return 0
		for slot in gear:
			if slot != "weapon" and gear[slot] is Dictionary and str(gear[slot].get("id", "")) == str(item["id"]): return 0
		return clampi(int(item.get("upgrade", 0)), 0, Economy.MAX_UPGRADE)
	# Only frozen battle summaries omit equipment. Old summaries default to +0.
	var snapshot: Variant = actor.get("weapon_upgrade", 0)
	return clampi(int(snapshot), 0, Economy.MAX_UPGRADE) if snapshot is int else 0

static func _valid_weapon(actor:Dictionary,item:Variant)->bool:
	if not item is Dictionary or str(item.get("slot",""))!="weapon" or str(item.get("id","")).is_empty():return false
	if not item.get("stats") is Dictionary or item["stats"].is_empty() or not item.get("upgrade",0) is int:return false
	# The same actual rules apply to human and NPC weapons. Preserve legacy
	# equipped items without owner metadata; reject explicit foreign custody.
	if item.has("owner_id") and str(item["owner_id"])!=str(actor.get("id","")):return false
	return Economy.can_equip_item(actor,item)

static func replacement_preview(actor:Dictionary,item:Dictionary)->Dictionary:
	# Compare an actual held, valid weapon before committing equipment. Never
	# write the candidate into the live actor, debit resources or roll RNG.
	if not actor.get("equipment") is Dictionary or not _valid_weapon(actor,item):return {}
	var owned:Dictionary={}
	for held in actor.get("inventory",[]):
		if held is Dictionary and str(held.get("id",""))==str(item["id"]):
			owned=held;break
	if owned.is_empty() or owned!=item:return {}
	var before:int=level(actor)
	var next_actor:Dictionary=actor.duplicate(false)
	var next_gear:Dictionary=actor["equipment"].duplicate(false)
	for slot in next_gear:
		if next_gear[slot] is Dictionary and str(next_gear[slot].get("id",""))==str(item["id"]):return {}
	next_gear["weapon"]=owned;next_actor["equipment"]=next_gear
	var after:int=level(next_actor)
	return {"rank_before":before,"rank_after":after,"caption_before":caption(before),"caption_after":caption(after)}

static func caption(upgrade:int)->String:
	var n:=clampi(upgrade,0,Economy.MAX_UPGRADE)
	if n<4:return "Без свечения"
	return ["Серебро","Аквамарин","Лазурь","Сапфир","Аметист","Гранат","Алый огонь"][n-4]

static func style(upgrade: int) -> Dictionary:
	var n := clampi(upgrade, 0, Economy.MAX_UPGRADE)
	if n < 4: return {"color": Color.TRANSPARENT, "intensity": 0.0, "radius": 0.0}
	if n <= 8:
		var t := float(n-4)/4.0
		# Preserve the owner-approved +7 appearance exactly; make intermediate
		# silver and silver-blue levels more distinct without whitening +7.
		var strength: float = [.78, 1.05, 1.27, 1.4125, 1.67][n-4]
		var radius: float = [1.8, 2.2, 2.9, 3.225, 3.8][n-4]
		var tint := Color("#d9f6ff").lerp(Color("#124bff"),t)
		if n == 5: tint=Color("#4de9d2")
		if n == 6: tint=Color("#44b5ff")
		if n == 8: tint=Color("#7954ff") # violet-blue, still distinct from reserved crimson/red
		return {"color":tint, "intensity":strength, "radius":radius}
	return {"color":Color("#ef465a") if n == 9 else Color("#ff2938"), "intensity":1.85 if n == 9 else 2.50, "radius":4.4 if n == 9 else 5.5}
