extends Node2D

var game_manager: Node
var local_transport: LocalTransport
var event_player: EventPlayer
var online_mode := false
var minigame: Node2D
var minigame_name := ""
var _request_pending := false
var _last_turn := -1
var _map_view := false
var _saved_camera_zoom := Vector2.ONE

@onready var board = $Board
@onready var ui = $UI
@onready var camera: Camera2D = $Camera2D


func _ready():
	online_mode = get_tree().get_meta("online_mode", false)

	var player_types: Array = get_tree().get_meta("player_types", [false, true, true, true])
	var player_names: Array = get_tree().get_meta("player_names", ["Player 1", "Player 2", "Player 3", "Player 4"])
	var characters: Array = get_tree().get_meta("character_ids", [1, 2, 3, 4])
	var difficulties: Array = get_tree().get_meta("bot_difficulties", [1, 1, 1, 1])

	game_manager = preload("res://scripts/game_manager.gd").new()
	add_child(game_manager)
	game_manager.online_mode = online_mode
	game_manager.create_players(self, player_types, player_names, characters, difficulties)
	game_manager.setup(board, camera, ui)
	game_manager.request = _send_request
	game_manager.can_roll = _can_roll

	event_player = EventPlayer.new()
	event_player.handler = _play_event
	add_child(event_player)
	event_player.drained.connect(_on_timeline_drained)

	_connect_actions()
	game_manager.update_player_positions()
	ui.set_dice_enabled(false)
	ui.set_use_item_enabled(false)

	if online_mode:
		NetworkManager.event_received.connect(_receive_event)
		NetworkManager.server_error.connect(_on_online_error)
		NetworkManager.disconnected.connect(_on_online_disconnected)
		NetworkManager.connected.connect(_on_reconnected)
		NetworkManager.connection_failed.connect(_on_connection_failed)
		NetworkManager.get_state()
	else:
		local_transport = LocalTransport.new()
		add_child(local_transport)
		local_transport.event_received.connect(_receive_event)
	
		var configs: Array = []
		for i in range(4):
			configs.append({
				"name": player_names[i],
				"characterId": characters[i],
				"isBot": player_types[i],
				"botDifficulty": difficulties[i],
			})
	
		var max_turns := int(get_tree().get_meta("max_turns", 20))
		var map_id := str(get_tree().get_meta("map_id", MapCatalog.DEFAULT_MAP_ID))
		local_transport.setup(configs, max_turns, map_id)


func _process(delta: float):
	if not local_transport:
		return

	var animation_busy := event_player.is_busy()
	var minigame_active := local_transport.session.minigame_active
	if not animation_busy or minigame_active:
		local_transport.tick(delta)


func _connect_actions() -> void:
	ui.use_item_pressed.connect(_on_use_item_pressed)
	ui.close_item_menu_pressed.connect(ui.hide_item_menu)
	ui.view_map_pressed.connect(_toggle_map_view)

	for item in GameProtocol.SHOP_ITEMS:
		ui.connect("use_" + item + "_pressed", _on_item_selected.bind(item))
		ui.connect("buy_" + item + "_pressed", _on_buy_item_pressed.bind(item))

	ui.leave_shop_pressed.connect(_answer_encounter.bind({"type": "leave_shop"}))
	ui.boo_steal_pressed.connect(_on_boo_steal_pressed)
	ui.leave_boo_pressed.connect(_answer_encounter.bind({"type": "leave_boo"}))
	ui.buy_star_pressed.connect(_answer_encounter.bind({"type": "buy_star"}))
	ui.leave_star_pressed.connect(_answer_encounter.bind({"type": "leave_star"}))


func _toggle_map_view() -> void:
	if _map_view:
		_exit_map_view()
	else:
		_enter_map_view()


func _enter_map_view() -> void:
	var bounds = board.get_map_bounds()
	if bounds.size == Vector2.ZERO:
		return

	_saved_camera_zoom = camera.zoom
	_map_view = true
	game_manager.set_camera_focus_enabled(false)

	var viewport_size: Vector2 = get_viewport_rect().size
	var ui_margin := Vector2(220, 72)
	var available_size := (viewport_size - ui_margin * 2.0).max(Vector2.ONE)
	var fitted_size = bounds.size + Vector2(180, 180)
	var horizontal_zoom: float = available_size.x / fitted_size.x
	var vertical_zoom: float = available_size.y / fitted_size.y
	var fit_zoom: float = min(horizontal_zoom, vertical_zoom)
	camera.position = bounds.position + bounds.size / 2.0
	camera.zoom = Vector2(fit_zoom, fit_zoom).clamp(Vector2.ONE * 0.05, Vector2.ONE)
	camera.reset_smoothing()

	ui.set_view_map_active(true)


