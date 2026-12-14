
extends Node

# ==================================================
# VOID CLIENT - AUTHENTICATION MANAGER
# Godot 4.6.3
# Microsoft + Xbox Live + Minecraft Java
# ==================================================

signal status_changed(message: String)
signal device_code_received(user_code: String, verification_uri: String, message: String)
signal login_completed(session: Dictionary)
signal login_failed(message: String)
signal logged_out

const DEVICE_CODE_URL = "https://login.microsoftonline.com/consumers/oauth2/v2.0/devicecode"
const TOKEN_URL = "https://login.microsoftonline.com/consumers/oauth2/v2.0/token"

const XBOX_AUTH_URL = "https://user.auth.xboxlive.com/user/authenticate"
const XSTS_AUTH_URL = "https://xsts.auth.xboxlive.com/xsts/authorize"

const MINECRAFT_LOGIN_URL = "https://api.minecraftservices.com/authentication/login_with_xbox"
const MINECRAFT_PROFILE_URL = "https://api.minecraftservices.com/minecraft/profile"

const OAUTH_SCOPE = "XboxLive.signin offline_access"

# ضع Client ID الخاص بتطبيقك هنا.
@export var client_id: String = ""

var http: HTTPRequest
var session: Dictionary = {}

var is_authenticating: bool = false
var is_authenticated: bool = false


func _ready() -> void:
	http = HTTPRequest.new()
	http.timeout = 30.0
	add_child(http)


# ==================================================
# PUBLIC LOGIN
# ==================================================

func start_login() -> void:

	if is_authenticating:
		return

	if client_id.strip_edges().is_empty():
		login_failed.emit(
			"Microsoft OAuth Client ID is missing."
		)
		return

	is_authenticating = true
	session.clear()

	status_changed.emit("Requesting Microsoft device code...")

	var device = await _request(
		HTTPClient.METHOD_POST,
		DEVICE_CODE_URL,
		"client_id=" + client_id.uri_encode()
		+ "&scope=" + OAUTH_SCOPE.uri_encode(),
		[
			"Content-Type: application/x-www-form-urlencoded"
		]
	)

	if not _response_ok(device):
		_fail(_error_message(device, "Could not request device code."))
		return

	var device_data: Dictionary = device["data"]

	var device_code = str(device_data.get("device_code", ""))
	var user_code = str(device_data.get("user_code", ""))
	var verification_uri = str(
		device_data.get("verification_uri", "")
	)

	var interval = int(device_data.get("interval", 5))
	var expires_in = int(device_data.get("expires_in", 900))

	if device_code.is_empty() or user_code.is_empty():
		_fail("Microsoft returned an invalid device code.")
		return

	device_code_received.emit(
		user_code,
		verification_uri,
		str(device_data.get("message", ""))
	)

	status_changed.emit("Waiting for Microsoft authorization...")

	var microsoft_token = await _poll_device_code(
		device_code,
		interval,
		expires_in
	)

	if microsoft_token.is_empty():
		_fail("Microsoft authentication was not completed.")
		return

	await _authenticate_xbox(microsoft_token)


# ==================================================
# DEVICE CODE POLLING
# ==================================================

func _poll_device_code(
	device_code: String,
	interval: int,
	expires_in: int
) -> String:

	var elapsed = 0

	while elapsed < expires_in:

		await get_tree().create_timer(interval).timeout
		elapsed += interval

		if not is_authenticating:
			return ""

		var body = (
			"grant_type=" +
			"urn:ietf:params:oauth:grant-type:device_code"
			+ "&client_id=" + client_id.uri_encode()
			+ "&device_code=" + device_code.uri_encode()
		)

		var response = await _request(
			HTTPClient.METHOD_POST,
			TOKEN_URL,
			body,
			[
				"Content-Type: application/x-www-form-urlencoded"
			]
		)

		if not response.has("data"):
			continue

		var data: Dictionary = response["data"]

		if response["code"] == 200:

			return str(data.get("access_token", ""))

		var error = str(data.get("error", ""))

		match error:

			"authorization_pending":
				continue

			"slow_down":
				interval += 5
				continue

			"authorization_declined":
				_fail("Microsoft authorization was declined.")
				return ""

			"expired_token":
				_fail("Microsoft device code expired.")
				return ""

			"bad_verification_code":
				_fail("Invalid Microsoft device code.")
				return ""

			_:
				if not error.is_empty():
					_fail("Microsoft OAuth error: " + error)
					return ""

	return ""


# ==================================================
# XBOX LIVE AUTHENTICATION
# ==================================================

func _authenticate_xbox(
	microsoft_token: String
) -> void:

	status_changed.emit("Authenticating with Xbox Live...")

	var body = {
		"Properties": {
			"AuthMethod": "RPS",
			"SiteName": "user.auth.xboxlive.com",
			"RpsTicket": "d=" + microsoft_token
		},
		"RelyingParty": "http://auth.xboxlive.com",
		"TokenType": "JWT"
	}

	var response = await _request(
		HTTPClient.METHOD_POST,
		XBOX_AUTH_URL,
		JSON.stringify(body),
		["Content-Type: application/json"]
	)

	if not _response_ok(response):
		_fail(_error_message(response, "Xbox Live authentication failed."))
		return

	var xbox_data: Dictionary = response["data"]

	var xbox_token = str(xbox_data.get("Token", ""))
	var claims = xbox_data.get("DisplayClaims", {})
	var xui = claims.get("xui", [])

	if xbox_token.is_empty() or xui.is_empty():
		_fail("Invalid Xbox Live response.")
		return

	var user_hash = str(xui[0].get("uhs", ""))

	if user_hash.is_empty():
		_fail("Xbox user hash is missing.")
		return

	var xuid = str(xui[0].get("xid", ""))

	await _authenticate_xsts(
		xbox_token,
		user_hash,
		xuid
	)


