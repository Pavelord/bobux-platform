extends RefCounted

# The codec runs on Luau values before Variant conversion. This preserves
# numeric keys, byte strings, buffers and cyclic-table errors at the API.
static func bindings() -> Dictionary:
	return {"source": CODEC, "encode_buffer": Marshalls.raw_to_base64, "decode_buffer": _decode_buffer}


static func _decode_buffer(encoded: String) -> Variant:
	var decoded := Marshalls.base64_to_raw(encoded)
	return decoded if Marshalls.raw_to_base64(decoded) == encoded else null


const CODEC := """
return function(encode_buffer, decode_buffer)
	local functions = {}
	local MAX_DEPTH = 128
	local encoding_escapes = {
		['"'] = '\\\\"', ['\\\\'] = '\\\\\\\\', ['\\b'] = '\\\\b', ['\\f'] = '\\\\f',
		['\\n'] = '\\\\n', ['\\r'] = '\\\\r', ['\\t'] = '\\\\t',
	}
	local decoding_escapes = {
		['"'] = '"', ['\\\\'] = '\\\\', ['/'] = '/', b = '\\b', f = '\\f', n = '\\n', r = '\\r', t = '\\t',
	}
	local function quote(value)
		local escaped = string.gsub(value, '[%z\\1-\\31"\\\\]', function(byte)
			return encoding_escapes[byte] or string.format('\\\\u%04x', string.byte(byte))
		end)
		return '"' .. escaped .. '"'
	end

	local function encode(value, active, depth)
		local kind = type(value)
		if kind == 'string' then return quote(value) end
		if kind == 'boolean' then return tostring(value) end
		if kind == 'number' then
			if value == value and math.abs(value) < math.huge then return tostring(value) end
			local special = value ~= value and 'nan' or (value < 0 and '-inf' or 'inf')
			return '{"m":null,"t":"numeric","v":' .. quote(special) .. '}'
		end
		if kind == 'buffer' then
			return '{"m":null,"t":"buffer","base64":' .. quote(encode_buffer(value)) .. '}'
		end
		if kind ~= 'table' then return 'null' end
		if active[value] then error('tables cannot be cyclic', 0) end
		if depth >= MAX_DEPTH then error('JSON table nesting is too deep', 0) end
		if next(value) == nil then return '[]' end
		active[value] = true
		local entries = {}
		local length = rawlen(value)
		if length > 0 then
			for index = 1, length do entries[index] = encode(rawget(value, index), active, depth + 1) end
			active[value] = nil
			return '[' .. table.concat(entries, ',') .. ']'
		end
		for key, child in next, value do
			local key_kind = type(key)
			if key_kind == 'number' then key = tostring(math.modf(key))
			elseif key_kind ~= 'string' then error('Invalid table key type used', 0) end
			entries[#entries + 1] = quote(key) .. ':' .. encode(child, active, depth + 1)
		end
		active[value] = nil
		return '{' .. table.concat(entries, ',') .. '}'
	end

	function functions.JSONEncode(_self, value)
		return encode(value, {}, 0)
	end

	function functions.UrlEncode(_self, value)
		assert(type(value) == 'string', 'UrlEncode expects a string')
		return (string.gsub(value, '[^a-zA-Z0-9]', function(byte)
			return string.format('%%%02X', string.byte(byte))
		end))
	end

	function functions.JSONDecode(_self, input)
		assert(type(input) == 'string', 'JSONDecode expects a string')
		local cursor = 1
		local function fail() error("Can't parse JSON", 0) end
		local function whitespace()
			local _, last = string.find(input, '^[ \\t\\r\\n]*', cursor)
			cursor = last + 1
		end
		local function hex4()
			local hex = string.sub(input, cursor, cursor + 3)
			if #hex ~= 4 or not string.match(hex, '^%x+$') then fail() end
			cursor += 4
			return tonumber(hex, 16)
		end
		local function read_string()
			cursor += 1
			local parts = {}
			while true do
				local special = string.find(input, '["\\\\%z\\1-\\31]', cursor)
				if not special then fail() end
				parts[#parts + 1] = string.sub(input, cursor, special - 1)
				local token = string.sub(input, special, special)
				cursor = special + 1
				if token == '"' then return table.concat(parts) end
				if token ~= '\\\\' then fail() end
				local escaped = string.sub(input, cursor, cursor)
				cursor += 1
				if escaped == 'u' then
					local point = hex4()
					if point >= 0xD800 and point <= 0xDBFF then
						if string.sub(input, cursor, cursor + 1) ~= '\\\\u' then fail() end
						cursor += 2
						local low = hex4()
						if low < 0xDC00 or low > 0xDFFF then fail() end
						point = 0x10000 + (point - 0xD800) * 1024 + low - 0xDC00
					elseif point >= 0xDC00 and point <= 0xDFFF then fail() end
					parts[#parts + 1] = utf8.char(point)
				else
					local character = decoding_escapes[escaped]
					if not character then fail() end
					parts[#parts + 1] = character
				end
			end
		end
		local function read_number()
			local start = cursor
			local integer = string.match(input, '^-?%d+', cursor)
			if not integer or string.match(integer, '^-?0%d') then fail() end
			cursor += #integer
			if string.sub(input, cursor, cursor) == '.' then
				local fraction = string.match(input, '^%.%d+', cursor)
				if not fraction then fail() end
				cursor += #fraction
			end
			if string.match(input, '^[eE]', cursor) then
				local exponent = string.match(input, '^[eE][+%-]?%d+', cursor)
				if not exponent then fail() end
				cursor += #exponent
			end
			return tonumber(string.sub(input, start, cursor - 1))
		end
		local read_value
		local json_null = {}
		local function read_array(depth)
			cursor += 1
			whitespace()
			local entries = {}
			if string.sub(input, cursor, cursor) == ']' then cursor += 1; return entries end
			repeat
				local value = read_value(depth + 1)
				entries[#entries + 1] = value == nil and json_null or value
				whitespace()
				local delimiter = string.sub(input, cursor, cursor)
				cursor += 1
				if delimiter == ']' then break end
				if delimiter ~= ',' then fail() end
			until false
			-- Keep the array allocation so holes re-encode as null.
			for index = 1, #entries do
				if entries[index] == json_null then entries[index] = nil end
			end
			return entries
		end
		local function read_object(depth)
			cursor += 1
			whitespace()
			local fields = {}
			if string.sub(input, cursor, cursor) == '}' then cursor += 1; return fields end
			local marked = false
			repeat
				whitespace()
				if string.sub(input, cursor, cursor) ~= '"' then fail() end
				local key = read_string()
				whitespace()
				if string.sub(input, cursor, cursor) ~= ':' then fail() end
				cursor += 1
				local value = read_value(depth + 1)
				if key == 'm' then marked = value == nil end
				fields[key] = value
				whitespace()
				local delimiter = string.sub(input, cursor, cursor)
				cursor += 1
				if delimiter == '}' then break end
				if delimiter ~= ',' then fail() end
			until false
			if marked and fields.t == 'numeric' then
				if fields.v == 'inf' then return math.huge end
				if fields.v == '-inf' then return -math.huge end
				if fields.v == 'nan' then return 0 / 0 end
				error('invalid numeric node', 0)
			end
			if marked and fields.t == 'buffer' then
				local encoded = fields.base64
				if type(encoded) ~= 'string' or #encoded % 4 ~= 0 or not string.match(encoded, '^[a-zA-Z0-9+/]*=?=?$') then
					error('invalid buffer node', 0)
				end
				local value = decode_buffer(encoded)
				if value == nil then error('invalid buffer node', 0) end
				return value
			end
			return fields
		end
		read_value = function(depth)
			if depth >= MAX_DEPTH then fail() end
			whitespace()
			local token = string.sub(input, cursor, cursor)
			if token == '"' then return read_string() end
			if token == '[' then return read_array(depth) end
			if token == '{' then return read_object(depth) end
			if token == '-' or string.match(token, '^%d$') then return read_number() end
			if string.sub(input, cursor, cursor + 3) == 'true' then cursor += 4; return true end
			if string.sub(input, cursor, cursor + 4) == 'false' then cursor += 5; return false end
			if string.sub(input, cursor, cursor + 3) == 'null' then cursor += 4; return nil end
			fail()
		end
		local value = read_value(0)
		whitespace()
		if cursor ~= #input + 1 then fail() end
		return value
	end
	return functions
end
"""
