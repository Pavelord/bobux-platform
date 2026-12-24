#include "luaState.h"
#include "lua/lua.h"

#include <classes/luaAPI.h>
#include <classes/luaByteString.h>
#include <classes/luaCallable.h>
#include <classes/luaCallableExtra.h>
#include <classes/luaCoroutine.h>
#include <classes/luaError.h>
#include <classes/luaFunctionRef.h>
#include <classes/luaTuple.h>
#include <lua_libraries.h>
#include <algorithm>
#include <cmath>
#include <cstring>

static const int BOBUX_MAX_TABLE_DEPTH = 64;
static const int BOBUX_MAX_PUSH_DEPTH = 64;

// A LuaTuple can return multiple values from a callback, but a container slot,
// global, or fixed-arity argument consumes exactly one. Restore the caller's
// stack on every failure, including failures several nested tables deep.
Ref<LuaError> LuaState::pushSingleVariant(lua_State *state, const Variant &value, int depth) {
	const int base = lua_gettop(state);
	Ref<LuaError> error = LuaState::pushVariantSafe(state, value, depth);
	if (error.is_valid() || lua_gettop(state) != base + 1) {
		lua_settop(state, base);
		if (error.is_valid()) {
			return error;
		}
		return LuaError::newError("expected one Lua value, not multiple return values", LuaError::ERR_TYPE);
	}
	return nullptr;
}

// Do not reinterpret unrelated userdata (e.g. opaque Lua proxies) as a
// Godot Variant. This tag and its destructor are shared by all VM threads.
static constexpr int BOBUX_VARIANT_TAG = 1;

Variant *LuaState::getUserdata(lua_State *state, int index) {
	return static_cast<Variant *>(lua_touserdatatagged(state, index, BOBUX_VARIANT_TAG));
}

static void pushVariantUserdata(lua_State *state, const Variant &value, const char *metatable) {
	Variant *storage = static_cast<Variant *>(lua_newuserdatatagged(state, sizeof(Variant), BOBUX_VARIANT_TAG));
	memnew_placement(storage, Variant(value));
	luaL_setmetatable(state, metatable);
}

// Luau hashes table keys by raw identity, not __eq. Use an unboxed VM
// vector as a collision-safe key for each live immutable Vector3 box. Only
// this private registry slot's address is global; values belong to the VM.
static char vector3IdentityKey;

static void createVector3IdentityCache(lua_State *state) {
	lua_newtable(state);
	lua_newtable(state);
	// Weak values + Luau's shrink-on-GC mode: a streamed-out map should
	// retain neither its coordinate boxes nor a peak-sized hash array.
	lua_pushliteral(state, "vs");
	lua_setfield(state, -2, "__mode");
	lua_setmetatable(state, -2);
	lua_rawsetp(state, LUA_REGISTRYINDEX, &vector3IdentityKey);
}

static void pushVector3Value(lua_State *state, const Variant &value) {
	Vector3 v = value.operator Vector3();
	// NaN is a valid result (e.g. normalize(zero)), not a legal VM key.
	// Also avoid merging distinct coordinates in double-precision hosts.
	if (std::isnan(v.x) || std::isnan(v.y) || std::isnan(v.z) ||
			static_cast<float>(v.x) != v.x || static_cast<float>(v.y) != v.y || static_cast<float>(v.z) != v.z) {
		pushVariantUserdata(state, value, "mt_Vector3");
		return;
	}

	lua_rawgetp(state, LUA_REGISTRYINDEX, &vector3IdentityKey);
	lua_pushvector(state, v.x, v.y, v.z);
	lua_rawget(state, -2);
	if (lua_isnil(state, -1)) {
		lua_pop(state, 1);
		// VM vector hashing equates -0 and +0, so make the stored sign
		// deterministic rather than depending on insertion order.
		if (v.x == 0) v.x = 0;
		if (v.y == 0) v.y = 0;
		if (v.z == 0) v.z = 0;
		pushVariantUserdata(state, v, "mt_Vector3");
		lua_pushvector(state, v.x, v.y, v.z);
		lua_pushvalue(state, -2);
		lua_rawset(state, -4);
	}
	lua_remove(state, -2); // leave exactly the requested box
}

// Godot Vector4 transport only; do not expose a Roblox-style constructor.
static int readVector4Component(lua_State *state) {
	Variant *value = LuaState::getUserdata(state, 1);
	size_t length = 0;
	const char *key = lua_type(state, 2) == LUA_TSTRING ? lua_tolstring(state, 2, &length) : nullptr;
	if (!value || value->get_type() != Variant::Type::VECTOR4 || !key || length != 1)
		return 0;
	const Vector4 v = value->operator Vector4();
	switch (key[0]) {
		case 'x': lua_pushnumber(state, v.x); break;
		case 'y': lua_pushnumber(state, v.y); break;
		case 'z': lua_pushnumber(state, v.z); break;
		case 'w': lua_pushnumber(state, v.w); break;
		default: return 0;
	}
	return 1;
}

