
extends Node

# ==================================================
# LIBRARY MANAGER
# GODOT 4.6.3
# Windows x64
# ==================================================

signal status_changed(message: String)
signal progress_changed(progress: float)
signal libraries_completed
signal libraries_failed(message: String)

const LIBRARY_FOLDER = "user://minecraft/libraries/"

var http: HTTPRequest

var libraries: Array = []
var current_index: int = 0

var downloading: bool = false
var current_path: String = ""
var current_sha1: String = ""

var current_version: String = ""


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
# START
# ==================================================

func start_download(version_metadata: Dictionary) -> void:

	if downloading:
		libraries_failed.emit(
            "A library download is already running."
		)
		return

	if not version_metadata.has("libraries"):
		libraries_failed.emit(
            "Library information is missing."
		)
		return

	libraries = version_metadata["libraries"]

	if typeof(libraries) != TYPE_ARRAY:
		libraries_failed.emit(
            "Invalid library information."
		)
		return

	current_version = str(
		version_metadata.get("id", "")
	)

	current_index = 0
	downloading = true

	status_changed.emit(
        "Preparing Minecraft libraries..."
	)

	download_next()


# ==================================================
# CHECK LIBRARY RULES
# ==================================================

func is_library_allowed(library: Dictionary) -> bool:

	if not library.has("rules"):
		return true

	var allowed = false

	for rule in library["rules"]:

		var action = str(rule.get("action", "allow"))

		if action == "allow":
			allowed = true

		elif action == "disallow":
			allowed = false

		if rule.has("os"):

			var os_rule = rule["os"]

			var os_name = str(
				os_rule.get("name", "")
			)

			if os_name == "windows":
				if action == "allow":
					allowed = true
				elif action == "disallow":
					allowed = false
			elif os_name != "":
				if action == "allow":
					allowed = false

	return allowed


# ==================================================
# DOWNLOAD NEXT LIBRARY
# ==================================================

func download_next() -> void:

	if not downloading:
		return

	if current_index >= libraries.size():

		downloading = false

		progress_changed.emit(100.0)

		status_changed.emit(
            "All libraries processed successfully!"
		)

		libraries_completed.emit()

		return

	var library = libraries[current_index]

	current_index += 1

	if typeof(library) != TYPE_DICTIONARY:
		download_next()
		return

	if not is_library_allowed(library):
		download_next()
		return

	var downloads = library.get("downloads", {})

	if typeof(downloads) != TYPE_DICTIONARY:
		download_next()
		return

	var artifact = downloads.get("artifact", {})

	if typeof(artifact) != TYPE_DICTIONARY:
		download_next()
		return

	var url = str(artifact.get("url", ""))
	var relative_path = str(artifact.get("path", ""))

	current_sha1 = str(artifact.get("sha1", ""))

	if not url.begins_with("https://"):
		download_next()
		return

	if relative_path.is_empty():
		download_next()
		return

	if relative_path.contains("..") or relative_path.begins_with("/"):
		_fail("Invalid library path.")
		return

	current_path = (
		LIBRARY_FOLDER + relative_path
	)

	var absolute_path = (
		ProjectSettings.globalize_path(current_path)
	)

	var directory = absolute_path.get_base_dir()

	var error = DirAccess.make_dir_recursive_absolute(
		directory
	)

	if error != OK:
		_fail("Could not create library directory.")
		return

	if FileAccess.file_exists(current_path):

		if verify_file(current_path, current_sha1):
			update_progress()
			download_next()
			return

	status_changed.emit(
		"Downloading library " +
		str(current_index) + "/" +
		str(libraries.size())
	)

	var request_error = http.request(
		url
	)

	if request_error != OK:
		_fail("Library request failed: " + str(request_error))


# ==================================================
# REQUEST COMPLETED
# ==================================================

func _on_request_completed(
	result: int,
	response_code: int,
	_headers: PackedStringArray,
	body: PackedByteArray
) -> void:

	if not downloading:
		return

	if result != HTTPRequest.RESULT_SUCCESS:
		_fail("Network error while downloading library.")
		return

	if response_code != 200:
		_fail("Library server returned HTTP " + str(response_code))
		return

	var file = FileAccess.open(
		current_path,
		FileAccess.WRITE
	)

	if file == null:
		_fail("Could not save library.")
		return

	file.store_buffer(body)
	file.close()

	if not verify_file(current_path, current_sha1):

		DirAccess.remove_absolute(
			ProjectSettings.globalize_path(current_path)
		)

		_fail("Library SHA-1 verification failed.")
		return

	update_progress()

	download_next()


# ==================================================
# VERIFY FILE
# ==================================================

func verify_file(path: String, expected_hash: String) -> bool:

	if expected_hash.is_empty():
		return false

	var file = FileAccess.open(
		path,
		FileAccess.READ
	)

	if file == null:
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

	return actual_hash.to_lower() == expected_hash.to_lower()


# ==================================================
# PROGRESS
# ==================================================

func update_progress() -> void:

	if libraries.is_empty():
		return

	var percentage = (
		float(current_index) /
		float(libraries.size())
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

	http.cancel_request()

	downloading = false

	status_changed.emit(
        "Library download cancelled."
	)

	libraries_failed.emit(
        "Download cancelled."
	)


# ==================================================
# ERROR
# ==================================================

func _fail(message: String) -> void:

	downloading = false

	status_changed.emit(
		"Error: " + message
	)

	libraries_failed.emit(message)

	push_warning(
		"Library Manager: " + message
	)
