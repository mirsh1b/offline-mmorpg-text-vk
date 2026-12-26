extends SceneTree

# Regression for real profile/back button hit-testing on the production scene.
# No world ticking, no writes. History records in the two history scenarios
# are explicit in-memory fixtures, not claimed as generated combat outcomes.
var ui:Control
var game:Node
var failures:int=0
var checks:int=0
var gui_clicks:int=0
var viewport_label:String=""

func _initialize()->void:
	call_deferred("run")

func check(ok:bool,label:String,detail:Variant="")->bool:
	checks+=1
	if not ok:failures+=1
	print("CHECK ","PASS" if ok else "FAIL"," ",viewport_label," ",label," | ",detail)
	return ok

func frames(count:int=3)->void:
	for i in count:await process_frame

func descendants(n:Node)->Array:
	var out:Array=[]
	for c in n.get_children():
		out.append(c)
		out.append_array(descendants(c))
	return out

func button(n:Node,title:String)->Button:
	for c in descendants(n):
		if c is Button and c.text==title and c.is_visible_in_tree():return c
	return null

func input(n:Node,hint:String)->LineEdit:
	for c in descendants(n):
		if c is LineEdit and c.placeholder_text==hint and c.is_visible_in_tree():return c
	return null

func press(b:Button,label:String)->bool:
	if not check(is_instance_valid(b) and b.is_visible_in_tree() and not b.disabled,"actionable "+label):return false
	if ui.center.is_ancestor_of(b):
		ui.center_scroll.ensure_control_visible(b)
		await frames(2)
	if not check(is_instance_valid(b),"live "+label):return false
	var receipt=[0]
	b.pressed.connect(func():receipt[0]+=1,CONNECT_ONE_SHOT)
	var pos:Vector2=b.get_global_rect().get_center()
	var caption:String=b.text
	var motion=InputEventMouseMotion.new()
	motion.position=pos;motion.global_position=pos
	root.push_input(motion,true)
	await frames(1)
	for down in [true,false]:
		var event=InputEventMouseButton.new()
		event.button_index=MOUSE_BUTTON_LEFT;event.pressed=down;event.position=pos;event.global_position=pos
		root.push_input(event,true)
		await frames(1)
	await frames(2)
	if receipt[0]==1:
		gui_clicks+=1
		print("GUI_CLICK ",viewport_label," | ",label," | ",caption," | ",pos," -> ",ui.current_tab," actor=",ui.selected_profile," origin=",ui.profile_return)
	return check(receipt[0]==1,"one real GUI dispatch "+label,receipt[0])

func click(title:String,label:String="")->bool:
	return await press(button(ui.center,title),title if label.is_empty() else label)

func nav(tab:String)->void:
	await press(ui.nav_buttons.get(tab),"nav "+tab)
	check(ui.current_tab==tab,"nav route "+tab,ui.current_tab)

func rank_actor(a:Dictionary)->bool:
	await nav("ranking")
	if ui.ranking_portraits:await click("Таблица")
	var q=input(ui.center,"Поиск по нику")
	if not check(q!=null,"rank search field"):return false
	q.text=str(a.nick)
	await click("Найти")
	for row in descendants(ui.center):
		if row.has_meta("rank_actor_id") and row.get_meta("rank_actor_id")==a.id:
			await press(button(row,"Профиль"),"exact ranking actor "+str(a.id))
			return check(ui.current_tab=="profile" and ui.selected_profile==str(a.id) and ui.profile_return=="ranking","rank profile identity and origin",[ui.current_tab,ui.selected_profile,ui.profile_return])
	return check(false,"exact ranking actor missing",a.id)

func history()->void:
	await click("История боёв")
	await click("Вся история игрока")

func header_back(expected:String,label:String)->void:
	# Production profile header is the first child row, with its back button
	# as the first button. Read and click the actual displayed caption even on
	# baseline, so a wrong label cannot mask a wrong final destination.
	var head=ui.center.get_child(0)
	var back:Button=null
	for c in descendants(head):
		if c is Button and c.text.begins_with("‹ "):
			back=c;break
	var caption:String=back.text if back!=null else "<missing>"
	check(caption==expected,"header caption "+label,caption+" != "+expected)
	await press(back,"FINAL BACK "+label)

