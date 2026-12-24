#include "luaState.h"

#include <classes/luaAPI.h>
#include <classes/luaCallableExtra.h>
#include <classes/luaObjectMetatable.h>
#include <classes/luaTuple.h>
#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstring>

static inline void bobux_push_error_utf8(lua_State *state, const Ref<LuaError> &err) {
	const CharString msg = err->getMessage().utf8();
	lua_pushlstring(state, msg.get_data(), static_cast<size_t>(msg.length()));
}

static inline Variant *bobux_userdata_variant(lua_State *state, int idx) {
	return LuaState::getUserdata(state, idx);
}

// --- Native C++ fast-paths for Vector3, Vector2, Color (zero closure/syscall overhead) ---

static int vec3_dot(lua_State *L) {
	Variant *a = bobux_userdata_variant(L, 1);
	Variant *b = bobux_userdata_variant(L, 2);
	if (!a || a->get_type() != Variant::Type::VECTOR3 || !b || b->get_type() != Variant::Type::VECTOR3) {
		lua_pushstring(L, "Vector3:Dot expects two Vector3 values");
		lua_error(L);
		return 0;
	}
	lua_pushnumber(L, a->operator Vector3().dot(b->operator Vector3()));
	return 1;
}

static int vec3_cross(lua_State *L) {
	Variant *a = bobux_userdata_variant(L, 1);
	Variant *b = bobux_userdata_variant(L, 2);
	if (!a || a->get_type() != Variant::Type::VECTOR3 || !b || b->get_type() != Variant::Type::VECTOR3) {
		lua_pushstring(L, "Vector3:Cross expects two Vector3 values");
		lua_error(L);
		return 0;
	}
	LuaState::pushVariantSafe(L, a->operator Vector3().cross(b->operator Vector3()));
	return 1;
}

static int vec3_lerp(lua_State *L) {
	Variant *a = bobux_userdata_variant(L, 1);
	Variant *b = bobux_userdata_variant(L, 2);
	if (!a || a->get_type() != Variant::Type::VECTOR3 || !b || b->get_type() != Variant::Type::VECTOR3 || !lua_isnumber(L, 3)) {
		lua_pushstring(L, "Vector3:Lerp expects (Vector3, number)");
		lua_error(L);
		return 0;
	}
	LuaState::pushVariantSafe(L, a->operator Vector3().lerp(b->operator Vector3(), lua_tonumber(L, 3)));
	return 1;
}

// The reference axis changes the sign, not the plane of rotation.
static int vec3_angle(lua_State *L) {
	Variant *a = bobux_userdata_variant(L, 1);
	Variant *b = bobux_userdata_variant(L, 2);
	Variant *axis = bobux_userdata_variant(L, 3);
	if (!a || a->get_type() != Variant::Type::VECTOR3 || !b || b->get_type() != Variant::Type::VECTOR3 ||
			(!lua_isnoneornil(L, 3) && (!axis || axis->get_type() != Variant::Type::VECTOR3))) {
		luaL_error(L, "Vector3:Angle expects a Vector3 and an optional Vector3 axis");
		return 0;
	}
	const Vector3 va = a->operator Vector3();
	const Vector3 vb = b->operator Vector3();
	const Vector3 cross = va.cross(vb);
	double angle = std::atan2(double(cross.length()), double(va.dot(vb)));
	if (axis && cross.dot(axis->operator Vector3()) < 0.0f)
		angle = -angle;
	lua_pushnumber(L, angle);
	return 1;
}

static int vec2_angle(lua_State *L) {
	Variant *a = bobux_userdata_variant(L, 1);
	Variant *b = bobux_userdata_variant(L, 2);
	if (!a || a->get_type() != Variant::Type::VECTOR2 || !b || b->get_type() != Variant::Type::VECTOR2 ||
			(!lua_isnoneornil(L, 3) && !lua_isboolean(L, 3))) {
		luaL_error(L, "Vector2:Angle expects a Vector2 and an optional boolean");
		return 0;
	}
	const Vector2 va = a->operator Vector2();
	const Vector2 vb = b->operator Vector2();
	const double angle = std::atan2(double(va.cross(vb)), double(va.dot(vb)));
	lua_pushnumber(L, lua_toboolean(L, 3) ? angle : std::abs(angle));
	return 1;
}

static int vector_fuzzy_eq(lua_State *L, Variant::Type expected) {
	Variant *a = bobux_userdata_variant(L, 1);
	Variant *b = bobux_userdata_variant(L, 2);
	if (!a || a->get_type() != expected || !b || b->get_type() != expected) {
		lua_pushboolean(L, false);
		return 1;
	}
	const double eps = luaL_optnumber(L, 3, 1e-5);
	bool match = true;
	if (expected == Variant::Type::VECTOR2) {
		const Vector2 x = a->operator Vector2(), y = b->operator Vector2();
		match = std::abs(double(x.x) - y.x) <= eps && std::abs(double(x.y) - y.y) <= eps;
	} else {
		// Roblox Vector3 uses a scale-aware tolerance on EACH component.
		const Vector3 x = a->operator Vector3(), y = b->operator Vector3();
		for (int i = 0; i < 3; ++i) {
			const double scale = std::max({1.0, std::abs(double(x[i])), std::abs(double(y[i]))});
			match = match && std::abs(double(x[i]) - y[i]) <= eps * scale;
		}
	}
	lua_pushboolean(L, match);
	return 1;
}

static int vec2_fuzzy_eq(lua_State *L) { return vector_fuzzy_eq(L, Variant::Type::VECTOR2); }
static int vec3_fuzzy_eq(lua_State *L) { return vector_fuzzy_eq(L, Variant::Type::VECTOR3); }

template <class V, Variant::Type kind>
static int vector_extrema(lua_State *L, bool maximum) {
	const int count = lua_gettop(L);
	V result;
	for (int i = 1; i <= count; ++i) {
		Variant *arg = bobux_userdata_variant(L, i);
		if (!arg || arg->get_type() != kind) {
			luaL_error(L, "Expected matching vector dimensions at argument %d", i);
			return 0;
		}
		const V value = static_cast<V>(*arg);
		result = i == 1 ? value : (maximum ? result.max(value) : result.min(value));
	}
	if (count < 1) {
		luaL_error(L, "Min/Max requires a vector");
		return 0;
	}
	LuaState::pushVariantSafe(L, result);
	return 1;
}

static int vec3_floor_div(lua_State *L) {
	Variant *a = bobux_userdata_variant(L, 1);
	Variant *b = bobux_userdata_variant(L, 2);
	if (!a || a->get_type() != Variant::Type::VECTOR3 ||
			(!lua_isnumber(L, 2) && (!b || b->get_type() != Variant::Type::VECTOR3))) {
		luaL_error(L, "Vector3 floor division expects a number or Vector3");
		return 0;
	}
	const Vector3 value = a->operator Vector3();
	const Vector3 quotient = b ? value / b->operator Vector3() : value / lua_tonumber(L, 2);
	LuaState::pushVariantSafe(L, quotient.floor());
	return 1;
}

