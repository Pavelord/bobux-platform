#include "luaAPI.h"

#include "luaCoroutine.h"
#include "luaObjectMetatable.h"

#include <luaState.h>

#ifdef _WIN32
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#else
#include <time.h>
#endif

#ifdef LAPI_GDEXTENSION
#include <godot_cpp/classes/file_access.hpp>
#endif

LuaAPI::LuaAPI() {
	lState = lua_newstate(&LuaAPI::luaAlloc, (void *)&luaAllocData);
	Ref<LuaDefaultObjectMetatable> mt;
	mt.instantiate();
	objectMetatable = mt;
	// Creating lua state instance
	state.setState(lState, this, true);
}

LuaAPI::~LuaAPI() {
	closing = true;
	budgetCallback = Callable();
	lua_State *closing_state = lState;
	lState = nullptr;
	if (closing_state) {
		lua_callbacks(closing_state)->interrupt = nullptr;
		lua_callbacks(closing_state)->userthread = nullptr;
		lua_callbacks(closing_state)->userdata = nullptr;

		// Prevent __gc / userdata destructors from re-referencing this dying RefCounted.
		lua_pushstring(closing_state, "__LAPI__");
		lua_pushnil(closing_state);
		lua_rawset(closing_state, LUA_REGISTRYINDEX);

		if (hostEnvironmentRef != LUA_NOREF) {
			luaL_unref(closing_state, LUA_REGISTRYINDEX, hostEnvironmentRef);
			hostEnvironmentRef = LUA_NOREF;
		}
		if (contextGlobalsRef != LUA_NOREF) {
			luaL_unref(closing_state, LUA_REGISTRYINDEX, contextGlobalsRef);
			contextGlobalsRef = LUA_NOREF;
		}
		lua_close(closing_state);
	}
	contexts.clear();
}

// Bind C++ functions to GDScript
void LuaAPI::_bind_methods() {
	ClassDB::bind_method(D_METHOD("get_runtime_name"), &LuaAPI::getRuntimeName);
	ClassDB::bind_method(D_METHOD("set_budget_callback", "callback"), &LuaAPI::setBudgetCallback);
	ClassDB::bind_method(D_METHOD("get_vm_cpu_time_usec"), &LuaAPI::getVMCPUTimeUsec);
	ClassDB::bind_method(D_METHOD("do_file", "FilePath", "Args"), &LuaAPI::doFile, DEFVAL(Array()));
	ClassDB::bind_method(D_METHOD("do_string", "Code", "Args"), &LuaAPI::doString, DEFVAL(Array()));
	ClassDB::bind_method(D_METHOD("do_named_string", "code", "source_name", "args"), &LuaAPI::doNamedString, DEFVAL(Array()));
	ClassDB::bind_method(D_METHOD("bind_libraries", "Array"), &LuaAPI::bindLibraries);
	ClassDB::bind_method(D_METHOD("sandbox_state"), &LuaAPI::sandboxState);
	ClassDB::bind_method(D_METHOD("set_hook", "Hook", "HookMask", "Count"), &LuaAPI::setHook);
	ClassDB::bind_method(D_METHOD("configure_gc", "What", "Data"), &LuaAPI::configureGC);
	ClassDB::bind_method(D_METHOD("get_memory_usage"), &LuaAPI::getMemoryUsage);
	ClassDB::bind_method(D_METHOD("push_variant", "Name", "var"), &LuaAPI::pushGlobalVariant);
	ClassDB::bind_method(D_METHOD("pull_variant", "Name"), &LuaAPI::pullVariant);
	ClassDB::bind_method(D_METHOD("get_registry_value", "Name"), &LuaAPI::getRegistryValue);
	ClassDB::bind_method(D_METHOD("set_registry_value", "Name", "var"), &LuaAPI::setRegistryValue);
	ClassDB::bind_method(D_METHOD("call_function", "LuaFunctionName", "Args"), &LuaAPI::callFunction);
	ClassDB::bind_method(D_METHOD("function_exists", "LuaFunctionName"), &LuaAPI::luaFunctionExists);
	ClassDB::bind_method(D_METHOD("new_coroutine"), &LuaAPI::newCoroutine);
	ClassDB::bind_method(D_METHOD("new_context_coroutine", "context_id"), &LuaAPI::newContextCoroutine);
	ClassDB::bind_method(D_METHOD("get_context_count"), &LuaAPI::getContextCount);
	ClassDB::bind_method(D_METHOD("stage_context_global", "name"), &LuaAPI::stageContextGlobal);
	ClassDB::bind_method(D_METHOD("seal_context_host"), &LuaAPI::sealContextHost);
	ClassDB::bind_method(D_METHOD("clear_context_globals"), &LuaAPI::clearContextGlobals);
	ClassDB::bind_method(D_METHOD("get_running_coroutine"), &LuaAPI::getRunningCoroutine);

	ClassDB::bind_method(D_METHOD("set_use_callables", "value"), &LuaAPI::setUseCallables);
	ClassDB::bind_method(D_METHOD("get_use_callables"), &LuaAPI::getUseCallables);
	ClassDB::bind_method(D_METHOD("set_object_metatable", "value"), &LuaAPI::setObjectMetatable);
	ClassDB::bind_method(D_METHOD("get_object_metatable"), &LuaAPI::getObjectMetatable);
	ClassDB::bind_method(D_METHOD("set_memory_limit", "limit"), &LuaAPI::setMemoryLimit);
	ClassDB::bind_method(D_METHOD("get_memory_limit"), &LuaAPI::getMemoryLimit);

	ADD_PROPERTY(PropertyInfo(Variant::BOOL, "use_callables"), "set_use_callables", "get_use_callables");
	ADD_PROPERTY(PropertyInfo(Variant::OBJECT, "object_metatable"), "set_object_metatable", "get_object_metatable");
	ADD_PROPERTY(PropertyInfo(Variant::INT, "memory_limit"), "set_memory_limit", "get_memory_limit");

	BIND_ENUM_CONSTANT(HOOK_MASK_CALL);
	BIND_ENUM_CONSTANT(HOOK_MASK_RETURN);
	BIND_ENUM_CONSTANT(HOOK_MASK_LINE);
	BIND_ENUM_CONSTANT(HOOK_MASK_COUNT);

	BIND_ENUM_CONSTANT(GC_STOP);
	BIND_ENUM_CONSTANT(GC_RESTART);
	BIND_ENUM_CONSTANT(GC_COLLECT);
	BIND_ENUM_CONSTANT(GC_COUNT);
	BIND_ENUM_CONSTANT(GC_COUNTB);
	BIND_ENUM_CONSTANT(GC_STEP);
	BIND_ENUM_CONSTANT(GC_SETPAUSE);
	BIND_ENUM_CONSTANT(GC_SETSTEPMUL);
}

