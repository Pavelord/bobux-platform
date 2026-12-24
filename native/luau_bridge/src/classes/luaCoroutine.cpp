#include "luaCoroutine.h"

#include "lua/lua.h"
#include "luaAPI.h"
#include "luaTuple.h"
#include <cmath>

#ifdef LAPI_GDEXTENSION
#include <godot_cpp/classes/file_access.hpp>
#endif

void LuaCoroutine::_bind_methods() {
	ClassDB::bind_method(D_METHOD("bind", "lua"), &LuaCoroutine::bind);
	ClassDB::bind_method(D_METHOD("get_context_id"), &LuaCoroutine::getContextID);
	ClassDB::bind_method(D_METHOD("set_budget_callback", "callback"), &LuaCoroutine::setBudgetCallback);
	ClassDB::bind_method(D_METHOD("stop_context"), &LuaCoroutine::stopContext);
	ClassDB::bind_method(D_METHOD("copy_host_global", "name"), &LuaCoroutine::copyHostGlobal);
	ClassDB::bind_method(D_METHOD("clear_host_context_slot", "name"), &LuaCoroutine::clearHostContextSlot);
	ClassDB::bind_method(D_METHOD("set_hook", "Hook", "HookMask", "Count"), &LuaCoroutine::setHook);
	ClassDB::bind_method(D_METHOD("resume", "Args"), &LuaCoroutine::resume);
#ifdef BOBUX_NATIVE_LUAU
	ClassDB::bind_method(D_METHOD("resume_scheduled_task"), &LuaCoroutine::resumeScheduledTask);
#endif
	ClassDB::bind_method(D_METHOD("yield_await", "Args"), &LuaCoroutine::yieldAwait);
	ClassDB::bind_method(D_METHOD("yield_state", "Args"), &LuaCoroutine::yield);
	ClassDB::bind_method(D_METHOD("load_string", "Code"), &LuaCoroutine::loadString);
	ClassDB::bind_method(D_METHOD("load_named_string", "code", "source_name"), &LuaCoroutine::loadNamedString);
	ClassDB::bind_method(D_METHOD("load_file", "FilePath"), &LuaCoroutine::loadFile);
	ClassDB::bind_method(D_METHOD("is_done"), &LuaCoroutine::isDone);
	ClassDB::bind_method(D_METHOD("was_preempted"), &LuaCoroutine::wasPreempted);
	ClassDB::bind_method(D_METHOD("call_function", "LuaFunctionName", "Args"), &LuaCoroutine::callFunction);
	ClassDB::bind_method(D_METHOD("do_string", "Code", "Args"), &LuaCoroutine::doString, DEFVAL(Array()));
	ClassDB::bind_method(D_METHOD("function_exists", "LuaFunctionName"), &LuaCoroutine::luaFunctionExists);
	ClassDB::bind_method(D_METHOD("push_variant", "Name", "var"), &LuaCoroutine::pushGlobalVariant);
	ClassDB::bind_method(D_METHOD("pull_variant", "Name"), &LuaCoroutine::pullVariant);
	ClassDB::bind_method(D_METHOD("get_registry_value", "Name"), &LuaCoroutine::getRegistryValue);
	ClassDB::bind_method(D_METHOD("set_registry_value", "Name", "var"), &LuaCoroutine::setRegistryValue);

	ADD_SIGNAL(MethodInfo("coroutine_resume"));
}

LuaCoroutine::~LuaCoroutine() {
	releaseThread();
}

void LuaCoroutine::releaseThread() {
	if (threadRef != LUA_NOREF && parent.is_valid() && !parent->isClosing() && parent->getState()) {
		luaL_unref(parent->getState(), LUA_REGISTRYINDEX, threadRef);
	}
	threadRef = LUA_NOREF;
	tState = nullptr;
}

void LuaCoroutine::bind(Ref<LuaAPI> lua) {
	releaseThread();
	parent = lua;
	done = false;
	tState = lua->newThreadState();
	threadRef = luaL_ref(lua->getState(), LUA_REGISTRYINDEX);
	state.setState(tState, lua.ptr(), false);
	lua_register(tState, "yield", luaYield);
}

void LuaCoroutine::bindOwnedThread(const Ref<LuaAPI> &lua, lua_State *thread, int reference) {
	releaseThread();
	parent = lua;
	done = false;
	tState = thread;
	threadRef = reference;
	state.setState(tState, lua.ptr(), false);
}

int64_t LuaCoroutine::getContextID() const {
	return tState && parent.is_valid() && !parent->isClosing() ? parent->getThreadContextID(tState) : 0;
}

