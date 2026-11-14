class_name LeafLeapLayout extends RefCounted

# Shared leaf layout for Leaf Leap. Server and client must agree on which side
# every leaf sits on, so the pattern is deterministic and lives in one place.

const PLAYER_COUNT := 4
const ROW_HEIGHT := 58.0
const LEAF_OFFSET := 54.0
const YARD_PER_ROW := 1

# Left (-1) and right (+1) leaf sides. Runs never exceed three leaves on the
# same side, matching the original minigame. The pattern repeats every 16 rows.
const SIDES: Array[int] = [1, -1, 1, 1, -1, 1, -1, -1, -1, 1, 1, 1, -1, -1, 1, -1]


static func side_for_row(row: int) -> int:
	return int(SIDES[posmod(row, SIDES.size())])


static func yards_for_row(row: int) -> int:
	return maxi(row, 0) * YARD_PER_ROW
