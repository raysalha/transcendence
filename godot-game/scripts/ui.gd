extends CanvasLayer

signal dice_pressed
signal restart_pressed
signal buy_mushroom_pressed
signal buy_move_star_pressed
signal buy_custom_dice_pressed
signal buy_double_dice_pressed
signal buy_curse_dice_pressed
signal buy_gold_pipe_pressed
signal buy_swap_block_pressed
signal leave_shop_pressed
signal buy_star_pressed
signal leave_star_pressed
signal boo_steal_pressed(action: String, target_player: int)
signal leave_boo_pressed
signal use_item_pressed
signal use_mushroom_pressed
signal use_move_star_pressed
signal use_custom_dice_pressed
signal use_double_dice_pressed
signal use_curse_dice_pressed
signal use_gold_pipe_pressed
signal use_swap_block_pressed
signal close_item_menu_pressed
signal view_map_pressed
signal custom_dice_confirmed(value: int)

const EVENT_LOG_LIMIT := 6

const ITEM_ICONS := {
	"mushroom": preload("res://assets/iconpack/mushroom.png"),
	"move_star": preload("res://assets/iconpack/star.png"),
	"custom_dice": preload("res://assets/iconpack/custom_dice.png"),
	"double_dice": preload("res://assets/iconpack/double_dice.png"),
	"curse_dice": preload("res://assets/iconpack/curse_dice.png"),
	"gold_pipe": preload("res://assets/iconpack/gold_pipe.png"),
	"swap_block": preload("res://assets/iconpack/swap_block.png"),
}

var custom_dice_value := 1
var current_player_number := 1
var current_input_slot := 1
var boo_selected_action := ""
var boo_targets: Array = []
var boo_coins := 0
var _event_log: Array[String] = []
var _event_log_rows: Array[Label] = []

@onready var shop_choices: VBoxContainer = $ShopPanel/VBoxContainer
@onready var shop_items: GridContainer = $ShopPanel/VBoxContainer/Items
@onready var star_choices: VBoxContainer = $StarPanel/VBoxContainer
@onready var item_choices: VBoxContainer = $ItemPanel/VBoxContainer
@onready var dice_choices: VBoxContainer = $CustomDicePanel/VBoxContainer
@onready var boo_choices: VBoxContainer = $BooPanel/VBoxContainer


func _ready():
	if GameInput.touch_enabled:
		shop_items.columns = 2
		TouchLayout.dialog($ShopPanel, shop_choices, Vector2(880, 616))
		TouchLayout.dialog($StarPanel, star_choices, Vector2(520, 360))
		TouchLayout.dialog($ItemPanel, item_choices, Vector2(560, 584))
		TouchLayout.dialog($CustomDicePanel, dice_choices, Vector2(560, 372))
		TouchLayout.dialog($BooPanel, boo_choices, Vector2(680, 592))
		TouchLayout.enlarge_controls($ActionButtons)
		TouchLayout.enlarge($GameOverPanel/RestartButton)
		$ActionButtons.offset_left = -240

	_set_mouse_passthrough($PlayersPanel)
	var messages := $Messages
	for i in range(EVENT_LOG_LIMIT):
		_event_log_rows.append(messages.get_node("Message" + str(i + 1)))
	_render_event_log()
	GameInput.hints_changed.connect(_update_control_hints)
	_update_control_hints()
	for i in range(4):
		var button = boo_choices.get_node("BooTarget" + str(i + 1) + "Button")
		button.pressed.connect(_on_boo_target_button_pressed.bind(i))


func _set_mouse_passthrough(node: Node):
	if node is Control:
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		_set_mouse_passthrough(child)


func _on_dice_button_pressed():
	dice_pressed.emit()


func _on_restart_button_pressed() -> void:
	restart_pressed.emit()


func show_dice_roll(kind: String, parts: Array, total: int):
	var detail = ""
	var is_double := kind == "DOUBLE" or kind == "CURSED DOUBLE"
	if is_double and parts.size() >= 2:
		detail = "%d + %d" % [int(parts[0]), int(parts[1])]
	$DiceResult.text = kind + (": " + detail if not detail.is_empty() else ":") + "\n" + str(total)
	$DiceResult.visible = true


func set_dice_remaining(remaining: int):
	var lines = $DiceResult.text.split("\n")
	if lines.size() == 2:
		$DiceResult.text = lines[0] + "\n" + str(remaining)