void LuaCoroutine::setBudgetCallback(Callable callback) {
	if (tState && parent.is_valid() && !parent->isClosing())
		parent->setThreadBudgetCallback(tState, callback);
}

void LuaCoroutine::stopContext() {
	if (tState && parent.is_valid() && !parent->isClosing())
		parent->stopThreadContext(tState);
}

bool LuaCoroutine::copyHostGlobal(String name) {
	return tState && parent.is_valid() && !parent->isClosing() && parent->copyHostGlobal(tState, name);
}

void LuaCoroutine::clearHostContextSlot(String name) {
	if (tState && parent.is_valid() && !parent->isClosing())
		parent->clearHostContextSlot(tState, name);
}

void LuaCoroutine::bindExisting(Ref<LuaAPI> lua, lua_State *source, int index) {
	lua_State *thread = lua_tothread(source, index);
	lua_pushvalue(source, index);
	bindOwnedThread(lua, thread, luaL_ref(source, LUA_REGISTRYINDEX));
}

#ifdef BOBUX_NATIVE_LUAU
Variant LuaCoroutine::resumeScheduledTask() {
	if (!tState || parent.is_null() || parent->isClosing() || parent->isThreadContextStopped(tState)) {
		return LuaError::newError("Script context is stopped", LuaError::ERR_RUNTIME);
	}
	int status = lua_status(tState);
	if (status != LUA_YIELD && status != LUA_BREAK) {
		return LuaError::newError("Scheduled task is no longer suspended", LuaError::ERR_RUNTIME);
	}

	LuaVMCallbackScope vm_scope(parent.ptr());
	lua_State *previous_scheduled = parent->scheduledThread;
	const auto previous_sample = parent->scheduledTaskBudgetSample;
	parent->scheduledThread = tState;
	parent->scheduledTaskBudgetSample = std::chrono::steady_clock::now();
	int count = 0;
	status = bobux_resume(tState, 0, &count);
	parent->scheduledTaskBudgetSample = previous_sample;
	parent->scheduledThread = previous_scheduled;

	preempted = status == LUA_BREAK;
	if (preempted) {
		return Variant();
	}
	done = status != LUA_YIELD;
	if (status != LUA_OK && status != LUA_YIELD) {
		return state.handleError(status);
	}
	double delay = 0.0;
	if (status == LUA_YIELD && count > 0 && lua_isnumber(tState, 1)) {
		delay = lua_tonumber(tState, 1);
		if (!std::isfinite(delay) || delay < 0.0)
			delay = 0.0;
	}
	lua_settop(tState, 0);
	return delay;
}
#endif

void LuaCoroutine::setHook(Callable hook, int mask, int count) {
	if (!tState)
		return;
	state.setHook(hook, mask, count);
}

Signal LuaCoroutine::yieldAwait(Array args) {
	if (!tState || !lua_checkstack(tState, args.size() + 2))
		return Signal(this, "coroutine_resume");
	if (lua_gettop(tState) > 0)
		lua_pop(tState, 1);
	for (int i = 0; i < args.size(); i++) {
		Ref<LuaError> err = LuaState::pushSingleVariant(tState, args[i]);
		if (!err.is_null()) {
			state.pushVariant(err->getMessage());
		}
	}
	return Signal(this, "coroutine_resume");
}

bool LuaCoroutine::luaFunctionExists(String functionName) {
	if (!tState || parent.is_null() || parent->isClosing() || parent->isThreadContextStopped(tState))
		return false;
	if (lua_status(tState) == LUA_OK)
		return state.luaFunctionExists(functionName);
	Variant result = parent->withContext(tState, LuaAPI::ContextOp::Exists, functionName, Array());
	return result.get_type() == Variant::BOOL && bool(result);
}

Variant LuaCoroutine::pullVariant(String name) {
	if (!tState || parent.is_null() || parent->isClosing() || parent->isThreadContextStopped(tState))
		return Variant();
	return lua_status(tState) == LUA_OK ? state.pullVariant(name) :
			parent->withContext(tState, LuaAPI::ContextOp::ReadGlobal, name, Array());
}

Ref<LuaError> LuaCoroutine::pushGlobalVariant(String name, Variant var) {
	if (!tState || parent.is_null() || parent->isClosing() || parent->isThreadContextStopped(tState))
		return LuaError::newError("Script context is stopped", LuaError::ERR_RUNTIME);
	if (lua_status(tState) == LUA_OK)
		return state.pushGlobalVariant(name, var);
	return parent->withContext(tState, LuaAPI::ContextOp::WriteGlobal, name, Array(), LUA_NOREF, &var);
}

