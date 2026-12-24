extends RefCounted
## Display policy only. Reward ownership is granted by the authenticated event
## API; local inventory, a display name or editor previews never earn a theme.
const EVENT_ID := "halloween_2026"
const START_UNIX := 1790802000.0 # 1 October 2026, 00:00 Moscow.
const END_UNIX := 1793480400.0 # 1 November 2026, 00:00 Moscow.

# Visual season in Kaliningrad. Independent from the final day of gift grants.
static func winter_active(now: float) -> bool:
	return is_finite(now) and now >= Time.get_unix_time_from_datetime_string("2026-12-14T22:00:00") and now < Time.get_unix_time_from_datetime_string("2027-01-06T22:00:00")

static func is_active(now: float) -> bool:
	return is_finite(now) and now >= START_UNIX and now < END_UNIX

static func receipt_from_state(state: Dictionary, account_id: String) -> Dictionary:
	if account_id.is_empty() or state.get("event_id") != EVENT_ID or state.get("development_preview",false) != false: return {}
	if state.has("user_id") and state.user_id != account_id: return {}
	var gift: bool = state.get("gift_owned") is bool and state.get("gift_owned") == true
	var eligible: bool = state.get("eligible_for_pumpkin") is bool and state.get("eligible_for_pumpkin") == true
	var pumpkin: bool = state.get("pumpkin_owned") is bool and state.get("pumpkin_owned") == true
	# Older official event responses already prove a valid dated gift. Newer
	# responses also expose the permanent display entitlement explicitly.
	var granted := (gift and eligible) or pumpkin
	if state.has("theme_unlocked"): granted = granted and state.theme_unlocked is bool and state.theme_unlocked == true
	if not granted: return {}
	return {"event_id":EVENT_ID,"user_id":account_id,"unlocked":true,"source":"authenticated_event_state"}

static func has_receipt(receipts: Dictionary, account_id: String) -> bool:
	if account_id.is_empty(): return false
	var receipt: Variant = receipts.get(account_id,{})
	return receipt is Dictionary and receipt.get("event_id") == EVENT_ID and receipt.get("user_id") == account_id and receipt.get("unlocked") == true and receipt.get("source") == "authenticated_event_state"

static func can_select_halloween(now: float, unlocked: bool) -> bool:
	return is_active(now) or unlocked

static func effective_theme(choice: String, now: float, unlocked: bool) -> String:
	if choice == "classic": return "classic"
	if choice == "halloween": return "halloween" if can_select_halloween(now,unlocked) else "classic"
	if winter_active(now): return "winter"
	return "halloween" if is_active(now) else "classic"
