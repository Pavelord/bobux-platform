#ifndef LUACOROUTINE_H
#define LUACOROUTINE_H

#include "luaError.h"

#ifndef LAPI_GDEXTENSION
#include "core/core_bind.h"
#include "core/object/ref_counted.h"
#else
#include <godot_cpp/classes/ref.hpp>
#endif

#include <luaState.h>
#include <lua/lua.hpp>

#ifdef LAPI_GDEXTENSION
using namespace godot;
#endif

class LuaAPI;

class LuaCoroutine : public RefCounted {
	GDCLASS(LuaCoroutine, RefCounted);

protected:
	static void _bind_methods();

public:
	~LuaCoroutine();
	void bind(Ref<LuaAPI> lua);
	int64_t getContextID() const;
	void setBudgetCallback(Callable callback);
	void stopContext();
	bool copyHostGlobal(String name);
	void clearHostContextSlot(String name);
	void bindExisting(Ref<LuaAPI> lua, lua_State *source, int index);
	void setHook(Callable hook, int mask, int count);

	Signal yieldAwait(Array args);

	bool luaFunctionExists(String functionName);

	Variant getRegistryValue(String name);
	Ref<LuaError> setRegistryValue(String name, Variant var);

	Ref<LuaError> loadString(String code);
	Ref<LuaError> loadNamedString(String code, String source_name);
	Ref<LuaError> loadFile(String fileName);
	Ref<LuaError> pushGlobalVariant(String name, Variant var);
	Ref<LuaError> yield(Array args);

	Variant resume(Array args);
#ifdef BOBUX_NATIVE_LUAU
	Variant resumeScheduledTask();
#endif
	Variant pullVariant(String name);
	Variant callFunction(String functionName, Array args);
	Variant doString(String code, Array args);

	bool isDone();
	bool wasPreempted() const { return preempted; }

	static int luaYield(lua_State *state);

	inline lua_State *getLuaState() {
		return tState;
	}

private:
	friend class LuaAPI;
	void bindOwnedThread(const Ref<LuaAPI> &lua, lua_State *thread, int reference);
	void releaseThread();
	Ref<LuaError> prepareLoad();
	Ref<LuaError> finishLoad(int status);
	LuaState state;
	Ref<LuaAPI> parent;
	lua_State *tState = nullptr;
	int threadRef = LUA_NOREF;
	bool done = false;
	bool preempted = false;
};

#endif