uint64_t LuaAPI::threadCPUTimeUsec() {
#ifdef _WIN32
	FILETIME creation, exit, kernel, user;
	if (GetThreadTimes(GetCurrentThread(), &creation, &exit, &kernel, &user)) {
		ULARGE_INTEGER kernel_time, user_time;
		kernel_time.LowPart = kernel.dwLowDateTime;
		kernel_time.HighPart = kernel.dwHighDateTime;
		user_time.LowPart = user.dwLowDateTime;
		user_time.HighPart = user.dwHighDateTime;
		return (kernel_time.QuadPart + user_time.QuadPart) / 10;
	}
	return 0;
#else
	timespec value;
	if (clock_gettime(CLOCK_THREAD_CPUTIME_ID, &value) == 0)
		return uint64_t(value.tv_sec) * 1000000 + uint64_t(value.tv_nsec) / 1000;
	return 0;
#endif
}

uint64_t LuaAPI::getVMCPUTimeUsec() const {
	const uint64_t now = threadCPUTimeUsec();
	const uint64_t active_native = nativeCallDepth ? now - nativeCallStartedUsec : 0;
	return now >= nativeCPUTimeUsec + active_native ? now - nativeCPUTimeUsec - active_native : 0;
}

void LuaAPI::beginNativeCall() {
	if (nativeCallDepth++ == 0)
		nativeCallStartedUsec = threadCPUTimeUsec();
}

void LuaAPI::endNativeCall() {
	if (nativeCallDepth && --nativeCallDepth == 0)
		nativeCPUTimeUsec += threadCPUTimeUsec() - nativeCallStartedUsec;
}

uint32_t LuaAPI::pauseNativeCalls() {
	const uint32_t depth = nativeCallDepth;
	if (depth) {
		nativeCPUTimeUsec += threadCPUTimeUsec() - nativeCallStartedUsec;
		nativeCallDepth = 0;
	}
	return depth;
}