func set_turn(player_number: int, player_name: String, slot: int = -1):
	current_player_number = player_number
	if slot >= 0:
		current_input_slot = slot
	else:
		var online_mode := bool(get_tree().get_meta("online_mode", false))
		current_input_slot = GameInput.slot_for(player_number, 1 if online_mode else 0)
	_update_control_hints()
	$TurnLabel.text = player_name + "'s Turn"

	highlight_player(player_number)


func set_current_player_is_human(is_human: bool):
	$ActionButtons/DiceButton.visible = is_human
	$ActionButtons/UseItemButton.visible = is_human


func update_player(
	player_number: int,
	player_name: String,
	coins: int,
	stars: int,
	player_color: Color,
	items: Array,
	rank: int,
):
	var card = get_node("PlayersPanel/PlayerCard" + str(player_number))

	var name_label = card.get_node("VBoxContainer/NameLabel")
	var coins_label = card.get_node("VBoxContainer/CoinsRow/CoinsLabel")
	var stars_label = card.get_node("VBoxContainer/StarsRow/StarsLabel")
	var inventory_row = card.get_node("VBoxContainer/InventoryRow")
	var rank_label = inventory_row.get_node("RankLabel")

	name_label.text = player_name
	name_label.modulate = player_color

	coins_label.text = str(coins)
	stars_label.text = str(stars)
	rank_label.text = _rank_text(rank)

	for i in range(3):
		var item_icon = inventory_row.get_node("ItemIcon" + str(i + 1))
		if i < items.size():
			item_icon.texture = ITEM_ICONS.get(str(items[i]), null)
			item_icon.visible = item_icon.texture != null
		else:
			item_icon.texture = null
			item_icon.visible = false


func update_players(players: Array):
	var order: Array[int] = []
	for i in range(players.size()):
		order.append(i)

	order.sort_custom(func(a: int, b: int):
		var player_a = players[a]
		var player_b = players[b]

		if player_a.stars != player_b.stars:
			return player_a.stars > player_b.stars
		if player_a.coins != player_b.coins:
			return player_a.coins > player_b.coins
		return player_a.player_number < player_b.player_number
	)

	var ranks := {}
	for i in range(order.size()):
		ranks[order[i]] = i + 1

	for i in range(players.size()):
		var player = players[i]

		update_player(
			i + 1,
			player.player_name,
			player.coins,
			player.stars,
			player.player_color,
			player.items,
			int(ranks.get(i, i + 1)),
		)


func _rank_text(rank: int) -> String:
	match rank:
		1:
			return "1st"
		2:
			return "2nd"
		3:
			return "3rd"
		_:
			return str(rank) + "th"


func highlight_player(player_number: int):
	for i in range(4):
		var card = get_node("PlayersPanel/PlayerCard" + str(i + 1))

		if i + 1 == player_number:
			card.modulate = Color(1.0, 1.0, 0.6)
		else:
			card.modulate = Color.WHITE


func set_game_turn(current: int, maximum: int):
	$GameTurnLabel.text = "Turns:\n" + str(current) + " / " + str(maximum)


func show_game_over(players: Array):
	var sorted_players = players.duplicate()

	sorted_players.sort_custom(
		func(a, b):
			if a.stars != b.stars:
				return a.stars > b.stars

			if a.coins != b.coins:
				return a.coins > b.coins
			return a.player_number < b.player_number
	)

	var results: Array = []
	for player in sorted_players:
		results.append({
			"player_number": player.player_number,
			"player_name": player.player_name,
			"stars": player.stars,
			"coins": player.coins,
		})

	MinigameUI.show_results_panel($GameOverPanel, $GameOverPanel/ResultsLabel, "Game Over!", results)
	$GameOverPanel/ResultsLabel.offset_bottom = -144.0
	$GameOverPanel/RestartButton.grab_focus()


func set_dice_enabled(enabled: bool):
	$ActionButtons/DiceButton.disabled = not enabled


func show_custom_dice_prompt(initial_value: int):
	custom_dice_value = clampi(initial_value, 1, GameProtocol.DICE_MAX)
	_update_custom_dice_value()
	$CustomDicePanel.visible = true


func hide_custom_dice_prompt():
	$CustomDicePanel.visible = false


func _update_custom_dice_value():
	dice_choices.get_node("HBoxContainer/ValueLabel").text = str(custom_dice_value)