func _exit_map_view() -> void:
	_map_view = false
	game_manager.set_camera_focus_enabled(true)
	var player = game_manager.players[game_manager.current_player]
	camera.position = player.position
	camera.zoom = _saved_camera_zoom
	camera.reset_smoothing()
	ui.set_view_map_active(false)


func _update_star_distance() -> void:
	var star_id: int = int(game_manager.star_space_id)
	if star_id < 0 or game_manager.players.is_empty():
		ui.set_star_distance(-1)
		return

	var player = game_manager.players[game_manager.current_player]
	ui.set_star_distance(board.get_distance(int(player.space_id), star_id))


func _on_use_item_pressed() -> void:
	if not _can_roll():
		return

	var player = game_manager.players[game_manager.current_player]
	ui.show_item_menu(player.items)


func _on_item_selected(item: String) -> void:
	if not _can_roll():
		return

	var player_state: Dictionary = game_manager.current_player_state()
	var item_already_used := bool(player_state.get("itemUsedThisTurn", false))
	if item_already_used:
		return

	ui.hide_item_menu()
	_send_request({"type": "use_item", "itemName": item})


func _on_buy_item_pressed(item: String) -> void:
	_answer_encounter({"type": "buy_item", "itemName": item})


func _on_boo_steal_pressed(action: String, target_player: int) -> void:
	_answer_encounter({"type": "boo_steal", "action": action, "targetPlayer": target_player})


func _receive_event(event: Dictionary) -> void:
	if event.get("resync", false):
		_close_prompts()

	_request_pending = false
	event_player.push(event)
	ui.set_dice_enabled(false)
	ui.set_use_item_enabled(false)


func _send_request(message: Dictionary, player_number: int = 0) -> void:
	if player_number == 0:
		player_number = game_manager.current_player + 1
	if not game_manager.controls_player(player_number):
		return

	if message.get("type") != "minigame_input":
		_request_pending = true
		ui.set_dice_enabled(false)
		ui.set_use_item_enabled(false)

	if online_mode:
		NetworkManager.send_request(message)
	else:
		local_transport.send_request(message, player_number)


func _can_roll() -> bool:
	if _request_pending or event_player.is_busy():
		return false
	if game_manager.game_over_state:
		return false

	var phase := int(game_manager.state.get("phase", -1))
	var waiting_for_roll := phase == GameSession.Phase.AWAITING_ROLL
	var player_number: int = game_manager.current_player + 1
	var controls_current_player: bool = game_manager.controls_player(player_number)
	return waiting_for_roll and controls_current_player


func _answer_encounter(message: Dictionary) -> void:
	var phase := int(game_manager.state.get("phase", -1))
	var waiting_for_encounter := phase == GameSession.Phase.AWAITING_ENCOUNTER
	if _request_pending or not waiting_for_encounter:
		return

	ui.hide_shop()
	ui.hide_star_menu()
	ui.hide_boo_menu()
	_send_request(message)


