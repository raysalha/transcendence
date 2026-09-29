extends CanvasLayer

signal dice_pressed
signal restart_pressed
signal buy_mushroom_pressed
signal buy_custom_dice_pressed
signal buy_double_dice_pressed
signal buy_curse_dice_pressed
signal buy_gold_pipe_pressed
signal buy_swap_block_pressed
signal leave_shop_pressed
signal buy_star_pressed
signal leave_star_pressed
signal use_item_pressed
signal use_mushroom_pressed
signal use_custom_dice_pressed
signal use_double_dice_pressed
signal use_curse_dice_pressed
signal use_gold_pipe_pressed
signal use_swap_block_pressed
signal close_item_menu_pressed
signal custom_dice_confirmed(value: int)

var custom_dice_value := 1
var current_player_number := 1


func _ready():
	_set_mouse_passthrough($PlayersPanel)


func _set_mouse_passthrough(node: Node):
	if node is Control:
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		_set_mouse_passthrough(child)


func _on_dice_button_pressed():
	dice_pressed.emit()


func _on_restart_button_pressed() -> void:
	restart_pressed.emit()


func set_dice_result(result: int):
	show_dice_roll("ROLL", [result], result)


func show_dice_roll(kind: String, parts: Array[int], total: int):
	var detail = ""
	if kind == "DOUBLE" or kind == "CURSED DOUBLE":
		detail = str(parts[0]) + " + " + str(parts[1])
	$DiceResult.text = kind + (": " + detail if not detail.is_empty() else ":") + "\n" + str(total)
	$DiceResult.visible = true


func set_dice_remaining(remaining: int):
	var lines = $DiceResult.text.split("\n")
	if lines.size() == 2:
		$DiceResult.text = lines[0] + "\n" + str(remaining)


func set_turn(player_number: int, player_name: String):
	current_player_number = player_number
	$TurnLabel.text = player_name + "'s Turn"
	call_deferred("_position_action_controls")

	highlight_player(player_number)


func set_current_player_is_human(is_human: bool):
	$DiceButton.visible = is_human
	$UseItemButton.visible = is_human
	if is_human:
		_position_action_controls()


func _position_action_controls():
	var viewport_size = get_viewport().get_visible_rect().size
	var is_left_corner = current_player_number == 1 or current_player_number == 3
	var is_top_corner = current_player_number == 1 or current_player_number == 2
	var card_y = 16.0 if is_top_corner else viewport_size.y - 121.0
	var controls_x = 212.0 if is_left_corner else viewport_size.x - 350.0

	$DiceButton.position = Vector2(controls_x, card_y)
	$UseItemButton.position = Vector2(controls_x, card_y + 38.0)


func update_player(
	player_number: int,
	player_name: String,
	coins: int,
	stars: int,
	player_color: Color,
	items: Array,
):
	var card = get_node("PlayersPanel/VBoxContainer/PlayerCard" + str(player_number))

	var name_label = card.get_node("VBoxContainer/NameLabel")
	var coins_label = card.get_node("VBoxContainer/CoinsLabel")
	var stars_label = card.get_node("VBoxContainer/StarsLabel")
	var inventory_label = card.get_node("VBoxContainer/InventoryLabel")

	name_label.text = "● " + player_name
	name_label.modulate = player_color

	coins_label.text = "Coins: " + str(coins)
	stars_label.text = "Stars: " + str(stars)

	if items.is_empty():
		inventory_label.text = "Items: None"
	else:
		var item_counts := {}
		for item in items:
			item_counts[item] = item_counts.get(item, 0) + 1

		var item_texts: Array[String] = []
		for item in item_counts:
			var item_name = str(item).replace("_", " ").capitalize()
			var count = item_counts[item]

			if count > 1:
				item_texts.append(item_name + " x" + str(count))
			else:
				item_texts.append(item_name)

		inventory_label.text = "Items: " + ", ".join(item_texts)


func update_players(players: Array):
	for i in range(players.size()):
		var player = players[i]

		update_player(
			i + 1,
			player.player_name,
			player.coins,
			player.stars,
			player.player_color,
			player.items,
		)


