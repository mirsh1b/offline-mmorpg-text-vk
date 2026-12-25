extends SceneTree
func _initialize()->void:call_deferred("_run")
func _run()->void:
	var game:Node=root.get_node("Game")
	game.set_process(false);game.save_enabled=false
	game.reset_game()
	game.create_character("Вестник",0,"mage","Тест системного чата","f2p",883723)
	game.add_event("Сезон","Настоящая запись тестового сезона.",{"important":true,"context":"season"})
	for i in range(600):game.add_chat("QA NPC","Сообщение %d"%i,"Мир")
	var count:=0;var preserved:=false
	for row in game.chat:
		if row.get("channel","")=="Система":
			count+=1
			if row.get("context","")=="season":preserved=true
	var ok:bool=game.chat.size()==500 and count>0 and count<=20 and preserved
	print("SYSTEM CHAT RETENTION ","PASS" if ok else "FAIL"," rows=",game.chat.size()," system=",count)
	quit(0 if ok else 1)
