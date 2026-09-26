extends Node

var game_manager
var board
var ui
var turn_controller

var shop_choice := ""
var star_choice := ""


func setup(game_manager_ref, board_ref, ui_ref, turn_controller_ref):
	game_manager = game_manager_ref
	board = board_ref
	ui = ui_ref
	turn_controller = turn_controller_ref

	# Connect the menu buttons directly to the object that handles their actions.
	ui.buy_mushroom_pressed.connect(_on_buy_mushroom)
	ui.leave_shop_pressed.connect(_on_leave_shop)
	ui.buy_star_pressed.connect(_on_buy_star)
	ui.leave_star_pressed.connect(_on_leave_star)
	ui.use_item_pressed.connect(open_item_menu)
	ui.use_mushroom_pressed.connect(use_mushroom)
	ui.close_item_menu_pressed.connect(close_item_menu)


func show_message(message: String):
	ui.show_event_message(message)


func hide_message():
	ui.hide_event_message()


func resolve_passed_space(player):
	var space = board.get_space_by_id(player.space_id)
	if space == null:
		return

	if player.space_id == game_manager.star_space_id:
		await star_space_event(player)
	elif space["type"] == "shop":
		await shop_space_event(player)


func resolve_landed_space(player):
	var space = board.get_space_by_id(player.space_id)
	if space == null:
		return

	# Star and shop spaces are handled when passed, not again on landing.
	if player.space_id == game_manager.star_space_id or space["type"] == "shop":
		return

	match space["type"]:
		"blue":
			await blue_space_event(player)
		"red":
			await red_space_event(player)
		"event":
			await event_space_event(player)
		_:
			print("Unknown space type: ", space["type"])


func star_space_event(player):
	if player.is_bot:
		await get_tree().create_timer(0.75).timeout
		if player.coins >= game_manager.STAR_COST:
			if game_manager.buy_star(player):
				show_message(player.player_name + " bought a STAR!")
				await get_tree().create_timer(1.5).timeout
				hide_message()
				game_manager.move_star(board)
				return

		show_message(player.player_name + " passed on the star.")
		await get_tree().create_timer(1.5).timeout
		hide_message()
		return

	star_choice = ""
	ui.show_star_menu(player.coins)
	while star_choice == "":
		await get_tree().process_frame
	ui.hide_star_menu()

	if star_choice == "buy":
		if game_manager.buy_star(player):
			show_message(player.player_name + " bought a STAR!")
			await get_tree().create_timer(1.5).timeout
			hide_message()
			game_manager.move_star(board)
		else:
			show_message("Not enough coins to buy the star!")
			await get_tree().create_timer(1.5).timeout
			hide_message()


func blue_space_event(player):
	game_manager.add_coins(player, 3)
	show_message(player.player_name + " gained 3 coins!")
	await get_tree().create_timer(1.5).timeout
	hide_message()


func red_space_event(player):
	game_manager.remove_coins(player, 3)
	show_message(player.player_name + " lost 3 coins!")
	await get_tree().create_timer(1.5).timeout
	hide_message()


func event_space_event(player):
	var event = randi_range(0, 2)
	var message := ""

	match event:
		0:
			game_manager.add_coins(player, 5)
			message = player.player_name + " found 5 coins!"
		1:
			game_manager.remove_coins(player, 5)
			message = player.player_name + " lost 5 coins!"
		2:
			game_manager.add_coins(player, 10)
			message = player.player_name + " found 10 coins!"

	show_message(message)
	await get_tree().create_timer(1.5).timeout
	hide_message()


func shop_space_event(player):
	if player.is_bot:
		if randf() < 0.5:
			show_message(player.player_name + " decided not to buy anything.")
			await get_tree().create_timer(1.5).timeout
			hide_message()
			return

		var can_buy_mushroom = (
			player.coins >= game_manager.MUSHROOM_COST
			and player.items.size() < player.MAX_ITEMS
			and not player.has_item("mushroom")
		)

		if can_buy_mushroom and game_manager.buy_item(player, "mushroom"):
			show_message(player.player_name + " bought a Mushroom!")
		else:
			show_message(player.player_name + " left the shop.")

		await get_tree().create_timer(1.5).timeout
		hide_message()
		return

	shop_choice = ""
	ui.show_shop(player.coins)
	while shop_choice == "":
		await get_tree().process_frame
	ui.hide_shop()

	if shop_choice == "mushroom":
		if game_manager.buy_item(player, "mushroom"):
			show_message(player.player_name + " bought a Mushroom!")
		else:
			show_message("You cannot buy that item!")

		await get_tree().create_timer(1.5).timeout
		hide_message()


func open_item_menu():
	if game_manager.turn_in_progress or game_manager.game_over_state:
		return

	var player = game_manager.players[game_manager.current_player]
	if player.is_bot:
		return

	if player.items.is_empty():
		show_message("You have no items!")
		return

	ui.show_item_menu(player.items)


func use_mushroom():
	if game_manager.turn_in_progress:
		return

	var player = game_manager.players[game_manager.current_player]
	if player.is_bot:
		return
	if not player.remove_item("mushroom"):
		return

	turn_controller.pending_dice_bonus += game_manager.MUSHROOM_BONUS
	game_manager.players_updated.emit()
	ui.set_use_item_enabled(not player.items.is_empty())
	ui.hide_item_menu()
	show_message(player.player_name + " will use a Mushroom on the next roll!")


func close_item_menu():
	ui.hide_item_menu()


func _on_buy_mushroom():
	shop_choice = "mushroom"


func _on_leave_shop():
	shop_choice = "leave"


func _on_buy_star():
	star_choice = "buy"


func _on_leave_star():
	star_choice = "leave"
