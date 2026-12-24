#ifndef LUAAPI_H
#define LUAAPI_H

#ifndef LAPI_GDEXTENSION
#include "core/core_bind.h"
#include "core/object/ref_counted.h"
#else
#include <godot_cpp/classes/ref.hpp>
#endif

#include "luaError.h"
#include <lua/lua.hpp>
#include <luaState.h>
#include <chrono>
#include <map>
#include <memory>

#ifdef LAPI_GDEXTENSION
using namespace godot;
#endif

class LuaCoroutine;
class LuaObjectMetatable;

class LuaAPI : public RefCounted {
	GDCLASS(LuaAPI, RefCounted);

protected:
	static void _bind_methods();

public:
	LuaAPI();
	~LuaAPI();

	String getRuntimeName() const { return "Luau 0.719"; }
	bool isClosing() const { return closing; }
	void setBudgetCallback(Callable callback);
	lua_State *scheduledThread = nullptr;
	uint64_t getVMCPUTimeUsec() const;
	void beginNativeCall();
	void endNativeCall();
	uint32_t pauseNativeCalls();
	void resumeNativeCalls(uint32_t depth);
	void setHook(Callable hook, int mask, int count);
	void setUseCallables(bool value);
	bool getUseCallables() const;
	void setObjectMetatable(Ref<LuaObjectMetatable> value);
	Ref<LuaObjectMetatable> getObjectMetatable() const;
	void setMemoryLimit(uint64_t limit);
	uint64_t getMemoryLimit() const;
	int configureGC(int what, int data);
	uint64_t getMemoryUsage() const;
	bool luaFunctionExists(String functionName);
	Variant pullVariant(String name);
	Variant callFunction(String functionName, Array args);
	Variant doFile(String fileName, Array args);
	Variant doString(String code, Array args);
	Variant doNamedString(String code, String source_name, Array args);
	Variant getRegistryValue(String name);
	Ref<LuaError> setRegistryValue(String name, Variant var);
	Ref<LuaError> bindLibraries(TypedArray<String> libs);
	Ref<LuaError> pushGlobalVariant(String name, Variant var);
	Ref<LuaError> sandboxState();
	Ref<LuaCoroutine> newCoroutine();
	Variant newContextCoroutine(int64_t context_id);
	int64_t getContextCount() const { return static_cast<int64_t>(contexts.size()); }
	int64_t getThreadContextID(lua_State *thread) const;
	bool isThreadContextStopped(lua_State *thread) const;
	void setThreadBudgetCallback(lua_State *thread, Callable callback);
	void stopThreadContext(lua_State *thread);
	Variant executeContext(lua_State *thread, String code_or_function, Array args, bool source, int function_ref = LUA_NOREF);
	lua_State *getCallbackContextThread(lua_State *thread) const;
	bool copyHostGlobal(lua_State *thread, String name);
	void clearHostContextSlot(lua_State *thread, String name);
	bool stageContextGlobal(String name);
	void sealContextHost();
	void clearContextGlobals();
	Ref<LuaCoroutine> getRunningCoroutine();
	lua_State *newThreadState();
	lua_State *getState();

	enum HookMask {
		HOOK_MASK_CALL = LUA_MASKCALL,
		HOOK_MASK_RETURN = LUA_MASKRET,
		HOOK_MASK_LINE = LUA_MASKLINE,
		HOOK_MASK_COUNT = LUA_MASKCOUNT,
	};

	enum GCOption {
		GC_STOP = LUA_GCSTOP,
		GC_RESTART = LUA_GCRESTART,
		GC_COLLECT = LUA_GCCOLLECT,
		GC_COUNT = LUA_GCCOUNT,
		GC_COUNTB = LUA_GCCOUNTB,
		GC_STEP = LUA_GCSTEP,
		GC_SETPAUSE = LUA_GCSETPAUSE,
		GC_SETSTEPMUL = LUA_GCSETSTEPMUL,
	};

private:
	friend class LuaCoroutine;
	std::chrono::steady_clock::time_point scheduledTaskBudgetSample;
	std::chrono::steady_clock::time_point unscheduledBudgetSample;
	struct Context {
		int64_t id = 0;
		uint32_t thread_refs = 0;
		uint32_t interrupt_count = 0;
		bool stopped = false;
		Callable budget;
		std::chrono::steady_clock::time_point last_budget_sample;
	};
	struct ContextThreadSetup {
		LuaAPI *owner;
		lua_State *thread = nullptr;
		int reference = LUA_NOREF;
	};
	std::map<int64_t, std::unique_ptr<Context>> contexts;
	lua_State *borrowedContextThread = nullptr;
	int hostEnvironmentRef = LUA_NOREF;
	int contextGlobalsRef = LUA_NOREF;
	bool contextHostSealed = false;
	bool closing = false;
	static void contextThread(lua_State *parent, lua_State *thread);
	static int createContextThread(lua_State *root);
	void attachContext(lua_State *thread, int64_t context_id);
	enum class ContextOp { Call, Source, Exists, ReadGlobal, WriteGlobal, ReadRegistry, WriteRegistry };
	Variant withContext(lua_State *thread, ContextOp op, const String &name, const Array &args,
			int function_ref = LUA_NOREF, const Variant *value = nullptr);
	Variant runContextOperation(ContextOp op, const String &name, const Array &args, int function_ref, const Variant *value);
	static int currentContextId(lua_State *thread);
	Callable budgetCallback;
	uint32_t interruptCount = 0;
	uint64_t nativeCPUTimeUsec = 0;
	uint64_t nativeCallStartedUsec = 0;
	uint32_t nativeCallDepth = 0;
	static uint64_t threadCPUTimeUsec();
	static void budgetInterrupt(lua_State *L, int gc);
	bool useCallables = true;
	LuaState state;
	lua_State *lState = nullptr;
	Ref<LuaObjectMetatable> objectMetatable;
	static void *luaAlloc(void *ud, void *ptr, size_t osize, size_t nsize);
	struct LuaAllocData {
		uint64_t memoryUsed = 0;
		uint64_t memoryLimit = 0;
	};
	LuaAllocData luaAllocData;

	Variant execute(int argc, int handlerIndex);
};

// Limit these scopes to protected Godot ABI calls. They end before Lua errors
// or yields, which may longjmp across C++ stack frames.
class LuaNativeCallScope {
	LuaAPI *owner;

public:
	explicit LuaNativeCallScope(LuaAPI *api) : owner(api) {
		if (owner)
			owner->beginNativeCall();
	}
	~LuaNativeCallScope() {
		if (owner)
			owner->endNativeCall();
	}
};

class LuaVMCallbackScope {
	LuaAPI *owner;
	uint32_t depth;

public:
	explicit LuaVMCallbackScope(LuaAPI *api) : owner(api), depth(api ? api->pauseNativeCalls() : 0) {}
	~LuaVMCallbackScope() {
		if (owner)
			owner->resumeNativeCalls(depth);
	}
};

VARIANT_ENUM_CAST(LuaAPI::HookMask)
VARIANT_ENUM_CAST(LuaAPI::GCOption)

#endif
