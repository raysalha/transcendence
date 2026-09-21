extends CanvasLayer

signal dice_pressed


func _on_dice_button_pressed():
	dice_pressed.emit()


func set_dice_result(result: int):
	$DiceResult.text = "Roll: " + str(result)


func set_turn(player_number: int):
	$TurnLabel.text = "Player " + str(player_number) + "'s Turn"