void LuaAPI::resumeNativeCalls(uint32_t depth) {
	if (depth) {
		nativeCallStartedUsec = threadCPUTimeUsec();
		nativeCallDepth = depth;
	}
}

void LuaAPI::setBudgetCallback(Callable callback) {
	budgetCallback = callback;
	if (lState && !closing) {
		lua_callbacks(lState)->userdata = this;
		lua_callbacks(lState)->interrupt = budgetInterrupt;
	}
}

void LuaAPI::budgetInterrupt(lua_State *L, int gc) {
	if (gc >= 0)
		return;
	LuaAPI *owner = static_cast<LuaAPI *>(lua_callbacks(L)->userdata);
	if (!owner || owner->isClosing())
		return;
	Context *context = static_cast<Context *>(lua_getthreaddata(L));
	if (context && context->stopped)
		luaL_error(L, "Script context is stopped");

	uint32_t &count = context ? context->interrupt_count : owner->interruptCount;
	if ((++count & 7u) != 0)
		return;

	const bool scheduled = owner->scheduledThread == L;
	const auto now = std::chrono::steady_clock::now();
	if (scheduled) {
		if (owner->scheduledTaskBudgetSample.time_since_epoch().count() != 0) {
			if (now < owner->scheduledTaskBudgetSample)
				return;
			owner->scheduledTaskBudgetSample = now + std::chrono::microseconds(200);
		}
	} else {
		// Sample unscheduled execution (e.g. task.spawn initial resume, callbacks)
		// every 150us so tight Luau loops do not cross the Godot ABI every 8 iterations.
		auto &sample = context ? context->last_budget_sample : owner->unscheduledBudgetSample;
		if (sample.time_since_epoch().count() != 0 && now < sample)
			return;
		sample = now + std::chrono::microseconds(150);
	}

	int action = 0;
	{
		Callable callback = context && context->budget.is_valid() ? context->budget : owner->budgetCallback;
		if (!callback.is_valid())
			return;
		Variant result = callback.call(scheduled);
		action = result.get_type() == Variant::INT ? int(result) : (bool(result) ? 2 : 0);
	}
	// Never execute Lua from a VM interrupt or throw across Godot temporaries.
	if (action == 2)
		luaL_error(L, "Script execution budget exceeded\n%s", lua_debugtrace(L));
	if (action == 1 && scheduled && lua_isyieldable(L))
		lua_break(L);
}

Variant LuaAPI::newContextCoroutine(int64_t context_id) {
	if (closing || !lState) {
		return LuaError::newError("LuaAPI state is closed", LuaError::ERR_RUNTIME);
	}
	if (context_id <= 0 || contexts.find(context_id) != contexts.end()) {
		return LuaError::newError("Context id must be positive and unique in this VM", LuaError::ERR_RUNTIME);
	}
	lua_callbacks(lState)->userdata = this;
	lua_callbacks(lState)->userthread = contextThread;
	lua_callbacks(lState)->interrupt = budgetInterrupt;
	ContextThreadSetup setup{this};
	const int base = lua_gettop(lState);
	const int status = lua_cpcall(lState, createContextThread, &setup);
	if (status != LUA_OK) {
		Ref<LuaError> error = state.handleError(status);
		lua_settop(lState, base);
		return error;
	}
	attachContext(setup.thread, context_id);
	Ref<LuaCoroutine> thread;
	thread.instantiate();
	thread->bindOwnedThread(Ref<LuaAPI>(this), setup.thread, setup.reference);
	return thread;
}

int LuaAPI::createContextThread(lua_State *root) {
	auto *setup = static_cast<ContextThreadSetup *>(lua_touserdata(root, 1));
	LuaAPI *owner = setup->owner;
	if (owner->hostEnvironmentRef == LUA_NOREF) {
		lua_pushvalue(root, LUA_GLOBALSINDEX);
		owner->hostEnvironmentRef = luaL_ref(root, LUA_REGISTRYINDEX);
	}
	lua_State *thread = lua_newthread(root);
	lua_rawgeti(thread, LUA_REGISTRYINDEX, owner->hostEnvironmentRef);
	lua_replace(thread, LUA_GLOBALSINDEX);
	luaL_sandboxthread(thread);
	// A Bobux context loads multiple chunks into one mutable environment:
	// bootstrap, authored source, callbacks and later Studio edits. The
	// single-load import cache would otherwise keep values from an earlier
	// chunk after a global is replaced. This leaves the sandbox and parent
	// library read-only flags intact; only the GETIMPORT shortcut is disabled.
	lua_setsafeenv(thread, LUA_GLOBALSINDEX, false);
	lua_pushcfunction(thread, currentContextId);
	lua_setglobal(thread, "__bobux_context_id");
	lua_register(thread, "yield", LuaCoroutine::luaYield);
	setup->reference = luaL_ref(root, LUA_REGISTRYINDEX);
	setup->thread = thread;
	return 0;
}

