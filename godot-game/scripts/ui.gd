extends CanvasLayer

signal dice_pressed
signal restart_pressed
signal buy_mushroom_pressed
signal leave_shop_pressed
signal buy_star_pressed
signal leave_star_pressed
signal use_item_pressed
signal use_mushroom_pressed
signal close_item_menu_pressed


func _on_dice_button_pressed():
	dice_pressed.emit()


func _on_restart_button_pressed() -> void:
	restart_pressed.emit()


func set_dice_result(result: int):
	$TopBar/MarginContainer/HBoxContainer/DiceResult.text = \
		"Roll: " + str(result)


func set_turn(player_number: int, player_name: String):
	$TopBar/MarginContainer/HBoxContainer/TurnLabel.text = \
		player_name + "'s Turn"

	highlight_player(player_number)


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
			var item_name = str(item).capitalize()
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
		var card = get_node(
			"PlayersPanel/VBoxContainer/PlayerCard" +
			str(i + 1)
		)

		if i + 1 == player_number:
			card.modulate = Color(1.0, 1.0, 0.6)
		else:
			card.modulate = Color.WHITE


func set_game_turn(current: int, maximum: int):
	$TopBar/MarginContainer/HBoxContainer/GameTurnLabel.text = \
		"Turn " + str(current) + " / " + str(maximum)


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
	$TopBar/MarginContainer/HBoxContainer/DiceButton.disabled = not enabled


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

	panel.visible = true

	mushroom_button.visible = items.has("mushroom")
	mushroom_button.disabled = not items.has("mushroom")


func hide_item_menu():
	$ItemPanel.visible = false


func _on_use_item_button_pressed():
	use_item_pressed.emit()


func _on_mushroom_button_pressed():
	use_mushroom_pressed.emit()


func _on_close_button_pressed():
	close_item_menu_pressed.emit()


func set_use_item_enabled(enabled: bool):
	$TopBar/MarginContainer/HBoxContainer/UseItemButton.disabled = not enabled
