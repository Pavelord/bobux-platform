extends RefCounted

const FIRST_MILLISECOND := -17987443200000
const LAST_MILLISECOND := 253402300799999
const DAYS_PER_MONTH := [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
const SELF := "res://addons/roblox_runtime/roblox_datetime.gd"
static var _iso_date := RegEx.create_from_string(
	"^(\\d{4})(?:-(\\d{2})(?:-(\\d{2})(?:[Tt ](\\d{2}):(\\d{2})(?::(\\d{2})(?:\\.(\\d+))?)?(?:[Zz]|([+-])(\\d{2})(?::?(\\d{2}))?)?)?)?)?$"
)
static var _format_tokens := RegEx.create_from_string("\\[[^\\]]*\\]|YYYY|YY|MM|DD|HH|hh|mm|ss|SSS|A|a")

var lua_metatable: Variant = null
var __bobux_attribute_kind: String:
	get: return "DateTime"
var UnixTimestamp: int:
	get: return int(float(UnixTimestampMillis) / 1000.0)
var UnixTimestampMillis: int


func _init(milliseconds: int = 0) -> void:
	UnixTimestampMillis = milliseconds


static func library() -> Dictionary:
	return {
		"now": now,
		"fromUnixTimestamp": from_unix_timestamp,
		"fromUnixTimestampMillis": from_unix_timestamp_millis,
		"fromUniversalTime": from_universal_time,
		"fromLocalTime": from_local_time,
		"fromIsoDate": from_iso_date,
	}


static func now() -> RefCounted:
	return _at(floori(Time.get_unix_time_from_system() * 1000.0))


static func from_unix_timestamp(seconds: Variant) -> Variant:
	if not _number(seconds):
		return _error("DateTime.fromUnixTimestamp expects a finite number")
	return from_unix_timestamp_millis((ceil(float(seconds)) if seconds < 0 else floor(float(seconds))) * 1000.0)


static func from_unix_timestamp_millis(milliseconds: Variant) -> Variant:
	if not _number(milliseconds) or milliseconds < FIRST_MILLISECOND or milliseconds > LAST_MILLISECOND:
		return _error("DateTime timestamp is outside its valid range")
	return _at(int(milliseconds))


static func from_universal_time(year: Variant, month: Variant, day: Variant,
		hour: Variant = 0, minute: Variant = 0, second: Variant = 0, millisecond: Variant = 0) -> Variant:
	var stamp: Variant = _milliseconds(year, month, day, hour, minute, second, millisecond)
	if stamp == null:
		return _error("Invalid calendar date")
	return from_unix_timestamp_millis(stamp)


static func from_local_time(year: Variant, month: Variant, day: Variant,
		hour: Variant = 0, minute: Variant = 0, second: Variant = 0, millisecond: Variant = 0) -> Variant:
	var stamp: Variant = _milliseconds(year, month, day, hour, minute, second, millisecond)
	if stamp == null:
		return _error("Invalid calendar date")
	return from_unix_timestamp_millis(stamp - _local_offset_milliseconds())


static func from_iso_date(text: Variant) -> Variant:
	if not text is String or text.length() > 96:
		return null
	var parsed := _iso_date.search(text)
	if parsed == null:
		return null
	var hour := int(parsed.get_string(4))
	var minute := int(parsed.get_string(5))
	var second := int(parsed.get_string(6))
	var zone_hour := int(parsed.get_string(9))
	var zone_minute := int(parsed.get_string(10))
	if hour > 23 or minute > 59 or second > 59 or zone_hour > 23 or zone_minute > 59:
		return null
	var fraction := int((parsed.get_string(7) + "000").left(3))
	var month := parsed.get_string(2)
	var day := parsed.get_string(3)
	var stamp: Variant = _milliseconds(int(parsed.get_string(1)), 1 if month.is_empty() else int(month),
		1 if day.is_empty() else int(day), hour, minute, second, fraction)
	if stamp == null:
		return null
	var offset := (zone_hour * 60 + zone_minute) * 60000
	stamp -= offset if parsed.get_string(8) == "+" else -offset
	return _at(int(stamp)) if stamp >= FIRST_MILLISECOND and stamp <= LAST_MILLISECOND else null


static func _milliseconds(year: Variant, month: Variant, day: Variant,
		hour: Variant, minute: Variant, second: Variant, millisecond: Variant) -> Variant:
	for value in [year, month, day, hour, minute, second, millisecond]:
		if not _number(value):
			return null
	if year < 1400 or year >= 10000 or month < 1 or month >= 13 or day < 1 or day >= 32:
		return null
	var calendar_year := floori(year)
	var calendar_month := floori(month)
	var calendar_day := floori(day)
	var max_day: int = DAYS_PER_MONTH[calendar_month - 1]
	if calendar_month == 2 and calendar_year % 4 == 0 and (calendar_year % 100 != 0 or calendar_year % 400 == 0):
		max_day += 1
	if calendar_day > max_day:
		return null
	var unix_seconds := Time.get_unix_time_from_datetime_dict({
		"year": calendar_year, "month": calendar_month, "day": calendar_day,
	})
	return unix_seconds * 1000.0 + floor(float(hour)) * 3600000.0 + floor(float(minute)) * 60000.0 \
		+ floor(float(second)) * 1000.0 + floor(float(millisecond))


static func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))


