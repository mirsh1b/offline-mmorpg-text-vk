extends RefCounted
const Security=preload("res://updater/update_security.gd")
const Storage=preload("res://updater/update_storage.gd")
const CONNECT_TIMEOUT_MS:int=20000
const IDLE_TIMEOUT_MS:int=30000
const TOTAL_TIMEOUT_MS:int=1800000

static func _bad(message:String,network_error:bool=true)->Dictionary:
	return {"ok":false,"error":message,"network_error":network_error}

static func _cancelled_result()->Dictionary:
	return {"ok":false,"canceled":true,"error":"Операция отменена.","network_error":false}

static func _header_values(headers:PackedStringArray,key:String)->Array[String]:
	var values:Array[String]=[]
	for line in headers:
		var colon:int=line.find(":")
		if colon>0 and line.substr(0,colon).strip_edges().to_lower()==key:
			values.append(line.substr(colon+1).strip_edges())
	return values

static func _proxy_endpoint(value:String)->Dictionary:
	# An OS-configured HTTP CONNECT proxy is optional; still verify TLS to
	# exactly the allowed GitHub hostname. Never accept proxy credentials or
	# read/emit secrets. No URL/manifest field can choose this proxy.
	if not value.begins_with("http://"):return {}
	var authority:String=value.substr(7).trim_suffix("/")
	if authority.contains("/") or authority.contains("@") or authority.contains("?") or authority.contains("#"):return {}
	var parts:PackedStringArray=authority.split(":",true)
	if parts.size()!=2 or not Security._chars_only(parts[0],"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-") or not Security._numeric(parts[1]):return {}
	var port:int=parts[1].to_int()
	if port<1 or port>65535:return {}
	return {"host":parts[0],"port":port}

static func _configured_proxy()->Dictionary:
	var value:String=OS.get_environment("HTTPS_PROXY")
	if value.is_empty():value=OS.get_environment("https_proxy")
	return _proxy_endpoint(value)

static func _trusted_tls()->TLSOptions:
	# Use the platform's installed CA store if available, otherwise Godot's
	# default trusted certificates. Never disable verification or accept a
	# downloaded certificate; TLSOptions pins verification to the request host.
	var roots:String=OS.get_system_ca_certificates()
	if not roots.is_empty():
		var chain:=X509Certificate.new()
		if chain.load_from_string(roots)==OK:return TLSOptions.client(chain)
	return TLSOptions.client()

static func _done(client:HTTPClient,result:Dictionary,file:FileAccess=null)->Dictionary:
	if file!=null:file.close()
	client.close()
	return result

