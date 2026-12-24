#include "luaFunctionRef.h"

#include <classes/luaAPI.h>
#include <luaState.h>

void LuaFunctionRef::_bind_methods() {
	ClassDB::bind_method(D_METHOD("invoke", "args"), &LuaFunctionRef::invoke);
}

LuaFunctionRef::LuaFunctionRef() {
	L = nullptr;
	ref = LUA_NOREF;
}

LuaFunctionRef::~LuaFunctionRef() {
	if (ref == LUA_NOREF || L == nullptr)
		return;
	if (ownerID.is_valid()) {
		LuaAPI *owner = Object::cast_to<LuaAPI>(ObjectDB::get_instance(ownerID));
		if (!owner || owner->isClosing() || !owner->getState())
			return;
	}
	luaL_unref(L, LUA_REGISTRYINDEX, ref);
	if (thread_ref != LUA_NOREF) {
		luaL_unref(L, LUA_REGISTRYINDEX, thread_ref);
	}
}

void LuaFunctionRef::setOwnerID(ObjectID id) {
	ownerID = id;
}

void LuaFunctionRef::setLuaState(lua_State *state) {
	L = state;
	lua_pushthread(L);
	thread_ref = luaL_ref(L, LUA_REGISTRYINDEX);
}

void LuaFunctionRef::setRef(int ref) {
	this->ref = ref;
}

bool LuaFunctionRef::canPushTo(lua_State *target) const {
	if (!target || !L || ref == LUA_NOREF || !ownerID.is_valid())
		return false;
	LuaAPI *owner = Object::cast_to<LuaAPI>(ObjectDB::get_instance(ownerID));
	if (!owner || owner->isClosing() || owner->getState() != lua_mainthread(target))
		return false;
	if (owner->isThreadContextStopped(L) || owner->isThreadContextStopped(target))
		return false;
	const int64_t source_id = owner->getThreadContextID(L);
	return source_id == 0 || source_id == owner->getThreadContextID(target);
}

Variant LuaFunctionRef::invoke(Array args) {
	if (L == nullptr || ref == LUA_NOREF)
		return LuaError::newError("LuaFunctionRef is invalid", LuaError::ERR_RUNTIME);
	if (ownerID.is_valid()) {
		LuaAPI *owner = Object::cast_to<LuaAPI>(ObjectDB::get_instance(ownerID));
		if (!owner || owner->isClosing() || !owner->getState())
			return LuaError::newError("LuaAPI state is closed", LuaError::ERR_RUNTIME);
		if (owner->getThreadContextID(L) != 0 || lua_status(L) != LUA_OK) {
			LuaVMCallbackScope scope(owner);
			return owner->executeContext(L, String(), args, false, ref);
		}
	}
	if (!lua_checkstack(L, args.size() + 4))
		return LuaError::newError("Lua stack overflow", LuaError::ERR_RUNTIME);

	const int base = lua_gettop(L);
	lua_pushcfunction(L, LuaState::luaErrorHandler);
	lua_rawgeti(L, LUA_REGISTRYINDEX, ref);

	for (int i = 0; i < args.size(); i++) {
		Ref<LuaError> push_err = LuaState::pushSingleVariant(L, args[i]);
		if (push_err.is_valid()) {
			lua_settop(L, base);
			return push_err;
		}
	}

	int err = lua_pcall(L, args.size(), 1, -2 - args.size());
	Variant ret;
	if (err != LUA_OK) {
		ret = LuaState::handleError(L, err);
	} else {
		ret = LuaState::getVariant(L, -1);
	}
	lua_settop(L, base);
	return ret;
}