static int vec3_abs(lua_State *L) {
	Variant *a = bobux_userdata_variant(L, 1);
	if (!a || a->get_type() != Variant::Type::VECTOR3)
		return 0;
	LuaState::pushVariantSafe(L, a->operator Vector3().abs());
	return 1;
}

static int vec3_sign(lua_State *L) {
	Variant *a = bobux_userdata_variant(L, 1);
	if (!a || a->get_type() != Variant::Type::VECTOR3)
		return 0;
	LuaState::pushVariantSafe(L, a->operator Vector3().sign());
	return 1;
}

static int vec3_floor(lua_State *L) {
	Variant *a = bobux_userdata_variant(L, 1);
	if (!a || a->get_type() != Variant::Type::VECTOR3)
		return 0;
	LuaState::pushVariantSafe(L, a->operator Vector3().floor());
	return 1;
}

static int vec3_ceil(lua_State *L) {
	Variant *a = bobux_userdata_variant(L, 1);
	if (!a || a->get_type() != Variant::Type::VECTOR3)
		return 0;
	LuaState::pushVariantSafe(L, a->operator Vector3().ceil());
	return 1;
}

static int vec3_max(lua_State *L) { return vector_extrema<Vector3, Variant::Type::VECTOR3>(L, true); }
static int vec3_min(lua_State *L) { return vector_extrema<Vector3, Variant::Type::VECTOR3>(L, false); }

static int vec2_dot(lua_State *L) {
	Variant *a = bobux_userdata_variant(L, 1);
	Variant *b = bobux_userdata_variant(L, 2);
	if (!a || a->get_type() != Variant::Type::VECTOR2 || !b || b->get_type() != Variant::Type::VECTOR2) {
		lua_pushstring(L, "Vector2:Dot expects two Vector2 values");
		lua_error(L);
		return 0;
	}
	lua_pushnumber(L, a->operator Vector2().dot(b->operator Vector2()));
	return 1;
}

static int vec2_cross(lua_State *L) {
	Variant *a = bobux_userdata_variant(L, 1);
	Variant *b = bobux_userdata_variant(L, 2);
	if (!a || a->get_type() != Variant::Type::VECTOR2 || !b || b->get_type() != Variant::Type::VECTOR2) {
		lua_pushstring(L, "Vector2:Cross expects two Vector2 values");
		lua_error(L);
		return 0;
	}
	lua_pushnumber(L, a->operator Vector2().cross(b->operator Vector2()));
	return 1;
}

static int vec2_lerp(lua_State *L) {
	Variant *a = bobux_userdata_variant(L, 1);
	Variant *b = bobux_userdata_variant(L, 2);
	if (!a || a->get_type() != Variant::Type::VECTOR2 || !b || b->get_type() != Variant::Type::VECTOR2 || !lua_isnumber(L, 3)) {
		lua_pushstring(L, "Vector2:Lerp expects (Vector2, number)");
		lua_error(L);
		return 0;
	}
	LuaState::pushVariantSafe(L, a->operator Vector2().lerp(b->operator Vector2(), lua_tonumber(L, 3)));
	return 1;
}

static int vec2_abs(lua_State *L) {
	Variant *a = bobux_userdata_variant(L, 1);
	if (!a || a->get_type() != Variant::Type::VECTOR2)
		return 0;
	LuaState::pushVariantSafe(L, a->operator Vector2().abs());
	return 1;
}

static int vec2_sign(lua_State *L) {
	Variant *a = bobux_userdata_variant(L, 1);
	if (!a || a->get_type() != Variant::Type::VECTOR2)
		return 0;
	LuaState::pushVariantSafe(L, a->operator Vector2().sign());
	return 1;
}

static int vec2_floor(lua_State *L) {
	Variant *a = bobux_userdata_variant(L, 1);
	if (!a || a->get_type() != Variant::Type::VECTOR2)
		return 0;
	LuaState::pushVariantSafe(L, a->operator Vector2().floor());
	return 1;
}

static int vec2_ceil(lua_State *L) {
	Variant *a = bobux_userdata_variant(L, 1);
	if (!a || a->get_type() != Variant::Type::VECTOR2)
		return 0;
	LuaState::pushVariantSafe(L, a->operator Vector2().ceil());
	return 1;
}

static int vec2_max(lua_State *L) { return vector_extrema<Vector2, Variant::Type::VECTOR2>(L, true); }
static int vec2_min(lua_State *L) { return vector_extrema<Vector2, Variant::Type::VECTOR2>(L, false); }

static int color_lerp(lua_State *L) {
	Variant *a = bobux_userdata_variant(L, 1);
	Variant *b = bobux_userdata_variant(L, 2);
	if (!a || a->get_type() != Variant::Type::COLOR || !b || b->get_type() != Variant::Type::COLOR || !lua_isnumber(L, 3)) {
		lua_pushstring(L, "Color3:Lerp expects (Color3, number)");
		lua_error(L);
		return 0;
	}
	LuaState::pushVariantSafe(L, a->operator Color().lerp(b->operator Color(), lua_tonumber(L, 3)));
	return 1;
}

static int color_to_hsv(lua_State *L) {
	Variant *a = bobux_userdata_variant(L, 1);
	if (!a || a->get_type() != Variant::Type::COLOR) {
		lua_pushstring(L, "Color3:ToHSV expects a Color3");
		lua_error(L);
		return 0;
	}
	const Color c = a->operator Color();
	lua_pushnumber(L, c.get_h());
	lua_pushnumber(L, c.get_s());
	lua_pushnumber(L, c.get_v());
	return 3;
}

static int color_to_hex(lua_State *L) {
	Variant *a = bobux_userdata_variant(L, 1);
	if (!a || a->get_type() != Variant::Type::COLOR) {
		lua_pushstring(L, "Color3:ToHex expects a Color3");
		lua_error(L);
		return 0;
	}
	const CharString hex = a->operator Color().to_html(false).utf8();
	lua_pushlstring(L, hex.get_data(), static_cast<size_t>(hex.length()));
	return 1;
}

