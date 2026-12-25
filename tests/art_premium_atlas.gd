extends SceneTree
const Art=preload("res://scripts/art.gd")
func _initialize()->void:
	var atlas:Image=Image.create_empty(1440,1260,false,Image.FORMAT_RGBA8)
	atlas.fill(Color("#17111c"))
	for j in 9:
		var b:Image=Art.background(["city","arena","forest","mine","crypt","volcano","boss","tower","packs"][j]).get_image()
		if b.is_compressed():b.decompress()
		b.convert(Image.FORMAT_RGBA8)
		b.resize(480,270,Image.INTERPOLATE_LANCZOS)
		atlas.blit_rect(b,Rect2i(0,0,480,270),Vector2i((j%3)*480,(j/3)*270))
	var classes:Array=["warrior","assassin","mage"]
	for j in 3:
		var hero:Image=Art.sprite(classes[j],216,j).get_image()
		atlas.blend_rect(hero,Rect2i(0,0,216,216),Vector2i(j*245+8,812))
		var p:Image=Art.portrait(classes[j],172,j).get_image()
		atlas.blit_rect(p,Rect2i(0,0,172,172),Vector2i(744+j*226,835))
	for j in 6:
		var sp:Image=Art.sprite(["golem","skeleton","fire_boss","fire_hound","goblin","dragon_boss"][j],162,j).get_image()
		atlas.blend_rect(sp,Rect2i(0,0,162,162),Vector2i(j*162,1040))
	for j in 4:
		var item:Image=Art.icon(["weapon","staff","dagger","crown"][j],j+2,100).get_image()
		atlas.blit_rect(item,Rect2i(0,0,100,100),Vector2i(990+j*109,1045))
	var c:Image=Art.chest(5,true,120).get_image()
	atlas.blend_rect(c,Rect2i(0,0,120,90),Vector2i(1260,1166))
	atlas.save_png("/tmp/rubezh_art_premium_v2.png")
	print("Premium atlas generated")
	quit()
