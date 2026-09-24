extends CanvasLayer

signal dice_pressed
signal restart_pressed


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
	player_color: Color
):
	var card = get_node(
		"PlayersPanel/VBoxContainer/PlayerCard" + str(player_number)
	)

	var name_label = card.get_node("VBoxContainer/NameLabel")
	var coins_label = card.get_node("VBoxContainer/CoinsLabel")
	var stars_label = card.get_node("VBoxContainer/StarsLabel")

	name_label.text = "● " + player_name
	name_label.modulate = player_color

	coins_label.text = "Coins: " + str(coins)
	stars_label.text = "Stars: " + str(stars)


func update_players(players: Array):
	for i in range(players.size()):
		var player = players[i]

		update_player(
			i + 1,
			player.player_name,
			player.coins,
			player.stars,
			player.player_color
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