func show_event_message(message: String):
	var panel = $EventMessage
	var label = panel.get_node("Label")

	label.text = message
	panel.visible = true
	_push_event_log(message)


func hide_event_message():
	$EventMessage.visible = false


func _push_event_log(message: String) -> void:
	if message.strip_edges().is_empty():
		return
	_event_log.append(message)
	while _event_log.size() > EVENT_LOG_LIMIT:
		_event_log.pop_front()
	_render_event_log()


func _render_event_log() -> void:
	for i in range(_event_log_rows.size()):
		var row := _event_log_rows[i]
		if i < _event_log.size():
			row.text = _event_log[i]
			row.modulate = Color.WHITE if i == _event_log.size() - 1 else Color(1.0, 1.0, 1.0, 0.72)
		else:
			row.text = ""
			row.modulate = Color.WHITE


func show_shop(coins: int, inventory_full: bool = false):
	$ShopPanel.visible = true
	shop_choices.get_node("CoinsLabel").text = "Coins: " + str(coins) + (" (Inventory full)" if inventory_full else "")
	for item in GameProtocol.SHOP_ITEMS:
		var button_name := "Buy" + str(item).to_pascal_case() + "Button"
		shop_items.get_node(button_name).disabled = inventory_full or coins < GameProtocol.ITEM_DEFINITIONS[item]["cost"]


func hide_shop():
	$ShopPanel.visible = false


func show_star_menu(coins: int):
	$StarPanel.visible = true
	star_choices.get_node("CoinsLabel").text = "Coins: " + str(coins)
	star_choices.get_node("BuyStarButton").disabled = coins < GameProtocol.STAR_COST


func hide_star_menu():
	$StarPanel.visible = false


func show_boo_menu(coins: int, targets: Array, star_cost: int):
	$BooPanel.visible = true
	boo_selected_action = ""
	boo_targets = targets
	boo_coins = coins
	boo_choices.get_node("CoinsLabel").text = "Coins: " + str(coins)
	boo_choices.get_node("StealCoinsButton").disabled = false
	boo_choices.get_node("StealStarButton").disabled = coins < star_cost
	boo_choices.get_node("StealStarButton").text = "Steal a Star - %d Coins" % star_cost
	_update_boo_targets()


func hide_boo_menu():
	$BooPanel.visible = false
	boo_selected_action = ""
	boo_targets = []


func _update_boo_targets():
	var target_label = boo_choices.get_node("TargetLabel")
	var choosing_target := not boo_selected_action.is_empty()
	target_label.visible = choosing_target
	target_label.text = (
		"Choose who to steal coins from:"
		if boo_selected_action == GameProtocol.BOO_STEAL_COINS
		else "Choose who to steal a star from:"
	)

	for i in range(4):
		var button = boo_choices.get_node("BooTarget" + str(i + 1) + "Button")
		if i >= boo_targets.size():
			button.visible = false
			continue

		var target: Dictionary = boo_targets[i]
		button.visible = choosing_target
		button.text = "%s - %d coins / %d stars" % [
			str(target.get("playerName", "Player %d" % (i + 1))),
			int(target.get("coins", 0)),
			int(target.get("stars", 0)),
		]

		var eligible := false
		if boo_selected_action == GameProtocol.BOO_STEAL_COINS:
			eligible = int(target.get("coins", 0)) > 0
		elif boo_selected_action == GameProtocol.BOO_STEAL_STAR:
			eligible = int(target.get("stars", 0)) > 0
		button.disabled = not eligible


func _on_boo_steal_coins_button_pressed():
	boo_selected_action = GameProtocol.BOO_STEAL_COINS
	_update_boo_targets()


func _on_boo_steal_star_button_pressed():
	if boo_coins < GameProtocol.BOO_STAR_COST:
		return
	boo_selected_action = GameProtocol.BOO_STEAL_STAR
	_update_boo_targets()


func _on_boo_target_button_pressed(target_index: int):
	if boo_selected_action.is_empty():
		return
	if target_index < 0 or target_index >= boo_targets.size():
		return
	var target: Dictionary = boo_targets[target_index]
	var target_player := int(target.get("playerNumber", -1))
	if target_player < 1:
		return
	boo_steal_pressed.emit(boo_selected_action, target_player)


func _on_boo_leave_button_pressed():
	leave_boo_pressed.emit()


