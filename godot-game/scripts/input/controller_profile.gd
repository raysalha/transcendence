class_name ControllerProfile
extends RefCounted

const WEB_PAD_REFRESH_INTERVAL := 0.5

const GENERIC_JOY_NAMES := [
	"",
	"Standard Gamepad Mapping",
	"Generic Gamepad",
	"Unknown",
]

var _web_pad_ids: Dictionary = {}
var _web_pad_elapsed := 0.0


func refresh_web_pad_ids(_force: bool = false) -> void:
	if not OS.has_feature("web"):
		return

	var raw: Variant = JavaScriptBridge.eval(
		"JSON.stringify((function(){var pads=navigator.getGamepads?navigator.getGamepads():[];var out=[];for(var i=0;i<pads.length;i++){var pad=pads[i];out.push(pad?[pad.index,pad.id]:null);}return out;})())",
		true
	)

	if raw == null:
		return

	var parsed: Variant = JSON.parse_string(str(raw))
	if not parsed is Array:
		return

	var next_ids: Dictionary = {}
	for entry in parsed:
		if entry is Array and entry.size() >= 2:
			next_ids[int(entry[0])] = str(entry[1])

	_web_pad_ids = next_ids


func tick(delta: float) -> void:
	if not OS.has_feature("web"):
		return

	_web_pad_elapsed += delta
	if _web_pad_elapsed < WEB_PAD_REFRESH_INTERVAL:
		return

	_web_pad_elapsed = 0.0
	refresh_web_pad_ids()


func classify_name(device_name: String) -> String:
	var name := device_name.strip_edges().to_lower()
	if name.is_empty() or GENERIC_JOY_NAMES.has(device_name.strip_edges()):
		return ""

	if (
		"054c" in name
		or "playstation" in name
		or "dualshock" in name
		or "dualsense" in name
		or "sony" in name
		or "ps3" in name
		or "ps4" in name
		or "ps5" in name
		or name == "wireless controller"
	):
		return "ps"

	if (
		"057e" in name
		or "switch" in name
		or "nintendo" in name
		or "joy-con" in name
		or "joycon" in name
		or name == "pro controller"
	):
		return "switch"

	if "045e" in name or "xbox" in name or "xinput" in name or "microsoft" in name:
		return "xbox"

	return ""


func family_for_name(device_name: String) -> String:
	# Preserve the historical fallback: unknown standard-layout pads use Xbox glyphs.
	var family_name := classify_name(device_name)
	return family_name if not family_name.is_empty() else "xbox"


func family_for_device(device: int) -> String:
	if device < 0 or not Input.get_connected_joypads().has(device):
		return "xbox"

	# On web, Godot reports the browser pad index as the device id and often
	# replaces the raw id with "Standard Gamepad Mapping". Prefer the browser id.
	var web_name := str(_web_pad_ids.get(device, ""))
	var web_family := classify_name(web_name)
	if not web_family.is_empty():
		return web_family

	var info: Dictionary = Input.get_joy_info(device)
	var vendor := int(info.get("vendor_id", 0))
	if vendor == 0x054c:
		return "ps"
	if vendor == 0x057e:
		return "switch"
	if vendor == 0x045e:
		return "xbox"

	var joy_name := Input.get_joy_name(device)
	var name_family := classify_name(joy_name)
	if not name_family.is_empty():
		return name_family

	return "xbox"