extends RefCounted
## Pure file writer. Called with an immutable deep copy for async autosave;
## no scene-tree access, shared actor references, or mutable session state.
static func write_blob(state: Dictionary, temp_absolute: String) -> Dictionary:
	var file := FileAccess.open_compressed(temp_absolute, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if file == null:
		return {"ok": false, "error": "Не удалось открыть временное сохранение (%s)." % FileAccess.get_open_error()}
	file.store_var(state, false)
	file.flush()
	var error := file.get_error()
	file = null
	if error != OK:
		return {"ok": false, "error": "Ошибка записи (%s)." % error}
	var verify := FileAccess.open_compressed(temp_absolute, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if verify == null or verify.get_length() <= 0:
		return {"ok": false, "error": "Не удалось проверить временное сохранение."}
	verify = null
	return {"ok": true}
