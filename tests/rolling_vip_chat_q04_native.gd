extends "res://tests/rolling_shell_chat_context_q04_native.gd"
## Same natural 10-minute NPC world and actual full/compact mouse routes;
## additionally verify the corrected VIP context offers its real action,
## never the false congratulations for nonexistent loot.
var vip_checks:int=0

func check_selected(msg:Dictionary,visible:bool)->void:
	super.check_selected(msg,visible)
	if msg.get("context",{}).get("kind")!="vip":return
	vip_checks+=1
	var options:Array=ui.chat_ui._options()
	check(options.any(func(r):return r.get("id")=="vip") and not options.any(func(r):return r.get("id")=="loot"),"real selected VIP context has virtual-donation discussion, no false find")
	var parent:Control=ui.chat_ui.quick if visible else ui.center
	check(find_button(parent,"Обсудить виртуальный донат")!=null and find_button(parent,"Поздравить с находкой")==null,"actual native action corresponds to real VIP promotion")
	print("VIP_NATIVE_SOURCE ",msg.get("nick")," : ",msg.get("text"))

func check(ok:bool,message:String)->bool:
	var result:bool=super.check(ok,message)
	if message=="six actual native screenshots":
		return super.check(vip_checks>=2,"actual VIP source verified in both native resolutions") and result
	return result