void LuaState::exposeConstructors() {
	lua_pushcfunction(L, [](lua_State *inner_state) -> int {
		const int argc = lua_gettop(inner_state);
		Vector2 v;
		if (argc >= 2)
			v = Vector2(lua_tonumber(inner_state, 1), lua_tonumber(inner_state, 2));
		pushVariantSafe(inner_state, v);
		return 1;
	});
	lua_setglobal(L, "Vector2");

	lua_pushcfunction(L, [](lua_State *inner_state) -> int {
		const int argc = lua_gettop(inner_state);
		Vector3 v;
		if (argc >= 3)
			v = Vector3(lua_tonumber(inner_state, 1), lua_tonumber(inner_state, 2), lua_tonumber(inner_state, 3));
		pushVariantSafe(inner_state, v);
		return 1;
	});
	lua_setglobal(L, "Vector3");

	lua_pushcfunction(L, [](lua_State *inner_state) -> int {
		const int argc = lua_gettop(inner_state);
		Color c;
		if (argc == 3)
			c = Color(lua_tonumber(inner_state, 1), lua_tonumber(inner_state, 2), lua_tonumber(inner_state, 3));
		else if (argc >= 4)
			c = Color(lua_tonumber(inner_state, 1), lua_tonumber(inner_state, 2), lua_tonumber(inner_state, 3), lua_tonumber(inner_state, 4));
		pushVariantSafe(inner_state, c);
		return 1;
	});
	lua_setglobal(L, "Color");

	lua_pushcfunction(L, [](lua_State *inner_state) -> int {
		const int argc = lua_gettop(inner_state);
		Rect2 r;
		if (argc == 2) {
			Variant *p = bobux_userdata_variant(inner_state, 1);
			Variant *s = bobux_userdata_variant(inner_state, 2);
			if (p && s)
				r = Rect2(p->operator Vector2(), s->operator Vector2());
		} else if (argc >= 4) {
			r = Rect2(lua_tonumber(inner_state, 1), lua_tonumber(inner_state, 2), lua_tonumber(inner_state, 3), lua_tonumber(inner_state, 4));
		}
		pushVariantSafe(inner_state, r);
		return 1;
	});
	lua_setglobal(L, "Rect2");

	lua_pushcfunction(L, [](lua_State *inner_state) -> int {
		const int argc = lua_gettop(inner_state);
		Plane p;
		if (argc == 4) {
			p = Plane(lua_tonumber(inner_state, 1), lua_tonumber(inner_state, 2), lua_tonumber(inner_state, 3), lua_tonumber(inner_state, 4));
		} else if (argc == 3) {
			Variant *a = bobux_userdata_variant(inner_state, 1);
			Variant *b = bobux_userdata_variant(inner_state, 2);
			Variant *c = bobux_userdata_variant(inner_state, 3);
			if (a && b && c)
				p = Plane(a->operator Vector3(), b->operator Vector3(), c->operator Vector3());
		} else if (argc == 2) {
			Variant *a = bobux_userdata_variant(inner_state, 1);
			if (a)
				p = Plane(a->operator Vector3(), lua_tonumber(inner_state, 2));
		}
		pushVariantSafe(inner_state, p);
		return 1;
	});
	lua_setglobal(L, "Plane");
}

