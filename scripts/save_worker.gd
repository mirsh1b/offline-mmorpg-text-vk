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
	return _verify_blob(state,temp_absolute)

static func _verify_blob(state:Dictionary,temp_absolute:String)->Dictionary:
	var verify := FileAccess.open_compressed(temp_absolute, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if verify == null or verify.get_length() <= 0:
		return {"ok": false, "error": "Не удалось проверить временное сохранение."}
	# Read back the entire serialized Variant with object decoding disabled.
	# A readable compression header alone does not establish save integrity.
	var decoded:Variant = verify.get_var(false)
	var read_error := verify.get_error()
	var consumed := verify.get_position() == verify.get_length()
	verify = null
	if read_error != OK or not consumed or not decoded is Dictionary or decoded != state:
		return {"ok": false, "error": "Временное сохранение не совпадает с исходными данными."}
	# Hash our unique completed blob on the writer thread. The coordinator
	# compares the previous durable world identity before its atomic rename.
	var digest:=FileAccess.get_sha256(temp_absolute)
	if digest.is_empty():return {"ok":false,"error":"Не удалось подтвердить временное сохранение."}
	return {"ok": true,"sha256":digest}