Variant LuaCoroutine::callFunction(String functionName, Array args) {
	if (!tState || parent.is_null() || parent->isClosing())
		return LuaError::newError("Script context is stopped", LuaError::ERR_RUNTIME);
	if (getContextID() != 0 || lua_status(tState) != LUA_OK)
		return parent->executeContext(tState, functionName, args, false);
	return state.callFunction(functionName, args);
}

Variant LuaCoroutine::doString(String code, Array args) {
	if (!tState || parent.is_null() || parent->isClosing())
		return LuaError::newError("Script context is stopped", LuaError::ERR_RUNTIME);
	return parent->executeContext(tState, code, args, true);
}

Variant LuaCoroutine::getRegistryValue(String name) {
	if (!tState || parent.is_null() || parent->isClosing() || parent->isThreadContextStopped(tState))
		return Variant();
	return lua_status(tState) == LUA_OK ? state.getRegistryValue(name) :
			parent->withContext(tState, LuaAPI::ContextOp::ReadRegistry, name, Array());
}

Ref<LuaError> LuaCoroutine::setRegistryValue(String name, Variant var) {
	if (!tState || parent.is_null() || parent->isClosing() || parent->isThreadContextStopped(tState))
		return LuaError::newError("Script context is stopped", LuaError::ERR_RUNTIME);
	if (lua_status(tState) == LUA_OK)
		return state.setRegistryValue(name, var);
	return parent->withContext(tState, LuaAPI::ContextOp::WriteRegistry, name, Array(), LUA_NOREF, &var);
}

Ref<LuaError> LuaCoroutine::prepareLoad() {
	if (!tState || parent.is_null() || parent->isClosing() || parent->isThreadContextStopped(tState))
		return LuaError::newError("Script context is stopped", LuaError::ERR_RUNTIME);
	const int status = lua_status(tState);
	if (status == LUA_YIELD || status == LUA_BREAK || (status == LUA_OK && lua_stackdepth(tState) != 0))
		return LuaError::newError("Cannot load over a running or suspended coroutine", LuaError::ERR_RUNTIME);
	if (status != LUA_OK)
		lua_resetthread(tState);
	else
		lua_settop(tState, 0);
	preempted = false;
	done = true;
	return nullptr;
}

Ref<LuaError> LuaCoroutine::finishLoad(int status) {
	if (status != LUA_OK) {
		Ref<LuaError> error = state.handleError(status);
		lua_settop(tState, 0);
		return error;
	}
	done = false;
	return nullptr;
}

Ref<LuaError> LuaCoroutine::loadString(String code) {
	return loadNamedString(code, String());
}

Ref<LuaError> LuaCoroutine::loadNamedString(String code, String source_name) {
	Ref<LuaError> error = prepareLoad();
	if (error.is_valid())
		return error;
	return finishLoad(bobux_load_named_source(tState, code, source_name));
}

Ref<LuaError> LuaCoroutine::loadFile(String fileName) {
	Ref<LuaError> error = prepareLoad();
	if (error.is_valid())
		return error;
	return finishLoad(luaL_loadfile(tState, fileName.utf8().get_data()));
}

Ref<LuaError> LuaCoroutine::yield(Array args) {
	if (!tState)
		return LuaError::newError("Coroutine state is closed", LuaError::ERR_RUNTIME);
	if (!lua_checkstack(tState, args.size() + 2))
		return LuaError::newError("Lua stack overflow", LuaError::ERR_RUNTIME);
	if (int count = lua_gettop(tState); count > 0) {
		lua_pop(tState, count);
	}
	for (int i = 0; i < args.size(); i++) {
		Ref<LuaError> err = LuaState::pushSingleVariant(tState, args[i]);
		if (!err.is_null()) {
			return err;
		}
	}
	lua_yield(tState, args.size());
	return nullptr;
}

