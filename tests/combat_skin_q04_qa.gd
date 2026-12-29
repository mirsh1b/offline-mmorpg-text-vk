extends SceneTree
## Focused pixel test of the actual Godot CanvasItem primitives. This does not
## replace the native Main fixture that verifies layouts and live target IDs.
const BattleSkin := preload("res://scripts/battle_hud_skin.gd")
const BG := Color("#a9bdc2")
const FRIEND := Color("#69bfc4")
const ENEMY := Color("#d77772")

class Sample extends Node2D:
	func _draw() -> void:
		draw_rect(Rect2(0, 0, 360, 190), BG)
		BattleSkin.nameplate(self, Rect2(16, 16, 120, 26), FRIEND, false)
		BattleSkin.nameplate(self, Rect2(164, 16, 120, 26), ENEMY, true)
		BattleSkin.health(self, Rect2(16, 58, 100, 4), 0.25, FRIEND, 0.7)
		BattleSkin.health(self, Rect2(16, 70, 100, 2), 0.50, FRIEND, 0.25)
		BattleSkin.health(self, Rect2(16, 82, 100, 4), -2.0, FRIEND, 0.0)
		BattleSkin.health(self, Rect2(16, 94, 100, 4), 1.6, ENEMY, 2.0)
		BattleSkin.plate(self, Rect2(16, 118, 320, 22), BattleSkin.INK, BattleSkin.EDGE, true)

var checks := 0
var bad := 0
func ck(value: bool, label: String) -> void:
	checks += 1
	if not value:
		bad += 1
		push_error(label)

func near(a: Color, b: Color, delta: float = 0.035) -> bool:
	return absf(a.r-b.r) < delta and absf(a.g-b.g) < delta and absf(a.b-b.b) < delta

func contrast(a: Color, b: Color) -> float:
	var light := a.srgb_to_linear().get_luminance()
	var dark := b.srgb_to_linear().get_luminance()
	return (maxf(light, dark)+0.05)/(minf(light, dark)+0.05)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Requires a real Godot viewport, run with X11/Wayland/Windows.")
		quit(2)
		return
	var vp := SubViewport.new()
	vp.size = Vector2i(360,190)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	vp.add_child(Sample.new())
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var im := vp.get_texture().get_image()
	ck(im != null and im.get_size() == vp.size, "actual renderer readback failed")
	if bad:
		quit(1)
		return
	var backdrop := im.get_pixel(4,4)
	var scrim := im.get_pixel(74,28)
	var outer := im.get_pixel(17,28)
	ck(contrast(BattleSkin.name_color(0,false),scrim) >= 4.5,"normal name contrast")
	ck(contrast(BattleSkin.name_color(1,false),scrim) >= 4.5,"VIP name contrast")
	ck(contrast(BattleSkin.name_color(0,true),scrim) >= 4.5,"rank name contrast")
	ck(BattleSkin.name_color(1,false) != BattleSkin.name_color(0,true) and BattleSkin.name_color(0,true) != BattleSkin.name_color(0,false),"separate VIP/rank/regular tints")
	ck(BattleSkin.name_color(1,true,false) == BattleSkin.INACTIVE,"dead actor is de-emphasized regardless of rank")
	ck(outer.get_luminance() > scrim.get_luminance()+0.15,"actual scrim ends show arena")
	ck(not near(im.get_pixel(18,16),im.get_pixel(168,17)),"selection inlay actually differs")
	var inside := true
	for x in range(14,138):
		for y in range(14,44):
			if not Rect2i(16,16,120,26).has_point(Vector2i(x,y)) and not near(im.get_pixel(x,y),backdrop):
				inside = false
	ck(inside,"normal actor plate paints outside solved bounds")
	var rail := im.get_pixel(106,60)
	ck(not near(im.get_pixel(40,60),rail) and near(im.get_pixel(41,60),rail),"actual 25% HP edge")
	ck(near(im.get_pixel(85,58),BattleSkin.SHIELD) and not near(im.get_pixel(86,58),BattleSkin.SHIELD),"independent 70% shield edge")
	ck(near(im.get_pixel(26,70),BattleSkin.SHIELD) and not near(im.get_pixel(26,71),BattleSkin.SHIELD),"2px rail retains HP under shield")
	ck(near(im.get_pixel(25,62),backdrop) and near(im.get_pixel(25,57),backdrop),"HP and shield never bleed into next row")
	ck(near(im.get_pixel(16,84),rail) and near(im.get_pixel(115,84),rail),"zero effective HP has zero paint")
	ck(near(im.get_pixel(115,94),BattleSkin.SHIELD) and not near(im.get_pixel(115,97),rail) and near(im.get_pixel(116,95),backdrop),"overfilled HP and shield clamp within final pixel")
	ck(im.get_pixel(18,129).get_luminance() > im.get_pixel(176,129).get_luminance()+0.18,"footer tips reveal the arena")
	print("Q04_NATIVE_SKIN checks=",checks," failed=",bad)
	quit(0 if bad == 0 else 1)
