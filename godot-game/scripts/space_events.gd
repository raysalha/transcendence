extends "res://scripts/space_item_controller.gd"

var shop_choice := ""
var star_choice := ""


func setup(game_manager_ref, board_ref, ui_ref, turn_controller_ref):
	setup_item_controller(game_manager_ref, board_ref, ui_ref, turn_controller_ref)

	ui.buy_mushroom_pressed.connect(_on_buy_mushroom)
	ui.buy_custom_dice_pressed.connect(_on_buy_custom_dice)
	ui.buy_double_dice_pressed.connect(_on_buy_double_dice)
	ui.buy_curse_dice_pressed.connect(_on_buy_curse_dice)
	ui.buy_gold_pipe_pressed.connect(_on_buy_gold_pipe)
	ui.buy_swap_block_pressed.connect(_on_buy_swap_block)
	ui.leave_shop_pressed.connect(_on_leave_shop)

	ui.buy_star_pressed.connect(_on_buy_star)
	ui.leave_star_pressed.connect(_on_leave_star)


func show_message(message: String):
	ui.show_event_message(message)


func hide_message():
	ui.hide_event_message()


func resolve_passed_space(player):
	var space = board.get_space_by_id(player.space_id)
	if space == null:
		return

	# Star and shop interactions happen while passing a space, not only after the
	# final step, so a player cannot walk past a purchasable star.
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

		var affordable_items: Array = []
		for item_name in game_manager.SHOP_ITEMS:
			if player.coins >= game_manager.ITEM_DEFINITIONS[item_name]["cost"]:
				affordable_items.append(item_name)

		# A bot must satisfy both constraints: at least one affordable item and an
		# available inventory slot before it is allowed to buy anything.
		if not affordable_items.is_empty() and player.items.size() < player.MAX_ITEMS:
			var item_name = affordable_items.pick_random()
			game_manager.buy_item(player, item_name)
			show_message(player.player_name + " bought " + game_manager.ITEM_DEFINITIONS[item_name]["label"] + "!")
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

	if shop_choice != "leave":
		if game_manager.buy_item(player, shop_choice):
			show_message(player.player_name + " bought " + game_manager.ITEM_DEFINITIONS[shop_choice]["label"] + "!")
		else:
			show_message("You cannot buy that item!")

		await get_tree().create_timer(1.5).timeout
		hide_message()


func _on_buy_mushroom():
	shop_choice = "mushroom"


func _on_buy_custom_dice():
	shop_choice = "custom_dice"


func _on_buy_double_dice():
	shop_choice = "double_dice"


func _on_buy_curse_dice():
	shop_choice = "curse_dice"


func _on_buy_gold_pipe():
	shop_choice = "gold_pipe"


func _on_buy_swap_block():
	shop_choice = "swap_block"


func _on_leave_shop():
	shop_choice = "leave"


func _on_buy_star():
	star_choice = "buy"


func _on_leave_star():
	star_choice = "leave"