void LuaState::setState(lua_State *state, LuaAPI *api, bool bindAPI) {
	this->L = state;
	if (!bindAPI) {
		return;
	}
	lua_setuserdatadtor(L, BOBUX_VARIANT_TAG, [](lua_State *, void *storage) {
		static_cast<Variant *>(storage)->~Variant();
	});
	lua_register(L, "print", luaPrint);

	lua_pushstring(L, "__LAPI__");
	lua_pushlightuserdata(L, api);
	lua_rawset(L, LUA_REGISTRYINDEX);

	createVector2Metatable();
	createVector3Metatable();
	createVector3IdentityCache(L);
	luaL_newmetatable(L, "mt_Vector4");
	lua_pushcfunction(L, readVector4Component);
	lua_setfield(L, -2, "__index");
	lua_pushliteral(L, "Vector4");
	lua_setfield(L, -2, "__metatable");
	lua_pop(L, 1);
	createColorMetatable();
	createRect2Metatable();
	createPlaneMetatable();
	createSignalMetatable();
	createObjectMetatable();
	createCallableMetatable();
	createCallableExtraMetatable();

	exposeConstructors();
	prepareVectorLibrary(L);
}

lua_State *LuaState::getState() const {
	return L;
}

Ref<LuaError> LuaState::bindLibraries(TypedArray<String> libs) {
	for (int i = 0; i < libs.size(); i++) {
		if (!loadLuaLibrary(L, libs[i])) {
			return LuaError::newError(vformat("Library \"%s\" does not exist.", libs[i]), LuaError::ERR_RUNTIME);
		}
		if (libs[i] == "base") {
			lua_register(L, "print", luaPrint);
		}
	}
	return nullptr;
}

void LuaState::setHook(Callable hook, int mask, int count) {
	if (hook.is_null()) {
		lua_sethook(L, nullptr, 0, 0);
		return;
	}
	lua_pushstring(L, "__HOOK");
	Ref<LuaError> err = pushVariantSafe(L, hook);
	if (err.is_valid()) {
		lua_pop(L, 1);
		return;
	}
	lua_settable(L, LUA_REGISTRYINDEX);
	lua_sethook(L, luaHook, mask, count);
}

// Resolve dotted paths inside lua_pcall: every __index / __newindex is
// executable code. Keep C++ temporaries outside this longjmp boundary.
// Arguments: table, full path, optional value (including an explicit nil).
static int accessPath(lua_State *state) {
	const bool write = lua_gettop(state) == 3;
	const char *field = lua_tostring(state, 2);
	lua_pushvalue(state, 1);
	for (;;) {
		const char *dot = std::strchr(field, '.');
		if (!lua_istable(state, -1)) {
			if (write)
				luaL_error(state, "cannot index a non-table in a dotted path");
			lua_pushnil(state);
			return 1;
		}
		if (!dot && write) {
			if (!*field)
				luaL_error(state, "empty field name");
			lua_pushstring(state, field);
			lua_pushvalue(state, 3);
			lua_settable(state, -3);
			return 0;
		}
		lua_pushlstring(state, field, dot ? size_t(dot - field) : std::strlen(field));
		lua_gettable(state, -2);
		lua_remove(state, -2);
		if (!dot)
			return 1;
		field = dot + 1;
	}
}

// A successful read leaves exactly one value. Writes and errors leave none.
Ref<LuaError> LuaState::resolveField(int root, const String &path, const Variant *write_value) {
	if (lua_status(L) != LUA_OK)
		return LuaError::newError("Cannot access a suspended Lua stack directly", LuaError::ERR_RUNTIME);
	if (!lua_checkstack(L, 8))
		return LuaError::newError("Lua stack overflow during field access", LuaError::ERR_RUNTIME);
	const int base = lua_gettop(L);
	const CharString name = path.utf8();
	// Frequent simple lookups should not allocate a closure. A missing key
	// can still be supplied by an inherited environment, handled below.
	if (!write_value && !std::strchr(name.get_data(), '.')) {
		lua_rawgetfield(L, root, name.get_data());
		if (!lua_isnil(L, -1) || !lua_getmetatable(L, root))
			return nullptr;
		lua_pop(L, 2);
	}
	lua_pushcfunction(L, accessPath);
	lua_pushvalue(L, root);
	lua_pushlstring(L, name.get_data(), size_t(name.length()));
	if (write_value) {
		Ref<LuaError> error = pushSingleVariant(L, *write_value);
		if (error.is_valid()) {
			lua_settop(L, base);
			return error;
		}
	}
	const int status = lua_pcall(L, write_value ? 3 : 2, write_value ? 0 : 1, 0);
	if (status != LUA_OK) {
		Ref<LuaError> error = handleError(status);
		lua_settop(L, base);
		return error;
	}
	return nullptr;
}

bool LuaState::luaFunctionExists(String functionName) {
	if (resolveField(LUA_GLOBALSINDEX, functionName).is_valid())
		return false;
	const bool found = lua_isfunction(L, -1);
	lua_pop(L, 1);
	return found;
}

Variant LuaState::getVar(int index) const {
	return getVariant(L, index);
}

Variant LuaState::readField(int root, const String &path) {
	Ref<LuaError> error = resolveField(root, path);
	if (error.is_valid())
		return error;
	Variant value = getVar(-1);
	lua_pop(L, 1);
	return value;
}

Variant LuaState::pullVariant(String name) {
	return readField(LUA_GLOBALSINDEX, name);
}

Variant LuaState::getRegistryValue(String name) {
	return readField(LUA_REGISTRYINDEX, name);
}

Ref<LuaError> LuaState::setRegistryValue(String name, Variant var) {
	return resolveField(LUA_REGISTRYINDEX, name, &var);
}

