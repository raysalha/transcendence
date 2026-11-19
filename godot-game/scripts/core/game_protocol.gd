class_name GameProtocol extends RefCounted

# Client -> Server requests
const REQ_AUTHENTICATE := "authenticate"
const REQ_CREATE_ROOM := "create_room"
const REQ_JOIN_ROOM := "join_room"
const REQ_GET_STATE := "get_state"
const REQ_ROLL_DICE := "roll_dice"
const REQ_MOVE_PLAYER := "move_player"
const REQ_CHOOSE_PATH := "choose_path"
const REQ_USE_ITEM := "use_item"
const REQ_BUY_ITEM := "buy_item"
const REQ_LEAVE_SHOP := "leave_shop"
const REQ_BOO_STEAL := "boo_steal"
const REQ_LEAVE_BOO := "leave_boo"
const REQ_BUY_STAR := "buy_star"
const REQ_LEAVE_STAR := "leave_star"
const REQ_END_TURN := "end_turn"
const REQ_SET_ROOM_SETTINGS := "set_room_settings"
const REQ_ADD_BOT := "add_bot"
const REQ_REMOVE_BOT := "remove_bot"
const REQ_UPDATE_BOT := "update_bot"
const REQ_SET_CHARACTER := "set_character"
const REQ_LEAVE_ROOM := "leave_room"
const REQ_START_GAME := "start_game"
const REQ_ROLL_TURN_ORDER := "roll_turn_order"
const REQ_GET_TURN_ORDER := "get_turn_order"
const REQ_ATTACH := "attach"

# Server -> Client events
const EVT_CONNECTED := "connected"
const EVT_ROOM_CREATED := "room_created"
const EVT_ROOM_STATE := "room_state"
const EVT_TURN_ORDER_STATE := "turn_order_state"
const EVT_TURN_ORDER_COMPLETE := "turn_order_complete"
const EVT_GAME_STATE := "game_state"
const EVT_DICE_ROLLED := "dice_rolled"
const EVT_PLAYER_MOVED := "player_moved"
const EVT_PATH_CHOICE_REQUIRED := "path_choice_required"
const EVT_ENCOUNTER_REQUIRED := "encounter_required"
const EVT_EVENT_MESSAGE := "event_message"
const EVT_TURN_CHANGED := "turn_changed"
const EVT_GAME_OVER := "game_over"
const EVT_LEFT_ROOM := "left_room"
const EVT_ERROR := "error"
const EVT_PONG := "pong"

# Encounter kinds
const ENCOUNTER_STAR := "star"
const ENCOUNTER_SHOP := "shop"
const ENCOUNTER_BOO := "boo"

# Dice modes
const DICE_ROLL := "ROLL"
const DICE_CUSTOM := "CUSTOM"
const DICE_DOUBLE := "DOUBLE"
const DICE_CURSED := "CURSED"
const DICE_CURSED_DOUBLE := "CURSED_DOUBLE"

# Game constants
const PLAYER_COUNT := 4
const DICE_MAX := 10
const STAR_COST := 20
const MUSHROOM_BONUS := 3
const MAX_ITEMS := 3
const MAX_TURNS := 20
const BANK_PASS_FEE := 5
const EVENT_MESSAGE_DURATION := 1.5
const BANK_PAUSE_DURATION := 0.1

# Boo space
const BOO_STAR_COST := 50
const BOO_COIN_MIN := 1
const BOO_COIN_MAX := 15
const BOO_STEAL_COINS := "coins"
const BOO_STEAL_STAR := "star"

const ITEM_DEFINITIONS := {
	"mushroom": {"label": "Mushroom", "cost": 5},
	"move_star": {"label": "Move Star", "cost": 5},
	"custom_dice": {"label": "Custom Dice", "cost": 8},
	"double_dice": {"label": "Double Dice", "cost": 12},
	"curse_dice": {"label": "Curse Dice", "cost": 8},
	"gold_pipe": {"label": "Gold Pipe", "cost": 15},
	"swap_block": {"label": "Swap Block", "cost": 10},
}

const SHOP_ITEMS := ["mushroom", "move_star", "custom_dice", "double_dice", "curse_dice", "gold_pipe", "swap_block"]


# Both hosts copy at emission so queued local events cannot alias session data.
static func connect_session(session: GameSession, deliver: Callable) -> void:
	var send := func(event: Dictionary): deliver.call(event.duplicate(true))
	var state := func(): send.call({"type": "game_state", "state": session.to_state_dict()})
	session.state_changed.connect(state)
	session.players_updated.connect(state)
	session.dice_rolled.connect(func(pn, result, kind, parts): send.call({"type": "dice_rolled", "playerNumber": pn, "result": result, "kind": kind, "parts": parts}))
	session.player_moved.connect(func(pn, spaces, finished): send.call({"type": "player_moved", "playerNumber": pn, "spacesVisited": spaces, "finished": finished}))
	session.path_choice_required.connect(func(pn, options): send.call({"type": "path_choice_required", "playerNumber": pn, "options": options}))
	session.encounter_required.connect(func(pn, encounter): send.call({"type": "encounter_required", "playerNumber": pn, "encounter": encounter}))
	session.event_message.connect(func(message): send.call({"type": "event_message", "message": message}))
	session.turn_changed.connect(func(player, turn): send.call({"type": "turn_changed", "currentPlayer": player, "currentTurn": turn}))
	session.game_over.connect(func(players): send.call({"type": "game_over", "players": players}))
	session.minigame_started.connect(func(name, snapshot): send.call({"type": "minigame_started", "minigame": name, "state": snapshot}))
	session.minigame_state_updated.connect(func(snapshot): send.call({"type": "minigame_state_updated", "state": snapshot}))
	session.minigame_finished.connect(func(results): send.call({"type": "minigame_finished", "results": results}))


static func dispatch_request(session: GameSession, player_number: int, message: Dictionary) -> bool:
	match message.get("type", ""):
		"roll_dice": session.request_roll(player_number, int(message.get("customValue", -1)))
		"move_player": session.request_move(player_number)
		"choose_path": session.request_choose_path(player_number, int(message.get("spaceId", -1)))
		"use_item": session.request_use_item(player_number, str(message.get("itemName", "")))
		"buy_item": session.request_buy_item(player_number, str(message.get("itemName", "")))
		"leave_shop": session.request_leave_shop(player_number)
		"boo_steal": session.request_boo_steal(player_number, str(message.get("action", "")), int(message.get("targetPlayer", -1)))
		"leave_boo": session.request_leave_boo(player_number)
		"buy_star": session.request_buy_star(player_number)
		"leave_star": session.request_leave_star(player_number)
		"end_turn": session.request_end_turn(player_number)
		"minigame_input":
			if message.get("input") is Dictionary:
				session.request_minigame_input(player_number, message["input"])
		_: return false
	return true