void LuaState::createVector2Metatable() {
	luaL_newmetatable(L, "mt_Vector2");

	lua_pushliteral(L, "__index");
	lua_pushcfunction(L, [](lua_State *S) -> int {
		Variant *v = bobux_userdata_variant(S, 1);
		if (!v || v->get_type() != Variant::Type::VECTOR2)
			return 0;
		const Vector2 vec = v->operator Vector2();
		if (lua_type(S, 2) == LUA_TSTRING) {
			const char *k = lua_tostring(S, 2);
			if (strcmp(k, "__bobux_native_vector") == 0) { lua_pushboolean(S, true); return 1; }
			if (strcmp(k, "X") == 0 || strcmp(k, "x") == 0) { lua_pushnumber(S, vec.x); return 1; }
			if (strcmp(k, "Y") == 0 || strcmp(k, "y") == 0) { lua_pushnumber(S, vec.y); return 1; }
			if (strcmp(k, "Magnitude") == 0 || strcmp(k, "magnitude") == 0) { lua_pushnumber(S, vec.length()); return 1; }
			if (strcmp(k, "Unit") == 0 || strcmp(k, "unit") == 0) {
				pushVariantSafe(S, vec.length_squared() > 0.0f ? vec.normalized() : Vector2());
				return 1;
			}
			if (strcmp(k, "Dot") == 0 || strcmp(k, "dot") == 0) { lua_pushcfunction(S, vec2_dot); return 1; }
			if (strcmp(k, "Cross") == 0 || strcmp(k, "cross") == 0) { lua_pushcfunction(S, vec2_cross); return 1; }
			if (strcmp(k, "Lerp") == 0 || strcmp(k, "lerp") == 0) { lua_pushcfunction(S, vec2_lerp); return 1; }
			if (strcmp(k, "Angle") == 0) { lua_pushcfunction(S, vec2_angle); return 1; }
			if (strcmp(k, "FuzzyEq") == 0) { lua_pushcfunction(S, vec2_fuzzy_eq); return 1; }
			if (strcmp(k, "Abs") == 0 || strcmp(k, "abs") == 0) { lua_pushcfunction(S, vec2_abs); return 1; }
			if (strcmp(k, "Sign") == 0 || strcmp(k, "sign") == 0) { lua_pushcfunction(S, vec2_sign); return 1; }
			if (strcmp(k, "Floor") == 0 || strcmp(k, "floor") == 0) { lua_pushcfunction(S, vec2_floor); return 1; }
			if (strcmp(k, "Ceil") == 0 || strcmp(k, "ceil") == 0) { lua_pushcfunction(S, vec2_ceil); return 1; }
			if (strcmp(k, "Max") == 0 || strcmp(k, "max") == 0) { lua_pushcfunction(S, vec2_max); return 1; }
			if (strcmp(k, "Min") == 0 || strcmp(k, "min") == 0) { lua_pushcfunction(S, vec2_min); return 1; }
		}
		Variant key = getVariant(S, 2);
		if (v->has_method(key.operator String())) {
			lua_pushvalue(S, 1);
			pushVariantSafe(S, key);
			lua_pushcclosure(S, luaUserdataFuncCall, 2);
			return 1;
		}
		pushVariantSafe(S, v->get(key));
		return 1;
	});
	lua_settable(L, -3);

	lua_pushliteral(L, "__newindex");
	lua_pushcfunction(L, [](lua_State *S) -> int {
		Variant *v = bobux_userdata_variant(S, 1);
		if (v)
			v->set(getVariant(S, 2), getVariant(S, 3));
		return 0;
	});
	lua_settable(L, -3);

	lua_pushliteral(L, "__unm");
	lua_pushcfunction(L, [](lua_State *S) -> int {
		Variant *a = bobux_userdata_variant(S, 1);
		if (!a)
			return 0;
		pushVariantSafe(S, -a->operator Vector2());
		return 1;
	});
	lua_settable(L, -3);

	lua_pushliteral(L, "__add");
	lua_pushcfunction(L, [](lua_State *S) -> int {
		Variant *a = bobux_userdata_variant(S, 1);
		Variant *b = bobux_userdata_variant(S, 2);
		if (!a || !b || a->get_type() != Variant::Type::VECTOR2 || b->get_type() != Variant::Type::VECTOR2) {
			lua_pushstring(S, "attempt to add incompatible types with Vector2");
			lua_error(S);
			return 0;
		}
		pushVariantSafe(S, a->operator Vector2() + b->operator Vector2());
		return 1;
	});
	lua_settable(L, -3);

	lua_pushliteral(L, "__sub");
	lua_pushcfunction(L, [](lua_State *S) -> int {
		Variant *a = bobux_userdata_variant(S, 1);
		Variant *b = bobux_userdata_variant(S, 2);
		if (!a || !b || a->get_type() != Variant::Type::VECTOR2 || b->get_type() != Variant::Type::VECTOR2) {
			lua_pushstring(S, "attempt to subtract incompatible types with Vector2");
			lua_error(S);
			return 0;
		}
		pushVariantSafe(S, a->operator Vector2() - b->operator Vector2());
		return 1;
	});
	lua_settable(L, -3);

	lua_pushliteral(L, "__mul");
	lua_pushcfunction(L, [](lua_State *S) -> int {
		if (lua_isnumber(S, 1)) {
			Variant *b = bobux_userdata_variant(S, 2);
			if (b && b->get_type() == Variant::Type::VECTOR2) {
				pushVariantSafe(S, b->operator Vector2() * lua_tonumber(S, 1));
				return 1;
			}
		} else {
			Variant *a = bobux_userdata_variant(S, 1);
			if (a && a->get_type() == Variant::Type::VECTOR2) {
				if (lua_isnumber(S, 2)) {
					pushVariantSafe(S, a->operator Vector2() * lua_tonumber(S, 2));
					return 1;
				}
				Variant *b = bobux_userdata_variant(S, 2);
				if (b && b->get_type() == Variant::Type::VECTOR2) {
					pushVariantSafe(S, a->operator Vector2() * b->operator Vector2());
					return 1;
				}
			}
		}
		lua_pushstring(S, "attempt to multiply incompatible types with Vector2");
		lua_error(S);
		return 0;
	});
	lua_settable(L, -3);

	lua_pushliteral(L, "__div");
	lua_pushcfunction(L, [](lua_State *S) -> int {
		Variant *a = bobux_userdata_variant(S, 1);
		if (a && a->get_type() == Variant::Type::VECTOR2) {
			if (lua_isnumber(S, 2)) {
				pushVariantSafe(S, a->operator Vector2() / lua_tonumber(S, 2));
				return 1;
			}
			Variant *b = bobux_userdata_variant(S, 2);
			if (b && b->get_type() == Variant::Type::VECTOR2) {
				pushVariantSafe(S, a->operator Vector2() / b->operator Vector2());
				return 1;
			}
		}
		lua_pushstring(S, "attempt to divide incompatible types with Vector2");
		lua_error(S);
		return 0;
	});
	lua_settable(L, -3);

	lua_pushliteral(L, "__eq");
	lua_pushcfunction(L, [](lua_State *S) -> int {
		Variant *a = bobux_userdata_variant(S, 1);
		Variant *b = bobux_userdata_variant(S, 2);
		lua_pushboolean(S, a && b && a->get_type() == Variant::Type::VECTOR2 && b->get_type() == Variant::Type::VECTOR2 && a->operator Vector2() == b->operator Vector2());
		return 1;
	});
	lua_settable(L, -3);

	lua_pushliteral(L, "__lt");
	lua_pushcfunction(L, [](lua_State *S) -> int {
		Variant *a = bobux_userdata_variant(S, 1);
		Variant *b = bobux_userdata_variant(S, 2);
		lua_pushboolean(S, a && b && a->operator Vector2() < b->operator Vector2());
		return 1;
	});
	lua_settable(L, -3);

	lua_pushliteral(L, "__le");
	lua_pushcfunction(L, [](lua_State *S) -> int {
		Variant *a = bobux_userdata_variant(S, 1);
		Variant *b = bobux_userdata_variant(S, 2);
		lua_pushboolean(S, a && b && a->operator Vector2() <= b->operator Vector2());
		return 1;
	});
	lua_settable(L, -3);

	lua_pushliteral(L, "__tostring");
	lua_pushcfunction(L, [](lua_State *S) -> int {
		Variant *a = bobux_userdata_variant(S, 1);
		if (!a || a->get_type() != Variant::Type::VECTOR2)
			return 0;
		const Vector2 v = a->operator Vector2();
		char buf[64];
		std::snprintf(buf, sizeof(buf), "%g, %g", v.x, v.y);
		lua_pushstring(S, buf);
		return 1;
	});
	lua_settable(L, -3);

	lua_pushliteral(L, "__metatable");
	lua_pushliteral(L, METATABLE_DISCLAIMER);
	lua_settable(L, -3);
	lua_pop(L, 1);
}

