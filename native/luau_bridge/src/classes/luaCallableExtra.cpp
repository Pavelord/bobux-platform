#include "luaCallableExtra.h"

#include "luaAPI.h"
#include "luaTuple.h"

#include <luaState.h>
#include <algorithm>
#ifndef LAPI_GDEXTENSION
#include "core/variant/callable.h"
#else
#include <godot_cpp/variant/callable.hpp>
#endif

void LuaCallableExtra::_bind_methods() {
	ClassDB::bind_static_method("LuaCallableExtra", D_METHOD("with_tuple", "Callable", "argc"), &LuaCallableExtra::withTuple);
	ClassDB::bind_static_method("LuaCallableExtra", D_METHOD("with_ref", "Callable"), &LuaCallableExtra::withRef);
	ClassDB::bind_static_method("LuaCallableExtra", D_METHOD("with_ref_and_tuple", "Callable", "argc"), &LuaCallableExtra::withRefAndTuple);
	ClassDB::bind_method(D_METHOD("set_info", "Callable", "argc", "isTuple", "wantsRef"), &LuaCallableExtra::setInfo);
	ClassDB::bind_method(D_METHOD("set_tuple", "isTuple"), &LuaCallableExtra::setTuple);
	ClassDB::bind_method(D_METHOD("get_tuple"), &LuaCallableExtra::getTuple);
	ClassDB::bind_method(D_METHOD("set_wants_ref", "wantsRef"), &LuaCallableExtra::setWantsRef);
	ClassDB::bind_method(D_METHOD("get_wants_ref"), &LuaCallableExtra::getWantsRef);
	ClassDB::bind_method(D_METHOD("set_argc", "argc"), &LuaCallableExtra::setArgc);
	ClassDB::bind_method(D_METHOD("get_argc"), &LuaCallableExtra::getArgc);

	ADD_PROPERTY(PropertyInfo(Variant::BOOL, "tuple", PROPERTY_HINT_NONE, "", PROPERTY_USAGE_NO_EDITOR), "set_tuple", "get_tuple");
	ADD_PROPERTY(PropertyInfo(Variant::BOOL, "wants_ref", PROPERTY_HINT_NONE, "", PROPERTY_USAGE_NO_EDITOR), "set_wants_ref", "get_wants_ref");
	ADD_PROPERTY(PropertyInfo(Variant::INT, "argc", PROPERTY_HINT_NONE, "", PROPERTY_USAGE_NO_EDITOR), "set_argc", "get_argc");
}

void LuaCallableExtra::setInfo(Callable function, int argc, bool isTuple, bool wantsRef) {
	this->function = function;
	this->argc = argc;
	this->isTuple = isTuple;
	this->wantsRef = wantsRef;
}

void LuaCallableExtra::setTuple(bool value) {
	this->isTuple = value;
}

void LuaCallableExtra::setWantsRef(bool value) {
	this->wantsRef = value;
}

void LuaCallableExtra::setArgc(int value) {
	this->argc = value;
}

bool LuaCallableExtra::getTuple() {
	return this->isTuple;
}

bool LuaCallableExtra::getWantsRef() {
	return this->wantsRef;
}

int LuaCallableExtra::getArgc() {
	return this->argc;
}