func expect_rank(a:Dictionary,label:String)->void:
	await header_back("‹ Рейтинг",label)
	var result=ui.current_tab
	check(result=="ranking","final route returns to ranking "+label,result)
	check(ui.ranking_query==str(a.nick) and ui.ranking_page==0,"ranking query and page retained "+label,[ui.ranking_query,ui.ranking_page])
	# Confirm actual original search result survived, not only variables.
	if ui.current_tab=="ranking":
		var found=false
		for c in descendants(ui.center):
			if c.has_meta("rank_actor_id") and c.get_meta("rank_actor_id")==a.id:found=true
		check(found,"rank actor remains visible "+label,a.id)

func test_rank_subviews(a:Dictionary)->void:
	if not await rank_actor(a):return
	await history()
	check(ui.current_tab=="history" and ui.history_actor_id==str(a.id),"history same actor",ui.history_actor_id)
	await click("Арена","history filter")
	await click("Профиль","history owner header returns")
	check(ui.current_tab=="profile" and ui.selected_profile==str(a.id),"return from history same actor",ui.selected_profile)
	await expect_rank(a,"ranking-history")
	if not await rank_actor(a):return
	await click("Статистика боёв")
	check(ui.current_tab=="stats" and ui.stats_actor_id==str(a.id),"stats same actor",ui.stats_actor_id)
	await click("‹ Профиль","stats owner header returns")
	check(ui.current_tab=="profile" and ui.selected_profile==str(a.id),"return from stats same actor",ui.selected_profile)
	await expect_rank(a,"ranking-stats")
	if not await rank_actor(a):return
	await history()
	await click("Профиль","combined history return")
	await click("Статистика боёв")
	await click("‹ Профиль","combined stats return")
	await expect_rank(a,"ranking-history-stats")
	# Explicit top navigation must discard any stale detail context.
	if not await rank_actor(a):return
	await history()
	await nav("ranking")
	if not await rank_actor(a):return
	await expect_rank(a,"new explicit rank entry")

func test_independent_history(a:Dictionary)->void:
	await nav("arena")
	await click("Все сражения арены")
	check(ui.current_tab=="history" and ui.history_actor_id=="player" and ui.history_filter=="arena","direct arena history",ui.history_actor_id)
	# Top header returns self to Hero. The second Profile is the actual
	# opponent link from the intentionally injected, labeled fixture.
	var opponent_buttons:Array=[]
	for c in descendants(ui.center):
		if c is Button and c.text=="Профиль":opponent_buttons.append(c)
	if not check(opponent_buttons.size()>=2,"independent history opponent link",opponent_buttons.size()):return
	await press(opponent_buttons[1],"independent history opponent")
	check(ui.current_tab=="profile" and ui.selected_profile==str(a.id),"opponent from history profile",ui.selected_profile)
	await click("Статистика боёв")
	await click("‹ Профиль")
	await header_back("‹ История","external-player-history origin")
	check(ui.current_tab=="history" and ui.history_actor_id=="player" and ui.history_filter=="arena","returns original independent player history",[ui.current_tab,ui.history_actor_id,ui.history_filter])
	if ui.current_tab=="history":
		await click("Профиль","own history header")
		check(ui.current_tab=="hero","self profile still goes to hero",ui.current_tab)

func test_nested_history(a:Dictionary,b:Dictionary)->void:
	if not await rank_actor(a):return
	await history()
	await click("Арена","outer history filter")
	var opponents:Array=[]
	for c in descendants(ui.center):
		if c is Button and c.text=="Профиль":opponents.append(c)
	if not check(opponents.size()>=2,"nested actor history opponent link",opponents.size()):return
	await press(opponents[1],"open other actor from history")
	check(ui.current_tab=="profile" and ui.selected_profile==str(b.id),"nested opponent profile identity",ui.selected_profile)
	await history()
	await click("Профиль","nested opponent history owner")
	await header_back("‹ История","nested returns outer actor history")
	check(ui.current_tab=="history" and ui.history_actor_id==str(a.id) and ui.history_filter=="arena","outer history actor and filter restored",[ui.current_tab,ui.history_actor_id,ui.history_filter])
	if ui.current_tab=="history" and ui.history_actor_id==str(a.id):
		await click("Профиль","outer history owner")
		check(ui.current_tab=="profile" and ui.selected_profile==str(a.id),"outer actor profile restored",ui.selected_profile)
		await expect_rank(a,"nested other actor full path")

