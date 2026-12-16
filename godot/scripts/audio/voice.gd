class_name Voice
extends RefCounted
## Reads each step's line aloud with the device voice: Taiwan Mandarin for our side,
## mainland Mandarin for PLA lines. Falls back to subtitles only when no voice is found.

static var _tw := ""
static var _cn := ""
static var _ready := false

static func _pick() -> void:
	_ready = true
	if not DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH):
		return
	var voices: Array = DisplayServer.tts_get_voices()
	for v: Dictionary in voices:
		var lang := String(v.get("language", "")).to_lower().replace("-", "_")
		var id := String(v.get("id", ""))
		if _tw == "" and (lang.begins_with("zh_tw") or lang.begins_with("cmn_tw") or lang.contains("hant")):
			_tw = id
		elif _cn == "" and (lang.begins_with("zh_cn") or lang.begins_with("cmn_cn") or lang.contains("hans")):
			_cn = id
	if _tw == "":
		for v: Dictionary in voices:
			if String(v.get("language", "")).to_lower().begins_with("zh"):
				_tw = String(v.get("id", ""))
				break
	if _cn == "":
		_cn = _tw

static func speak(who: String, text: String, interrupt := true) -> void:
	if not Settings.get_v("voice_on"):
		return
	if not _ready:
		_pick()
	var pla := who.begins_with("共軍") or who.contains("解放軍") or who.contains("火箭軍")
	var id := _cn if pla else _tw
	if id == "":
		return
	var vol := int(clampf(float(Settings.get_v("vol_voice")) * float(Settings.get_v("vol_master")), 0.0, 1.0) * 100.0)
	var clean := text.replace("　", "，").replace("．", "，")
	DisplayServer.tts_speak(clean, id, vol, 1.0, 1.05, 0, interrupt)

static func stop() -> void:
	if DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH):
		DisplayServer.tts_stop()