Variant LuaState::callFunction(String functionName, Array args) {
	if (!lua_checkstack(L, args.size() + 4)) {
		return LuaError::newError("Lua stack overflow", LuaError::ERR_RUNTIME);
	}
	const int base = lua_gettop(L);
	lua_pushcfunction(L, luaErrorHandler);
	Ref<LuaError> lookup = resolveField(LUA_GLOBALSINDEX, functionName);
	if (lookup.is_valid()) {
		lua_settop(L, base);
		return lookup;
	}
	for (int i = 0; i < args.size(); ++i) {
		Ref<LuaError> err = pushSingleVariant(L, args[i]);
		if (err.is_valid()) {
			lua_settop(L, base);
			return err;
		}
	}
	int ret = lua_pcall(L, args.size(), 1, -2 - args.size());
	if (ret != LUA_OK) {
		Variant error = handleError(ret);
		lua_settop(L, base);
		return error;
	}
	Variant toReturn = getVar(-1);
	lua_settop(L, base);
	return toReturn;
}

Ref<LuaError> LuaState::pushVariant(Variant var) const {
	return LuaState::pushVariantSafe(L, var);
}

Ref<LuaError> LuaState::pushGlobalVariant(String name, Variant var) {
	return resolveField(LUA_GLOBALSINDEX, name, &var);
}

Ref<LuaError> LuaState::handleError(int lua_error) const {
	return LuaState::handleError(L, lua_error);
}

LuaAPI *LuaState::getAPI(lua_State *state) {
	lua_pushstring(state, "__LAPI__");
	lua_rawget(state, LUA_REGISTRYINDEX);
	LuaAPI *api = (LuaAPI *)lua_touserdata(state, -1);
	lua_pop(state, 1);
	if (api && api->isClosing()) {
		return nullptr;
	}
	return api;
}

Ref<LuaError> LuaState::pushVariant(lua_State *state, Variant var) {
	return pushVariantSafe(state, var, 0);
}

