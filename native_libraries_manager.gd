
extends Node

# ==================================================
# VOID CLIENT - NATIVE LIBRARIES MANAGER
# Godot 4.6.3
# Windows x64
# ==================================================

signal status_changed(message: String)
signal progress_changed(progress: float)
signal natives_completed(path: String)
signal natives_failed(message: String)

const LIBRARIES_FOLDER = "user://minecraft/libraries/"
const VERSIONS_FOLDER = "user://minecraft/versions/"

var http: HTTPRequest

var downloading: bool = false
var request_in_progress: bool = false

var current_version: String = ""
var current_path: String = ""
var current_hash: String = ""

var native_jobs: Array = []
var current_index: int = 0

var total_jobs: int = 0
var completed_jobs: int = 0

var natives_folder: String = ""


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

func start_download(metadata: Dictionary) -> void:

	if downloading or request_in_progress:
		natives_failed.emit(
            "Native download is already running."
		)
		return

	current_version = str(
		metadata.get("id", "")
	)

	if current_version.is_empty():
		_fail("Invalid Minecraft version.")
		return

	if not metadata.has("libraries"):
		_fail("Library metadata is missing.")
		return

	var libraries = metadata["libraries"]

	if typeof(libraries) != TYPE_ARRAY:
		_fail("Invalid libraries metadata.")
		return

	natives_folder = (
		VERSIONS_FOLDER +
		current_version + "/" +
		current_version + "-natives/"
	)

	var folder_error = DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path(natives_folder)
	)

	if folder_error != OK:
		_fail("Could not create natives folder.")
		return

	native_jobs.clear()

	for library in libraries:

		if typeof(library) != TYPE_DICTIONARY:
			continue

		if not _is_library_allowed(library):
			continue

		_collect_native_job(library)

	current_index = 0
	completed_jobs = 0
	total_jobs = native_jobs.size()

	downloading = true

	status_changed.emit(
        "Preparing Windows native libraries..."
	)

	_download_next()


# ==================================================
# LIBRARY RULES
# ==================================================

func _is_library_allowed(library: Dictionary) -> bool:

	if not library.has("rules"):
		return true

	var allowed = false

	for rule in library["rules"]:

		if typeof(rule) != TYPE_DICTIONARY:
			continue

		var action = str(
			rule.get("action", "allow")
		)

		var matches = true

		if rule.has("os"):

			var os_rule = rule["os"]

			if typeof(os_rule) == TYPE_DICTIONARY:

				var os_name = str(
					os_rule.get("name", "")
				)

				if os_name != "" and os_name != "windows":
					matches = false

				var os_arch = str(
					os_rule.get("arch", "")
				)

				if os_arch != "":
					if os_arch == "x86":
						matches = false

		if matches:
			allowed = action == "allow"

	return allowed


# ==================================================
# COLLECT NATIVE JOB
# ==================================================

func _collect_native_job(library: Dictionary) -> void:

	var natives = library.get("natives", {})

	if typeof(natives) != TYPE_DICTIONARY:
		return

	var classifiers = library.get(
		"downloads", {}
	).get("classifiers", {})

	if typeof(classifiers) != TYPE_DICTIONARY:
		return

	var classifier_name = str(
		natives.get("windows", "")
	)

	if classifier_name.is_empty():
		return

	var arch = "64"

	if Engine.get_architecture_name() == "x86_32":
		arch = "32"

	classifier_name = classifier_name.replace(
		"${arch}",
		arch
	)

	if not classifiers.has(classifier_name):
		return

	var artifact = classifiers[classifier_name]

	if typeof(artifact) != TYPE_DICTIONARY:
		return

	var url = str(
		artifact.get("url", "")
	)

	var relative_path = str(
		artifact.get("path", "")
	)

	var sha1 = str(
		artifact.get("sha1", "")
	)

	if not url.begins_with("https://"):
		return

	if relative_path.is_empty():
		return

	if relative_path.contains(".."):
		return

	if not _is_valid_hash(sha1):
		return

	native_jobs.append({
		"url": url,
		"path": relative_path,
		"sha1": sha1.to_lower()
	})


# ==================================================
# DOWNLOAD NEXT
# ==================================================

