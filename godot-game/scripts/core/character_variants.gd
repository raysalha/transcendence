class_name CharacterVariants extends RefCounted

# The player only chooses one of three unique characters. Each unique
# character owns four color variants, assigned by seat order when several
# players pick the same character.
const FAMILIES := {
	1: [1, 4, 5, 6],
	2: [2, 7, 8, 9],
	3: [3, 10, 11, 12],
}

static func clamp_choice(choice: int) -> int:
	return clampi(choice, 1, 3)


static func archetype_for_asset(asset_id: int) -> int:
	for choice in [1, 2, 3]:
		if FAMILIES[choice].has(asset_id):
			return choice
	return clamp_choice(asset_id)


static func asset_for(choice: int, already_used: int) -> int:
	var family: Array = FAMILIES[clamp_choice(choice)]
	return int(family[clampi(already_used, 0, family.size() - 1)])


# Resolves a list of picked characters (1-3) to asset IDs (1-12) by seat order.
static func resolve_many(choices: Array) -> Array[int]:
	var used := {1: 0, 2: 0, 3: 0}
	var resolved: Array[int] = []

	for raw in choices:
		var choice := clamp_choice(int(raw))
		resolved.append(asset_for(choice, used[choice]))
		used[choice] = int(used[choice]) + 1

	return resolved