func _on_buy_mushroom_button_pressed():
	buy_mushroom_pressed.emit()


func _on_buy_move_star_button_pressed():
	buy_move_star_pressed.emit()


func _on_buy_custom_dice_button_pressed():
	buy_custom_dice_pressed.emit()


func _on_buy_double_dice_button_pressed():
	buy_double_dice_pressed.emit()


func _on_buy_curse_dice_button_pressed():
	buy_curse_dice_pressed.emit()


func _on_buy_gold_pipe_button_pressed():
	buy_gold_pipe_pressed.emit()


func _on_buy_swap_block_button_pressed():
	buy_swap_block_pressed.emit()


func _on_shop_leave_button_pressed():
	leave_shop_pressed.emit()


func _on_buy_star_button_pressed():
	buy_star_pressed.emit()


func _on_star_leave_button_pressed():
	leave_star_pressed.emit()


func show_item_menu(items: Array):
	var panel = $ItemPanel
	var container = item_choices
	var mushroom_button = container.get_node("MushroomButton")
	var move_star_button = container.get_node("MoveStarButton")
	var custom_dice_button = container.get_node("CustomDiceButton")
	var double_dice_button = container.get_node("DoubleDiceButton")
	var curse_dice_button = container.get_node("CurseDiceButton")
	var gold_pipe_button = container.get_node("GoldPipeButton")
	var swap_block_button = container.get_node("SwapBlockButton")

	panel.visible = true

	mushroom_button.visible = items.has("mushroom")
	mushroom_button.disabled = not items.has("mushroom")
	move_star_button.visible = items.has("move_star")
	move_star_button.disabled = not items.has("move_star")
	custom_dice_button.visible = items.has("custom_dice")
	custom_dice_button.disabled = not items.has("custom_dice")
	double_dice_button.visible = items.has("double_dice")
	double_dice_button.disabled = not items.has("double_dice")
	curse_dice_button.visible = items.has("curse_dice")
	curse_dice_button.disabled = not items.has("curse_dice")
	gold_pipe_button.visible = items.has("gold_pipe")
	gold_pipe_button.disabled = not items.has("gold_pipe")
	swap_block_button.visible = items.has("swap_block")
	swap_block_button.disabled = not items.has("swap_block")


func hide_item_menu():
	$ItemPanel.visible = false


func _on_use_item_button_pressed():
	use_item_pressed.emit()


func _on_mushroom_button_pressed():
	use_mushroom_pressed.emit()


func _on_move_star_button_pressed():
	use_move_star_pressed.emit()


func _on_custom_dice_button_pressed():
	use_custom_dice_pressed.emit()


func _on_custom_dice_left_button_pressed():
	custom_dice_value = max(1, custom_dice_value - 1)
	_update_custom_dice_value()


func _on_custom_dice_right_button_pressed():
	custom_dice_value = min(GameProtocol.DICE_MAX, custom_dice_value + 1)
	_update_custom_dice_value()


func _on_custom_dice_confirm_button_pressed():
	custom_dice_confirmed.emit(custom_dice_value)


func _on_double_dice_button_pressed():
	use_double_dice_pressed.emit()


func _on_curse_dice_button_pressed():
	use_curse_dice_pressed.emit()


func _on_gold_pipe_button_pressed():
	use_gold_pipe_pressed.emit()


func _on_swap_block_button_pressed():
	use_swap_block_pressed.emit()


func _on_close_button_pressed():
	close_item_menu_pressed.emit()


func _on_view_map_button_pressed():
	view_map_pressed.emit()


func set_view_map_active(active: bool):
	$ActionButtons/ViewMapButton.text = "Close Map" if active else "View Map"


func set_star_distance(distance: int):
	var value := str(distance) if distance >= 0 else "?"
	$ActionButtons/StarDistanceLabel.text = "Star Distance: " + value + " tiles"


func set_use_item_enabled(enabled: bool):
	$ActionButtons/UseItemButton.disabled = not enabled


func _update_control_hints() -> void:
	var slot := current_input_slot

	for entry in [["DiceButton", "roll"], ["UseItemButton", "item"], ["ViewMapButton", "map"]]:
		var button: Button = $ActionButtons.get_node(entry[0])

		button.icon = null if GameInput.touch_enabled else InputGlyphs.glyph(slot, entry[1])
		button.expand_icon = true
		button.add_theme_constant_override("icon_max_width", 28)