static func transfer(owner:Node,url:String,kind:String,root:String,expected:int,cancelled:Callable,progress:Callable)->Dictionary:
	# HTTPClient is polled on frame ticks so UI remains responsive. Unlike an
	# implicit HTTP redirect, every hop is inspected before the next TLS call.
	if not Security.initial_url_allowed(url,kind):return _bad("Ссылка обновления не разрешена.",false)
	var manifest:bool=kind=="manifest"
	var limit:int=Security.MAX_MANIFEST if manifest else expected
	if not manifest and (Security.size_value(expected)<0 or not Storage._work_safe(root,kind)):return _bad("Неверные размер или путь загрузки.",false)
	var downloaded:int=0
	var overall_start:int=Time.get_ticks_msec()
	for _hop in range(Security.MAX_REDIRECTS+1):
		if cancelled.call():return _cancelled_result()
		var parts:Dictionary=Security.split_https(url)
		if parts.is_empty():return _bad("Небезопасный адрес обновления.",false)
		var client:=HTTPClient.new()
		client.read_chunk_size=262144
		var proxy:Dictionary=_configured_proxy()
		if not proxy.is_empty():client.set_https_proxy(proxy["host"],proxy["port"])
		var connect_error:Error=client.connect_to_host(str(parts["host"]),443,_trusted_tls())
		if connect_error!=OK:return _done(client,_bad("Не удалось подключиться к серверу обновлений."))
		var started:int=Time.get_ticks_msec()
		while client.get_status() in [HTTPClient.STATUS_RESOLVING,HTTPClient.STATUS_CONNECTING]:
			if cancelled.call():return _done(client,_cancelled_result())
			if Time.get_ticks_msec()-started>CONNECT_TIMEOUT_MS:return _done(client,_bad("Время подключения к серверу истекло."))
			client.poll()
			await owner.get_tree().process_frame
		if client.get_status()!=HTTPClient.STATUS_CONNECTED:return _done(client,_bad("Не удалось установить защищённое соединение."))
		var headers:PackedStringArray=["User-Agent: RubezhLauncher","Accept: application/json, application/octet-stream, */*","Accept-Encoding: identity"]
		if client.request(HTTPClient.METHOD_GET,str(parts["target"]),headers)!=OK:return _done(client,_bad("Не удалось отправить запрос обновления."))
		started=Time.get_ticks_msec()
		while client.get_status()==HTTPClient.STATUS_REQUESTING:
			if cancelled.call():return _done(client,_cancelled_result())
			if Time.get_ticks_msec()-started>IDLE_TIMEOUT_MS:return _done(client,_bad("Сервер обновлений не ответил вовремя."))
			client.poll()
			await owner.get_tree().process_frame
		if not client.has_response():return _done(client,_bad("Соединение прервано до ответа сервера."))
		var status:int=client.get_response_code()
		var response_headers:PackedStringArray=client.get_response_headers()
		if status in [301,302,303,307,308]:
			var locations:Array[String]=_header_values(response_headers,"location")
			if locations.size()!=1:return _done(client,_bad("Неоднозначное перенаправление обновления.",false))
			var next:String=Security.redirect_url(url,locations[0],kind)
			client.close()
			if next.is_empty():return _bad("Сервер перенаправил загрузку на неразрешенный адрес.",false)
			url=next
			continue
		if status!=200:return _done(client,_bad("Сервер обновлений вернул HTTP %d."%status,status>=500 or status==429))
		var encodings:Array[String]=_header_values(response_headers,"content-encoding")
		if encodings.size()>1 or (encodings.size()==1 and encodings[0].to_lower()!="identity"):
			return _done(client,_bad("Неожиданное кодирование файла обновления.",false))
		var lengths:Array[String]=_header_values(response_headers,"content-length")
		if lengths.size()>1:return _done(client,_bad("Неоднозначный размер ответа.",false))
		var length:int=client.get_response_body_length()
		if length>limit or (not manifest and length>=0 and length!=expected):return _done(client,_bad("Размер ответа не совпал с манифестом или превышает предел.",false))
		var file:FileAccess=null
		var body:PackedByteArray=[]
		if not manifest:
			# Recheck fixed staging paths after network I/O; never open a link.
			if not Storage._work_safe(root,kind):return _done(client,_bad("Временный путь перестал быть безопасным.",false))
			file=FileAccess.open(Storage.stage_path(root,kind),FileAccess.WRITE)
			if file==null:return _done(client,_bad("Нет доступа для записи обновления рядом с лаунчером.",false))
		downloaded=0
		var total:int=length if manifest and length>=0 else (0 if manifest else expected)
		progress.call(downloaded,total)
		var last_bytes:int=Time.get_ticks_msec()
		while client.get_status()==HTTPClient.STATUS_BODY:
			if cancelled.call():return _done(client,_cancelled_result(),file)
			var now:int=Time.get_ticks_msec()
			if now-last_bytes>IDLE_TIMEOUT_MS or now-overall_start>TOTAL_TIMEOUT_MS:return _done(client,_bad("Загрузка прервана по времени ожидания."),file)
			client.poll()
			var chunk:PackedByteArray=client.read_response_body_chunk()
			if not chunk.is_empty():
				downloaded+=chunk.size()
				if downloaded>limit:return _done(client,_bad("Загрузка превысила допустимый размер.",false),file)
				if manifest:body.append_array(chunk)
				else:
					file.store_buffer(chunk)
					if file.get_error()!=OK:return _done(client,_bad("Не удалось записать файл обновления.",false),file)
				last_bytes=now
				progress.call(downloaded,total)
			await owner.get_tree().process_frame
		if cancelled.call():return _done(client,_cancelled_result(),file)
		if downloaded<=0 or (length>=0 and downloaded!=length) or (not manifest and downloaded!=expected):
			return _done(client,_bad("Соединение оборвалось: получены не все байты файла."),file)
		if client.get_status() not in [HTTPClient.STATUS_CONNECTED,HTTPClient.STATUS_DISCONNECTED]:return _done(client,_bad("Ошибка соединения при завершении загрузки."),file)
		if file!=null:
			file.flush()
			if file.get_error()!=OK:return _done(client,_bad("Ошибка записи временного файла.",false),file)
		progress.call(downloaded,total)
		return _done(client,{"ok":true,"body":body,"bytes":downloaded},file)
	return _bad("Слишком много перенаправлений от сервера.",false)
