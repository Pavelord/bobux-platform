#pragma once
#include "bobux_luau_compat.h"
#include <godot_cpp/variant/string.hpp>
void prepareVectorLibrary(lua_State *L);
bool bindVectorLibrary(lua_State *L);
bool loadLuaLibrary(lua_State *L, godot::String name);