Ref<LuaError> LuaState::pushVariantSafe(lua_State *state, const Variant &var, int depth) {
	if (depth > BOBUX_MAX_PUSH_DEPTH) {
		return LuaError::newError("Variant nesting depth exceeded", LuaError::ERR_RUNTIME);
	}
	if (!lua_checkstack(state, 6)) {
		return LuaError::newError("Lua stack overflow", LuaError::ERR_RUNTIME);
	}
	switch (var.get_type()) {
		case Variant::Type::NIL:
			lua_pushnil(state);
			break;
		case Variant::Type::STRING_NAME:
		case Variant::Type::STRING: {
			const CharString text = (var.operator String()).utf8();
			lua_pushlstring(state, text.get_data(), static_cast<size_t>(text.length()));
			break;
		}
		case Variant::Type::INT:
			lua_pushnumber(state, static_cast<double>(static_cast<int64_t>(var)));
			break;
		case Variant::Type::FLOAT:
			lua_pushnumber(state, var.operator double());
			break;
		case Variant::Type::BOOL:
			lua_pushboolean(state, (bool)var);
			break;
		case Variant::Type::PACKED_BYTE_ARRAY:
#ifdef BOBUX_NATIVE_LUAU
		{
			PackedByteArray bytes = var.operator PackedByteArray();
			void *buffer = lua_newbuffer(state, static_cast<size_t>(bytes.size()));
			if (!bytes.is_empty())
				std::memcpy(buffer, bytes.ptr(), static_cast<size_t>(bytes.size()));
			break;
		}
#endif
		case Variant::Type::PACKED_INT64_ARRAY:
		case Variant::Type::PACKED_INT32_ARRAY:
		case Variant::Type::PACKED_STRING_ARRAY:
		case Variant::Type::PACKED_FLOAT64_ARRAY:
		case Variant::Type::PACKED_FLOAT32_ARRAY:
		case Variant::Type::PACKED_VECTOR2_ARRAY:
		case Variant::Type::PACKED_VECTOR3_ARRAY:
		case Variant::Type::PACKED_COLOR_ARRAY:
		case Variant::Type::ARRAY: {
			Array array = var.operator Array();
			lua_createtable(state, array.size(), 0);
			for (int i = 0; i < array.size(); i++) {
				Ref<LuaError> err = pushSingleVariant(state, array[i], depth + 1);
				if (!err.is_null()) {
					lua_pop(state, 1);
					return err;
				}
				lua_rawseti(state, -2, i + 1);
			}
			break;
		}
		case Variant::Type::DICTIONARY: {
			Dictionary dict = var.operator Dictionary();
			lua_createtable(state, 0, dict.size());
			Array keys = dict.keys();
			for (int i = 0; i < dict.size(); i++) {
				Variant key = keys[i];
				Variant value = dict[key];
				Ref<LuaError> err = pushSingleVariant(state, key, depth + 1);
				if (!err.is_null()) {
					lua_pop(state, 1);
					return err;
				}
				// Lua rejects these keys by raising a VM error. Report it to Godot
				// instead of jumping out of an unprotected host-side conversion.
				if (lua_isnil(state, -1) || (lua_type(state, -1) == LUA_TNUMBER && std::isnan(lua_tonumber(state, -1)))) {
					lua_pop(state, 2);
					return LuaError::newError("Lua table keys cannot be nil or NaN", LuaError::ERR_TYPE);
				}
				err = pushSingleVariant(state, value, depth + 1);
				if (!err.is_null()) {
					lua_pop(state, 2);
					return err;
				}
				lua_settable(state, -3);
			}
			break;
		}
		case Variant::Type::VECTOR2: {
			pushVariantUserdata(state, var, "mt_Vector2");
			break;
		}
		case Variant::Type::VECTOR3: {
			pushVector3Value(state, var);
			break;
		}
		case Variant::Type::VECTOR4: {
			pushVariantUserdata(state, var, "mt_Vector4");
			break;
		}
		case Variant::Type::COLOR: {
			pushVariantUserdata(state, var, "mt_Color");
			break;
		}
		case Variant::Type::RECT2: {
			pushVariantUserdata(state, var, "mt_Rect2");
			break;
		}
		case Variant::Type::PLANE: {
			pushVariantUserdata(state, var, "mt_Plane");
			break;
		}
		case Variant::Type::SIGNAL: {
			pushVariantUserdata(state, var, "mt_Signal");
			break;
		}
		case Variant::Type::OBJECT: {
			Object *obj = var.operator Object *();
			if (obj == nullptr) {
				lua_pushnil(state);
				break;
			}
			if (LuaByteString *bytes = Object::cast_to<LuaByteString>(obj)) {
				const PackedByteArray data = bytes->getBytes();
				lua_pushlstring(state, reinterpret_cast<const char *>(data.ptr()), static_cast<size_t>(data.size()));
				break;
			}
			// Never longjmp from pushVariantSafe; return the LuaError so callers unwind C++ cleanly.
#ifndef LAPI_GDEXTENSION
			if (Ref<LuaError> err = Object::cast_to<LuaError>(obj); !err.is_null()) {
#else
			if (Ref<LuaError> err = dynamic_cast<LuaError *>(obj); !err.is_null()) {
#endif
				return err;
			}
#ifndef LAPI_GDEXTENSION
			if (Ref<LuaTuple> tuple = Object::cast_to<LuaTuple>(obj); tuple.is_valid()) {
#else
			if (Ref<LuaTuple> tuple = dynamic_cast<LuaTuple *>(obj); tuple.is_valid()) {
#endif
				if (!lua_checkstack(state, tuple->size() + 4)) {
					return LuaError::newError("Lua stack overflow pushing tuple", LuaError::ERR_RUNTIME);
				}
				const int base = lua_gettop(state);
				for (int i = 0; i < tuple->size(); i++) {
					Ref<LuaError> err = pushSingleVariant(state, tuple->get(i), depth + 1);
					if (!err.is_null()) {
						lua_settop(state, base);
						return err;
					}
				}
				break;
			}
#ifndef LAPI_GDEXTENSION
			if (Ref<LuaCoroutine> thread = Object::cast_to<LuaCoroutine>(obj); thread.is_valid()) {
#else
			if (Ref<LuaCoroutine> thread = dynamic_cast<LuaCoroutine *>(obj); thread.is_valid()) {
#endif
				return LuaError::newError("pushing threads is currently not supported.", LuaError::ERR_TYPE);
			}
#ifndef LAPI_GDEXTENSION
			if (Ref<LuaFunctionRef> funcRef = Object::cast_to<LuaFunctionRef>(obj); funcRef.is_valid()) {
#else
			if (Ref<LuaFunctionRef> funcRef = dynamic_cast<LuaFunctionRef *>(obj); funcRef.is_valid()) {
#endif
				if (!funcRef->canPushTo(state))
					return LuaError::newError("Lua function reference belongs to a different or stopped context", LuaError::ERR_TYPE);
				// The registry belongs to the entire VM. Fetch on the target
				// stack once; moving another slot would consume the source.
				lua_rawgeti(state, LUA_REGISTRYINDEX, funcRef->getRef());
				break;
			}
#ifndef LAPI_GDEXTENSION
			if (Ref<LuaCallableExtra> func = Object::cast_to<LuaCallableExtra>(obj); func.is_valid()) {
#else
			if (Ref<LuaCallableExtra> func = dynamic_cast<LuaCallableExtra *>(obj); func.is_valid()) {
#endif
				pushVariantUserdata(state, var, "mt_CallableExtra");
				break;
			}

			// Godot's instance ID distinguishes objects even when their addresses are reused.
			lua_getfield(state, LUA_REGISTRYINDEX, "bobux_object_identity");
			if (lua_isnil(state, -1)) {
				lua_pop(state, 1);
				lua_newtable(state);
				lua_newtable(state);
				lua_pushstring(state, "v");
				lua_setfield(state, -2, "__mode");
				lua_setmetatable(state, -2);
				lua_pushvalue(state, -1);
				lua_setfield(state, LUA_REGISTRYINDEX, "bobux_object_identity");
			}
			const uint64_t object_id = obj->get_instance_id();
			lua_pushlstring(state, reinterpret_cast<const char *>(&object_id), sizeof(object_id));
			lua_rawget(state, -2);
			if (!lua_isnil(state, -1)) {
				Variant *cached = getUserdata(state, -1);
				if (cached != nullptr && static_cast<Object *>(*cached) == obj) {
					lua_remove(state, -2);
					break;
				}
			}
			lua_pop(state, 1);
			pushVariantUserdata(state, var, "mt_Object");
			lua_pushlstring(state, reinterpret_cast<const char *>(&object_id), sizeof(object_id));
			lua_pushvalue(state, -2);
			lua_rawset(state, -4);
			lua_remove(state, -2);
			break;
		}
		case Variant::Type::CALLABLE: {
			Callable callable = var.operator Callable();
			if (!callable.is_valid() || callable.is_null()) {
				lua_pushnil(state);
				break;
			}
#ifndef LAPI_GDEXTENSION
			if (callable.is_custom()) {
				CallableCustom *custom = callable.get_custom();
				LuaCallable *luaCallable = dynamic_cast<LuaCallable *>(custom);
				if (luaCallable != nullptr) {
					if (luaCallable->getLuaState() != lua_mainthread(state))
						return LuaError::newError("Callable belongs to a different Lua VM", LuaError::ERR_TYPE);
					lua_rawgeti(state, LUA_REGISTRYINDEX, luaCallable->getFuncRef());
					break;
				}
				Ref<LuaCallableExtra> callableCustom;
				callableCustom.instantiate();
				callableCustom->setInfo(callable, 0, false, false);
				return LuaState::pushVariantSafe(state, callableCustom, depth + 1);
			}
#endif
			pushVariantUserdata(state, var, "mt_Callable");
			break;
		}
		default:
			return LuaError::newError(vformat("can't pass Variants of type \"%s\" to Lua.", Variant::get_type_name(var.get_type())), LuaError::ERR_TYPE);
	}
	return nullptr;
}

Variant LuaState::getVariant(lua_State *state, int index) {
	std::vector<const void *> active_tables;
	return getVariantSafe(state, index, active_tables, 0);
}

Variant LuaState::getVariantSafe(lua_State *state, int index, std::vector<const void *> &active_tables, int depth) {
	Variant result;
	int type = lua_type(state, index);
	switch (type) {
		case LUA_TSTRING: {
			size_t length = 0;
			const char *bytes = lua_tolstring(state, index, &length);
			result = LuaByteString::fromRaw(bytes, length);
			break;
		}
		case LUA_TNUMBER:
			result = lua_tonumber(state, index);
			break;
		case LUA_TBOOLEAN:
			result = (bool)lua_toboolean(state, index);
			break;
#ifdef BOBUX_NATIVE_LUAU
		case LUA_TVECTOR: {
			// Also accept an unboxed VM vector when reading a native result.
			const float *v = lua_tovector(state, index);
			result = Vector3(v[0], v[1], v[2]);
			break;
		}
		case LUA_TBUFFER: {
			size_t length = 0;
			const void *buffer = lua_tobuffer(state, index, &length);
			PackedByteArray bytes;
			bytes.resize(static_cast<int64_t>(length));
			if (length > 0)
				std::memcpy(bytes.ptrw(), buffer, length);
			result = bytes;
			break;
		}
#endif
		case LUA_TUSERDATA:
			if (Variant *value = getUserdata(state, index))
				result = *value;
			else
				return LuaError::newError("Cannot convert opaque userdata to a Godot value", LuaError::ERR_TYPE);
			break;
		case LUA_TTABLE: {
			if (depth >= BOBUX_MAX_TABLE_DEPTH) {
				return LuaError::newError("Table nesting depth limit exceeded", LuaError::ERR_RUNTIME);
			}
			const int table_index = index < 0 ? lua_gettop(state) + index + 1 : index;
			const void *table_ptr = lua_topointer(state, table_index);
			if (std::find(active_tables.begin(), active_tables.end(), table_ptr) != active_tables.end()) {
				return LuaError::newError("tables cannot be cyclic", LuaError::ERR_RUNTIME);
			}
			if (!lua_checkstack(state, 4)) {
				return LuaError::newError("Lua stack overflow reading table", LuaError::ERR_RUNTIME);
			}
			active_tables.push_back(table_ptr);

#ifndef LAPI_LUAJIT
			lua_len(state, table_index);
#else
			lua_objlen(state, table_index);
#endif
			int len = lua_tointeger(state, -1);
			lua_pop(state, 1);

			bool sequence = len > 0;
			if (sequence) {
				int entries = 0;
				lua_pushnil(state);
				while (lua_next(state, table_index) != 0) {
					entries++;
					if (lua_type(state, -2) != LUA_TNUMBER) {
						sequence = false;
					} else {
						const double key = lua_tonumber(state, -2);
						sequence = key >= 1 && key <= len && key == static_cast<int>(key);
					}
					lua_pop(state, 1);
					if (!sequence) {
						lua_pop(state, 1);
						break;
					}
				}
				sequence = sequence && entries == len;
			}
			if (sequence) {
				Array array;
				array.resize(len);
				for (int i = 1; i <= len; i++) {
#ifndef LAPI_LUAJIT
					lua_geti(state, table_index, i);
#else
					lua_rawgeti(state, table_index, i);
#endif
					Variant elem = getVariantSafe(state, -1, active_tables, depth + 1);
					lua_pop(state, 1);
					if (elem.get_type() == Variant::Type::OBJECT) {
#ifdef LAPI_GDEXTENSION
						if (LuaError *err = dynamic_cast<LuaError *>(elem.operator Object *())) {
#else
						if (LuaError *err = Object::cast_to<LuaError>(elem.operator Object *())) {
#endif
							active_tables.pop_back();
							return Variant(err);
						}
					}
					array[i - 1] = elem;
				}
				active_tables.pop_back();
				result = array;
				break;
			}
			lua_pushnil(state);
			Dictionary dict;
			while (lua_next(state, table_index) != 0) {
				Variant key = getVariantSafe(state, -2, active_tables, depth + 1);
				if (key.get_type() == Variant::Type::OBJECT) {
#ifdef LAPI_GDEXTENSION
					if (LuaError *err = dynamic_cast<LuaError *>(key.operator Object *())) {
#else
					if (LuaError *err = Object::cast_to<LuaError>(key.operator Object *())) {
#endif
						lua_pop(state, 2);
						active_tables.pop_back();
						return Variant(err);
					}
				}
				Variant value = getVariantSafe(state, -1, active_tables, depth + 1);
				lua_pop(state, 1);
				if (value.get_type() == Variant::Type::OBJECT) {
#ifdef LAPI_GDEXTENSION
					if (LuaError *err = dynamic_cast<LuaError *>(value.operator Object *())) {
#else
					if (LuaError *err = Object::cast_to<LuaError>(value.operator Object *())) {
#endif
						lua_pop(state, 1);
						active_tables.pop_back();
						return Variant(err);
					}
				}
				dict[key] = value;
			}
			active_tables.pop_back();
			result = dict;
			break;
		}
		case LUA_TFUNCTION: {
			Ref<LuaAPI> api = getAPI(state);
			if (api.is_null()) {
				break;
			}
			lua_pushvalue(state, index);
			if (api->getUseCallables()) {
				LuaCallable *callable = memnew(LuaCallable(api, luaL_ref(state, LUA_REGISTRYINDEX), state));
				result = Callable(callable);
			} else {
				Ref<LuaFunctionRef> funcRef;
				funcRef.instantiate();
				funcRef->setOwnerID(ObjectID(api->get_instance_id()));
				funcRef->setRef(luaL_ref(state, LUA_REGISTRYINDEX));
				lua_State *context = api->getCallbackContextThread(state);
				funcRef->setLuaState(context ? context : state);
				result = funcRef;
			}
			break;
		}
		case LUA_TTHREAD: {
			Ref<LuaAPI> api = getAPI(state);
			if (api.is_null()) {
				break;
			}
			Ref<LuaCoroutine> thread;
			thread.instantiate();
			thread->bindExisting(api, state, index);
			result = thread;
			break;
		}
		case LUA_TNIL: {
			break;
		}
		default:
			result = LuaError::newError(vformat("Unsupported lua type '%d' in LuaState::getVariant", type), LuaError::ERR_RUNTIME);
	}
	return result;
}

Ref<LuaError> LuaState::handleError(lua_State *state, int lua_error) {
	String msg;
	switch (lua_error) {
		case LUA_ERRRUN: {
			String utf8_str;
			const char *raw = lua_tostring(state, -1);
			if (raw)
				utf8_str.parse_utf8(raw);
			msg += "[LUA_ERRRUN - runtime error ]\n";
			msg += utf8_str;
			msg += "\n";
			lua_pop(state, 1);
			break;
		}
		case LUA_ERRSYNTAX: {
			String utf8_str;
			const char *raw = lua_tostring(state, -1);
			if (raw)
				utf8_str.parse_utf8(raw);
			msg += "[LUA_ERRSYNTAX - syntax error ]\n";
			msg += utf8_str;
			msg += "\n";
			lua_pop(state, 1);
			break;
		}
		case LUA_ERRMEM: {
			msg += "[LUA_ERRMEM - memory allocation error ]\n";
			break;
		}
		case LUA_ERRERR: {
			msg += "[LUA_ERRERR - error while calling LuaState::luaErrorHandler ]\n";
			break;
		}
		case LUA_ERRFILE: {
			msg += "[LUA_ERRFILE - error while opening file]\n";
			break;
		}
		default:
			break;
	}
	return LuaError::newError(msg, static_cast<LuaError::ErrorType>(lua_error));
}

#ifndef LAPI_GDEXTENSION
Ref<LuaError> LuaState::handleError(const StringName &func, Callable::CallError error, const Variant **p_arguments, int argc) {
	switch (error.error) {
		case Callable::CallError::CALL_ERROR_INVALID_ARGUMENT: {
			return LuaError::newError(
					vformat("Error calling function: %s - Invalid type for argument %s, expected %s but is %s.",
							String(func), itos(error.argument + 1),
							Variant::get_type_name(Variant::Type(error.expected)),
							Variant::get_type_name(p_arguments[error.argument]->get_type())),
					LuaError::ERR_RUNTIME);
		}
		case Callable::CallError::CALL_ERROR_TOO_MANY_ARGUMENTS: {
			return LuaError::newError(
					vformat("Error calling function: %s - Too many arguments, expected %d but got %d.", String(func), error.argument, argc),
					LuaError::ERR_RUNTIME);
		}
		case Callable::CallError::CALL_ERROR_TOO_FEW_ARGUMENTS: {
			return LuaError::newError(
					vformat("Error calling function: %s - Too few arguments, expected %d but got %d.", String(func), error.argument, argc),
					LuaError::ERR_RUNTIME);
		}
		case Callable::CallError::CALL_ERROR_INVALID_METHOD: {
			return LuaError::newError(vformat("Error calling function: %s - Method is invalid.", String(func)), LuaError::ERR_RUNTIME);
		}
		case Callable::CallError::CALL_ERROR_INSTANCE_IS_NULL: {
			return LuaError::newError(vformat("Error calling function: %s - Instance is null.", String(func)), LuaError::ERR_RUNTIME);
		}
		default:
			return nullptr;
	}
}
#else
Ref<LuaError> LuaState::handleError(const StringName &func, GDExtensionCallError error, const Variant **p_arguments, int argc) {
	switch (error.error) {
		case GDEXTENSION_CALL_ERROR_INVALID_ARGUMENT: {
			return LuaError::newError(
					vformat("Error calling function: %s - Invalid type for argument %s, expected %s but is %s.",
							String(func), itos(error.argument + 1),
							Variant::get_type_name(Variant::Type(error.expected)),
							Variant::get_type_name(p_arguments[error.argument]->get_type())),
					LuaError::ERR_RUNTIME);
		}
		case GDEXTENSION_CALL_ERROR_TOO_MANY_ARGUMENTS: {
			return LuaError::newError(
					vformat("Error calling function: %s - Too many arguments, expected %d but got %d.", String(func), error.argument, argc),
					LuaError::ERR_RUNTIME);
		}
		case GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS: {
			return LuaError::newError(
					vformat("Error calling function: %s - Too few arguments, expected %d but got %d.", String(func), error.argument, argc),
					LuaError::ERR_RUNTIME);
		}
		case GDEXTENSION_CALL_ERROR_INVALID_METHOD: {
			return LuaError::newError(vformat("Error calling function: %s - Method is invalid.", String(func)), LuaError::ERR_RUNTIME);
		}
		case GDEXTENSION_CALL_ERROR_INSTANCE_IS_NULL: {
			return LuaError::newError(vformat("Error calling function: %s - Instance is null.", String(func)), LuaError::ERR_RUNTIME);
		}
		default:
			return nullptr;
	}
}
#endif

int LuaState::luaErrorHandler(lua_State *state) {
	const char *msg = lua_tostring(state, -1);
	luaL_traceback(state, state, msg, 2);
	lua_remove(state, -2);
	return 1;
}

int LuaState::luaPrint(lua_State *state) {
	int args = lua_gettop(state);
	String final_string;
	for (int n = 1; n <= args; ++n) {
		String it_string;
		switch (lua_type(state, n)) {
			case LUA_TUSERDATA: {
				Variant *value = getUserdata(state, n);
				it_string = value ? value->operator String() : String("userdata");
				break;
			}
			case LUA_TBOOLEAN: {
				it_string = lua_toboolean(state, n) ? "true" : "false";
				break;
			}
			default: {
				const char *raw = lua_tostring(state, n);
				if (raw)
					it_string.parse_utf8(raw);
				break;
			}
		}
		final_string += it_string;
		if (n < args) {
			final_string += ", ";
		}
	}
	print_line(final_string);
	return 0;
}

static inline void bobux_push_lua_error_string(lua_State *state, const Ref<LuaError> &err) {
	const CharString utf8 = err->getMessage().utf8();
	lua_pushlstring(state, utf8.get_data(), static_cast<size_t>(utf8.length()));
}

#ifndef LAPI_GDEXTENSION
#include "core/object/object.h"
int LuaState::luaCallableCall(lua_State *state) {
	bool should_throw = false;
	int result_count = 1;
	{
		int argc = lua_gettop(state) - 1;
		Callable callable = (Callable)LuaState::getVariant(state, 1);
		Array args;
		args.resize(argc);
		Vector<const Variant *> mem_args;
		mem_args.resize(argc);
		int index = 2;
		for (int i = 0; i < argc; i++) {
			args[i] = LuaState::getVariant(state, index++);
			if (args[i].get_type() == Variant::Type::OBJECT) {
				if (Ref<LuaError> err = Object::cast_to<LuaError>(args[i].operator Object *()); !err.is_null()) {
					bobux_push_lua_error_string(state, err);
					should_throw = true;
					break;
				}
			}
			mem_args.write[i] = &args[i];
		}
		if (!should_throw) {
			const Variant **p_args = (const Variant **)mem_args.ptr();
			Variant returned;
			Callable::CallError error;
			{
				LuaNativeCallScope native_scope(getAPI(state));
				callable.callp(p_args, argc, returned, error);
			}
			if (error.error != error.CALL_OK) {
				Ref<LuaError> err = LuaState::handleError(callable.get_method(), error, p_args, argc);
				bobux_push_lua_error_string(state, err);
				should_throw = true;
			} else {
				Ref<LuaError> err = LuaState::pushVariantSafe(state, returned);
				if (!err.is_null()) {
					bobux_push_lua_error_string(state, err);
					should_throw = true;
				} else if (returned.get_type() == Variant::Type::OBJECT) {
					if (LuaTuple *tuple = Object::cast_to<LuaTuple>(returned.operator Object *()); tuple != nullptr) {
						result_count = tuple->size();
					}
				}
			}
		}
	}
	if (should_throw) {
		lua_error(state);
		return 0;
	}
	return result_count;
}
#else
int LuaState::luaCallableCall(lua_State *state) {
	bool should_throw = false;
	int result_count = 1;
	{
		int argc = lua_gettop(state) - 1;
		Callable callable = (Callable)LuaState::getVariant(state, 1);
		Array args;
		int index = 2;
		for (int i = 0; i < argc; i++) {
			Variant var = LuaState::getVariant(state, index++);
			if (var.get_type() == Variant::Type::OBJECT) {
				if (Ref<LuaError> err = dynamic_cast<LuaError *>(var.operator Object *()); !err.is_null()) {
					bobux_push_lua_error_string(state, err);
					should_throw = true;
					break;
				}
			}
			args.append(var);
		}
		if (!should_throw) {
			Variant returned;
			{
				LuaNativeCallScope native_scope(getAPI(state));
				returned = callable.callv(args);
			}
			Ref<LuaError> err = LuaState::pushVariantSafe(state, returned);
			if (!err.is_null()) {
				bobux_push_lua_error_string(state, err);
				should_throw = true;
			} else if (returned.get_type() == Variant::Type::OBJECT) {
				if (LuaTuple *tuple = dynamic_cast<LuaTuple *>(returned.operator Object *()); tuple != nullptr) {
					result_count = tuple->size();
				}
			}
		}
	}
	if (should_throw) {
		lua_error(state);
		return 0;
	}
	return result_count;
}
#endif

int LuaState::luaUserdataFuncCall(lua_State *state) {
	bool should_throw = false;
	int result_count = 1;
	{
		Variant *obj = getUserdata(state, lua_upvalueindex(1));
		if (!obj) {
			luaL_error(state, "Expected a Godot receiver");
			return 0;
		}
		String fName = LuaState::getVariant(state, lua_upvalueindex(2));
		const int first = lua_rawequal(state, 1, lua_upvalueindex(1)) ? 2 : 1;
		const int argc = lua_gettop(state) - first + 1;
		Array args;
		args.resize(argc);
		Vector<const Variant *> mem_args;
		mem_args.resize(argc);
		for (int i = 0; i < argc; i++) {
			args[i] = LuaState::getVariant(state, first + i);
			if (args[i].get_type() == Variant::Type::OBJECT) {
#ifndef LAPI_GDEXTENSION
				if (Ref<LuaError> err = Object::cast_to<LuaError>(args[i].operator Object *()); !err.is_null()) {
#else
				if (Ref<LuaError> err = dynamic_cast<LuaError *>(args[i].operator Object *()); !err.is_null()) {
#endif
					bobux_push_lua_error_string(state, err);
					should_throw = true;
					break;
				}
			}
			mem_args.write[i] = &args[i];
		}
		if (!should_throw) {
			const Variant **p_args = (const Variant **)mem_args.ptr();
			Variant returned;
			const CharString method_utf8 = fName.utf8();
#ifndef LAPI_GDEXTENSION
			Callable::CallError error;
			{
				LuaNativeCallScope native_scope(getAPI(state));
				obj->callp(method_utf8.get_data(), p_args, argc, returned, error);
			}
			if (error.error != error.CALL_OK) {
				Ref<LuaError> err = LuaState::handleError(fName, error, p_args, argc);
				bobux_push_lua_error_string(state, err);
				should_throw = true;
			}
#else
			GDExtensionCallError error;
			{
				LuaNativeCallScope native_scope(getAPI(state));
				obj->callp(method_utf8.get_data(), p_args, argc, returned, error);
			}
			if (error.error != GDEXTENSION_CALL_OK) {
				Ref<LuaError> err = LuaState::handleError(fName, error, p_args, argc);
				bobux_push_lua_error_string(state, err);
				should_throw = true;
			}
#endif
			if (!should_throw) {
				Ref<LuaError> push_err = LuaState::pushVariantSafe(state, returned);
				if (!push_err.is_null()) {
					bobux_push_lua_error_string(state, push_err);
					should_throw = true;
				} else if (returned.get_type() == Variant::Type::OBJECT) {
#ifndef LAPI_GDEXTENSION
					if (LuaTuple *tuple = Object::cast_to<LuaTuple>(returned.operator Object *()); tuple != nullptr) {
#else
					if (LuaTuple *tuple = dynamic_cast<LuaTuple *>(returned.operator Object *()); tuple != nullptr) {
#endif
						result_count = tuple->size();
					}
				}
			}
		}
	}
	if (should_throw) {
		lua_error(state);
		return 0;
	}
	return result_count;
}

void LuaState::luaHook(lua_State *state, lua_Debug *ar) {
	bool should_throw = false;
	{
		LuaAPI *api = getAPI(state);
		if (!api)
			return;
		lua_pushstring(state, "__HOOK");
		lua_rawget(state, LUA_REGISTRYINDEX);
		Callable hook = LuaState::getVariant(state, -1);
		lua_pop(state, 1);
		if (hook.is_null()) {
			return;
		}
		Array args;
		args.append(Ref<LuaAPI>(api));
		args.append(3);
		args.append(ar->currentline);
#ifndef LAPI_GDEXTENSION
		const int argc = 3;
		const Variant *p_args[argc];
		for (int i = 0; i < argc; i++) {
			p_args[i] = &args[i];
		}
		Variant returned;
		Callable::CallError error;
		hook.callp(p_args, argc, returned, error);
		if (error.error != error.CALL_OK) {
			Ref<LuaError> err = LuaState::handleError(hook.get_method(), error, p_args, argc);
			bobux_push_lua_error_string(state, err);
			should_throw = true;
		} else if (returned.get_type() != Variant::NIL) {
			Ref<LuaError> err = LuaState::pushVariantSafe(state, returned);
			if (!err.is_null()) {
				bobux_push_lua_error_string(state, err);
				should_throw = true;
			}
		}
#else
		Variant returned = hook.callv(args);
		if (returned.get_type() != Variant::NIL) {
			Ref<LuaError> err = LuaState::pushVariantSafe(state, returned);
			if (!err.is_null()) {
				bobux_push_lua_error_string(state, err);
				should_throw = true;
			}
		}
#endif
	}
	if (should_throw) {
		lua_error(state);
	}
}
