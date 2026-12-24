#include "luaCallable.h"
#include "luaAPI.h"

#ifndef LAPI_GDEXTENSION
#include "core/templates/hashfuncs.h"
#else
#include <gdextension_interface.h>
#include <godot_cpp/templates/hashfuncs.hpp>
#endif

LuaCallable::LuaCallable(Ref<LuaAPI> obj, int ref, lua_State *p_state) {
	objectID = obj->get_instance_id();
	funcRef = ref;
	state = obj->getState();
	contextThread = obj->getCallbackContextThread(p_state);
	if (contextThread) {
		lua_pushthread(contextThread);
		contextThreadRef = luaL_ref(contextThread, LUA_REGISTRYINDEX);
	}
	h = (uint32_t)hash_djb2_one_64((uint64_t)this);
}

LuaCallable::~LuaCallable() {
	LuaAPI *owner = Object::cast_to<LuaAPI>(ObjectDB::get_instance(objectID));
	if (owner && !owner->isClosing() && owner->getState()) {
		luaL_unref(owner->getState(), LUA_REGISTRYINDEX, funcRef);
		if (contextThreadRef != LUA_NOREF)
			luaL_unref(owner->getState(), LUA_REGISTRYINDEX, contextThreadRef);
	}
}

bool LuaCallable::compare_equal(const CallableCustom *p_a, const CallableCustom *p_b) {
	return p_a == p_b;
}

bool LuaCallable::compare_less(const CallableCustom *p_a, const CallableCustom *p_b) {
	return p_a < p_b;
}

CallableCustom::CompareEqualFunc LuaCallable::get_compare_equal_func() const {
	return compare_equal;
}

CallableCustom::CompareLessFunc LuaCallable::get_compare_less_func() const {
	return compare_less;
}

ObjectID LuaCallable::get_object() const {
	return objectID;
}

String LuaCallable::get_as_text() const {
	return vformat("LuaCallable 0x%X", h);
}

lua_State *LuaCallable::getLuaState() const {
	return state;
}

uint32_t LuaCallable::hash() const {
	return h;
}

bool LuaCallable::is_valid() const {
	LuaAPI *owner = Object::cast_to<LuaAPI>(ObjectDB::get_instance(objectID));
	return owner && !owner->isClosing() && owner->getState() && (!contextThread || !owner->isThreadContextStopped(contextThread));
}

void LuaCallable::call(const Variant **p_arguments, int p_argcount, Variant &r_return_value, LAPI_CALL_ERROR &r_call_error) const {
	if (!is_valid()) {
		r_return_value = Variant();
#ifdef LAPI_GDEXTENSION
		r_call_error.error = GDEXTENSION_CALL_ERROR_INSTANCE_IS_NULL;
#else
		r_call_error.error = Callable::CallError::CALL_ERROR_INSTANCE_IS_NULL;
#endif
		return;
	}
	LuaAPI *owner = Object::cast_to<LuaAPI>(ObjectDB::get_instance(objectID));
	if (contextThread) {
		Array args;
		args.resize(p_argcount);
		for (int i = 0; i < p_argcount; ++i)
			args[i] = *p_arguments[i];
		LuaVMCallbackScope vm_scope(owner);
		r_return_value = owner->executeContext(contextThread, String(), args, false, funcRef);
#ifdef LAPI_GDEXTENSION
		r_call_error.error = GDEXTENSION_CALL_OK;
#else
		r_call_error.error = Callable::CallError::CALL_OK;
#endif
		return;
	}

	if (!lua_checkstack(state, p_argcount + 4)) {
		r_return_value = LuaError::newError("Lua stack overflow in LuaCallable::call", LuaError::ERR_RUNTIME);
#ifdef LAPI_GDEXTENSION
		r_call_error.error = GDEXTENSION_CALL_OK;
#else
		r_call_error.error = Callable::CallError::CALL_OK;
#endif
		return;
	}

	const int stack_base = lua_gettop(state);
	lua_pushcfunction(state, LuaState::luaErrorHandler);
	lua_rawgeti(state, LUA_REGISTRYINDEX, funcRef);

	for (int i = 0; i < p_argcount; i++) {
		Ref<LuaError> push_err = LuaState::pushSingleVariant(state, *p_arguments[i]);
		if (push_err.is_valid()) {
			lua_settop(state, stack_base);
			r_return_value = push_err;
#ifdef LAPI_GDEXTENSION
			r_call_error.error = GDEXTENSION_CALL_OK;
#else
			r_call_error.error = Callable::CallError::CALL_OK;
#endif
			return;
		}
	}

	int ret;
	{
		LuaVMCallbackScope vm_scope(owner);
		ret = lua_pcall(state, p_argcount, 1, -2 - p_argcount);
	}
	if (ret != LUA_OK) {
		r_return_value = LuaState::handleError(state, ret);
	} else {
		r_return_value = LuaState::getVariant(state, -1);
	}
	lua_settop(state, stack_base);

#ifndef LAPI_GDEXTENSION
	r_call_error.error = LAPI_CALL_ERROR::CALL_OK;
#else
	r_call_error.error = GDExtensionCallErrorType::GDEXTENSION_CALL_OK;
#endif
}

int LuaCallable::getFuncRef() {
	return funcRef;
}
