extends SceneTree
## Real authored normalized sprites inside actual premium UI TextureRects:
## verify no width-induced body shrink and no clipping, including winged
## T5/T6. Requires the complete art candidate; not an invented placeholder.
const Art=preload("res://scripts/art.gd")
var ui:Control
var checks:int=0
var failures:int=0
func _initialize()->void:_run.call_deferred()
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures+=1;push_error("FAIL "+msg)
func frames()->void:
	for i in range(3):await process_frame
func by_meta(node:Node,key:String)->Array:
	var found:Array=[]
	if node.has_meta(key):found.append(node)
	for child in node.get_children():found.append_array(by_meta(child,key))
	return found
func _render_scale(preview:TextureRect)->float:
	return minf(preview.size.x/preview.texture.get_width(),preview.size.y/preview.texture.get_height())
func _run()->void:
	var game=root.get_node("Game");game.set_process(false);game.save_enabled=false
	root.size=Vector2i(1920,1080)
	ui=load("res://scenes/main.tscn").instantiate();root.add_child(ui);await frames()
	check(Art.missing_hero_assets().is_empty(),"all 35 real idle sources imported")
	if not Art.missing_hero_assets().is_empty():quit(1);return
	# Actual test container for the production preview/gallery component, with
	# real viewport widths. No actor state or fabricated art is used.
	var scroll=ScrollContainer.new();scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;ui.add_child(scroll);ui.center_scroll=scroll
	var holder=VBoxContainer.new();holder.size_flags_horizontal=Control.SIZE_EXPAND_FILL;scroll.add_child(holder)
	for res in [Vector2i(1920,1080),Vector2i(2560,1440),Vector2i(1280,720)]:
		root.size=res;await frames()
		for cls in Art.HERO_CLASSES:
			var a:Dictionary={"class_id":cls,"gear_visual_tier":6,"avatar":0}
			var gallery:Control=ui.workshop_ui._visual_tier_gallery(holder,a);await frames()
			var previews:Array=by_meta(gallery,"visual_tier_preview")
			check(previews.size()==7,cls+" seven actual tier cards")
			for rect in previews:
				var tier:int=rect.get_meta("visual_tier_preview");var snap:Dictionary={"class_id":cls,"gear_visual_tier":tier};var layout:Dictionary=Art.hero_render_layout(snap,420)
				check(rect.texture!=null and rect.texture.get_size()==Vector2(layout.canvas_size),cls+" exact normalized gallery tier "+str(tier))
				if rect.texture==null:continue
				check(absf(_render_scale(rect)*420.0-150.0)<=1.2,cls+" no wings-induced shrink at "+str(res)+" tier "+str(tier)+" scale "+str(_render_scale(rect)*420.0))
			check(gallery.get_combined_minimum_size().x<=scroll.size.x+4,cls+" gallery fits viewport "+str(res))
			holder.remove_child(gallery);gallery.queue_free();await frames()
			# True hero stage for novice and winged prestige from the same API.
			for tier in [0,5,6]:
				var snap:Dictionary={"class_id":cls,"gear_visual_tier":tier,"avatar":0}
				var hero:TextureRect=ui._hero_stage(holder,snap,410,402);await frames()
				var stage:Control=hero.get_parent();var nominal:float=hero.get_meta("hero_body_nominal_display_height")
				check(hero.texture!=null and absf(_render_scale(hero)*520.0-nominal)<=1.2,cls+" same physical full hero stage T"+str(tier))
				var r:Rect2=hero.get_rect();check(r.position.x>=-1 and r.position.y>=-1 and r.end.x<=stage.size.x+1 and r.end.y<=stage.size.y+1,cls+" full figure and wings inside stage T"+str(tier))
				holder.remove_child(stage);stage.queue_free();await frames()
	print("ART UI SCALE ",checks," checks, failures=",failures)
	quit(failures)
