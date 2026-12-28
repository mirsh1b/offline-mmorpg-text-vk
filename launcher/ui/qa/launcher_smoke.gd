extends SceneTree
# Test-only. Any synthetic snapshot below is labeled QA and is never exported.
# The optional screenshot is captured BEFORE synthetic test snapshots.

var failures:Array[String]=[]

class ActionProbe extends Node:
	var called:Array[String]=[]
	func update_and_play()->void:called.append("update_and_play")
	func launch_game()->bool:
		called.append("launch_game")
		return true
	func install_game()->void:called.append("install_game")
	func update_launcher()->void:called.append("update_launcher")
	func retry()->void:called.append("retry")
	func check_updates()->void:called.append("check_updates")
	func cancel()->void:called.append("cancel")

func _initialize()->void:
	call_deferred("run")

func check(condition:bool,description:String)->void:
	if not condition:
		failures.append(description)
		printerr("FAIL: ",description)

func inside(control:Control,bounds:Rect2)->bool:
	return bounds.grow(1.0).encloses(control.get_global_rect())

func check_layout(ui,bounds:Rect2,case_name:String)->void:
	for control in [ui.main_stack,ui.body,ui.hero_panel,ui.news_panel,ui.control_panel,ui.footer_panel,ui.play_button,ui.game_button,ui.launcher_button,ui.cancel_button,ui.retry_button]:
		check(inside(control,bounds),"layout "+case_name+" contains "+str(control.name))
	if ui.old_play_button.visible:check(inside(ui.old_play_button,bounds),"layout "+case_name+" contains explicit old play")
	print("LAYOUT ",case_name," viewport=",bounds," main=",ui.main_stack.get_global_rect()," sidebar=",ui.control_panel.get_global_rect()," play=",ui.play_button.get_global_rect()," footer=",ui.footer_panel.get_global_rect())

func run()->void:
	var requested=Vector2i(1920,1080)
	var output=""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--size="):
			var parts=arg.trim_prefix("--size=").split("x")
			if parts.size()==2:requested=Vector2i(int(parts[0]),int(parts[1]))
		if arg.begins_with("--screenshot="):output=arg.trim_prefix("--screenshot=")
	root.size=requested
	var ui=load("res://scenes/main.tscn").instantiate()
	root.add_child(ui)
	await process_frame
	await process_frame
	check(ui.visible,"ordinary launcher UI displayed")
	check(root.size==requested,"requested window resolution")
	var bounds=ui.get_viewport_rect()
	check_layout(ui,bounds,"real_state")
	print("REAL_STATE ",ui.snapshot.get("state","")," network=",ui.snapshot.get("network","")," installed=",ui.snapshot.get("installed_version","")," launcher=",ui.snapshot.get("launcher_version","")," playing permitted=",not ui.play_button.disabled)
	if not output.is_empty():
		if DisplayServer.get_name()=="headless":
			check(false,"requested real screenshot but graphics backend is headless")
		else:
			await RenderingServer.frame_post_draw
			var picture=root.get_texture().get_image()
			check(picture!=null and not picture.is_empty(),"actual rendered viewport image")
			if picture!=null and not picture.is_empty():
				var err=picture.save_png(output)
				check(err==OK,"actual native screenshot saved")
				print("RENDER_SCREENSHOT ",output," pixels=",picture.get_size())
	# Isolated contract checks. The action probe is not part of the production
	# launcher and does not touch the real updater or the installed game.
	var actual=ui.updater
	var probe=ActionProbe.new()
	root.add_child(probe)
	ui.updater=probe
	var fixture={"state":"downloading","network":"online","status":"QA snapshot","installed_version":"0.1.0","latest_version":"0.2.0","launcher_version":"1.0.0","latest_launcher_version":"1.1.0","game_installed":true,"can_play":false,"can_install":false,"can_update_launcher":false,"can_retry":false,"can_cancel":true,"downloaded":1048576,"total":4194304,"speed_bps":524288,"phase":"downloading","news":[{"title":"Тестовый заголовок QA","body":"Чтение произвольного текста выпуска","date":"QA"}]}
	ui._render_state(fixture)
	await process_frame
	await process_frame
	check(ui.play_button.disabled and ui.game_button.disabled and not ui.cancel_button.disabled,"download only exposes permitted cancellation")
	check(ui.progress.value==1048576.0 and ui.progress.max_value==4194304.0,"progress uses exact received and total bytes")
	check(ui.bytes_label.text.contains("25%") and ui.speed_label.text.contains("КиБ/с"),"actual percentage and bytes per second formatting")
	check(ui.installed_game.text=="0.1.0" and ui.available_game.text=="0.2.0" and ui.available_launcher.text=="1.1.0","version labels from snapshot")
	check(ui.news_title.text=="Тестовый заголовок QA","news text from supplied snapshot")
	ui.cancel_button.pressed.emit()
	check(probe.called==["cancel"],"cancel calls actual binding")
	check_layout(ui,bounds,"download_fixture")
	fixture.merge({"state":"offline","network":"offline","status":"Без сети","error":"","can_play":true,"can_update_and_play":true,"can_install":false,"can_cancel":false,"can_retry":true,"downloaded":0,"total":0,"speed_bps":0,"phase":""},true)
	ui._render_state(fixture)
	check(not ui.play_button.disabled and ui.old_play_button.visible and not ui.old_play_button.disabled and ui.old_play_button.text=="Без сети" and not ui.retry_button.disabled,"explicit verified offline launch remains separately available")
	ui.old_play_button.pressed.emit()
	ui.retry_button.pressed.emit()
	check(probe.called==["cancel","launch_game","retry"],"offline play and retry route to updater")
	fixture.merge({"state":"ready","network":"online","can_play":true,"can_install":true,"can_update_launcher":true,"can_retry":false,"can_check":true},true)
	ui._render_state(fixture)
	check(ui.play_button.text.contains("ОБНОВИТЬ") and ui.old_play_button.visible and not ui.old_play_button.disabled,"known updates use primary chain, old local game explicit")
	ui.play_button.pressed.emit()
	ui.game_button.pressed.emit()
	ui.launcher_button.pressed.emit()
	ui.retry_button.pressed.emit()
	check(probe.called==["cancel","launch_game","retry","update_and_play","install_game","update_launcher","check_updates"],"primary chain, manual install, self update and refresh bindings")
	await process_frame
	check_layout(ui,bounds,"update_available")
	fixture.merge({"state":"error","network":"offline","status":"Ошибка","error":"Тестовая ошибка QA: недоступен файл "+("длинное уточнение ".repeat(20)),"game_installed":false,"can_play":true,"can_update_and_play":false,"can_install":false,"can_update_launcher":false,"can_retry":true,"can_check":false},true)
	ui._render_state(fixture)
	await process_frame
	await process_frame
	check(ui.play_button.disabled and not ui.old_play_button.visible and ui.old_play_button.disabled,"never play unverified installation even if inconsistent action capability")
	check(ui.status_detail.text.contains("Тестовая ошибка QA") and ui.status_detail.tooltip_text==ui.status_detail.text,"detailed errors not lost")
	check_layout(ui,bounds,"long_error_fixture")
	ui.updater=actual
	probe.queue_free()
	print("LAUNCHER_SMOKE failures=",failures)
	quit(0 if failures.is_empty() else 1)
