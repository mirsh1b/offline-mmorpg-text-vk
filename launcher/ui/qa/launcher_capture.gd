extends RefCounted
## Only included in the separate launcher Visual QA export. Captures the real
## rendered window and the observed updater state, not synthetic fixture data.

static func capture(ui:Control)->void:
	var args=OS.get_cmdline_user_args()
	var layout_only=args.has("--launcher-layout-check")
	if not OS.has_feature("rubezh_launcher_qa") or (not args.has("--launcher-capture") and not layout_only):return
	if not layout_only and DisplayServer.get_name()=="headless":
		printerr("LAUNCHER_QA_CAPTURE_REQUIRES_NATIVE_WINDOW")
		ui.get_tree().quit(4)
		return
	var requested=Vector2i(1920,1080)
	for arg in args:
		if arg.begins_with("--size="):
			var parts=arg.trim_prefix("--size=").split("x")
			if parts.size()==2 and parts[0].is_valid_int() and parts[1].is_valid_int():
				requested=Vector2i(clampi(int(parts[0]),1280,2560),clampi(int(parts[1]),720,1440))
	var window=ui.get_window()
	window.mode=Window.MODE_WINDOWED
	window.size=requested
	window.position=Vector2i.ZERO
	await ui.get_tree().process_frame
	await ui.get_tree().process_frame
	if layout_only:
		# This can execute the exported QA pack on a headless Godot runtime:
		# no fake pixels or fabricated updater states are involved.
		var bounds=ui.get_viewport_rect()
		var pass_layout=window.size==requested
		for control in [ui.main_stack,ui.body,ui.hero_panel,ui.news_panel,ui.control_panel,ui.footer_panel,ui.play_button,ui.game_button,ui.launcher_button,ui.cancel_button,ui.retry_button]:
			if not bounds.grow(1.0).encloses(control.get_global_rect()):pass_layout=false
		var beta=OS.has_feature("rubezh_launcher_beta")
		if beta and not is_instance_valid(ui.beta_badge):pass_layout=false
		print("EXPORTED_LAUNCHER_QA channel=",("beta" if beta else "stable")," local_version=",ui._local_version()," window=",window.size," logical=",bounds," beta_badge=",is_instance_valid(ui.beta_badge)," layout_ok=",pass_layout)
		ui.get_tree().quit(0 if pass_layout else 5)
		return
	# Wait for the real initial updater check (but never manufacture a result).
	for _i in range(32):
		if str(ui.snapshot.get("state","")) not in ["starting","checking","idle"]:break
		await ui.get_tree().create_timer(.25).timeout
	await RenderingServer.frame_post_draw
	var actual=window.get_texture().get_image()
	if actual==null or actual.is_empty():
		printerr("LAUNCHER_QA_CAPTURE_EMPTY")
		ui.get_tree().quit(2)
		return
	var pixels=actual.get_size()
	var directory=OS.get_executable_path().get_base_dir()
	var basename="launcher_qa_frame_%dx%d_%d" % [pixels.x,pixels.y,OS.get_process_id()]
	var result=actual.save_png(directory.path_join(basename+".png"))
	var state_file=FileAccess.open(directory.path_join(basename+".json"),FileAccess.WRITE)
	if state_file!=null:
		state_file.store_string(JSON.stringify({
			"window":[window.size.x,window.size.y],
			"pixels":[pixels.x,pixels.y],
			"channel":"beta" if OS.has_feature("rubezh_launcher_beta") else "stable",
			"local_project_version":ui._local_version(),
			"state":ui.snapshot.get("state",""),
			"network":ui.snapshot.get("network",""),
			"installed_version":ui.snapshot.get("installed_version",""),
			"latest_version":ui.snapshot.get("latest_version",""),
			"launcher_version":ui.snapshot.get("launcher_version",""),
			"latest_launcher_version":ui.snapshot.get("latest_launcher_version",""),
			"play_available":not ui.play_button.disabled,
			"install_available":not ui.game_button.disabled,
			"self_update_available":not ui.launcher_button.disabled,
			"downloaded":ui.snapshot.get("downloaded",0),
			"total":ui.snapshot.get("total",0),
			"phase":ui.snapshot.get("phase","")
		},"\t"))
		state_file.close()
	print("LAUNCHER_QA_CAPTURE ",basename," result=",result)
	ui.get_tree().quit(0 if result==OK and pixels==requested else 3)
