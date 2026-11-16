class_name MinigameUI extends RefCounted

const RESULTS_DURATION := 5.0
const BACKDROP_COLOR := Color(0.03, 0.08, 0.12, 0.72)


static func show_results(host: Node, game_title: String, results: Array) -> void:
	show_results_panel(_ensure_backdrop(host), _ensure_label(host), game_title, results)


static func show_results_panel(backdrop: ColorRect, label: Label, game_title: String, results: Array) -> void:
	backdrop.visible = true
	backdrop.color = BACKDROP_COLOR
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.z_index = 100

	label.visible = true
	label.z_index = 101
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.offset_left = 96.0
	label.offset_top = 72.0
	label.offset_right = -96.0
	label.offset_bottom = -72.0
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.text_direction = Control.TEXT_DIRECTION_LTR
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 28)
	label.add_theme_color_override("font_color", Color.WHITE)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 6)
	label.text = format_results(game_title, results)


static func hide_results(host: Node) -> void:
	var backdrop := host.get_node_or_null("UI/ResultsBackdrop") as ColorRect
	if backdrop != null:
		backdrop.visible = false
	var label := host.get_node_or_null("UI/WinnerLabel") as Label
	if label != null:
		label.visible = false


static func format_results(game_title: String, results: Array) -> String:
	var lines: PackedStringArray = [game_title.to_upper(), ""]
	var rank := 1
	for result in results:
		if not (result is Dictionary):
			continue
		var player_number := int(result.get("player_number", 0))
		var name := str(result.get("player_name", "Player %d" % player_number))
		if name.strip_edges().is_empty():
			name = "Player %d" % player_number
		# Keep a username's text direction separate from its rank and score.
		name = "\u2068%s\u2069" % name
		var coins := int(result.get("coins", 0))
		var score_part := _score_part(result)
		if result.has("stars"):
			var stars := int(result["stars"])
			lines.append("%d. %s  -  %d stars, %d coins" % [rank, name, stars, coins])
		elif score_part.is_empty():
			lines.append("%d. %s  (+%d coins)" % [rank, name, coins])
		else:
			lines.append("%d. %s  -  %s  (+%d coins)" % [rank, name, score_part, coins])
		rank += 1
	if rank == 1:
		lines.append("No results")
	return "\n".join(lines)


static func _score_part(result: Dictionary) -> String:
	if result.has("time"):
		var t := float(result.get("time", 0.0))
		return "%.2f s" % t if t > 0.0 else ""
	if result.has("time_ms"):
		var ms := int(result.get("time_ms", 0))
		return "%.2f s" % (float(ms) / 1000.0) if ms > 0 else ""
	if result.has("yards"):
		return "%d yd" % int(result.get("yards", 0))
	if result.has("score"):
		var score := int(result.get("score", 0))
		if result.has("presses") and score <= 0:
			return "%d presses" % int(result.get("presses", 0))
		return "%d pts" % score
	return ""


static func _ensure_ui(host: Node) -> CanvasLayer:
	var ui := host.get_node_or_null("UI") as CanvasLayer
	if ui != null:
		return ui
	ui = CanvasLayer.new()
	ui.name = "UI"
	host.add_child(ui)
	return ui


static func _ensure_backdrop(host: Node) -> ColorRect:
	var existing := host.get_node_or_null("UI/ResultsBackdrop") as ColorRect
	if existing != null:
		return existing
	var ui := _ensure_ui(host)
	var backdrop := ColorRect.new()
	backdrop.name = "ResultsBackdrop"
	backdrop.visible = false
	ui.add_child(backdrop)
	return backdrop


static func _ensure_label(host: Node) -> Label:
	var existing := host.get_node_or_null("UI/WinnerLabel") as Label
	if existing != null:
		return existing
	var ui := _ensure_ui(host)
	var label := Label.new()
	label.name = "WinnerLabel"
	label.visible = false
	ui.add_child(label)
	return label