func highlight_player(player_number: int):
	for i in range(4):
		var card = get_node("PlayersPanel/VBoxContainer/PlayerCard" + str(i + 1))

		if i + 1 == player_number:
			card.modulate = Color(1.0, 1.0, 0.6)
		else:
			card.modulate = Color.WHITE


func set_game_turn(current: int, maximum: int):
	$GameTurnLabel.text = "Turns:\n" + str(current) + " / " + str(maximum)


func show_game_over(players: Array):
	var panel = $GameOverPanel
	var results = panel.get_node("CenterContainer/Panel/VBoxContainer/ResultsLabel")
	var sorted_players = players.duplicate()
	var text := ""

	sorted_players.sort_custom(
		func(a, b):
			if a.stars != b.stars:
				return a.stars > b.stars

			return a.coins > b.coins
	)

	for i in range(sorted_players.size()):
		var player = sorted_players[i]

		text += (
			str(i + 1) +
			". Player " +
			str(player.player_number) +
			"    " +
			"Stars: " +
			str(player.stars) +
			"    " +
			"Coins: " +
			str(player.coins) +
			"\n"
		)

	results.text = text
	panel.visible = true


func hide_game_over():
	$GameOverPanel.visible = false


func set_dice_enabled(enabled: bool):
	$DiceButton.disabled = not enabled


func show_custom_dice_prompt(initial_value: int):
	custom_dice_value = clampi(initial_value, 1, 6)
	_update_custom_dice_value()
	$CustomDicePanel.visible = true


func hide_custom_dice_prompt():
	$CustomDicePanel.visible = false


func _update_custom_dice_value():
	$CustomDicePanel/VBoxContainer/HBoxContainer/ValueLabel.text = str(custom_dice_value)


func show_event_message(message: String):
	var panel = $EventMessage
	var label = panel.get_node("Label")

	label.text = message
	panel.visible = true


func hide_event_message():
	$EventMessage.visible = false


func show_shop(coins: int):
	$ShopPanel.visible = true
	$ShopPanel/VBoxContainer/CoinsLabel.text = \
		"Coins: " + str(coins)

	$ShopPanel/VBoxContainer/BuyMushroomButton.disabled = coins < 5
	$ShopPanel/VBoxContainer/BuyCustomDiceButton.disabled = coins < 8
	$ShopPanel/VBoxContainer/BuyDoubleDiceButton.disabled = coins < 12
	$ShopPanel/VBoxContainer/BuyCurseDiceButton.disabled = coins < 8
	$ShopPanel/VBoxContainer/BuyGoldPipeButton.disabled = coins < 15
	$ShopPanel/VBoxContainer/BuySwapBlockButton.disabled = coins < 10


func hide_shop():
	$ShopPanel.visible = false


func show_star_menu(coins: int):
	$StarPanel.visible = true
	$StarPanel/VBoxContainer/CoinsLabel.text = "Coins: " + str(coins)
	$StarPanel/VBoxContainer/BuyStarButton.disabled = coins < 20


func hide_star_menu():
	$StarPanel.visible = false


func _on_buy_mushroom_button_pressed():
	buy_mushroom_pressed.emit()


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
	var container = panel.get_node("VBoxContainer")
	var mushroom_button = container.get_node("MushroomButton")
	var custom_dice_button = container.get_node("CustomDiceButton")
	var double_dice_button = container.get_node("DoubleDiceButton")
	var curse_dice_button = container.get_node("CurseDiceButton")
	var gold_pipe_button = container.get_node("GoldPipeButton")
	var swap_block_button = container.get_node("SwapBlockButton")

	panel.visible = true

	mushroom_button.visible = items.has("mushroom")
	mushroom_button.disabled = not items.has("mushroom")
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


func _on_custom_dice_button_pressed():
	use_custom_dice_pressed.emit()


func _on_custom_dice_left_button_pressed():
	custom_dice_value = max(1, custom_dice_value - 1)
	_update_custom_dice_value()


func _on_custom_dice_right_button_pressed():
	custom_dice_value = min(6, custom_dice_value + 1)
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


func set_use_item_enabled(enabled: bool):
	$UseItemButton.disabled = not enabled