# ==================================================
# XSTS AUTHENTICATION
# ==================================================

func _authenticate_xsts(
	xbox_token: String,
	user_hash: String,
	xuid: String
) -> void:

	status_changed.emit("Authenticating with Xbox XSTS...")

	var body = {
		"Properties": {
			"SandboxId": "RETAIL",
			"UserTokens": [xbox_token]
		},
		"RelyingParty": "rp://api.minecraftservices.com/",
		"TokenType": "JWT"
	}

	var response = await _request(
		HTTPClient.METHOD_POST,
		XSTS_AUTH_URL,
		JSON.stringify(body),
		["Content-Type: application/json"]
	)

	if not _response_ok(response):
		_fail(_error_message(response, "Xbox XSTS authentication failed."))
		return

	var data: Dictionary = response["data"]

	var xsts_token = str(data.get("Token", ""))

	if xsts_token.is_empty():
		_fail("Invalid XSTS token.")
		return

	await _authenticate_minecraft(
		user_hash,
		xsts_token,
		xuid
	)


# ==================================================
# MINECRAFT AUTHENTICATION
# ==================================================

func _authenticate_minecraft(
	user_hash: String,
	xsts_token: String,
	xuid: String
) -> void:

	status_changed.emit("Authenticating with Minecraft Services...")

	var body = {
		"identityToken": "XBL3.0 x=" + user_hash + ";" + xsts_token
	}

	var response = await _request(
		HTTPClient.METHOD_POST,
		MINECRAFT_LOGIN_URL,
		JSON.stringify(body),
		["Content-Type: application/json"]
	)

	if not _response_ok(response):
		_fail(_error_message(response, "Minecraft authentication failed."))
		return

	var data: Dictionary = response["data"]

	var minecraft_token = str(data.get("access_token", ""))

	if minecraft_token.is_empty():
		_fail("Minecraft access token is missing.")
		return

	await _get_minecraft_profile(
		minecraft_token,
		xuid
	)


# ==================================================
# GET MINECRAFT PROFILE
# ==================================================

func _get_minecraft_profile(
	minecraft_token: String,
	xuid: String
) -> void:

	status_changed.emit("Getting Minecraft player profile...")

	var response = await _request(
		HTTPClient.METHOD_GET,
		MINECRAFT_PROFILE_URL,
		"",
		[
			"Authorization: Bearer " + minecraft_token
		]
	)

	if not _response_ok(response):
		_fail(
			_error_message(
				response,
				"Could not retrieve Minecraft profile. Make sure this account owns Minecraft Java Edition."
			)
		)
		return

	var profile: Dictionary = response["data"]

	var username = str(profile.get("name", ""))
	var uuid = str(profile.get("id", ""))

	if username.is_empty() or uuid.is_empty():
		_fail("Minecraft profile is incomplete.")
		return

	session = {
		"username": username,
		"uuid": uuid,
		"access_token": minecraft_token,
		"user_type": "msa",
		"client_id": client_id,
		"xuid": xuid
	}

	is_authenticated = true
	is_authenticating = false

	status_changed.emit("Successfully authenticated!")

	login_completed.emit(session.duplicate(true))


# ==================================================
# HTTP REQUEST HELPER
# ==================================================

func _request(
	method: HTTPClient.Method,
	url: String,
	body: String,
	headers: PackedStringArray
) -> Dictionary:

	if not is_instance_valid(http):
		return {
			"success": false,
			"error": "HTTP client is unavailable."
		}

	var error = http.request(
		url,
		headers,
		method,
		body
	)

	if error != OK:
		return {
			"success": false,
			"error": "HTTP request could not start: " + str(error)
		}

	var result = await http.request_completed

	var response_code = int(result[1])
	var response_body: PackedByteArray = result[3]

	var parsed = JSON.parse_string(
		response_body.get_string_from_utf8()
	)

	var data: Dictionary = {}

	if typeof(parsed) == TYPE_DICTIONARY:
		data = parsed

	return {
		"success": result[0] == HTTPRequest.RESULT_SUCCESS,
		"code": response_code,
		"data": data,
		"error": ""
	}


# ==================================================
# RESPONSE HELPERS
# ==================================================

func _response_ok(response: Dictionary) -> bool:

	return (
		response.get("success", false)
		and int(response.get("code", 0)) >= 200
		and int(response.get("code", 0)) < 300
	)


func _error_message(
	response: Dictionary,
	default_message: String
) -> String:

	if response.has("data"):

		var data = response["data"]

		var description = str(
			data.get(
				"error_description",
				data.get("error", "")
			)
		)

		if not description.is_empty():
			return description

	if response.has("error"):
		return str(response["error"])

	return default_message


# ==================================================
# FAILURE
# ==================================================

func _fail(message: String) -> void:

	is_authenticating = false
	is_authenticated = false
	session.clear()

	push_warning("[AUTH] " + message)
	login_failed.emit(message)


# ==================================================
# SESSION
# ==================================================

func get_session() -> Dictionary:

	return session.duplicate(true)


func is_logged_in() -> bool:

	return is_authenticated


func logout() -> void:

	session.clear()
	is_authenticated = false
	is_authenticating = false

	logged_out.emit()
	status_changed.emit("Logged out.")
