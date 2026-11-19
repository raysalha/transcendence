extends Node2D

const COIN_TEXTURE := preload("res://assets/iconpack/coin.png")
const ITEM_TEXTURES := {
	"mushroom": preload("res://assets/iconpack/mushroom.png"),
	"move_star": preload("res://assets/iconpack/star.png"),
	"custom_dice": preload("res://assets/iconpack/custom_dice.png"),
	"double_dice": preload("res://assets/iconpack/double_dice.png"),
	"curse_dice": preload("res://assets/iconpack/curse_dice.png"),
	"gold_pipe": preload("res://assets/iconpack/gold_pipe.png"),
	"swap_block": preload("res://assets/iconpack/swap_block.png"),
}
const FEEDBACK_OUTLINE := Color(0.03, 0.12, 0.18, 1)
const FEEDBACK_GAIN_COLOR := Color(0.45, 1.0, 0.55, 1)
const FEEDBACK_LOSS_COLOR := Color(1.0, 0.42, 0.42, 1)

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


# Returns how long the caller should wait for the feedback to finish. Effects
# are anchored to this player so they follow camera and board placement tweens.
func play_item_used(item_name: String) -> float:
	var texture: Texture2D = ITEM_TEXTURES.get(item_name)
	if texture == null:
		return 0.0

	var icon := Sprite2D.new()
	icon.texture = texture
	icon.scale = _icon_scale(texture, 146.0)
	icon.position = Vector2(0.0, -16.0)
	icon.modulate.a = 0.0
	icon.z_index = 30
	add_child(icon)

	var tween := create_tween()
	tween.tween_property(icon, "modulate:a", 1.0, 0.08)
	tween.parallel().tween_property(icon, "position", Vector2(8.0, -66.0), 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(icon, "scale", icon.scale * 0.5, 0.42)
	tween.parallel().tween_property(icon, "rotation", 0.6 if randf() < 0.5 else -0.6, 0.42)
	tween.tween_property(icon, "modulate:a", 0.0, 0.14)
	tween.tween_callback(icon.queue_free)
	return 0.64


func play_coins_changed(amount: int) -> float:
	if amount == 0:
		return 0.0

	var gained := amount > 0
	var count := mini(abs(amount), 10)
	var stagger := 0.07
	var move_duration := 0.34
	var total_duration := 0.12 + float(count - 1) * stagger + move_duration + 0.12

	for i in range(count):
		var spread := (float(i) - float(count - 1) / 2.0) * 8.0
		var start_position := Vector2(spread, -74.0) if gained else Vector2(spread * 0.4, -14.0)
		var end_position := Vector2(spread * 0.35, -12.0) if gained else Vector2(spread * 1.6, -76.0)
		_spawn_coin(start_position, end_position, float(i) * stagger, move_duration, gained)

	_spawn_coin_label(amount)
	return total_duration + 0.1


func _spawn_coin(start_position: Vector2, end_position: Vector2, delay: float, move_duration: float, gained: bool) -> void:
	var coin := Sprite2D.new()
	coin.texture = COIN_TEXTURE
	coin.scale = _icon_scale(COIN_TEXTURE, 34.0)
	coin.position = start_position
	coin.modulate.a = 0.0
	coin.z_index = 30
	add_child(coin)

	var tween := create_tween()
	tween.tween_interval(delay)
	tween.tween_property(coin, "modulate:a", 1.0, 0.08)
	tween.parallel().tween_property(coin, "position", end_position, move_duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT if gained else Tween.EASE_IN)
	tween.parallel().tween_property(coin, "scale", coin.scale * (0.7 if gained else 0.55), move_duration)
	tween.tween_property(coin, "modulate:a", 0.0, 0.12)
	tween.tween_callback(coin.queue_free)


func _spawn_coin_label(amount: int) -> void:
	var label := Label.new()
	label.text = ("+%d" % amount) if amount > 0 else str(amount)
	label.add_theme_font_size_override("font_size", 30)
	label.add_theme_color_override("font_color", FEEDBACK_GAIN_COLOR if amount > 0 else FEEDBACK_LOSS_COLOR)
	label.add_theme_constant_override("outline_size", 6)
	label.add_theme_color_override("font_outline_color", FEEDBACK_OUTLINE)
	label.position = Vector2(34.0, -46.0)
	label.z_index = 40
	add_child(label)

	var tween := create_tween()
	tween.tween_interval(0.05)
	tween.tween_property(label, "position", Vector2(34.0, -68.0), 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(label, "modulate:a", 0.0, 0.35)
	tween.tween_callback(label.queue_free)


func _icon_scale(texture: Texture2D, target_size: float) -> Vector2:
	var size := texture.get_size()
	var longest := maxf(size.x, size.y)
	if longest <= 0.0:
		return Vector2.ONE
	return Vector2.ONE * (target_size / longest)
