extends Node2D

@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D

@export var player_color := Color.YELLOW
@export var player_number := 1
@export var character_id := 1
@export var is_bot := false

var space_id := 0
var is_moving := false
var coins := 10
var stars := 0
var player_name := ""
var items: Array[String] = []
var cursed_dice_next_roll := false
var bot_difficulty := 1


func _ready():
	queue_redraw()


func setup():
	setup_animations()
	animated_sprite.play("idle")
	queue_redraw()


func setup_animations():
	var idle_texture = load("res://assets/characters/%d/Idle_4.png" % character_id)
	var walk_texture = load("res://assets/characters/%d/Walk_6.png" % character_id)
	var jump_texture = load("res://assets/characters/%d/Jump_8.png" % character_id)
	var attack_texture = load("res://assets/characters/%d/Attack2_6.png" % character_id)

	var sprite_frames = SpriteFrames.new()

	sprite_frames.add_animation("idle")
	sprite_frames.set_animation_speed("idle", 8.0)
	sprite_frames.set_animation_loop("idle", true)

	for i in range(4):
		var frame = AtlasTexture.new()
		frame.atlas = idle_texture
		frame.region = Rect2(i * 32, 0, 32, 32)

		sprite_frames.add_frame("idle", frame)

	sprite_frames.add_animation("walk")
	sprite_frames.set_animation_speed("walk", 8.0)
	sprite_frames.set_animation_loop("walk", true)

	for i in range(6):
		var frame = AtlasTexture.new()
		frame.atlas = walk_texture
		frame.region = Rect2(i * 32, 0, 32, 32)

		sprite_frames.add_frame("walk", frame)

	sprite_frames.add_animation("jump")
	sprite_frames.set_animation_speed("jump", 48.0)
	sprite_frames.set_animation_loop("jump", false)

	for i in range(8):
		var frame = AtlasTexture.new()
		frame.atlas = jump_texture
		frame.region = Rect2(i * 32, 0, 32, 32)

		sprite_frames.add_frame("jump", frame)

	sprite_frames.add_animation("attack")
	sprite_frames.set_animation_speed("attack", 40.0)
	sprite_frames.set_animation_loop("attack", false)

	for i in range(6):
		var frame = AtlasTexture.new()
		frame.atlas = attack_texture
		frame.region = Rect2(i * 32, 0, 32, 32)

		sprite_frames.add_frame("attack", frame)

	animated_sprite.sprite_frames = sprite_frames


func _draw():
	var font := ThemeDB.fallback_font
	var name_font_size := 14

	var name_size := font.get_string_size(
		player_name,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		name_font_size
	)

	draw_string(
		font,
		Vector2(-name_size.x / 2.0, -32.0),
		player_name,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		name_font_size,
		Color.WHITE
	)


func move_to_space(target_position: Vector2, duration: float = 0.5):
	is_moving = true
	animated_sprite.play("walk")

	var movement_direction = target_position - position
	if abs(movement_direction.x) > 0.1:
		animated_sprite.flip_h = movement_direction.x < 0

	var tween := create_tween()
	tween.tween_property(self, "position", target_position, duration)

	await tween.finished

	position = target_position
	is_moving = false
	animated_sprite.play("idle")
