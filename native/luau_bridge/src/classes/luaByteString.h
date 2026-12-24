#ifndef LUABYTESTRING_H
#define LUABYTESTRING_H

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/variant.hpp>

using namespace godot;

// Godot String cannot represent every Lua byte string. This carrier is never
// exposed as Lua userdata: pushVariant restores an actual LUA_TSTRING.
class LuaByteString : public RefCounted {
	GDCLASS(LuaByteString, RefCounted);
protected:
	static void _bind_methods();
private:
	PackedByteArray data;
public:
	static Variant fromBytes(PackedByteArray bytes);
	static Variant fromRaw(const char *bytes, size_t length);
	PackedByteArray getBytes() const { return data; }
	void setBytes(PackedByteArray bytes) { data = bytes; }
};

#endif
