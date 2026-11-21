class_name MinigameCatalog extends RefCounted

# Single place to register a minigame. The server only loads the session
# script; clients only load the scene.

const SESSION_PATHS := {
	"coin_scramble": "res://scripts/core/minigames/coin_scramble_session.gd",
	"button_mash": "res://scripts/core/minigames/button_mash_session.gd",
	"leaf_leap": "res://scripts/core/minigames/leaf_leap_session.gd",
	"speed_hockey": "res://scripts/core/minigames/speed_hockey_session.gd",
	"pushy_penguins": "res://scripts/core/minigames/minesweeper_session.gd",
}

const SCENE_PATHS := {
	"coin_scramble": "res://scenes/minigames/coin_scramble.tscn",
	"button_mash": "res://scenes/minigames/button_mash.tscn",
	"leaf_leap": "res://scenes/minigames/leaf_leap.tscn",
	"speed_hockey": "res://scenes/minigames/speed_hockey.tscn",
	"pushy_penguins": "res://scenes/minigames/minesweeper.tscn",
}


static func session_script(minigame_id: String) -> Script:
	if not SESSION_PATHS.has(minigame_id):
		return null
	return load(SESSION_PATHS[minigame_id]) as Script


static func scene(minigame_id: String) -> PackedScene:
	if not SCENE_PATHS.has(minigame_id):
		return null
	return load(SCENE_PATHS[minigame_id]) as PackedScene