func _play_event(event: Dictionary) -> void:
	match event.get("type", ""):
		"game_state":
			await _apply_game_state(event)
		"dice_rolled":
			_close_prompts()
			ui.hide_item_menu()
			game_manager.dice_roll = int(event.get("result", 0))
			var kind := str(event.get("kind", "ROLL"))
			var parts: Array = event.get("parts", [])
			ui.show_dice_roll(kind, parts, game_manager.dice_roll)
			await get_tree().create_timer(0.45).timeout
		"player_moved":
			_close_prompts()
			var index := int(event.get("playerNumber", 0)) - 1
			if index >= 0 and index < game_manager.players.size():
				var player = game_manager.players[index]
				var spaces: Array = event.get("spacesVisited", [])
				await game_manager.move_player_along_spaces(player, spaces)
				_update_star_distance()
		"path_choice_required":
			var player_number := int(event.get("playerNumber", 0))
			var options: Array = event.get("options", [])
			var interactive: bool = game_manager.controls_player(player_number)
			game_manager.show_paths(player_number, options, interactive)
		"encounter_required":
			var player_number := int(event.get("playerNumber", 0))
			var encounter: Dictionary = event.get("encounter", {})
			_show_encounter(player_number, encounter)
		"event_message":
			ui.show_event_message(str(event.get("message", "")))
			await get_tree().create_timer(GameProtocol.EVENT_MESSAGE_DURATION).timeout
			ui.hide_event_message()
		"game_over":
			_close_prompts()
			ui.show_game_over(game_manager.players)
		"minigame_started":
			_close_prompts()
			_show_minigame(str(event.get("minigame", "")), event.get("state", {}))
		"minigame_state_updated":
			if is_instance_valid(minigame):
				minigame.apply_state(event.get("state", {}))
		"minigame_finished":
			if is_instance_valid(minigame):
				minigame.show_results(event.get("results", []))
				await get_tree().create_timer(MinigameUI.RESULTS_DURATION).timeout
			_hide_minigame()


func _apply_game_state(event: Dictionary) -> void:
	var snapshot: Dictionary = event.get("state", {})
	var state_map_id := str(snapshot.get("mapId", ""))
	if not state_map_id.is_empty():
		board.set_map(state_map_id)
	get_tree().set_meta("map_id", board.map_id)

	var previous_space_ids: Array = []
	var previous_visual := {"coins": [], "items": []}
	for game_player in game_manager.players:
		previous_space_ids.append(game_player.space_id)
		previous_visual["coins"].append(game_player.coins)
		previous_visual["items"].append(game_player.items.duplicate())

	var local_user_id: String = NetworkManager.user_id if online_mode else ""
	game_manager.apply_state(snapshot, local_user_id)
	game_manager.update_player_positions()
	board.star_space_id = game_manager.star_space_id
	board.bank_coins = game_manager.bank_coins
	board.queue_redraw()
	ui.update_players(game_manager.players)
	ui.set_game_turn(game_manager.current_turn, game_manager.max_turns)
	_update_star_distance()

	var player = game_manager.players[game_manager.current_player]
	ui.set_turn(player.player_number, player.player_name, game_manager.input_slot_for(player.player_number))
	var turn_changed: bool = _last_turn != game_manager.current_player
	var player_changed_space := false
	if game_manager.current_player < previous_space_ids.size():
		player_changed_space = player.space_id != int(previous_space_ids[game_manager.current_player])
	if turn_changed:
		_last_turn = game_manager.current_player
		ui.hide_item_menu()
		ui.hide_custom_dice_prompt()
		game_manager.waiting_for_custom_dice = false

	var feedback_duration := 0.0
	if not event.get("resync", false):
		feedback_duration = _play_state_feedback(previous_visual, snapshot)

	# Teleport items (Gold Pipe, Swap Block) move the current player without a walk animation.
	if turn_changed or player_changed_space:
		await game_manager.focus_on_player(player)
	if feedback_duration > 0.0:
		await get_tree().create_timer(feedback_duration).timeout

	_sync_prompts()
	if bool(game_manager.state.get("minigameActive", false)):
		_show_minigame(str(game_manager.state.get("currentMinigame", "")), game_manager.state.get("minigameState", {}))
	elif event.get("resync", false):
		_hide_minigame()

	if game_manager.game_over_state:
		ui.show_game_over(game_manager.players)


# Compare the authoritative snapshot with the last visual state so coins and
# consumed items get feedback in both offline and online play.
func _play_state_feedback(previous_visual: Dictionary, snapshot: Dictionary) -> float:
	var remote_players: Array = snapshot.get("players", [])
	var previous_coins: Array = previous_visual.get("coins", [])
	var previous_items: Array = previous_visual.get("items", [])
	var duration := 0.0

	for i in range(mini(game_manager.players.size(), remote_players.size())):
		var player = game_manager.players[i]
		var remote_player: Dictionary = remote_players[i]
		var before_coins: int = int(previous_coins[i]) if i < previous_coins.size() else int(remote_player.get("coins", 0))
		var coin_delta := int(remote_player.get("coins", before_coins)) - before_coins
		if coin_delta != 0:
			duration = maxf(duration, player.play_coins_changed(coin_delta))

		var old_items: Array = previous_items[i] if i < previous_items.size() else []
		var new_items: Array = remote_player.get("items", [])
		for item in old_items:
			if not new_items.has(item):
				duration = maxf(duration, player.play_item_used(str(item)))

	return duration