void LuaAPI::attachContext(lua_State *thread, int64_t context_id) {
	Context *inherited = static_cast<Context *>(lua_getthreaddata(thread));
	auto context = std::make_unique<Context>();
	context->id = context_id;
	context->thread_refs = 1;
	lua_setthreaddata(thread, context.get());
	contexts.emplace(context_id, std::move(context));
	if (inherited && --inherited->thread_refs == 0)
		contexts.erase(inherited->id);
}

int LuaAPI::currentContextId(lua_State *thread) {
	const Context *context = static_cast<Context *>(lua_getthreaddata(thread));
	lua_pushnumber(thread, context ? static_cast<double>(context->id) : 0.0);
	return 1;
}

void LuaAPI::contextThread(lua_State *parent, lua_State *thread) {
	LuaAPI *owner = static_cast<LuaAPI *>(lua_callbacks(thread)->userdata);
	if (!owner || owner->isClosing())
		return;
	if (parent) {
		Context *context = static_cast<Context *>(lua_getthreaddata(parent));
		lua_setthreaddata(thread, context);
		if (context)
			++context->thread_refs;
	} else {
		Context *context = static_cast<Context *>(lua_getthreaddata(thread));
		lua_setthreaddata(thread, nullptr);
		if (context && --context->thread_refs == 0)
			owner->contexts.erase(context->id);
	}
}

int64_t LuaAPI::getThreadContextID(lua_State *thread) const {
	Context *context = static_cast<Context *>(lua_getthreaddata(thread));
	return context ? context->id : 0;
}

bool LuaAPI::isThreadContextStopped(lua_State *thread) const {
	Context *context = static_cast<Context *>(lua_getthreaddata(thread));
	return context && context->stopped;
}

void LuaAPI::setThreadBudgetCallback(lua_State *thread, Callable callback) {
	Context *context = static_cast<Context *>(lua_getthreaddata(thread));
	if (context && !context->stopped)
		context->budget = callback;
}

void LuaAPI::stopThreadContext(lua_State *thread) {
	Context *context = static_cast<Context *>(lua_getthreaddata(thread));
	if (context) {
		context->stopped = true;
		context->budget = Callable();
	}
}

lua_State *LuaAPI::getCallbackContextThread(lua_State *thread) const {
	return thread == lState ? borrowedContextThread : (getThreadContextID(thread) ? thread : nullptr);
}

bool LuaAPI::copyHostGlobal(lua_State *thread, String name) {
	if (closing || !lState || !thread || thread == lState || hostEnvironmentRef == LUA_NOREF || !getThreadContextID(thread) || isThreadContextStopped(thread))
		return false;
	if (!lua_checkstack(lState, 4) || !lua_checkstack(thread, 4))
		return false;
	const CharString key = name.utf8();
	const int source_ref = contextGlobalsRef != LUA_NOREF ? contextGlobalsRef : hostEnvironmentRef;
	lua_rawgeti(lState, LUA_REGISTRYINDEX, source_ref);
	lua_pushlstring(lState, key.get_data(), key.length());
	lua_rawget(lState, -2);
	if (lua_isnil(lState, -1)) {
		lua_pop(lState, 2);
		return false;
	}
	lua_xmove(lState, thread, 1);
	lua_pop(lState, 1);
	lua_pushvalue(thread, LUA_GLOBALSINDEX);
	lua_pushlstring(thread, key.get_data(), key.length());
	lua_pushvalue(thread, -3);
	lua_rawset(thread, -3);
	lua_pop(thread, 2);
	return true;
}