func _download_next() -> void:

	if not downloading:
		return

	if current_index >= total_jobs:

		downloading = false

		progress_changed.emit(100.0)

		status_changed.emit(
            "Windows native libraries are ready!"
		)

		natives_completed.emit(
			natives_folder
		)

		return

	var job = native_jobs[current_index]

	current_index += 1

	var relative_path = str(job["path"])

	current_path = (
		LIBRARIES_FOLDER + relative_path
	)

	current_hash = str(job["sha1"])

	var absolute_path = (
		ProjectSettings.globalize_path(current_path)
	)

	var directory = absolute_path.get_base_dir()

	var error = DirAccess.make_dir_recursive_absolute(
		directory
	)

	if error != OK:
		_fail("Could not create native library directory.")
		return

	if FileAccess.file_exists(current_path):

		if _verify_file(current_path, current_hash):
			_extract_native(current_path)
			return

		DirAccess.remove_absolute(
			absolute_path
		)

	status_changed.emit(
		"Downloading native " +
		str(current_index) + "/" +
		str(total_jobs)
	)

	request_in_progress = true

	var request_error = http.request(
		str(job["url"])
	)

	if request_error != OK:
		_fail("Native download request failed.")


# ==================================================
# REQUEST COMPLETED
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
		_fail("Native download network error.")
		return

	if response_code != 200:
		_fail(
			"Native server returned HTTP " +
			str(response_code)
		)
		return

	var file = FileAccess.open(
		current_path,
		FileAccess.WRITE
	)

	if file == null:
		_fail("Could not save native archive.")
		return

	file.store_buffer(body)
	file.close()

	if not _verify_file(current_path, current_hash):

		DirAccess.remove_absolute(
			ProjectSettings.globalize_path(current_path)
		)

		_fail("Native SHA-1 verification failed.")
		return

	_extract_native(current_path)


# ==================================================
# VERIFY FILE
# ==================================================

func _verify_file(path: String, expected_hash: String) -> bool:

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
# EXTRACT NATIVE ARCHIVE
# ==================================================

func _extract_native(archive_path: String) -> void:

	status_changed.emit(
        "Extracting native library..."
	)

	var zip = ZIPReader.new()

	var error = zip.open(archive_path)

	if error != OK:
		_fail("Could not open native archive.")
		return

	var files = zip.get_files()

	for entry in files:

		var entry_path = str(entry)

		if entry_path.contains(".."):
			continue

		if entry_path.begins_with("/"):
			continue

		if entry_path.begins_with("META-INF/"):
			continue

		if entry_path.ends_with("/"):
			continue

		var file_name = entry_path.get_file()

		if not file_name.to_lower().ends_with(".dll"):
			continue

		var contents = zip.read_file(entry_path)

		if contents.is_empty():
			continue

		var target_path = (
			natives_folder + file_name
		)

		var target_absolute = (
			ProjectSettings.globalize_path(target_path)
		)

		var directory = target_absolute.get_base_dir()

		var directory_error = DirAccess.make_dir_recursive_absolute(
			directory
		)

		if directory_error != OK:
			zip.close()
			_fail("Could not create extraction directory.")
			return

		var output = FileAccess.open(
			target_path,
			FileAccess.WRITE
		)

		if output == null:
			zip.close()
			_fail("Could not extract native DLL.")
			return

		output.store_buffer(contents)
		output.close()

	zip.close()

	completed_jobs += 1

	_update_progress()

	_download_next()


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

	if total_jobs <= 0:
		progress_changed.emit(100.0)
		return

	var percentage = (
		float(completed_jobs) /
		float(total_jobs)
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

	status_changed.emit(
        "Native download cancelled."
	)

	natives_failed.emit(
        "Download cancelled."
	)


# ==================================================
# ERROR
# ==================================================

func _fail(message: String) -> void:

	downloading = false
	request_in_progress = false

	status_changed.emit(
		"Error: " + message
	)

	natives_failed.emit(message)

	push_warning(
		"Void Client Native Manager: " + message
	)


# ==================================================
# GET NATIVES PATH
# ==================================================

func get_natives_path() -> String:

	return ProjectSettings.globalize_path(
		natives_folder
	)