func _sync_prompts() -> void:
	_close_prompts()
	var state: Dictionary = game_manager.state
	var player_number: int = game_manager.current_player + 1
	var encounter: Dictionary = state.get("pendingEncounter", {})
	if not encounter.is_empty():
		_show_encounter(player_number, encounter)

	var path: Dictionary = state.get("pendingPathChoice", {})
	if not path.is_empty():
		var options: Array = path.get("options", [])
		var interactive: bool = game_manager.controls_player(player_number)
		game_manager.show_paths(player_number, options, interactive)


func _show_encounter(player_number: int, encounter: Dictionary) -> void:
	ui.hide_shop()
	ui.hide_star_menu()
	ui.hide_boo_menu()
	if not game_manager.controls_player(player_number):
		return

	var coins := int(encounter.get("coins", 0))
	match encounter.get("kind"):
		"shop":
			var player = game_manager.players[player_number - 1]
			var inventory_full: bool = player.items.size() >= GameProtocol.MAX_ITEMS
			ui.show_shop(coins, inventory_full)
		"star":
			ui.show_star_menu(coins)
		"boo":
			ui.show_boo_menu(
				coins,
				encounter.get("targets", []),
				int(encounter.get("star_cost", GameProtocol.BOO_STAR_COST))
			)


func _close_prompts() -> void:
	game_manager.clear_paths()
	ui.hide_shop()
	ui.hide_star_menu()
	ui.hide_boo_menu()


func _on_timeline_drained() -> void:
	if not _request_pending:
		_sync_prompts()

	var player_number: int = game_manager.current_player + 1
	var player = game_manager.players[game_manager.current_player]
	var player_state: Dictionary = game_manager.current_player_state()
	var controls_current_player: bool = game_manager.controls_player(player_number)
	var show_actions: bool = controls_current_player and not game_manager.game_over_state
	var can_act := _can_roll()
	var has_items: bool = not player.items.is_empty()
	var item_already_used := bool(player_state.get("itemUsedThisTurn", false))
	var can_use_item := can_act and has_items and not item_already_used

	ui.set_current_player_is_human(show_actions)
	ui.set_dice_enabled(can_act)
	ui.set_use_item_enabled(can_use_item)

	var phase := int(game_manager.state.get("phase", -1))
	var waiting_for_end_turn := phase == GameSession.Phase.AWAITING_END_TURN
	if not _request_pending and waiting_for_end_turn:
		_send_request({"type": "end_turn"})


func _show_minigame(minigame_id: String, state: Dictionary) -> void:
	if minigame_id.is_empty():
		return

	if not is_instance_valid(minigame) or minigame_name != minigame_id:
		if is_instance_valid(minigame):
			remove_child(minigame)
			minigame.queue_free()
			minigame = null
		var scene := MinigameCatalog.scene(minigame_id)
		if scene == null:
			push_error("Unknown minigame: %s" % minigame_id)
			return
		minigame = scene.instantiate()
		minigame_name = minigame_id
		var local_player_number: int = game_manager.online_local_player_number if online_mode else 0
		minigame.configure_players(game_manager.players, local_player_number)
		minigame.input_requested.connect(_on_minigame_input)
		add_child(minigame)
		board.hide()
		ui.hide()
		camera.enabled = false
		for player in game_manager.players:
			player.hide()

	minigame.apply_state(state)


func _on_minigame_input(player_number: int, input: Dictionary) -> void:
	_send_request({"type": "minigame_input", "input": input}, player_number)


func _hide_minigame() -> void:
	if is_instance_valid(minigame):
		minigame.queue_free()
		minigame = null
	minigame_name = ""
	board.show()
	ui.show()
	camera.enabled = true
	for player in game_manager.players:
		player.show()


func _notification(what: int):
	match what:
		NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_APPLICATION_RESUMED:
			if online_mode and NetworkManager.is_online:
				NetworkManager.get_state()


func _on_reconnected(_user_id: String) -> void:
	NetworkManager.get_state()
	ui.hide_event_message()


