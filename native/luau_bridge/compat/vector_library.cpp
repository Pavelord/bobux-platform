#include "lua_libraries.h"
#include <classes/luaError.h>
#include <luaState.h>

namespace {
// Luau's math implementation operates on unboxed three-component vectors.
// Bobux exposes Godot Vector3 userdata: the Script prelude recognizes its
// metatable, CFrame and Part consume it, and callbacks must see that same type.
static_assert(LUA_VECTOR_SIZE == 3, "Bobux Vector3 needs a three-component Luau VM");

void boxVector(lua_State *L, int index) {
	const float *v = lua_tovector(L, index);
	const Vector3 result(v[0], v[1], v[2]);
	const bool failed = LuaState::pushVariantSafe(L, result).is_valid();
	if (failed)
		luaL_error(L, "Could not return a Vector3 from the vector library");
}

int callVectorFunction(lua_State *L) {
	const int argc = lua_gettop(L);
	for (int i = 1; i <= argc; ++i) {
		const Variant *value = LuaState::getUserdata(L, i);
		if (value && value->get_type() == Variant::Type::VECTOR3) {
			const Vector3 v = value->operator Vector3();
			lua_pushvector(L, v.x, v.y, v.z);
			lua_replace(L, i);
		}
	}
	// The pinned VM owns argument checking, component math, signed angles,
	// zero normalization and variadic min/max. No C++ owners across lua_call.
	lua_pushvalue(L, lua_upvalueindex(1));
	lua_insert(L, 1);
	lua_call(L, argc, 1);
	if (lua_type(L, -1) == LUA_TVECTOR)
		boxVector(L, -1);
	return 1;
}

// A VM-local, non-string registry slot is not confused with a script global.
char vectorLibraryKey;
} // namespace

void prepareVectorLibrary(lua_State *L) {
	// Initialize on a pristine VM, before host code can populate _LOADED or
	// shadow globals. Publish the frozen adapter only when base/vector binds.
	lua_pushcfunction(L, luaopen_vector);
	lua_call(L, 0, 1);
	const char *const functions[] = {
		"create", "magnitude", "normalize", "cross", "dot", "angle", "floor",
		"ceil", "abs", "sign", "clamp", "lerp", "max", "min"
	};
	for (const char *name : functions) {
		lua_rawgetfield(L, -1, name);
		lua_pushcclosurek(L, callVectorFunction, name, 1, nullptr);
		lua_setfield(L, -2, name);
	}
	for (const char *name : {"zero", "one"}) {
		lua_rawgetfield(L, -1, name);
		boxVector(L, -1);
		lua_setfield(L, -3, name);
		lua_pop(L, 1);
	}
	lua_setreadonly(L, -1, true);
	lua_pushlightuserdata(L, &vectorLibraryKey);
	lua_insert(L, -2);
	lua_rawset(L, LUA_REGISTRYINDEX);
	lua_pushnil(L);
	lua_setglobal(L, LUA_VECLIBNAME);
}

bool bindVectorLibrary(lua_State *L) {
	if (lua_getreadonly(L, LUA_GLOBALSINDEX))
		return false;
	lua_pushlightuserdata(L, &vectorLibraryKey);
	lua_rawget(L, LUA_REGISTRYINDEX);
	lua_rawsetfield(L, LUA_GLOBALSINDEX, LUA_VECLIBNAME);
	return true;
}