bool LuaAPI::stageContextGlobal(String name) {
	if (closing || !lState || borrowedContextThread || contextHostSealed || !lua_checkstack(lState, 6))
		return false;
	const CharString key = name.utf8();
	const int base = lua_gettop(lState);
	lua_pushvalue(lState, LUA_GLOBALSINDEX);
	lua_pushlstring(lState, key.get_data(), key.length());
	lua_rawget(lState, base + 1);
	if (lua_isnil(lState, -1)) {
		lua_settop(lState, base);
		return false;
	}
	if (contextGlobalsRef == LUA_NOREF) {
		lua_newtable(lState);
		contextGlobalsRef = luaL_ref(lState, LUA_REGISTRYINDEX);
	}
	lua_rawgeti(lState, LUA_REGISTRYINDEX, contextGlobalsRef);
	lua_pushlstring(lState, key.get_data(), key.length());
	lua_pushvalue(lState, base + 2);
	lua_rawset(lState, base + 3);
	lua_pushlstring(lState, key.get_data(), key.length());
	lua_pushnil(lState);
	lua_rawset(lState, base + 1);
	lua_settop(lState, base);
	return true;
}

void LuaAPI::clearHostContextSlot(lua_State *thread, String name) {
	if (closing || !lState)
		return;
	const int64_t id = getThreadContextID(thread);
	if (!id || contextGlobalsRef == LUA_NOREF || !lua_checkstack(lState, 4))
		return;
	const CharString key = name.utf8();
	const int base = lua_gettop(lState);
	lua_rawgeti(lState, LUA_REGISTRYINDEX, contextGlobalsRef);
	lua_pushlstring(lState, key.get_data(), key.length());
	lua_rawget(lState, -2);
	if (lua_istable(lState, -1)) {
		lua_pushnumber(lState, static_cast<double>(id));
		lua_pushnil(lState);
		lua_rawset(lState, -3);
	}
	lua_settop(lState, base);
}

void LuaAPI::sealContextHost() {
	if (closing || !lState || borrowedContextThread || contextHostSealed)
		return;
	luaL_sandbox(lState);
	contextHostSealed = true;
}

void LuaAPI::clearContextGlobals() {
	if (contextGlobalsRef == LUA_NOREF || !lState)
		return;
	luaL_unref(lState, LUA_REGISTRYINDEX, contextGlobalsRef);
	contextGlobalsRef = LUA_NOREF;
}

Ref<LuaError> LuaAPI::sandboxState() {
	if (closing || !lState)
		return LuaError::newError("LuaAPI state is closed", LuaError::ERR_RUNTIME);
	luaL_sandbox(lState);
	return nullptr;
}

Variant LuaAPI::executeContext(lua_State *thread, String code_or_function, Array args, bool source, int function_ref) {
	return withContext(thread, source ? ContextOp::Source : ContextOp::Call, code_or_function, args, function_ref);
}

// A yielded stack is not a legal lua_pcall target. Borrow its environment
// and budget on the root for both method calls and dotted property access.
// All executable lookups (including metatables) run inside protected calls.
Variant LuaAPI::withContext(lua_State *thread, ContextOp op, const String &name, const Array &args,
		int function_ref, const Variant *value) {
	if (closing || !lState || !thread)
		return LuaError::newError("Script context is stopped", LuaError::ERR_RUNTIME);
	Context *context = static_cast<Context *>(lua_getthreaddata(thread));
	if (context && context->stopped)
		return LuaError::newError("Script context is stopped", LuaError::ERR_RUNTIME);
	if (!lua_checkstack(lState, args.size() + 6) || !lua_checkstack(thread, 4))
		return LuaError::newError("Lua stack overflow", LuaError::ERR_RUNTIME);

	const int base = lua_gettop(lState);
	Context *previous = static_cast<Context *>(lua_getthreaddata(lState));
	lua_State *previous_thread = borrowedContextThread;
	borrowedContextThread = thread;
	if (context)
		++context->thread_refs;
	lua_setthreaddata(lState, context);
	lua_pushvalue(lState, LUA_GLOBALSINDEX);
	const int previous_environment = luaL_ref(lState, LUA_REGISTRYINDEX);
	lua_pushvalue(thread, LUA_GLOBALSINDEX);
	lua_xmove(thread, lState, 1);
	lua_replace(lState, LUA_GLOBALSINDEX);

	Variant result = runContextOperation(op, name, args, function_ref, value);

	lua_pushvalue(lState, LUA_GLOBALSINDEX);
	lua_xmove(lState, thread, 1);
	lua_replace(thread, LUA_GLOBALSINDEX);
	lua_rawgeti(lState, LUA_REGISTRYINDEX, previous_environment);
	lua_replace(lState, LUA_GLOBALSINDEX);
	luaL_unref(lState, LUA_REGISTRYINDEX, previous_environment);
	lua_settop(lState, base);
	lua_setthreaddata(lState, previous);
	borrowedContextThread = previous_thread;
	if (context && --context->thread_refs == 0)
		contexts.erase(context->id);
	return result;
}

