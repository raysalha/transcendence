extends CanvasLayer

signal dice_pressed


func _on_dice_button_pressed():
	dice_pressed.emit()


func set_dice_result(result: int):
	$TopBar/MarginContainer/HBoxContainer/DiceResult.text = \
		"Roll: " + str(result)


func set_turn(player_number: int):
	$TopBar/MarginContainer/HBoxContainer/TurnLabel.text = \
		"Player " + str(player_number) + "'s Turn"

	highlight_player(player_number)


func update_player(
	player_number: int,
	coins: int,
	stars: int,
	player_color: Color
):
	var card = get_node(
		"PlayersPanel/VBoxContainer/PlayerCard" +
		str(player_number)
	)

	var name_label = card.get_node("VBoxContainer/NameLabel")
	var coins_label = card.get_node("VBoxContainer/CoinsLabel")
	var stars_label = card.get_node("VBoxContainer/StarsLabel")

	name_label.text = "● PLAYER " + str(player_number)
	name_label.modulate = player_color

	coins_label.text = "Coins: " + str(coins)
	stars_label.text = "Stars: " + str(stars)


func update_players(players: Array):
	for i in range(players.size()):
		var player = players[i]

		update_player(
			i + 1,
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


func set_dice_enabled(enabled: bool):
	$TopBar/MarginContainer/HBoxContainer/DiceButton.disabled = not enabled


func show_event_message(message: String):
	var panel = $EventMessage
	var label = panel.get_node("Label")

	label.text = message
	panel.visible = true


func hide_event_message():
	$EventMessage.visible = false