#ifndef LAPI_GDEXTENSION
Variant LuaCoroutine::resume(Array args) {
	if (!tState || parent.is_null() || parent->isClosing() || parent->isThreadContextStopped(tState))
		return LuaError::newError("Script context is stopped", LuaError::ERR_RUNTIME);
	if (done) {
		return LuaError::newError("Thread is done executing", LuaError::ERR_RUNTIME);
	}
	List<Connection> resume_connections;
	get_signal_connection_list("coroutine_resume", &resume_connections);
	if (resume_connections.size() > 0) {
		if (resume_connections.size() != 1) {
			return LuaError::newError("Cannot have more than one connection to the coroutine_resume signal", LuaError::ERR_RUNTIME);
		}
		Callable callback = resume_connections[0].callable;
		if (!callback.is_valid()) {
			return LuaError::newError("Invalid callable connected to the coroutine_resume signal", LuaError::ERR_RUNTIME);
		}
		disconnect("coroutine_resume", callback);
		Vector<const Variant *> mem_args;
		mem_args.resize(args.size());
		for (int i = 0; i < args.size(); i++) {
			mem_args.write[i] = &args[i];
		}
		const Variant **p_args = (const Variant **)mem_args.ptr();
		Variant returned;
		Callable::CallError error;
		callback.callp(p_args, args.size(), returned, error);
		if (error.error != Callable::CallError::CALL_OK) {
			return state.handleError(callback.get_method(), error, p_args, args.size());
		}
		args = Array();
		args.append(returned);
	}

	if (!lua_checkstack(tState, args.size() + 2)) {
		return LuaError::newError("Lua stack overflow", LuaError::ERR_RUNTIME);
	}
	const int base = lua_gettop(tState);
	for (int i = 0; i < args.size(); i++) {
		Ref<LuaError> err = LuaState::pushSingleVariant(tState, args[i]);
		if (!err.is_null()) {
			lua_settop(tState, base);
			return err;
		}
	}

#ifndef LAPI_LUAJIT
	int argc = 0;
	lua_State *previous_scheduled = parent->scheduledThread;
	parent->scheduledThread = tState;
	preempted = false;
	int ret = bobux_resume(tState, args.size(), &argc);
	parent->scheduledThread = previous_scheduled;
	if (ret == LUA_BREAK) {
		preempted = true;
		return Array();
	}
#else
	int ret = lua_resume(tState, args.size());
	int argc = lua_gettop(tState);
#endif
	if (ret == LUA_OK) {
		done = true;
	} else if (ret != LUA_YIELD) {
		done = true;
		return state.handleError(ret);
	}
	Array toReturn;
	for (int i = 1; i <= argc; i++) {
		toReturn.append(state.getVar(i));
	}
	return toReturn;
}
#else
Variant LuaCoroutine::resume(Array args) {
	if (!tState || parent.is_null() || parent->isClosing() || parent->isThreadContextStopped(tState))
		return LuaError::newError("Script context is stopped", LuaError::ERR_RUNTIME);
	if (done) {
		return LuaError::newError("Thread is done executing", LuaError::ERR_RUNTIME);
	}
	TypedArray<Dictionary> resume_connections = get_signal_connection_list("coroutine_resume");
	if (resume_connections.size() > 0) {
		if (resume_connections.size() != 1) {
			return LuaError::newError("Cannot have more than one connection to the coroutine_resume signal", LuaError::ERR_RUNTIME);
		}
		// Dictionary.get's second parameter is a default value, not an
		// out-parameter. Treat the stored signal callback as a Callable.
		const Dictionary connection = resume_connections[0];
		Callable callback = connection.get("callable", Variant());
		if (!callback.is_valid()) {
			return LuaError::newError("Invalid callable connected to the coroutine_resume signal", LuaError::ERR_RUNTIME);
		}
		disconnect("coroutine_resume", callback);
		Variant returned = callback.callv(args);
		args = Array();
		args.append(returned);
	}

	if (!lua_checkstack(tState, args.size() + 2)) {
		return LuaError::newError("Lua stack overflow", LuaError::ERR_RUNTIME);
	}
	const int base = lua_gettop(tState);
	for (int i = 0; i < args.size(); i++) {
		Ref<LuaError> err = LuaState::pushSingleVariant(tState, args[i]);
		if (!err.is_null()) {
			lua_settop(tState, base);
			return err;
		}
	}

#ifndef LAPI_LUAJIT
	int argc = 0;
	lua_State *previous_scheduled = parent->scheduledThread;
	parent->scheduledThread = tState;
	preempted = false;
	int ret = bobux_resume(tState, args.size(), &argc);
	parent->scheduledThread = previous_scheduled;
	if (ret == LUA_BREAK) {
		preempted = true;
		return Array();
	}
#else
	int ret = lua_resume(tState, args.size());
	int argc = lua_gettop(tState);
#endif
	if (ret == LUA_OK) {
		done = true;
	} else if (ret != LUA_YIELD) {
		done = true;
		return state.handleError(ret);
	}
	Array toReturn;
	for (int i = 1; i <= argc; i++) {
		toReturn.append(state.getVar(i));
	}
	return toReturn;
}
#endif

bool LuaCoroutine::isDone() {
	return done;
}

int LuaCoroutine::luaYield(lua_State *state) {
	int argc = lua_gettop(state);
	return lua_yield(state, argc);
}
