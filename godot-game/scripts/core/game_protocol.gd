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
const REQ_BUY_STAR := "buy_star"
const REQ_LEAVE_STAR := "leave_star"
const REQ_END_TURN := "end_turn"
const REQ_SET_ROOM_SETTINGS := "set_room_settings"
const REQ_ADD_BOT := "add_bot"
const REQ_REMOVE_BOT := "remove_bot"
const REQ_LEAVE_ROOM := "leave_room"
const REQ_START_GAME := "start_game"
const REQ_ATTACH := "attach"

# Server -> Client events
const EVT_CONNECTED := "connected"
const EVT_ROOM_CREATED := "room_created"
const EVT_ROOM_STATE := "room_state"
const EVT_GAME_STARTING := "game_starting"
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

# Dice modes
const DICE_ROLL := "ROLL"
const DICE_CUSTOM := "CUSTOM"
const DICE_DOUBLE := "DOUBLE"
const DICE_CURSED := "CURSED"
const DICE_CURSED_DOUBLE := "CURSED_DOUBLE"

# Game constants
const PLAYER_COUNT := 4
const STAR_COST := 20
const MUSHROOM_BONUS := 3
const MAX_ITEMS := 3
const MAX_TURNS := 20

const ITEM_DEFINITIONS := {
	"mushroom": {"label": "Mushroom", "cost": 5},
	"custom_dice": {"label": "Custom Dice", "cost": 8},
	"double_dice": {"label": "Double Dice", "cost": 12},
	"curse_dice": {"label": "Curse Dice", "cost": 8},
	"gold_pipe": {"label": "Gold Pipe", "cost": 15},
	"swap_block": {"label": "Swap Block", "cost": 10},
}

const SHOP_ITEMS := ["mushroom", "custom_dice", "double_dice", "curse_dice", "gold_pipe", "swap_block"]
