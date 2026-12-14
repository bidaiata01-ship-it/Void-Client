
extends Node

# ==================================================
# DOWNLOAD MANAGER
# GODOT 4.6.3
# ==================================================

signal download_status_changed(message: String)
signal download_progress_changed(progress: float)
signal download_completed(version: String)
signal download_failed(message: String)

# ==================================================
# VARIABLES
# ==================================================

var request: HTTPRequest

var downloading: bool = false
var request_in_progress: bool = false
var stage: String = ""

var current_version: String = ""
var current_path: String = ""
var expected_sha1: String = ""


# ==================================================
# READY
# ==================================================

func _ready() -> void:

	request = HTTPRequest.new()
	request.timeout = 180
	request.download_chunk_size = 65536

	add_child(request)

	request.request_completed.connect(
		_on_request_completed
	)


# ==================================================
# START DOWNLOAD
# ==================================================

func download_version(version_data: Dictionary) -> void:

	if request_in_progress or downloading or stage != "":
		download_failed.emit("A download is already running.")
		return

	current_version = str(
		version_data.get("id", "")
	)

	if current_version.is_empty():
		_fail("Invalid Minecraft version.")
		return

	var metadata_url = str(
		version_data.get("url", "")
	)

	if not metadata_url.begins_with("https://"):
		_fail("Invalid metadata URL.")
		return

	var folder = (
		"user://minecraft/versions/" + current_version
	)

	var absolute_folder = (
		ProjectSettings.globalize_path(folder)
	)

	var dir_error = DirAccess.make_dir_recursive_absolute(
		absolute_folder
	)

	if dir_error != OK:
		_fail("Could not create Minecraft folder.")
		return

	stage = "metadata"
	request_in_progress = true

	download_progress_changed.emit(0.0)

	download_status_changed.emit(
        "Downloading version information..."
	)

	var error = request.request(metadata_url)

	if error != OK:
		_fail("Metadata request error: " + str(error))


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

	if result != HTTPRequest.RESULT_SUCCESS:
		_fail("Network request failed: " + str(result))
		return

	if response_code != 200:
		_fail("HTTP server error: " + str(response_code))
		return

	match stage:

		"metadata":
			_process_metadata(body)

		"client":
			_process_client(body)

		_:
			_fail("Unknown download stage.")


# ==================================================
# PROCESS METADATA
# ==================================================

func _process_metadata(body: PackedByteArray) -> void:

	var data = JSON.parse_string(
		body.get_string_from_utf8()
	)

	if typeof(data) != TYPE_DICTIONARY:
		_fail("Invalid version metadata.")
		return

	if not data.has("downloads"):
		_fail("Download information is missing.")
		return

	var downloads_data = data["downloads"]

	if typeof(downloads_data) != TYPE_DICTIONARY:
		_fail("Invalid downloads information.")
		return

	if not downloads_data.has("client"):
		_fail("Minecraft client is unavailable.")
		return

	var client_data = downloads_data["client"]

	if typeof(client_data) != TYPE_DICTIONARY:
		_fail("Invalid client information.")
		return

	var client_url = str(
		client_data.get("url", "")
	)

	expected_sha1 = str(
		client_data.get("sha1", "")
	)

	if not client_url.begins_with("https://"):
		_fail("Invalid client URL.")
		return

	if expected_sha1.length() != 40:
		_fail("Invalid SHA-1 information.")
		return

	var folder = (
		"user://minecraft/versions/" + current_version
	)

	# Save metadata JSON

	var metadata_path = (
		folder + "/" + current_version + ".json"
	)

	var metadata_file = FileAccess.open(
		metadata_path,
		FileAccess.WRITE
	)

	if metadata_file == null:
		_fail("Could not save metadata.")
		return

	metadata_file.store_string(
		JSON.stringify(data, "\t")
	)

	metadata_file.close()

	# Prepare client download

	current_path = (
		folder + "/" + current_version + ".jar"
	)

	stage = "client"
	downloading = true
	request_in_progress = true

	download_progress_changed.emit(0.0)

	download_status_changed.emit(
        "Downloading Minecraft client..."
	)

	var error = request.request(
		client_url
	)

	if error != OK:
		_fail("Client download error: " + str(error))


# ==================================================
# PROCESS CLIENT
# ==================================================

func _process_client(body: PackedByteArray) -> void:

	downloading = false

	download_status_changed.emit(
        "Saving Minecraft client..."
	)

	if not save_client_file(body):
		_fail("Could not save client JAR.")
		return

	_verify_client()


# ==================================================
# SAVE CLIENT FILE
# ==================================================

func save_client_file(body: PackedByteArray) -> bool:

	var file = FileAccess.open(
		current_path,
		FileAccess.WRITE
	)

	if file == null:
		return false

	file.store_buffer(body)

	file.close()

	return true


# ==================================================
# DOWNLOAD PROGRESS
# ==================================================

func _process(_delta: float) -> void:

	if not downloading:
		return

	if not is_instance_valid(request):
		return

	var total = request.get_body_size()

	var received = request.get_downloaded_bytes()

	if total > 0:

		var progress = (
			float(received) / float(total)
		) * 100.0

		download_progress_changed.emit(
			clampf(progress, 0.0, 100.0)
		)


# ==================================================
# VERIFY CLIENT
# ==================================================

func _verify_client() -> void:

	downloading = false

	download_status_changed.emit(
        "Verifying downloaded file..."
	)

	var actual_sha1 = calculate_sha1(
		current_path
	)

	if actual_sha1.is_empty():

		_remove_downloaded_file()

		_fail("Could not calculate SHA-1.")

		return

	if actual_sha1.to_lower() != expected_sha1.to_lower():

		_remove_downloaded_file()

		_fail("SHA-1 verification failed. File removed.")

		return

	stage = ""

	download_progress_changed.emit(100.0)

	download_status_changed.emit(
		"Minecraft " + current_version +
        " downloaded and verified successfully!"
	)

	download_completed.emit(
		current_version
	)


# ==================================================
# SHA-1 CALCULATION
# ==================================================

func calculate_sha1(path: String) -> String:

	var file = FileAccess.open(
		path,
		FileAccess.READ
	)

	if file == null:
		return ""

	var context = HashingContext.new()

	var error = context.start(
		HashingContext.HASH_SHA1
	)

	if error != OK:
		file.close()
		return ""

	while file.get_position() < file.get_length():

		var remaining = (
			file.get_length() - file.get_position()
		)

		var amount = mini(
			65536,
			remaining
		)

		var buffer = file.get_buffer(amount)

		if buffer.size() != amount:
			file.close()
			return ""

		context.update(buffer)

	file.close()

	return context.finish().hex_encode()


# ==================================================
# REMOVE INVALID FILE
# ==================================================

func _remove_downloaded_file() -> void:

	var absolute_path = (
		ProjectSettings.globalize_path(current_path)
	)

	if FileAccess.file_exists(current_path):

		DirAccess.remove_absolute(
			absolute_path
		)


# ==================================================
# ERROR HANDLER
# ==================================================

func _fail(message: String) -> void:

	downloading = false
	request_in_progress = false
	stage = ""

	download_status_changed.emit(
		"Error: " + message
	)

	download_failed.emit(message)

	push_warning(
		"Download Manager: " + message
	)


# ==================================================
# CANCEL DOWNLOAD
# ==================================================

func cancel_download() -> void:

	if not request_in_progress:
		return

	request.cancel_request()

	downloading = false
	request_in_progress = false
	stage = ""

	download_progress_changed.emit(0.0)

	download_status_changed.emit(
        "Download cancelled."
	)

	download_failed.emit(
        "Download cancelled by user."
	)
