extends RefCounted
## Public cosmetic definitions. Ownership is verified separately by the server.
const REM_ID := "rem_rezero"
const STANDARD_HEIGHT := 5.201200008392334
const REM_ROOT := "res://assets/characters/rem_rezero/"
const REM_VISUAL_REVISION := "rem-smile-20261224"

static func normalize_id(value: Variant) -> String:
	return REM_ID if value is String and value == REM_ID else ""

## Legacy profiles contain an empty skin field. Only an explicit choice of
## Bobux opts the owner out of the new personal default; names never grant it.
static func resolve_skin_id(allowed: bool, avatar: Variant = {}) -> String:
	if not allowed: return ""
	var source: Dictionary = avatar if avatar is Dictionary else {}
	if source.get("character_skin_choice_explicit",false) is bool and bool(source.get("character_skin_choice_explicit",false)):
		return normalize_id(source.get("character_skin_id",""))
	return REM_ID

static func profile_account_id(profile: Dictionary) -> String:
	var value: Variant = profile.get("id",profile.get("user_id",""))
	return value.strip_edges() if value is String else ""

static func preview_appearance(profile: Dictionary) -> Dictionary:
	var avatar: Dictionary = {}
	# Public profile data is the persistent source. Outfits may supply these
	# fields in future, but missing old outfit fields must not erase the choice.
	for key in ["avatar_data","avatar_outfit"]:
		var source: Variant = profile.get(key,{})
		if source is Dictionary:
			for field in ["character_skin_id","character_skin_choice_explicit","character_emotion"]:
				if source.has(field): avatar[field] = source[field]
	# Public profile alone never grants personal cosmetics.
	return {"skin_id":"","emotion":sanitize_emotion(avatar.get("character_emotion",{}))}

static func local_choices(allowed: bool) -> Array[Dictionary]:
	var result: Array[Dictionary] = [{"id":"","name":"Bobux"}]
	if allowed:
		result.append({"id":REM_ID,"name":"Рем (Re:Zero)"})
	return result

# Existing profiles and room snapshots may carry face controls. Keep the
# wire shape for compatibility, with a fresh dictionary per caller.
static func sanitize_emotion(_value: Variant) -> Dictionary:
	return {"smile":0.82, "tears":false, "intensity":0.0}
