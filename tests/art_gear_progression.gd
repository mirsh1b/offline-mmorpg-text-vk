extends SceneTree
const Art=preload("res://scripts/art.gd")
const Economy=preload("res://scripts/economy.gd")
const Combat=preload("res://scripts/combat.gd")
func _initialize()->void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=341
	for cls in ["warrior","assassin","mage"]:
		var a:Dictionary=Economy.init_player({"id":"hero_"+cls,"class_id":cls,"level":1},"f2p",rng)
		var textures:Array[Texture2D]=[]
		for tier in 3:
			if tier>0:
				for i in range(3 if tier==1 else 4):
					var slot:String=Economy.SLOTS[i]
					a.equipment[slot]=Economy.generate_item(20 if tier==1 else 75,[0,0,100,0,0,0] if tier==1 else [0,0,0,100,0,0],rng,"QA",slot,cls)
			assert(Economy.gear_visual_tier(a)==tier)
			var suffix:String=["_novice","_mid",""][tier]
			var tex:Texture2D=Art._asset("hero_"+cls+suffix)
			assert(tex!=null)
			assert(Art.full_hero(a,0)==tex)
			var full:Texture2D=Art.base_sprite(a,256,0)
			assert(full.get_size()==Vector2(256,256))
			textures.append(full)
			var portrait:Texture2D=Art.roster_portrait(a,280,0)
			assert(portrait.get_size()==Vector2(280,280))
			assert(portrait.get_image().get_pixel(0,0).a<=.01)
		for i in range(1,3):assert(textures[i].get_image().get_data()!=textures[i-1].get_image().get_data())
	print("GEAR ART 3 classes x 3 actual equipment tiers, transparent portraits + distinct textures PASS")
	quit()