Variant LuaAPI::runContextOperation(ContextOp op, const String &name, const Array &args,
		int function_ref, const Variant *value) {
	switch (op) {
		case ContextOp::ReadGlobal: return state.pullVariant(name);
		case ContextOp::WriteGlobal: return state.pushGlobalVariant(name, *value);
		case ContextOp::ReadRegistry: return state.getRegistryValue(name);
		case ContextOp::WriteRegistry: return state.setRegistryValue(name, *value);
		case ContextOp::Exists: return state.luaFunctionExists(name);
		case ContextOp::Source: return doString(name, args);
		case ContextOp::Call:
			if (function_ref == LUA_NOREF)
				return state.callFunction(name, args);
			break;
	}
	const int handler = lua_gettop(lState) + 1;
	lua_pushcfunction(lState, LuaState::luaErrorHandler);
	lua_rawgeti(lState, LUA_REGISTRYINDEX, function_ref);
	for (int i = 0; i < args.size(); ++i) {
		Ref<LuaError> error = LuaState::pushSingleVariant(lState, args[i]);
		if (error.is_valid())
			return error;
	}
	return execute(args.size(), handler);
}

Ref<LuaError> LuaAPI::bindLibraries(TypedArray<String> libs) {
	if (closing || !lState)
		return LuaError::newError("LuaAPI state is closed", LuaError::ERR_RUNTIME);
	return state.bindLibraries(libs);
}

void LuaAPI::setHook(Callable hook, int mask, int count) {
	if (closing || !lState)
		return;
	state.setHook(hook, mask, count);
}

int LuaAPI::configureGC(int what, int data) {
	if (closing || !lState)
		return 0;
	return lua_gc(lState, what, data);
}

void LuaAPI::setUseCallables(bool value) {
	useCallables = value;
}

bool LuaAPI::getUseCallables() const {
	return useCallables;
}

void LuaAPI::setObjectMetatable(Ref<LuaObjectMetatable> value) {
	objectMetatable = value;
}

Ref<LuaObjectMetatable> LuaAPI::getObjectMetatable() const {
	return objectMetatable;
}

void LuaAPI::setMemoryLimit(uint64_t limit) {
	luaAllocData.memoryLimit = limit;
}

uint64_t LuaAPI::getMemoryLimit() const {
	return luaAllocData.memoryLimit;
}

Variant LuaAPI::getRegistryValue(String name) {
	if (closing || !lState)
		return Variant();
	return state.getRegistryValue(name);
}

Ref<LuaError> LuaAPI::setRegistryValue(String name, Variant var) {
	if (closing || !lState)
		return LuaError::newError("LuaAPI state is closed", LuaError::ERR_RUNTIME);
	return state.setRegistryValue(name, var);
}

uint64_t LuaAPI::getMemoryUsage() const {
	return luaAllocData.memoryUsed;
}

bool LuaAPI::luaFunctionExists(String functionName) {
	if (closing || !lState)
		return false;
	return state.luaFunctionExists(functionName);
}

Variant LuaAPI::pullVariant(String name) {
	if (closing || !lState)
		return Variant();
	return state.pullVariant(name);
}

Variant LuaAPI::callFunction(String functionName, Array args) {
	if (closing || !lState)
		return LuaError::newError("LuaAPI state is closed", LuaError::ERR_RUNTIME);
	return state.callFunction(functionName, args);
}

Ref<LuaError> LuaAPI::pushGlobalVariant(String name, Variant var) {
	if (closing || !lState)
		return LuaError::newError("LuaAPI state is closed", LuaError::ERR_RUNTIME);
	return state.pushGlobalVariant(name, var);
}

