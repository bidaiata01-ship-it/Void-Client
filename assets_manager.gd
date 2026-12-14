
extends Node

# ==================================================
# ASSETS MANAGER
# GODOT 4.6.3
# Minecraft Official Assets
# ==================================================

signal status_changed(message: String)
signal progress_changed(progress: float)
signal assets_completed(asset_index: String)
signal assets_failed(message: String)

const ASSETS_BASE_URL = "https://resources.download.minecraft.net/"

const INDEX_FOLDER = "user://minecraft/assets/indexes/"
const OBJECT_FOLDER = "user://minecraft/assets/objects/"

var http: HTTPRequest

var downloading: bool = false
var request_in_progress: bool = false

var stage: String = ""

var current_version: String = ""
var current_index_id: String = ""

var asset_index_data: Dictionary = {}
var asset_objects: Array = []

var current_object_index: int = 0
var current_object_hash: String = ""
var current_object_size: int = 0
var current_object_path: String = ""

var total_objects: int = 0
var completed_objects: int = 0


# ==================================================
# READY
# ==================================================

func _ready() -> void:

	http = HTTPRequest.new()
	http.timeout = 180
	http.download_chunk_size = 65536

	add_child(http)

	http.request_completed.connect(
		_on_request_completed
	)


# ==================================================
# START ASSET DOWNLOAD
# ==================================================

func start_download(version_metadata: Dictionary) -> void:

	if downloading or request_in_progress:
		assets_failed.emit(
            "An asset download is already running."
		)
		return

	if not version_metadata.has("assetIndex"):
		assets_failed.emit(
            "Asset index information is missing."
		)
		return

	var index_info = version_metadata["assetIndex"]

	if typeof(index_info) != TYPE_DICTIONARY:
		assets_failed.emit(
            "Invalid asset index information."
		)
		return

	current_version = str(
		version_metadata.get("id", "")
	)

	current_index_id = str(
		index_info.get("id", "")
	)

	var index_url = str(
		index_info.get("url", "")
	)

	if current_version.is_empty() or current_index_id.is_empty():
		assets_failed.emit("Invalid version or asset index ID.")
		return

	if not index_url.begins_with("https://"):
		assets_failed.emit("Invalid asset index URL.")
		return

	var error = DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path(INDEX_FOLDER)
	)

	if error != OK:
		assets_failed.emit("Could not create asset index folder.")
		return

	error = DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path(OBJECT_FOLDER)
	)

	if error != OK:
		assets_failed.emit("Could not create asset objects folder.")
		return

	downloading = true
	request_in_progress = true
	stage = "index"

	status_changed.emit(
        "Downloading asset index..."
	)

	var request_error = http.request(index_url)

	if request_error != OK:
		_fail("Asset index request failed: " + str(request_error))


# ==================================================
# REQUEST CALLBACK
# ==================================================

func _on_request_completed(
	result: int,
	response_code: int,
	_headers: PackedStringArray,
	body: PackedByteArray
) -> void:

	request_in_progress = false

	if not downloading:
		return

	if result != HTTPRequest.RESULT_SUCCESS:
		_fail("Network error: " + str(result))
		return

	if response_code != 200:
		_fail("HTTP error: " + str(response_code))
		return

	match stage:

		"index":
			_process_asset_index(body)

		"object":
			_process_asset_object(body)

		_:
			_fail("Unknown asset download stage.")


# ==================================================
# PROCESS ASSET INDEX
# ==================================================

func _process_asset_index(body: PackedByteArray) -> void:

	var parsed = JSON.parse_string(
		body.get_string_from_utf8()
	)

	if typeof(parsed) != TYPE_DICTIONARY:
		_fail("Invalid asset index JSON.")
		return

	if not parsed.has("objects"):
		_fail("Asset objects are missing.")
		return

	var objects = parsed["objects"]

	if typeof(objects) != TYPE_DICTIONARY:
		_fail("Invalid asset objects.")
		return

	asset_index_data = parsed
	asset_objects.clear()

	for object_name in objects:

		var object_data = objects[object_name]

		if typeof(object_data) != TYPE_DICTIONARY:
			continue

		var hash = str(
			object_data.get("hash", "")
		)

		var size = int(
			object_data.get("size", -1)
		)

		if not _is_valid_hash(hash) or size < 0:
			_fail("Invalid asset entry.")
			return

		asset_objects.append({
			"name": str(object_name),
			"hash": hash.to_lower(),
			"size": size
		})

	var index_path = (
		INDEX_FOLDER + current_index_id + ".json"
	)

	var file = FileAccess.open(
		index_path,
		FileAccess.WRITE
	)

	if file == null:
		_fail("Could not save asset index.")
		return

	file.store_buffer(body)
	file.close()

	total_objects = asset_objects.size()
	completed_objects = 0
	current_object_index = 0

	status_changed.emit(
		"Asset index loaded. Preparing " +
		str(total_objects) + " assets..."
	)

	stage = "object"

	_download_next_object()


