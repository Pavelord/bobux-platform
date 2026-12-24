#include "luaByteString.h"
#include <godot_cpp/classes/ref.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <cstring>

void LuaByteString::_bind_methods() {
	ClassDB::bind_static_method("LuaByteString", D_METHOD("from_bytes", "bytes"), &LuaByteString::fromBytes);
	ClassDB::bind_method(D_METHOD("get_bytes"), &LuaByteString::getBytes);
	ClassDB::bind_method(D_METHOD("set_bytes", "bytes"), &LuaByteString::setBytes);
}

static bool text_utf8(const unsigned char *bytes, size_t length, bool &ascii) {
	// Godot treats a leading UTF-8 BOM as text encoding metadata. Lua does not.
	if (length >= 3 && bytes[0] == 0xef && bytes[1] == 0xbb && bytes[2] == 0xbf) return false;
	for (size_t i = 0; i < length;) {
		const unsigned char first = bytes[i++];
		if (first == 0) return false;
		if (first < 0x80) continue;
		ascii = false;
		int rest;
		if (first >= 0xc2 && first <= 0xdf) rest = 1;
		else if (first >= 0xe0 && first <= 0xef) rest = 2;
		else if (first >= 0xf0 && first <= 0xf4) rest = 3;
		else return false;
		if (length - i < static_cast<size_t>(rest)) return false;
		if ((first == 0xe0 && bytes[i] < 0xa0) || (first == 0xed && bytes[i] > 0x9f)
			|| (first == 0xf0 && bytes[i] < 0x90) || (first == 0xf4 && bytes[i] > 0x8f)) return false;
		for (int n = 0; n < rest; n++) if ((bytes[i++] & 0xc0) != 0x80) return false;
	}
	return true;
}

Variant LuaByteString::fromRaw(const char *bytes, size_t length) {
	if (length == 0) return String();
	bool ascii = true;
	if (text_utf8(reinterpret_cast<const unsigned char *>(bytes), length, ascii)) {
		String text;
		text.parse_utf8(bytes, static_cast<int>(length));
		// Property names and ordinary API keys are ASCII. No re-encoding or
		// extra allocation is needed after their byte validation above.
		if (ascii) return text;
		const CharString encoded = text.utf8();
		if (static_cast<size_t>(encoded.length()) == length && std::memcmp(bytes, encoded.get_data(), length) == 0) return text;
	}
	Ref<LuaByteString> result;
	result.instantiate();
	PackedByteArray data;
	data.resize(static_cast<int64_t>(length));
	std::memcpy(data.ptrw(), bytes, length);
	result->setBytes(data);
	return result;
}

Variant LuaByteString::fromBytes(PackedByteArray bytes) {
	return fromRaw(reinterpret_cast<const char *>(bytes.ptr()), static_cast<size_t>(bytes.size()));
}