func test_guild_origin()->void:
	await nav("guilds")
	var guild_button:Button=null
	for c in descendants(ui.center):
		if c is Button and c.has_meta("guild_profile_id"):
			guild_button=c;break
	if not check(guild_button!=null,"public guild link"):return
	var guild_id:String=str(guild_button.get_meta("guild_profile_id"))
	await press(guild_button,"public guild "+guild_id)
	var member:Button=null
	for c in descendants(ui.center):
		if c is Button and c.has_meta("guild_public_actor_id") and c.get_meta("guild_public_actor_id")!="player":
			member=c;break
	if not check(member!=null,"public guild NPC member"):return
	var actor_id:String=str(member.get_meta("guild_public_actor_id"))
	await press(member,"public guild member "+actor_id)
	check(ui.current_tab=="profile" and ui.selected_profile==actor_id and ui.profile_section=="gear","guild member opens correct equipment profile",[ui.selected_profile,ui.profile_section])
	await click("Статистика боёв")
	await click("‹ Профиль")
	check(ui.profile_section=="gear","original equipment section preserved",ui.profile_section)
	await header_back("‹ Гильдии","public guild member via stats")
	check(ui.current_tab=="guilds" and ui.guild_ui.public_guild_id==guild_id,"same public guild restored",[ui.current_tab,ui.guild_ui.public_guild_id])
	if ui.current_tab=="guilds":await click("‹ Реестр")

func test_direct_stats(a:Dictionary)->void:
	# Stats router can be entered independently of profile (e.g. scoreboard).
	# Use production router with explicit actor and then real header clicks.
	ui.stats_actor_id=str(a.id)
	ui._go("stats")
	await frames()
	await click("‹ Профиль","direct stats opens profile")
	check(ui.current_tab=="profile" and ui.selected_profile==str(a.id) and ui.profile_return=="stats","legitimate direct stats origin",[ui.current_tab,ui.profile_return])
	await header_back("‹ Статистика","direct stats back")
	check(ui.current_tab=="stats" and ui.stats_actor_id==str(a.id),"direct stats stays selectable",[ui.current_tab,ui.stats_actor_id])

func run()->void:
	game=root.get_node("Game")
	game.save_enabled=false
	game.save_path="user://slot04_profile_navigation_never_written.save"
	game.set_speed(0)
	ui=load("res://scenes/main.tscn").instantiate()
	root.add_child(ui)
	await frames()
	game.create_character("Тестовый Странник",2,"warrior","Рубеж Регрессия Навигации","f2p",5193781)
	game.set_speed(0)
	await frames()
	if not check(game.npcs.size()==1000,"real complete world",game.npcs.size()):quit(2);return
	var a:Dictionary=game.npcs[999]
	var b:Dictionary=game.npcs[998]
	# Explicit fixture for the two historical opponent links, isolated from
	# persistent saves and unrelated combat/economy rules.
	game.player["history"]=[{"kind":"arena","won":true,"opponent_id":str(a.id),"opponent_nick":str(a.nick),"time":0.0,"rating_delta":0}]
	a["history"]=[{"kind":"arena","won":true,"opponent_id":str(b.id),"opponent_nick":str(b.nick),"time":0.0,"rating_delta":0}]
	print("FIXTURE in-memory history links player->",a.id,"->",b.id,"; no world advance")
	for res in [Vector2i(1920,1080),Vector2i(2560,1440)]:
		root.size=res
		viewport_label="%dx%d"%[res.x,res.y]
		await frames()
		print("GEOMETRY requested=",res," window=",root.size," logical_UI=",ui.size," stretch=",root.content_scale_size," driver=",DisplayServer.get_name())
		await test_rank_subviews(a)
		await test_independent_history(a)
		await test_nested_history(a,b)
		await test_guild_origin()
		await nav("ranking")
		await test_direct_stats(a)
		check(game.time_min==0 and game.time_scale==0,"world stayed paused",[game.time_min,game.time_scale])
	check(not FileAccess.file_exists(game.save_path),"no save file created")
	print("PROFILE_NAVIGATION ","PASS" if failures==0 else "FAIL"," checks=",checks," failures=",failures," actual_gui_clicks=",gui_clicks," signal_fallback=0 world_minutes=",game.time_min)
	quit(0 if failures==0 else 1)