void LuaState::createVector3Metatable() {
	luaL_newmetatable(L, "mt_Vector3");
	lua_pushliteral(L, "Vector3");
	lua_setfield(L, -2, "__type");

	lua_pushliteral(L, "__index");
	lua_pushcfunction(L, [](lua_State *S) -> int {
		Variant *v = bobux_userdata_variant(S, 1);
		if (!v || v->get_type() != Variant::Type::VECTOR3)
			return 0;
		const Vector3 vec = v->operator Vector3();
		if (lua_type(S, 2) == LUA_TSTRING) {
			const char *k = lua_tostring(S, 2);
			if (strcmp(k, "__bobux_native_vector") == 0) { lua_pushboolean(S, true); return 1; }
			if (strcmp(k, "X") == 0 || strcmp(k, "x") == 0) { lua_pushnumber(S, vec.x); return 1; }
			if (strcmp(k, "Y") == 0 || strcmp(k, "y") == 0) { lua_pushnumber(S, vec.y); return 1; }
			if (strcmp(k, "Z") == 0 || strcmp(k, "z") == 0) { lua_pushnumber(S, vec.z); return 1; }
			if (strcmp(k, "Magnitude") == 0 || strcmp(k, "magnitude") == 0) { lua_pushnumber(S, vec.length()); return 1; }
			if (strcmp(k, "Unit") == 0 || strcmp(k, "unit") == 0) {
				pushVariantSafe(S, vec.length_squared() > 0.0f ? vec.normalized() : Vector3());
				return 1;
			}
			if (strcmp(k, "Dot") == 0 || strcmp(k, "dot") == 0) { lua_pushcfunction(S, vec3_dot); return 1; }
			if (strcmp(k, "Cross") == 0 || strcmp(k, "cross") == 0) { lua_pushcfunction(S, vec3_cross); return 1; }
			if (strcmp(k, "Lerp") == 0 || strcmp(k, "lerp") == 0) { lua_pushcfunction(S, vec3_lerp); return 1; }
			if (strcmp(k, "Angle") == 0 || strcmp(k, "angle_to") == 0) { lua_pushcfunction(S, vec3_angle); return 1; }
			if (strcmp(k, "FuzzyEq") == 0 || strcmp(k, "isClose") == 0 || strcmp(k, "is_equal_approx") == 0) { lua_pushcfunction(S, vec3_fuzzy_eq); return 1; }
			if (strcmp(k, "Abs") == 0 || strcmp(k, "abs") == 0) { lua_pushcfunction(S, vec3_abs); return 1; }
			if (strcmp(k, "Sign") == 0 || strcmp(k, "sign") == 0) { lua_pushcfunction(S, vec3_sign); return 1; }
			if (strcmp(k, "Floor") == 0 || strcmp(k, "floor") == 0) { lua_pushcfunction(S, vec3_floor); return 1; }
			if (strcmp(k, "Ceil") == 0 || strcmp(k, "ceil") == 0) { lua_pushcfunction(S, vec3_ceil); return 1; }
			if (strcmp(k, "Max") == 0 || strcmp(k, "max") == 0) { lua_pushcfunction(S, vec3_max); return 1; }
			if (strcmp(k, "Min") == 0 || strcmp(k, "min") == 0) { lua_pushcfunction(S, vec3_min); return 1; }
		}
		Variant key = getVariant(S, 2);
		if (v->has_method(key.operator String())) {
			lua_pushvalue(S, 1);
			pushVariantSafe(S, key);
			lua_pushcclosure(S, luaUserdataFuncCall, 2);
			return 1;
		}
		pushVariantSafe(S, v->get(key));
		return 1;
	});
	lua_settable(L, -3);

	lua_pushliteral(L, "__newindex");
	lua_pushcfunction(L, [](lua_State *S) -> int {
		// In particular, vector.one/zero are shared across script contexts.
		luaL_error(S, "Vector3 components are read-only");
		return 0;
	});
	lua_settable(L, -3);

	lua_pushliteral(L, "__unm");
	lua_pushcfunction(L, [](lua_State *S) -> int {
		Variant *a = bobux_userdata_variant(S, 1);
		if (!a)
			return 0;
		pushVariantSafe(S, -a->operator Vector3());
		return 1;
	});
	lua_settable(L, -3);

	lua_pushliteral(L, "__add");
	lua_pushcfunction(L, [](lua_State *S) -> int {
		Variant *a = bobux_userdata_variant(S, 1);
		Variant *b = bobux_userdata_variant(S, 2);
		if (!a || !b || a->get_type() != Variant::Type::VECTOR3 || b->get_type() != Variant::Type::VECTOR3) {
			lua_pushstring(S, "attempt to add incompatible types with Vector3");
			lua_error(S);
			return 0;
		}
		pushVariantSafe(S, a->operator Vector3() + b->operator Vector3());
		return 1;
	});
	lua_settable(L, -3);

	lua_pushliteral(L, "__sub");
	lua_pushcfunction(L, [](lua_State *S) -> int {
		Variant *a = bobux_userdata_variant(S, 1);
		Variant *b = bobux_userdata_variant(S, 2);
		if (!a || !b || a->get_type() != Variant::Type::VECTOR3 || b->get_type() != Variant::Type::VECTOR3) {
			lua_pushstring(S, "attempt to subtract incompatible types with Vector3");
			lua_error(S);
			return 0;
		}
		pushVariantSafe(S, a->operator Vector3() - b->operator Vector3());
		return 1;
	});
	lua_settable(L, -3);

	lua_pushliteral(L, "__mul");
	lua_pushcfunction(L, [](lua_State *S) -> int {
		if (lua_isnumber(S, 1)) {
			Variant *b = bobux_userdata_variant(S, 2);
			if (b && b->get_type() == Variant::Type::VECTOR3) {
				pushVariantSafe(S, b->operator Vector3() * lua_tonumber(S, 1));
				return 1;
			}
		} else {
			Variant *a = bobux_userdata_variant(S, 1);
			if (a && a->get_type() == Variant::Type::VECTOR3) {
				if (lua_isnumber(S, 2)) {
					pushVariantSafe(S, a->operator Vector3() * lua_tonumber(S, 2));
					return 1;
				}
				Variant *b = bobux_userdata_variant(S, 2);
				if (b && b->get_type() == Variant::Type::VECTOR3) {
					pushVariantSafe(S, a->operator Vector3() * b->operator Vector3());
					return 1;
				}
			}
		}
		lua_pushstring(S, "attempt to multiply incompatible types with Vector3");
		lua_error(S);
		return 0;
	});
	lua_settable(L, -3);

	lua_pushliteral(L, "__div");
	lua_pushcfunction(L, [](lua_State *S) -> int {
		Variant *a = bobux_userdata_variant(S, 1);
		if (a && a->get_type() == Variant::Type::VECTOR3) {
			if (lua_isnumber(S, 2)) {
				pushVariantSafe(S, a->operator Vector3() / lua_tonumber(S, 2));
				return 1;
			}
			Variant *b = bobux_userdata_variant(S, 2);
			if (b && b->get_type() == Variant::Type::VECTOR3) {
				pushVariantSafe(S, a->operator Vector3() / b->operator Vector3());
				return 1;
			}
		}
		lua_pushstring(S, "attempt to divide incompatible types with Vector3");
		lua_error(S);
		return 0;
	});
	lua_settable(L, -3);

	lua_pushliteral(L, "__idiv");
	lua_pushcfunction(L, vec3_floor_div);
	lua_settable(L, -3);

	lua_pushliteral(L, "__eq");
	lua_pushcfunction(L, [](lua_State *S) -> int {
		Variant *a = bobux_userdata_variant(S, 1);
		Variant *b = bobux_userdata_variant(S, 2);
		lua_pushboolean(S, a && b && a->get_type() == Variant::Type::VECTOR3 && b->get_type() == Variant::Type::VECTOR3 && a->operator Vector3() == b->operator Vector3());
		return 1;
	});
	lua_settable(L, -3);

	lua_pushliteral(L, "__tostring");
	lua_pushcfunction(L, [](lua_State *S) -> int {
		Variant *a = bobux_userdata_variant(S, 1);
		if (!a || a->get_type() != Variant::Type::VECTOR3)
			return 0;
		const Vector3 v = a->operator Vector3();
		char buf[96];
		std::snprintf(buf, sizeof(buf), "%g, %g, %g", v.x, v.y, v.z);
		lua_pushstring(S, buf);
		return 1;
	});
	lua_settable(L, -3);

	lua_pushliteral(L, "__metatable");
	lua_pushliteral(L, METATABLE_DISCLAIMER);
	lua_settable(L, -3);
	lua_pop(L, 1);
}