int LuaCallableExtra::call(lua_State *state) {
	bool should_throw = false;
	int result_count = 1;
	{
		int l_argc = lua_gettop(state) - 1;
		Variant self_var = LuaState::getVariant(state, 1);
#ifndef LAPI_GDEXTENSION
		LuaCallableExtra *func = Object::cast_to<LuaCallableExtra>(static_cast<Object *>(self_var));
#else
		LuaCallableExtra *func = dynamic_cast<LuaCallableExtra *>(static_cast<Object *>(self_var));
#endif
		if (func == nullptr) {
			lua_pushstring(state, "Error during LuaCallableExtra::call func==null");
			should_throw = true;
		} else {
			int noneMulty = l_argc;
			if (func->isTuple) {
				noneMulty = std::min(l_argc, std::max(0, func->argc - 1));
			}

			Array args;
			if (func->wantsRef) {
				LuaAPI *api = LuaState::getAPI(state);
				args.append(api ? Variant(Ref<LuaAPI>(api)) : Variant());
			}

			int index = 2;
			for (int i = 0; i < noneMulty; i++) {
				Variant v = LuaState::getVariant(state, index++);
				if (v.get_type() == Variant::Type::OBJECT) {
#ifndef LAPI_GDEXTENSION
					if (Ref<LuaError> err = Object::cast_to<LuaError>(static_cast<Object *>(v)); !err.is_null()) {
#else
					if (Ref<LuaError> err = dynamic_cast<LuaError *>(static_cast<Object *>(v)); !err.is_null()) {
#endif
						const CharString msg = err->getMessage().utf8();
						lua_pushlstring(state, msg.get_data(), static_cast<size_t>(msg.length()));
						should_throw = true;
						break;
					}
				}
				args.append(v);
			}

			if (!should_throw && func->isTuple) {
				Array tupleArgs;
				for (int i = noneMulty; i < l_argc; i++) {
					Variant v = LuaState::getVariant(state, index++);
					if (v.get_type() == Variant::Type::OBJECT) {
#ifndef LAPI_GDEXTENSION
						if (Ref<LuaError> err = Object::cast_to<LuaError>(static_cast<Object *>(v)); !err.is_null()) {
#else
						if (Ref<LuaError> err = dynamic_cast<LuaError *>(static_cast<Object *>(v)); !err.is_null()) {
#endif
							const CharString msg = err->getMessage().utf8();
							lua_pushlstring(state, msg.get_data(), static_cast<size_t>(msg.length()));
							should_throw = true;
							break;
						}
					}
					tupleArgs.push_back(v);
				}
				if (!should_throw)
					args.append(LuaTuple::fromArray(tupleArgs));
			}

			if (!should_throw) {
				Vector<const Variant *> mem_args;
				mem_args.resize(args.size());
				for (int i = 0; i < args.size(); i++) {
					mem_args.write[i] = &args[i];
				}
				const Variant **p_args = (const Variant **)mem_args.ptr();
				Variant returned;
#ifndef LAPI_GDEXTENSION
				Callable::CallError error;
				{
					LuaNativeCallScope native_scope(LuaState::getAPI(state));
					func->function.callp(p_args, args.size(), returned, error);
				}
				if (error.error != error.CALL_OK) {
					Ref<LuaError> err = LuaState::handleError(func->function.get_method(), error, p_args, args.size());
					const CharString msg = err->getMessage().utf8();
					lua_pushlstring(state, msg.get_data(), static_cast<size_t>(msg.length()));
					should_throw = true;
				}
#else
				{
					LuaNativeCallScope native_scope(LuaState::getAPI(state));
					returned = func->function.callv(args);
				}
#endif
				if (!should_throw) {
					Ref<LuaError> push_err = LuaState::pushVariantSafe(state, returned);
					if (!push_err.is_null()) {
						const CharString msg = push_err->getMessage().utf8();
						lua_pushlstring(state, msg.get_data(), static_cast<size_t>(msg.length()));
						should_throw = true;
					} else if (returned.get_type() == Variant::Type::OBJECT) {
#ifndef LAPI_GDEXTENSION
						if (LuaTuple *tuple = Object::cast_to<LuaTuple>(static_cast<Object *>(returned)); tuple != nullptr) {
#else
						if (LuaTuple *tuple = dynamic_cast<LuaTuple *>(static_cast<Object *>(returned)); tuple != nullptr) {
#endif
							result_count = tuple->size();
						}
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

Ref<LuaCallableExtra> LuaCallableExtra::withTuple(Callable func, int argc) {
	Ref<LuaCallableExtra> toReturn;
	toReturn.instantiate();
	toReturn->setInfo(func, argc, true, false);
	return toReturn;
}

Ref<LuaCallableExtra> LuaCallableExtra::withRef(Callable func) {
	Ref<LuaCallableExtra> toReturn;
	toReturn.instantiate();
	toReturn->setInfo(func, 0, false, true);
	return toReturn;
}

Ref<LuaCallableExtra> LuaCallableExtra::withRefAndTuple(Callable func, int argc) {
	Ref<LuaCallableExtra> toReturn;
	toReturn.instantiate();
	toReturn->setInfo(func, argc, true, true);
	return toReturn;
}