func _on_online_error(message: String) -> void:
	if message == "You are not in a room":
		_on_connection_failed("The game session has ended. Create or join a room to play again.")
		return
	_request_pending = false
	ui.show_event_message(message)
	ui.set_dice_enabled(_can_roll())
	ui.set_use_item_enabled(false)


func _on_connection_failed(message: String) -> void:
	get_tree().set_meta("online_error", message)
	get_tree().set_meta("online_mode", false)
	get_tree().change_scene_to_file.call_deferred("res://scenes/main_menu.tscn")


func _on_online_disconnected() -> void:
	_close_prompts()
	ui.set_dice_enabled(false)
	ui.set_use_item_enabled(false)
	ui.show_event_message("Connection lost. Reconnecting…")
	NetworkManager.reconnect()


func _on_dice_pressed():
	game_manager.take_turn()


func _on_restart_pressed():
	_on_exit_to_main_menu()


func _on_exit_to_main_menu():
	if online_mode:
		NetworkManager.leave_room()
	get_tree().set_meta("online_mode", false)
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")


func input_slot() -> int:
	return game_manager.input_slot_for(game_manager.current_player + 1)


func accepts_controller(slot: int, event: InputEvent = null) -> bool:
	if game_manager.game_over_state: return true
	if game_manager.players[game_manager.current_player].is_bot and _is_map_input(event):
		return true
	return slot == input_slot() and game_manager.controls_player(game_manager.current_player + 1)


func _is_map_input(event: InputEvent) -> bool:
	if event == null or is_instance_valid(minigame):
		return false
	var slot := input_slot()
	if event is InputEventJoypadButton and game_manager.players[game_manager.current_player].is_bot:
		slot = GameInput.devices.find(event.device) + 1
	return slot > 0 and GameInput.matches(event, slot, "map")


func _input_panel() -> Control:
	for panel_name in ["GameOverPanel", "CustomDicePanel", "ItemPanel", "ShopPanel", "StarPanel", "BooPanel"]:
		var panel: Control = ui.get_node(panel_name)
		if panel.visible: return panel
	return null


func input_controls() -> Array[Control]:
	if is_instance_valid(minigame) or not is_instance_valid(game_manager):
		return []

	var panel := _input_panel()
	if panel != null:
		return GameInput.collect_controls(panel)

	var arrows: Array[Control] = []
	for arrow in game_manager._arrows:
		if is_instance_valid(arrow) and not arrow.disabled:
			arrows.append(arrow)

	if not arrows.is_empty():
		# add the map button in the focus scope
		arrows.append_array(GameInput.collect_controls(ui.get_node("ActionButtons/ViewMapButton")))
		return arrows

	return GameInput.collect_controls(ui.get_node("ActionButtons"))


func handle_game_input(event: InputEvent) -> bool:
	if is_instance_valid(minigame):
		return false

	var slot := input_slot()

	if _is_map_input(event):
		_toggle_map_view()
		return true

	var panel := _input_panel()
	if panel != null:
		return false

	if GameInput.matches(event, slot, "item"):
		var button: Button = ui.get_node("ActionButtons/UseItemButton")
		if not button.disabled and button.visible:
			_on_use_item_pressed()

		return true

	if not game_manager._arrows.is_empty():
		var direction := GameInput.navigation_step(event, slot)
		if direction != Vector2.ZERO:
			var best: Control
			var score := -INF

			for arrow in game_manager._arrows:
				if arrow.disabled:
					continue

				var dot: float = Vector2.RIGHT.rotated(arrow.rotation).dot(direction)
				if dot > score:
					best = arrow
					score = dot

			if best != null:
				best.grab_focus()

			return true

		# Confirm the highlighted arrow through normal focus navigation.
		return false

	if event is InputEventKey and GameInput.matches(event, slot, "roll"):
		if _can_roll():
			if _map_view:
				_exit_map_view()

			_on_dice_pressed()

		return true

	return false


func input_back() -> void:
	if ui.get_node("ItemPanel").visible:
		ui.hide_item_menu()
	elif _map_view:
		_exit_map_view()
	elif ui.get_node("ShopPanel").visible:
		_answer_encounter({"type": "leave_shop"})
	elif ui.get_node("StarPanel").visible:
		_answer_encounter({"type": "leave_star"})
	elif ui.get_node("BooPanel").visible:
		_answer_encounter({"type": "leave_boo"})
	else:
		$PauseMenu.open()