void LuaState::createRect2Metatable() {
	luaL_newmetatable(L, "mt_Rect2");

	lua_pushliteral(L, "__index");
	lua_pushcfunction(L, [](lua_State *S) -> int {
		Variant *v = bobux_userdata_variant(S, 1);
		if (!v)
			return 0;
		Variant key = getVariant(S, 2);
		if (v->has_method(key.operator String())) {
			lua_pushvalue(S, 1);
			pushVariantSafe(S, key);
			lua_pushcclosure(S, luaUserdataFuncCall, 2);
			return 1;
		}
		pushVariantSafe(S, v->get(key));
		return 1;
	});
	lua_settable(L, -3);

	lua_pushliteral(L, "__newindex");
	lua_pushcfunction(L, [](lua_State *S) -> int {
		Variant *v = bobux_userdata_variant(S, 1);
		if (v)
			v->set(getVariant(S, 2), getVariant(S, 3));
		return 0;
	});
	lua_settable(L, -3);

	lua_pushliteral(L, "__eq");
	lua_pushcfunction(L, [](lua_State *S) -> int {
		Variant *a = bobux_userdata_variant(S, 1);
		Variant *b = bobux_userdata_variant(S, 2);
		lua_pushboolean(S, a && b && a->operator Rect2() == b->operator Rect2());
		return 1;
	});
	lua_settable(L, -3);

	lua_pushliteral(L, "__metatable");
	lua_pushliteral(L, METATABLE_DISCLAIMER);
	lua_settable(L, -3);
	lua_pop(L, 1);
}

void LuaState::createPlaneMetatable() {
	luaL_newmetatable(L, "mt_Plane");

	lua_pushliteral(L, "__index");
	lua_pushcfunction(L, [](lua_State *S) -> int {
		Variant *v = bobux_userdata_variant(S, 1);
		if (!v)
			return 0;
		Variant key = getVariant(S, 2);
		if (v->has_method(key.operator String())) {
			lua_pushvalue(S, 1);
			pushVariantSafe(S, key);
			lua_pushcclosure(S, luaUserdataFuncCall, 2);
			return 1;
		}
		pushVariantSafe(S, v->get(key));
		return 1;
	});
	lua_settable(L, -3);

	lua_pushliteral(L, "__newindex");
	lua_pushcfunction(L, [](lua_State *S) -> int {
		Variant *v = bobux_userdata_variant(S, 1);
		if (v)
			v->set(getVariant(S, 2), getVariant(S, 3));
		return 0;
	});
	lua_settable(L, -3);

	lua_pushliteral(L, "__eq");
	lua_pushcfunction(L, [](lua_State *S) -> int {
		Variant *a = bobux_userdata_variant(S, 1);
		Variant *b = bobux_userdata_variant(S, 2);
		lua_pushboolean(S, a && b && a->operator Plane() == b->operator Plane());
		return 1;
	});
	lua_settable(L, -3);

	lua_pushliteral(L, "__metatable");
	lua_pushliteral(L, METATABLE_DISCLAIMER);
	lua_settable(L, -3);
	lua_pop(L, 1);
}

void LuaState::createColorMetatable() {
	luaL_newmetatable(L, "mt_Color");

	lua_pushliteral(L, "__index");
	lua_pushcfunction(L, [](lua_State *S) -> int {
		Variant *v = bobux_userdata_variant(S, 1);
		if (!v || v->get_type() != Variant::Type::COLOR)
			return 0;
		const Color col = v->operator Color();
		if (lua_type(S, 2) == LUA_TSTRING) {
			const char *k = lua_tostring(S, 2);
			if (strcmp(k, "__bobux_native_vector") == 0) { lua_pushboolean(S, true); return 1; }
			if (strcmp(k, "R") == 0 || strcmp(k, "r") == 0) { lua_pushnumber(S, col.r); return 1; }
			if (strcmp(k, "G") == 0 || strcmp(k, "g") == 0) { lua_pushnumber(S, col.g); return 1; }
			if (strcmp(k, "B") == 0 || strcmp(k, "b") == 0) { lua_pushnumber(S, col.b); return 1; }
			if (strcmp(k, "Lerp") == 0 || strcmp(k, "lerp") == 0) { lua_pushcfunction(S, color_lerp); return 1; }
			if (strcmp(k, "ToHSV") == 0 || strcmp(k, "to_hsv") == 0) { lua_pushcfunction(S, color_to_hsv); return 1; }
			if (strcmp(k, "ToHex") == 0 || strcmp(k, "to_html") == 0) { lua_pushcfunction(S, color_to_hex); return 1; }
		}
		Variant key = getVariant(S, 2);
		if (v->has_method(key.operator String())) {
			lua_pushvalue(S, 1);
			pushVariantSafe(S, key);
			lua_pushcclosure(S, luaUserdataFuncCall, 2);
			return 1;
		}
		pushVariantSafe(S, v->get(key));
		return 1;
	});
	lua_settable(L, -3);

	lua_pushliteral(L, "__newindex");
	lua_pushcfunction(L, [](lua_State *S) -> int {
		Variant *v = bobux_userdata_variant(S, 1);
		if (v)
			v->set(getVariant(S, 2), getVariant(S, 3));
		return 0;
	});
	lua_settable(L, -3);

	lua_pushliteral(L, "__add");
	lua_pushcfunction(L, [](lua_State *S) -> int {
		Variant *a = bobux_userdata_variant(S, 1);
		Variant *b = bobux_userdata_variant(S, 2);
		if (!a || !b || a->get_type() != Variant::Type::COLOR || b->get_type() != Variant::Type::COLOR) {
			lua_pushstring(S, "attempt to add incompatible types with Color3");
			lua_error(S);
			return 0;
		}
		pushVariantSafe(S, a->operator Color() + b->operator Color());
		return 1;
	});
	lua_settable(L, -3);

	lua_pushliteral(L, "__sub");
	lua_pushcfunction(L, [](lua_State *S) -> int {
		Variant *a = bobux_userdata_variant(S, 1);
		Variant *b = bobux_userdata_variant(S, 2);
		if (!a || !b || a->get_type() != Variant::Type::COLOR || b->get_type() != Variant::Type::COLOR) {
			lua_pushstring(S, "attempt to subtract incompatible types with Color3");
			lua_error(S);
			return 0;
		}
		pushVariantSafe(S, a->operator Color() - b->operator Color());
		return 1;
	});
	lua_settable(L, -3);

	lua_pushliteral(L, "__mul");
	lua_pushcfunction(L, [](lua_State *S) -> int {
		Variant *a = bobux_userdata_variant(S, 1);
		if (a && a->get_type() == Variant::Type::COLOR) {
			if (lua_isnumber(S, 2)) {
				pushVariantSafe(S, a->operator Color() * lua_tonumber(S, 2));
				return 1;
			}
			Variant *b = bobux_userdata_variant(S, 2);
			if (b && b->get_type() == Variant::Type::COLOR) {
				pushVariantSafe(S, a->operator Color() * b->operator Color());
				return 1;
			}
		}
		return 0;
	});
	lua_settable(L, -3);

	lua_pushliteral(L, "__div");
	lua_pushcfunction(L, [](lua_State *S) -> int {
		Variant *a = bobux_userdata_variant(S, 1);
		if (a && a->get_type() == Variant::Type::COLOR) {
			if (lua_isnumber(S, 2)) {
				pushVariantSafe(S, a->operator Color() / lua_tonumber(S, 2));
				return 1;
			}
			Variant *b = bobux_userdata_variant(S, 2);
			if (b && b->get_type() == Variant::Type::COLOR) {
				pushVariantSafe(S, a->operator Color() / b->operator Color());
				return 1;
			}
		}
		return 0;
	});
	lua_settable(L, -3);

	lua_pushliteral(L, "__eq");
	lua_pushcfunction(L, [](lua_State *S) -> int {
		Variant *a = bobux_userdata_variant(S, 1);
		Variant *b = bobux_userdata_variant(S, 2);
		lua_pushboolean(S, a && b && a->get_type() == Variant::Type::COLOR && b->get_type() == Variant::Type::COLOR && a->operator Color() == b->operator Color());
		return 1;
	});
	lua_settable(L, -3);

	lua_pushliteral(L, "__tostring");
	lua_pushcfunction(L, [](lua_State *S) -> int {
		Variant *a = bobux_userdata_variant(S, 1);
		if (!a || a->get_type() != Variant::Type::COLOR)
			return 0;
		const Color c = a->operator Color();
		char buf[96];
		std::snprintf(buf, sizeof(buf), "%g, %g, %g", c.r, c.g, c.b);
		lua_pushstring(S, buf);
		return 1;
	});
	lua_settable(L, -3);

	lua_pushliteral(L, "__metatable");
	lua_pushliteral(L, METATABLE_DISCLAIMER);
	lua_settable(L, -3);
	lua_pop(L, 1);
}

