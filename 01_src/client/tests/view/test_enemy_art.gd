extends GutTest
## 구현사항 31 §3-2: 적 시트 경로·방향 규칙

const S := EnemyArt.Dir.SOUTH
const E := EnemyArt.Dir.EAST
const N := EnemyArt.Dir.NORTH
const W := EnemyArt.Dir.WEST


func after_each() -> void:
	EnemyArt.clear_overrides()


func test_facing_four_directions() -> void:
	assert_eq(EnemyArt.facing(Vector2(5, 0), S), E)
	assert_eq(EnemyArt.facing(Vector2(-5, 1), S), W)
	assert_eq(EnemyArt.facing(Vector2(1, 6), E), S)
	assert_eq(EnemyArt.facing(Vector2(0, -6), E), N)


func test_facing_keeps_previous_on_tiny_move() -> void:
	assert_eq(EnemyArt.facing(Vector2(0.2, 0.1), W), W)
	assert_eq(EnemyArt.facing(Vector2.ZERO, N), N)


func test_facing_tie_prefers_horizontal() -> void:
	assert_eq(EnemyArt.facing(Vector2(3, 3), N), E)


func test_missing_sheet_is_null() -> void:
	assert_null(EnemyArt.load_sheet("no_such_enemy"))


func test_sheet_path_format() -> void:
	assert_eq(EnemyArt.sheet_path("basic"), "res://assets/sprites/enemies/enemy_basic_walk.png")


func test_override_and_frame_math() -> void:
	var img := Image.create(48 * 6, 48 * 4, false, Image.FORMAT_RGBA8)
	var tex := ImageTexture.create_from_image(img)
	EnemyArt.set_override("fake", tex)
	assert_eq(EnemyArt.load_sheet("fake"), tex)
	assert_eq(EnemyArt.frame_size(tex), 48)
	assert_eq(EnemyArt.frame_count(tex), 6)