static func _at(milliseconds: int) -> RefCounted:
	return (load(SELF) as Script).new(milliseconds)


static func _local_offset_milliseconds() -> int:
	return int(Time.get_time_zone_from_system().get("bias", 0)) * 60000


static func _calendar(milliseconds: int) -> Dictionary:
	var time := Time.get_datetime_dict_from_unix_time(floori(float(milliseconds) / 1000.0))
	return {"Year": time.year, "Month": time.month, "Day": time.day, "Hour": time.hour,
		"Minute": time.minute, "Second": time.second, "Millisecond": posmod(milliseconds, 1000)}


func ToUniversalTime(_self_arg: Variant = null) -> Dictionary:
	return _calendar(UnixTimestampMillis)


func ToLocalTime(_self_arg: Variant = null) -> Dictionary:
	return _calendar(UnixTimestampMillis + _local_offset_milliseconds())


func ToIsoDate(_self_arg: Variant = null) -> String:
	var time := ToUniversalTime()
	return "%04d-%02d-%02dT%02d:%02d:%02dZ" % [time.Year, time.Month, time.Day, time.Hour, time.Minute, time.Second]


func FormatUniversalTime(first: Variant, second: Variant = null, _locale: Variant = null) -> String:
	return _format_calendar(ToUniversalTime(), str(second if is_same(first, self) else first))


func FormatLocalTime(first: Variant, second: Variant = null, _locale: Variant = null) -> String:
	return _format_calendar(ToLocalTime(), str(second if is_same(first, self) else first))


static func _format_calendar(time: Dictionary, format: String) -> String:
	var tokens := {"YYYY": "%04d" % time.Year, "YY": "%02d" % (int(time.Year) % 100),
		"MM": "%02d" % time.Month, "DD": "%02d" % time.Day, "HH": "%02d" % time.Hour,
		"hh": "%02d" % ((int(time.Hour) + 11) % 12 + 1), "mm": "%02d" % time.Minute,
		"ss": "%02d" % time.Second, "SSS": "%03d" % time.Millisecond,
		"A": "AM" if time.Hour < 12 else "PM", "a": "am" if time.Hour < 12 else "pm"}
	var result := ""
	var cursor := 0
	for match_ in _format_tokens.search_all(format):
		var token := match_.get_string()
		result += format.substr(cursor, match_.get_start() - cursor)
		result += token.substr(1, token.length() - 2) if token.begins_with("[") else tokens[token]
		cursor = match_.get_end()
	return result + format.substr(cursor)


func __newindex(_lua: Variant, key: Variant, _value: Variant) -> Variant:
	return _error("%s is read-only" % str(key))


func __eq(_lua: Variant, other: Variant) -> bool:
	return _is_datetime(other) and UnixTimestampMillis == other.UnixTimestampMillis


func __lt(_lua: Variant, other: Variant) -> Variant:
	return UnixTimestampMillis < other.UnixTimestampMillis if _is_datetime(other) else _error("Expected DateTime")


func __le(_lua: Variant, other: Variant) -> Variant:
	return UnixTimestampMillis <= other.UnixTimestampMillis if _is_datetime(other) else _error("Expected DateTime")


func _is_datetime(other: Variant) -> bool:
	return other is RefCounted and other.get_script() == get_script()


func __tostring(_lua: Variant = null) -> String:
	return str(UnixTimestampMillis)


static func _error(message: String) -> Variant:
	return preload("res://addons/roblox_runtime/roblox_attribute_policy.gd").error_value(message)