Variant LuaAPI::doFile(String fileName, Array args) {
	if (closing || !lState)
		return LuaError::newError("LuaAPI state is closed", LuaError::ERR_RUNTIME);
	String path;
	{
#ifndef LAPI_GDEXTENSION
		Error error;
		Ref<FileAccess> file = FileAccess::open(fileName, FileAccess::READ, &error);
		if (error != Error::OK) {
			return LuaError::newError(vformat("error '%s' while opening file '%s'", error_names[error], fileName), LuaError::ERR_FILE);
		}
#else
		Ref<FileAccess> file = FileAccess::open(fileName, FileAccess::READ);
		if (!file.is_valid()) {
			return LuaError::newError(vformat("error while opening file '%s'", fileName), LuaError::ERR_FILE);
		}
#endif
		path = file->get_path_absolute();
	}

	if (!lua_checkstack(lState, args.size() + 4)) {
		return LuaError::newError("Lua stack overflow", LuaError::ERR_RUNTIME);
	}
	const int base = lua_gettop(lState);
	lua_pushcfunction(lState, LuaState::luaErrorHandler);
	int err = luaL_loadfile(lState, path.utf8().get_data());
	if (err != LUA_OK) {
		Variant error = state.handleError(err);
		lua_settop(lState, base);
		return error;
	}
	int argc = args.size();
	for (int i = 0; i < argc; i++) {
		Ref<LuaError> push_err = LuaState::pushSingleVariant(lState, args[i]);
		if (push_err.is_valid()) {
			lua_settop(lState, base);
			return push_err;
		}
	}
	int handlerIndex = -2 - argc;
	Variant ret = execute(argc, handlerIndex);
	lua_settop(lState, base);
	return ret;
}

Variant LuaAPI::doString(String code, Array args) {
	return doNamedString(code, String(), args);
}

Variant LuaAPI::doNamedString(String code, String source_name, Array args) {
	if (closing || !lState)
		return LuaError::newError("LuaAPI state is closed", LuaError::ERR_RUNTIME);
	if (!lua_checkstack(lState, args.size() + 4)) {
		return LuaError::newError("Lua stack overflow", LuaError::ERR_RUNTIME);
	}
	const int base = lua_gettop(lState);
	lua_pushcfunction(lState, LuaState::luaErrorHandler);
	int err = bobux_load_named_source(lState, code, source_name);
	if (err != LUA_OK) {
		Variant error = state.handleError(err);
		lua_settop(lState, base);
		return error;
	}
	int argc = args.size();
	for (int i = 0; i < argc; i++) {
		Ref<LuaError> push_err = LuaState::pushSingleVariant(lState, args[i]);
		if (push_err.is_valid()) {
			lua_settop(lState, base);
			return push_err;
		}
	}
	int handlerIndex = -2 - argc;
	Variant ret = execute(argc, handlerIndex);
	lua_settop(lState, base);
	return ret;
}

Variant LuaAPI::execute(int argc, int handlerIndex) {
	int err = lua_pcall(lState, argc, 1, handlerIndex);
	if (err != LUA_OK) {
		return state.handleError(err);
	}
	return state.getVar();
}

Ref<LuaCoroutine> LuaAPI::newCoroutine() {
	Ref<LuaCoroutine> thread;
	thread.instantiate();
	thread->bind(this);
	return thread;
}

Ref<LuaCoroutine> LuaAPI::getRunningCoroutine() {
	Variant top = state.getVar();
	if (top.get_type() != Variant::Type::OBJECT) {
		return nullptr;
	}
#ifndef LAPI_GDEXTENSION
	Ref<LuaCoroutine> thread = Object::cast_to<LuaCoroutine>(top);
#else
	Ref<LuaCoroutine> thread = dynamic_cast<LuaCoroutine *>(top.operator Object *());
#endif
	return thread;
}

lua_State *LuaAPI::newThreadState() {
	return lua_newthread(lState);
}

lua_State *LuaAPI::getState() {
	return lState;
}

void *LuaAPI::luaAlloc(void *ud, void *ptr, size_t osize, size_t nsize) {
	LuaAllocData *data = (LuaAllocData *)ud;
	if (nsize == 0) {
		if (ptr != nullptr) {
			data->memoryUsed -= osize;
			memfree(ptr);
		}
		return nullptr;
	}
	// Luau requires shrinking an allocation to succeed even if the host
	// lowered the memory budget in the meantime. Only charge actual growth.
	const uint64_t old_size = ptr ? uint64_t(osize) : 0;
	if (uint64_t(nsize) > old_size && data->memoryLimit != 0 &&
			(data->memoryUsed > data->memoryLimit || uint64_t(nsize) - old_size > data->memoryLimit - data->memoryUsed))
		return nullptr;
	void *result = ptr ? memrealloc(ptr, nsize) : memalloc(nsize);
	if (result)
		data->memoryUsed = data->memoryUsed - old_size + uint64_t(nsize);
	return result;
}
