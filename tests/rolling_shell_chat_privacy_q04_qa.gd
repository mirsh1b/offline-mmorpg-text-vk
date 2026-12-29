extends "res://tests/post_beta_guild_chat_pending_revoke_qa.gd"
## Retain the existing actual failed-write guild-audience regression; only
## adapt its old «Ответить» selector to today's unchanged «Действия» button
## and add assertions for the new compact presentation. No production edits.

func _row_button(node:Node,body:String)->Button:
	if node is Label and node.is_visible_in_tree() and node.text==body:
		var cursor:Node=node
		while cursor!=ui.center and cursor!=null:
			if cursor is PanelContainer:
				var button:Button=find_button(cursor,"Действия")
				if button!=null:return button
			cursor=cursor.get_parent()
	for child in node.get_children():
		var found:Button=_row_button(child,body)
		if found!=null:return found
	return null

func check(ok:bool,message:String)->bool:
	var base:bool=super.check(ok,message)
	if not base:return false
	if message=="actual previous private context displayed on older full page":
		var c=ui.chat_ui
		return super.check(c.compact_context.text.contains(str(c.selected_context.get("text",""))) and c.compact_context.tooltip_text.is_empty() and c.compact_clear.visible,"new private preview authorized, no raw private native tooltip")
	if message in ["actual pending tab pointer stays original channel and immediately redacts both private caches and body","actual full-only cache triggers immediate revocation before pending tab change","actual first pending compact reveal refused and original private cache redacted; guild workspace untouched"]:
		var c=ui.chat_ui
		return super.check(c.compact_context.text=="Личные сообщения обновятся после сохранения." and c.compact_context.tooltip_text.is_empty() and not c.compact_clear.visible and c.compact_anchor_paragraph==-1 and c.rich.text.is_empty(),"new preview tooltip/clear/anchor and marker all redacted immediately")
	return base
