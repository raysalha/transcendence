extends Node2D

# Dedicated Minesweeper character node. Alive penguins switch between
# Idle_4, Run_6 and Death_8; no other character sheets are used here.

@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D

@export var character_id := 1

const IDLE_FRAMES := 4
const RUN_FRAMES := 6
const DEATH_FRAMES := 8
const IDLE_FPS := 4.0
const RUN_FPS := 6.0
const DEATH_FPS := 10.0


func setup(id: int) -> void:
	character_id = clampi(id, 1, 12)

	var frames := SpriteFrames.new()
	if frames.has_animation("default"):
		frames.remove_animation("default")

	_add_sheet(frames, "idle", "Idle_4.png", IDLE_FRAMES, IDLE_FPS)
	_add_sheet(frames, "run", "Run_6.png", RUN_FRAMES, RUN_FPS)
	_add_sheet(frames, "death", "Death_8.png", DEATH_FRAMES, DEATH_FPS)

	frames.set_animation_loop("idle", true)
	frames.set_animation_loop("run", true)
	frames.set_animation_loop("death", false)

	animated_sprite.sprite_frames = frames
	animated_sprite.play("idle")


func play_idle() -> void:
	if animated_sprite.animation != &"idle":
		animated_sprite.play("idle")


func play_run() -> void:
	if animated_sprite.animation != &"run":
		animated_sprite.play("run")


func play_death() -> void:
	if animated_sprite.animation != &"death":
		animated_sprite.play("death")


func _add_sheet(frames: SpriteFrames, animation: String, file_name: String, frame_count: int, fps: float) -> void:
	var path := "res://assets/characters/%d/%s" % [character_id, file_name]
	var texture := load(path) as Texture2D
	if texture == null:
		push_error("Missing Minesweeper sprite sheet: %s" % path)
		return

	frames.add_animation(animation)
	var frame_width := int(texture.get_width()) / frame_count
	for i in range(frame_count):
		var atlas := AtlasTexture.new()
		atlas.atlas = texture
		atlas.region = Rect2(float(i * frame_width), 0.0, float(frame_width), float(texture.get_height()))
		frames.add_frame(animation, atlas, 1.0 / fps)
