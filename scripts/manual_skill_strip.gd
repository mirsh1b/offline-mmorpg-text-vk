extends RefCounted
## Presentation-only fixed order for the actual pending choice. Never invent a
## permitted action: only Combat.choice.skills authorizes the button.
const ORDER=["basic","primary","utility"]
const READY=Color("9cd09b")
const GOLD=Color("d8ac69")
const MUTED=Color("9baab5")
const RED=Color("d77772")

static func slots(choice:Dictionary,class_skills:Array)->Array[Dictionary]:
	var offered:Dictionary={}
	var cooldowns:Dictionary={}
	for skill in choice.get("skills",[]):
		offered[str(skill.get("id",""))]=skill
	for cd in choice.get("cooldowns",[]):
		cooldowns[str(cd.get("id",""))]=cd
	var active:Array=class_skills.filter(func(skill):return str(skill.get("type",""))=="active")
	var result:Array[Dictionary]=[]
	for id in ORDER:
		if not offered.has(id) and not cooldowns.has(id):continue
		var skill:Dictionary=offered.get(id,{})
		var cd:Dictionary=cooldowns.get(id,{})
		var catalog:Dictionary={}
		if id=="primary" and active.size()>=1:catalog=active[0]
		if id=="utility" and active.size()>=2:catalog=active[1]
		result.append({"id":id,"name":str(skill.get("name",cd.get("name","Способность"))),"description":str(skill.get("description",catalog.get("description",""))),"offered":offered.has(id),"targets":skill.get("target_indices",[]),"cooldown":cd})
	return result

static func status(slot:Dictionary,choice:Dictionary,selected:int,actionable:bool)->Dictionary:
	var cd:Dictionary=slot.get("cooldown",{})
	if not slot.get("offered",false):
		var remaining:int=maxi(0,int(cd.get("actions_remaining",0)))
		var requirement:int=maxi(0,int(cd.get("rage_required",0)))
		var needs_rage:bool=requirement>0 and (not choice.has("rage") or int(choice.rage)<requirement)
		var parts:PackedStringArray=[]
		if remaining>0:parts.append("До готовности: %d %s"%[remaining,_attack_word(remaining)])
		if needs_rage:parts.append("Ярость %d/%d"%[int(choice.rage),requirement] if choice.has("rage") else "Требуется ярость: %d"%requirement)
		if parts.is_empty():parts.append("Не готова")
		return {"text":" · ".join(parts),"color":GOLD,"enabled":false,"recommended":false}
	if not selected in slot.get("targets",[]):
		return {"text":"Цель защищена" if selected>=0 else "Выберите цель","color":RED,"enabled":false,"recommended":false}
	if not actionable:
		return {"text":"Ожидание решения","color":MUTED,"enabled":false,"recommended":false}
	var recommended:bool=selected==int(choice.get("recommended_target",-1)) and slot.id==str(choice.get("recommended_skill",""))
	return {"text":"Совет движка · готова" if recommended else "Готова · для выбранной цели","color":READY,"enabled":true,"recommended":recommended}

static func _attack_word(n:int)->String:
	if n%100 in [11,12,13,14]:return "атак"
	if n%10==1:return "атака"
	if n%10 in [2,3,4]:return "атаки"
	return "атак"