void LuaState::createSignalMetatable() {
	luaL_newmetatable(L, "mt_Signal");

	lua_pushliteral(L, "__index");
	lua_pushcfunction(L, [](lua_State *S) -> int {
		Variant *v = bobux_userdata_variant(S, 1);
		if (!v)
			return 0;
		Variant key = getVariant(S, 2);
		if (v->has_method(key.operator String())) {
			lua_pushvalue(S, 1);
			pushVariantSafe(S, key);
			lua_pushcclosure(S, luaUserdataFuncCall, 2);
			return 1;
		}
		pushVariantSafe(S, v->get(key));
		return 1;
	});
	lua_settable(L, -3);

	lua_pushliteral(L, "__metatable");
	lua_pushliteral(L, METATABLE_DISCLAIMER);
	lua_settable(L, -3);
	lua_pop(L, 1);
}

static inline Ref<LuaObjectMetatable> bobux_resolve_object_mt(const Variant &obj, const Ref<LuaAPI> &api) {
	Ref<LuaObjectMetatable> mt = obj.get("lua_metatable");
	if (!mt.is_valid() && api.is_valid()) {
		mt = api->getObjectMetatable();
	}
	return mt;
}

static int bobux_push_or_prepare_throw(lua_State *S, const Variant &ret, bool &should_throw) {
	Ref<LuaError> err = LuaState::pushVariantSafe(S, ret);
	if (!err.is_null()) {
		bobux_push_error_utf8(S, err);
		should_throw = true;
		return 0;
	}
	if (ret.get_type() == Variant::Type::OBJECT) {
#ifndef LAPI_GDEXTENSION
		if (LuaTuple *tuple = Object::cast_to<LuaTuple>(ret.operator Object *()); tuple != nullptr) {
#else
		if (LuaTuple *tuple = dynamic_cast<LuaTuple *>(ret.operator Object *()); tuple != nullptr) {
#endif
			return tuple->size();
		}
	}
	return 1;
}

void LuaState::createObjectMetatable() {
	luaL_newmetatable(L, "mt_Object");

	lua_pushliteral(L, "__index");
	lua_pushcfunction(L, [](lua_State *S) -> int {
		bool should_throw = false;
		int count = 0;
		{
			Variant arg1 = getVariant(S, 1);
			Variant arg2 = getVariant(S, 2);
			Ref<LuaAPI> api = getAPI(S);
			Ref<LuaObjectMetatable> mt = bobux_resolve_object_mt(arg1, api);
			if (mt.is_valid()) {
				Variant ret;
				{
					LuaNativeCallScope native_scope(api.ptr());
					ret = mt->__index(arg1, api, arg2);
				}
				count = bobux_push_or_prepare_throw(S, ret, should_throw);
			}
		}
		if (should_throw) {
			lua_error(S);
			return 0;
		}
		return count;
	});
	lua_settable(L, -3);

	lua_pushliteral(L, "__newindex");
	const auto set_member = [](lua_State *S) -> int {
		bool should_throw = false;
		{
			Variant arg1 = getVariant(S, 1);
			Variant arg2 = getVariant(S, 2);
			Variant arg3 = getVariant(S, 3);
			if (arg3.get_type() == Variant::Type::OBJECT) {
#ifndef LAPI_GDEXTENSION
				if (Ref<LuaError> val_err = Object::cast_to<LuaError>(static_cast<Object *>(arg3)); !val_err.is_null()) {
#else
				if (Ref<LuaError> val_err = dynamic_cast<LuaError *>(static_cast<Object *>(arg3)); !val_err.is_null()) {
#endif
					bobux_push_error_utf8(S, val_err);
					should_throw = true;
				}
			}
			if (!should_throw) {
				Ref<LuaAPI> api = getAPI(S);
				Ref<LuaObjectMetatable> mt = bobux_resolve_object_mt(arg1, api);
				if (mt.is_valid()) {
					Ref<LuaError> err;
					{
						LuaNativeCallScope native_scope(api.ptr());
						err = mt->__newindex(arg1, api, arg2, arg3);
					}
					if (!err.is_null()) {
						bobux_push_error_utf8(S, err);
						should_throw = true;
					}
				}
			}
		}
		if (should_throw) {
			lua_error(S);
			return 0;
		}
		return 0;
	};
	lua_pushcfunction(L, set_member);
	lua_settable(L, -3);

	lua_pushliteral(L, "__call");
	lua_pushcfunction(L, [](lua_State *S) -> int {
		bool should_throw = false;
		int count = 0;
		{
			Variant arg1 = getVariant(S, 1);
			Ref<LuaAPI> api = getAPI(S);
			Ref<LuaObjectMetatable> mt = bobux_resolve_object_mt(arg1, api);
			if (mt.is_valid()) {
				int argc = lua_gettop(S);
				Array args;
				args.resize(std::max(0, argc - 1));
				for (int i = 1; i < argc; i++) {
					args[i - 1] = LuaState::getVariant(S, i + 1);
				}
				Variant ret;
				{
					LuaNativeCallScope native_scope(api.ptr());
					ret = mt->__call(arg1, api, LuaTuple::fromArray(args));
				}
				count = bobux_push_or_prepare_throw(S, ret, should_throw);
			}
		}
		if (should_throw) {
			lua_error(S);
			return 0;
		}
		return count;
	});
	lua_settable(L, -3);

	lua_pushliteral(L, "__tostring");
	lua_pushcfunction(L, [](lua_State *S) -> int {
		bool should_throw = false;
		int count = 0;
		{
			Variant arg1 = getVariant(S, 1);
			Ref<LuaAPI> api = getAPI(S);
			Ref<LuaObjectMetatable> mt = bobux_resolve_object_mt(arg1, api);
			if (mt.is_valid()) {
				String s = mt->__tostring(arg1, api);
				count = bobux_push_or_prepare_throw(S, s, should_throw);
			}
		}
		if (should_throw) {
			lua_error(S);
			return 0;
		}
		return count;
	});
	lua_settable(L, -3);

	lua_pushliteral(L, "__len");
	lua_pushcfunction(L, [](lua_State *S) -> int {
		bool should_throw = false;
		int count = 0;
		{
			Variant arg1 = getVariant(S, 1);
			Ref<LuaAPI> api = getAPI(S);
			Ref<LuaObjectMetatable> mt = bobux_resolve_object_mt(arg1, api);
			if (mt.is_valid()) {
				count = bobux_push_or_prepare_throw(S, mt->__len(arg1, api), should_throw);
			}
		}
		if (should_throw) {
			lua_error(S);
			return 0;
		}
		return count;
	});
	lua_settable(L, -3);

	lua_pushliteral(L, "__unm");
	lua_pushcfunction(L, [](lua_State *S) -> int {
		bool should_throw = false;
		int count = 0;
		{
			Variant arg1 = getVariant(S, 1);
			Ref<LuaAPI> api = getAPI(S);
			Ref<LuaObjectMetatable> mt = bobux_resolve_object_mt(arg1, api);
			if (mt.is_valid()) {
				count = bobux_push_or_prepare_throw(S, mt->__unm(arg1, api), should_throw);
			}
		}
		if (should_throw) {
			lua_error(S);
			return 0;
		}
		return count;
	});
	lua_settable(L, -3);

#define BOBUX_OBJ_BINOP(NAME, METHOD)                                                 \
	lua_pushliteral(L, NAME);                                                         \
	lua_pushcfunction(L, [](lua_State *S) -> int {                                    \
		bool should_throw = false;                                                    \
		int count = 0;                                                                \
		{                                                                             \
			Variant arg1 = getVariant(S, 1);                                          \
			Variant arg2 = getVariant(S, 2);                                          \
			Ref<LuaAPI> api = getAPI(S);                                              \
			Ref<LuaObjectMetatable> mt = bobux_resolve_object_mt(arg1, api);          \
			if (mt.is_valid()) {                                                      \
				Variant ret;                                                          \
				{                                                                     \
					LuaNativeCallScope native_scope(api.ptr());                       \
					ret = mt->METHOD(arg1, api, arg2);                                \
				}                                                                     \
				count = bobux_push_or_prepare_throw(S, ret, should_throw);            \
			}                                                                         \
		}                                                                             \
		if (should_throw) {                                                           \
			lua_error(S);                                                             \
			return 0;                                                                 \
		}                                                                             \
		return count;                                                                 \
	});                                                                               \
	lua_settable(L, -3);

	BOBUX_OBJ_BINOP("__add", __add)
	BOBUX_OBJ_BINOP("__sub", __sub)
	BOBUX_OBJ_BINOP("__mul", __mul)
	BOBUX_OBJ_BINOP("__div", __div)
	BOBUX_OBJ_BINOP("__idiv", __idiv)
	BOBUX_OBJ_BINOP("__mod", __mod)
	BOBUX_OBJ_BINOP("__pow", __pow)
	BOBUX_OBJ_BINOP("__concat", __concat)
	BOBUX_OBJ_BINOP("__band", __band)
	BOBUX_OBJ_BINOP("__bor", __bor)
	BOBUX_OBJ_BINOP("__bxor", __bxor)
	BOBUX_OBJ_BINOP("__shl", __shl)
	BOBUX_OBJ_BINOP("__shr", __shr)
	BOBUX_OBJ_BINOP("__eq", __eq)
	BOBUX_OBJ_BINOP("__lt", __lt)
	BOBUX_OBJ_BINOP("__le", __le)
#undef BOBUX_OBJ_BINOP

	lua_pushliteral(L, "__bnot");
	lua_pushcfunction(L, [](lua_State *S) -> int {
		bool should_throw = false;
		int count = 0;
		{
			Variant arg1 = getVariant(S, 1);
			Ref<LuaAPI> api = getAPI(S);
			Ref<LuaObjectMetatable> mt = bobux_resolve_object_mt(arg1, api);
			if (mt.is_valid()) {
				count = bobux_push_or_prepare_throw(S, mt->__bnot(arg1, api), should_throw);
			}
		}
		if (should_throw) {
			lua_error(S);
			return 0;
		}
		return count;
	});
	lua_settable(L, -3);

	lua_pushliteral(L, "__metatable");
	lua_pushliteral(L, METATABLE_DISCLAIMER);
	lua_settable(L, -3);
	lua_pop(L, 1);
}

void LuaState::createCallableMetatable() {
	luaL_newmetatable(L, "mt_Callable");
	lua_pushstring(L, "__call");
	lua_pushcfunction(L, luaCallableCall);
	lua_settable(L, -3);
	lua_pushliteral(L, "__metatable");
	lua_pushliteral(L, METATABLE_DISCLAIMER);
	lua_settable(L, -3);
	lua_pop(L, 1);
}

void LuaState::createCallableExtraMetatable() {
	luaL_newmetatable(L, "mt_CallableExtra");
	lua_pushstring(L, "__call");
	lua_pushcfunction(L, LuaCallableExtra::call);
	lua_settable(L, -3);
	lua_pushliteral(L, "__metatable");
	lua_pushliteral(L, METATABLE_DISCLAIMER);
	lua_settable(L, -3);
	lua_pop(L, 1);
}
