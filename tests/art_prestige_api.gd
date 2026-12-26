extends SceneTree
## Executes independently of the art-production gate. No fake PNGs are made or loaded.
const Art=preload("res://scripts/art.gd")
const Economy=preload("res://scripts/economy.gd")

func _initialize()->void:
	var suffixes:Array[String]=["_novice","_mid","","_prestige_1","_prestige_2","_prestige_3","_prestige_4"]
	var classes:Array[String]=["warrior","assassin","mage","berserker","archer"]
	assert(Art._class_key("Берсерк")=="berserker")
	assert(Art._class_key(3)=="berserker")
	assert(Art._class_key(4)=="archer" and Art._class_key("Лучник")=="archer")
	assert(Art._class_key({"class_id":"Берсерк"})=="berserker")
	assert(Art.hero_asset_key("goblin",6)=="")
	for cls in classes:
		for tier in 7:
			var snap:Dictionary={"class_id":cls,"gear_visual_tier":tier}
			assert(Art._appearance_tier(snap)==tier)
			assert(Art.hero_asset_key(snap,tier)=="hero_"+cls+suffixes[tier])
			var canonical:Texture2D=Art._asset(Art.hero_asset_key(snap,tier))
			assert(Art._generated_unit(cls,0,"idle",tier)==canonical)
			var posed:Texture2D=Art._generated_unit(cls,0,"attack",tier)
			if posed==null:
				assert(not Art.has_pose(snap,"attack"))
				if canonical!=null:
					assert(Art.sprite_pose(snap,"attack",144,0)==Art.base_sprite(snap,144,0))
			var live:Dictionary={"class_id":cls,"level":1,"gear_visual_tier":tier,"equipment":{}}
			assert(Art._appearance_tier(live)==Economy.gear_visual_tier(live))
			assert(Art._appearance_tier(live)==0)
			if canonical==null and (cls in ["berserker","archer"] or tier>=3):
				var missing:Texture2D=Art.base_sprite(snap,144,0)
				assert(missing!=null and not missing.get_image().get_used_rect().has_area())
	assert(Art._appearance_tier({"gear_visual_tier":-2})==0)
	assert(Art._appearance_tier({"gear_visual_tier":23})==6)
	assert(Art.hero_asset_key("berserker",23)=="hero_berserker_prestige_4")
	for cls in ["warrior","assassin","mage"]:
		for tier in 3:
			var snap:Dictionary={"class_id":cls,"gear_visual_tier":tier}
			var raw:Texture2D=Art._asset(Art.hero_asset_key(snap,tier))
			assert(raw!=null and Art.full_hero(snap,0)==raw)
			var rendered:Texture2D=Art.base_sprite(snap,144,0)
			assert(rendered.get_size()==Vector2(144,144))
			assert(Art.base_sprite(snap,144,0)==rendered)
			var icon:Texture2D=Art.portrait(snap,96,0)
			assert(Art.portrait(snap,96,0)==icon)
			assert(icon.get_size()==Vector2(96,96))
	var item_icon:Texture2D=Art.icon({"slot":"weapon","affinity":"berserker","name":"Двуручный меч","rarity":2},"common",40)
	assert(item_icon==Art.skill_icon("berserker","basic",40))
	var actions:Array[Texture2D]=[]
	for skill in ["basic","primary","utility"]:
		var t:Texture2D=Art.skill_icon("berserker",skill,40)
		assert(t!=null and t.get_size()==Vector2(40,40))
		for other in actions:
			assert(other.get_image().get_data()!=t.get_image().get_data())
		actions.append(t)
	assert(actions[2]!=Art.skill_icon("warrior","utility",40))
	assert(actions[2]!=Art.skill_icon("mage","utility",40))
	var bow:Texture2D=Art.icon({"slot":"weapon","weapon_type":"bow","affinity":"archer","name":"Лук","rarity":2},"common",40)
	assert(bow==Art.skill_icon("archer","basic",40))
	var aim:Texture2D=Art.skill_icon("archer","primary",40)
	var volley:Texture2D=Art.skill_icon("archer","utility",40)
	assert(bow.get_image().get_data()!=aim.get_image().get_data() and aim.get_image().get_data()!=volley.get_image().get_data())
	print("PRESTIGE ART API PASS: 5 classes, 7 snapshot slots, live equipment precedence, same-tier pose fallback, original-class legacy assets and distinct Berserker and Archer skill/item icons")
	print("Production hero assets absent: ",Art.missing_hero_assets().size(),"/35. Run art_prestige_assets.gd for strict release validation.")
	quit()
