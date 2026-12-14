
extends Node

signal versions_loaded
signal versions_failed(message)

const MANIFEST_URL = "https://piston-meta.mojang.com/mc/game/version_manifest_v2.json"

var request: HTTPRequest
var download_manager
var version_entries: Array = []

var latest_release := ""
var latest_snapshot := ""


func _ready():
	request = HTTPRequest.new()
	request.timeout = 30
	add_child(request)

	request.request_completed.connect(_on_request_completed)


func setup(manager):
	download_manager = manager


func fetch_versions():
	if request.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return

	var error = request.request(MANIFEST_URL)

	if error != OK:
		versions_failed.emit("Request error: " + str(error))


func _on_request_completed(result, response_code, _headers, body):
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		versions_failed.emit("Could not connect to Mojang.")
		return

	var data = JSON.parse_string(body.get_string_from_utf8())

	if typeof(data) != TYPE_DICTIONARY:
		versions_failed.emit("Invalid manifest.")
		return

	if not data.has("versions") or not data.has("latest"):
		versions_failed.emit("Incomplete manifest.")
		return

	version_entries = data["versions"]
	latest_release = str(data["latest"]["release"])
	latest_snapshot = str(data["latest"]["snapshot"])

	versions_loaded.emit()


func get_versions(type: String) -> Array:
	var result: Array = []

	for entry in version_entries:
		if entry.get("type", "") == type:
			result.append(str(entry.get("id", "")))

	return result


func get_version_data(version_id: String) -> Dictionary:
	for entry in version_entries:
		if str(entry.get("id", "")) == version_id:
			return entry

	return {}