# ==================================================
# DOWNLOAD NEXT OBJECT
# ==================================================

func _download_next_object() -> void:

	if not downloading:
		return

	if current_object_index >= total_objects:

		downloading = false
		stage = ""

		progress_changed.emit(100.0)

		status_changed.emit(
            "All assets downloaded and verified!"
		)

		assets_completed.emit(current_index_id)

		return

	var object_data = asset_objects[current_object_index]

	current_object_index += 1

	current_object_hash = str(
		object_data["hash"]
	)

	current_object_size = int(
		object_data["size"]
	)

	var prefix = current_object_hash.substr(0, 2)

	var object_folder = (
		OBJECT_FOLDER + prefix + "/"
	)

	var absolute_folder = (
		ProjectSettings.globalize_path(object_folder)
	)

	var error = DirAccess.make_dir_recursive_absolute(
		absolute_folder
	)

	if error != OK:
		_fail("Could not create asset object folder.")
		return

	current_object_path = (
		object_folder + current_object_hash
	)

	# Verify an existing asset first.

	if FileAccess.file_exists(current_object_path):

		if verify_asset(current_object_path):
			completed_objects += 1
			_update_progress()
			_download_next_object()
			return

		DirAccess.remove_absolute(
			ProjectSettings.globalize_path(current_object_path)
		)

	var url = (
		ASSETS_BASE_URL +
		prefix + "/" +
		current_object_hash
	)

	status_changed.emit(
		"Downloading asset " +
		str(current_object_index) +
		"/" +
		str(total_objects)
	)

	request_in_progress = true

	var request_error = http.request(url)

	if request_error != OK:
		_fail("Asset request failed: " + str(request_error))


# ==================================================
# PROCESS DOWNLOADED OBJECT
# ==================================================

func _process_asset_object(body: PackedByteArray) -> void:

	if body.size() != current_object_size:
		_fail("Asset size verification failed.")
		return

	var file = FileAccess.open(
		current_object_path,
		FileAccess.WRITE
	)

	if file == null:
		_fail("Could not save asset.")
		return

	file.store_buffer(body)
	file.close()

	if not verify_asset(current_object_path):

		DirAccess.remove_absolute(
			ProjectSettings.globalize_path(current_object_path)
		)

		_fail("Asset SHA-1 verification failed.")
		return

	completed_objects += 1

	_update_progress()

	_download_next_object()


# ==================================================
# VERIFY ASSET
# ==================================================

func verify_asset(path: String) -> bool:

	var file = FileAccess.open(
		path,
		FileAccess.READ
	)

	if file == null:
		return false

	if file.get_length() != current_object_size:
		file.close()
		return false

	var context = HashingContext.new()

	var error = context.start(
		HashingContext.HASH_SHA1
	)

	if error != OK:
		file.close()
		return false

	while file.get_position() < file.get_length():

		var remaining = (
			file.get_length() - file.get_position()
		)

		var amount = mini(65536, remaining)

		var buffer = file.get_buffer(amount)

		if buffer.size() != amount:
			file.close()
			return false

		context.update(buffer)

	file.close()

	var actual_hash = context.finish().hex_encode()

	return actual_hash.to_lower() == current_object_hash


# ==================================================
# HASH VALIDATION
# ==================================================

func _is_valid_hash(hash: String) -> bool:

	if hash.length() != 40:
		return false

	for character in hash.to_lower():

		if not "0123456789abcdef".contains(character):
			return false

	return true


# ==================================================
# PROGRESS
# ==================================================

func _update_progress() -> void:

	if total_objects <= 0:
		progress_changed.emit(100.0)
		return

	var percentage = (
		float(completed_objects) /
		float(total_objects)
	) * 100.0

	progress_changed.emit(
		clampf(percentage, 0.0, 100.0)
	)


# ==================================================
# CANCEL
# ==================================================

func cancel_download() -> void:

	if not downloading:
		return

	if request_in_progress:
		http.cancel_request()

	downloading = false
	request_in_progress = false
	stage = ""

	status_changed.emit(
        "Asset download cancelled."
	)

	assets_failed.emit(
        "Asset download cancelled."
	)


# ==================================================
# ERROR HANDLER
# ==================================================

func _fail(message: String) -> void:

	downloading = false
	request_in_progress = false
	stage = ""

	status_changed.emit(
		"Error: " + message
	)

	assets_failed.emit(message)

	push_warning(
		"Assets Manager: " + message
	)
