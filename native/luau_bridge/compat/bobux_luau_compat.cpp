#include "bobux_luau_compat.h"
#include <Luau/Compiler.h>
#include <cstring>
#include <list>
#include <memory>
#include <mutex>
#include <string>
#include <string_view>
#include <unordered_map>

namespace {
constexpr size_t BYTECODE_CACHE_LIMIT = 8 * 1024 * 1024;
constexpr size_t BYTECODE_CACHE_ENTRY_LIMIT = 2048;
constexpr size_t MAX_SOURCE_BYTES = 2 * 1024 * 1024;

using Bytecode = std::shared_ptr<const std::string>;
using LruList = std::list<std::string>;

struct CacheEntry {
	Bytecode bytecode;
	size_t size = 0;
	LruList::iterator lru_it;
};

std::mutex bytecode_cache_mutex;
LruList bytecode_lru;
// Own the source exactly once, in the list. Splice preserves node/byte
// addresses, and eviction always erases the view before destroying its node.
std::unordered_map<std::string_view, CacheEntry> bytecode_cache;
size_t bytecode_cache_bytes = 0;

Bytecode compile_source(std::string_view source) {
	{
		std::lock_guard<std::mutex> lock(bytecode_cache_mutex);
		const auto cached = bytecode_cache.find(source);
		if (cached != bytecode_cache.end()) {
			bytecode_lru.splice(bytecode_lru.begin(), bytecode_lru, cached->second.lru_it);
			return cached->second.bytecode;
		}
	}

	std::string key(source);
	Luau::CompileOptions opts;
	opts.optimizationLevel = 1;
	opts.debugLevel = 1;
	// In sealed environments FASTCALL vector.create can bypass the bridge
	// and return a VM vector with no Bobux Vector3 methods. Disable imports
	// only for this adapter; the library and sandbox remain read-only.
	static const char *const adaptedGlobals[] = { "vector", nullptr };
	opts.mutableGlobals = adaptedGlobals;
	auto bytecode = std::make_shared<const std::string>(Luau::compile(key, opts));
	const size_t size = key.size() + bytecode->size();
	if (bytecode->empty() || (*bytecode)[0] == 0 || size > BYTECODE_CACHE_LIMIT)
		return bytecode;

	std::lock_guard<std::mutex> lock(bytecode_cache_mutex);
	const auto cached = bytecode_cache.find(source);
	if (cached != bytecode_cache.end()) {
		bytecode_lru.splice(bytecode_lru.begin(), bytecode_lru, cached->second.lru_it);
		return cached->second.bytecode;
	}
	// Evict least-recently-used entries incrementally instead of clearing the entire cache.
	while (!bytecode_lru.empty() &&
			(bytecode_cache_bytes + size > BYTECODE_CACHE_LIMIT || bytecode_cache.size() >= BYTECODE_CACHE_ENTRY_LIMIT)) {
		const std::string &victim_key = bytecode_lru.back();
		auto it = bytecode_cache.find(victim_key);
		if (it != bytecode_cache.end()) {
			bytecode_cache_bytes -= it->second.size;
			bytecode_cache.erase(it);
		}
		bytecode_lru.pop_back();
	}
	bytecode_lru.push_front(std::move(key));
	bytecode_cache.emplace(std::string_view(bytecode_lru.front()), CacheEntry{bytecode, size, bytecode_lru.begin()});
	bytecode_cache_bytes += size;
	return bytecode;
}
} // namespace

static int load_source(lua_State *L, const char *source, size_t length, const char *chunk_name) {
	if (!source || length > MAX_SOURCE_BYTES) {
		lua_pushstring(L, "Script exceeds source size limit or failed to compile");
		return LUA_ERRSYNTAX;
	}
	if (std::memchr(source, 0, length)) {
		// Never silently execute just the prefix before a zero byte.
		lua_pushstring(L, "Script source contains an embedded zero byte");
		return LUA_ERRSYNTAX;
	}
	const Bytecode bytecode = compile_source(std::string_view(source, length));
	if (bytecode->empty()) {
		lua_pushstring(L, "Script exceeds source size limit or failed to compile");
		return LUA_ERRSYNTAX;
	}
	// Chunk names are loader metadata, not part of the compilation key.
	const int failed = luau_load(L, chunk_name, bytecode->data(), bytecode->size(), 0);
	if (!failed)
		return LUA_OK;
	return !bytecode->empty() && (*bytecode)[0] == 0 ? LUA_ERRSYNTAX : LUA_ERRMEM;
}

int luaL_loadstring(lua_State *L, const char *source) {
	return load_source(L, source, source ? std::strlen(source) : 0, "=Bobux");
}

int bobux_load_named_source(lua_State *L, const godot::String &code, const godot::String &name) {
	const godot::CharString source = code.utf8();
	if (name.is_empty())
		return load_source(L, source.get_data(), size_t(source.length()), "=Bobux");
	// Keep the diagnostic on one line. Limit in characters, not bytes, so
	// an international label cannot be cut mid-codepoint by luaO_chunkid.
	const godot::String label = godot::String("=") + name.right(56).replace("\n", " ").replace("\r", " ").replace("\t", " ");
	const godot::CharString chunk = label.utf8();
	return load_source(L, source.get_data(), size_t(source.length()), chunk.get_data());
}

static int source_loader(lua_State *L) {
	size_t size = 0;
	const char *source = luaL_checklstring(L, 1, &size);
	if (size > 1024 * 1024)
		return luaL_error(L, "Script exceeds source size limit"), 0;
	const char *chunk_name = luaL_optstring(L, 2, "=Bobux");
	int status = load_source(L, source, size, chunk_name);
	if (status == LUA_OK)
		return 1;
	lua_pushnil(L);
	lua_insert(L, -2);
	return 2;
}

static int collect_garbage(lua_State *L) {
	const char *mode = luaL_optstring(L, 1, "collect");
	if (strcmp(mode, "count") == 0) {
		lua_pushnumber(L, lua_gc(L, LUA_GCCOUNT, 0));
		return 1;
	}
	if (strcmp(mode, "collect") == 0)
		lua_gc(L, LUA_GCCOLLECT, 0);
	return 0;
}

void bobux_install_base_bridge(lua_State *L) {
	lua_pushcfunction(L, source_loader);
	lua_setglobal(L, "load");
	lua_pushcfunction(L, source_loader);
	lua_setglobal(L, "loadstring");
	lua_pushcfunction(L, collect_garbage);
	lua_setglobal(L, "collectgarbage");
}

int luaL_loadfile(lua_State *L, const char *path) {
	auto file = godot::FileAccess::open(path, godot::FileAccess::READ);
	if (file.is_null()) {
		lua_pushstring(L, "Cannot open script file");
		return LUA_ERRFILE;
	}
	return bobux_load_named_source(L, file->get_as_text(), file->get_path().get_file());
}

static int raw_getmetatable(lua_State *L) {
	if (!lua_getmetatable(L, 1))
		lua_pushnil(L);
	return 1;
}

static int private_sethook(lua_State *L) {
	return 0;
}

void bobux_install_debug_bridge(lua_State *L) {
	lua_getglobal(L, "debug");
	lua_pushcfunction(L, raw_getmetatable);
	lua_setfield(L, -2, "getmetatable");
	lua_pushcfunction(L, private_sethook);
	lua_setfield(L, -2, "sethook");
	lua_pop(L, 1);
}

void lua_sethook(lua_State *, lua_Hook, int, int) {
}
