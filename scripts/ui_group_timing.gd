extends RefCounted

# Presentation only. Never look at worker packets, seeds, future results or
# mutate the scheduler. A due date is not a claim that the action succeeded.
const SocialSkin=preload("res://scripts/ui_social_skin.gd")
const Locks=preload("res://scripts/group_activity_lock.gd")
const GOLD=Color("e4c28a")
const MUTED=Color("adb8bd")
const TEAL=Color("7dc5c8")
const RED=Color("ea9b8a")

static func status(game,id:String="player")->Dictionary:
	if game.has_method("activity_status"):
		return game.activity_status(id)
	return {}

static func busy(game,id:String="player")->bool:
	if game.has_method("activity_busy"):return bool(game.activity_busy(id))
	return bool(status(game,id).get("busy",false))

static func duration(ms:int)->String:
	var seconds=maxi(0,ceili(float(ms)/1000.0))
	if seconds>=3600:return "%d ч %02d мин %02d с" % [seconds/3600,(seconds%3600)/60,seconds%60]
	return "%02d:%02d" % [seconds/60,seconds%60]

static func job_name(kind:String)->String:
	var names={"arena":"Дуэль","team_arena_2v2":"Арена 2×2","team_arena_5v5":"Арена 5×5","guild_raid":"Гильдейский рейд","guild_war":"Война гильдий","guild_mass_war":"Война 30×30","party_dungeon":"Групповой поход","dungeon":"Подземелье","tower":"Башня","boss":"Мировой босс","sleep":"Сон","rest":"Отдых","team_attendance":"Отметка участия в арене","guild_attendance":"Отметка участия гильдии","party_create":"Создание группы","party_set_goal":"Изменение цели группы"}
	if names.has(kind):return names[kind]
	if kind.begins_with("guild_"):return "Гильдейское действие"
	if kind.begins_with("party_"):return "Действие группы"
	if kind.begins_with("team_"):return "Действие команды"
	return "Действие героя"

static func actor_job(game,id:String)->Dictionary:
	var current=status(game,id)
	var job:Dictionary=current.get("active",{})
	return job if not job.is_empty() else current.get("defense",{})

static func group_signature(game,record:Dictionary,match_kind:String="")->Array:
	var job=group_job(game,record,match_kind)
	return [group_locked(game,record,match_kind),job.get("job_id",""),job.get("status","")]

static func pending_record(record:Dictionary)->bool:
	for key in ["pending_action","pending_activity","pending_match","pending_battle","pending_raid","pending_war"]:
		if not str(record.get(key,"")).is_empty():return true
	return false

static func group_key(record:Dictionary,match_kind:String="")->String:
	var id=str(record.get("id",""))
	if id.is_empty():return ""
	if not match_kind.is_empty():return Locks.team_key(id)
	if record.has("leader_id") and record.has("target_size"):return Locks.party_key(id)
	if record.has("leader_id") and record.has("treasury"):return "guild:"+id
	return ""

static func group_locked(game,record:Dictionary,match_kind:String="")->bool:
	var key=group_key(record,match_kind)
	return pending_record(record) or (not key.is_empty() and Locks.enabled(game) and Locks.occupied(game,key))

static func group_job(game,record:Dictionary,match_kind:String="")->Dictionary:
	var key=group_key(record,match_kind)
	if not key.is_empty() and game.has_method("activity_group_status"):
		var group:Dictionary=game.activity_group_status(key)
		if not group.is_empty():return group
	var expected=str(record.get("pending_activity",""))
	if expected.is_empty():expected=str(record.get("pending_action",""))
	if expected.is_empty() and (match_kind.is_empty() or str(record.get("pending_match","")).is_empty()):return {}
	for id in record.get("members",[]):
		var current=status(game,str(id))
		for lane in ["active","defense"]:
			var job:Dictionary=current.get(lane,{})
			if not job.is_empty() and ((not expected.is_empty() and job.get("job_id")==expected) or (expected.is_empty() and job.get("kind")==match_kind)):return job
	return {}

static func job_caption(job:Dictionary,paused:bool)->String:
	var phase=str(job.get("status",""))
	var tail=" · мир на паузе" if paused else ""
	if phase in ["reserved","computing"]:return job_name(str(job.get("kind","")))+" · резерв / расчёт"+tail
	if phase=="manual_wait":return job_name(str(job.get("kind","")))+" · решение до "+duration(int(job.get("remaining_ms",0)))+tail
	if phase=="manual_turn":return job_name(str(job.get("kind","")))+" · до следующего хода "+duration(int(job.get("remaining_ms",0)))+tail
	return job_name(str(job.get("kind","")))+" · осталось "+duration(int(job.get("remaining_ms",0)))+tail

static func job_progress(job:Dictionary)->float:
	var phase=str(job.get("status",""))
	if phase in ["reserved","computing","manual_wait","manual_turn"] or int(job.get("due_ms",0))<=int(job.get("start_ms",0)):return -1.0
	return clampf(1.0-float(job.get("remaining_ms",0))/float(int(job["due_ms"])-int(job["start_ms"])),0.0,1.0)

static func mount(ui,parent:Control,record:Dictionary={},match_kind:String="")->void:
	var initial=status(ui.game)
	if not initial.get("ok",false):return
	var first=group_job(ui.game,record,match_kind)
	if first.is_empty() and not group_locked(ui.game,record,match_kind) and not initial.get("busy",false) and str(initial.get("clock_error","")).is_empty():return
	var box=SocialSkin.surface(ui,parent,TEAL,3)
	var row=ui._h(box,8)
	SocialSkin.marker(row,TEAL,14,3)
	var text=ui._text(row,"",15,TEAL)
	text.set_meta("group_timing_status",true);text.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var progress=ProgressBar.new();progress.custom_minimum_size=Vector2(105,10);progress.show_percentage=false;progress.max_value=100.0
	progress.set_meta("group_timing_progress",true);row.add_child(progress)
	var refresh=func():
		if not is_instance_valid(text):return
		var own=status(ui.game)
		var job=group_job(ui.game,record,match_kind)
		if job.is_empty():job=own.get("active",{})
		if job.is_empty():job=own.get("defense",{})
		var value=job_progress(job)
		if not str(own.get("clock_error","")).is_empty():
			text.text="Мировое время остановлено · "+str(own.get("clock_error",""))
			text.add_theme_color_override("font_color",RED);value=-1.0
		elif own.get("pending_save",false):
			text.text="Ожидает сохранения · результат ещё не подтверждён"
			text.add_theme_color_override("font_color",GOLD);value=-1.0
		elif not job.is_empty():
			text.text=job_caption(job,int(ui.game.time_scale)==0)
			text.add_theme_color_override("font_color",TEAL)
		elif group_locked(ui.game,record,match_kind):
			text.text="Группа занята · ждём завершения операции"
		else:
			box.hide();return
		text.tooltip_text=text.text+" · награды и изменения только по фактическому завершению."
		progress.visible=value>=0.0
		if value>=0.0:progress.value=value*100.0
	refresh.call()
	var timer=Timer.new();timer.wait_time=0.5;timer.timeout.connect(refresh);box.add_child(timer);timer.start()
