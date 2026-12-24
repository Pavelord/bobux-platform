# Native Luau bridge
Based on Godot LuaAPI. Retain the adjacent LICENSE and all upstream notices.
Use pinned dependencies: Luau 0.719 commit 54426c4217740440c25d51fd579a4746028551c3 at deps/luau, Godot-cpp commit 78ffea5b136f3178c31cddb28f6b963ceaa89420 at deps/godot-cpp. Godot LuaAPI upstream commit edf4afe7665a03978e8a4a3a15b727a66c4dc03d.
From the project root, obtain the two public upstream sources at these exact revisions (review their MIT notices). Use a Visual Studio x64 C++17 developer shell and install Python SCons. Then build:

```
git clone https://github.com/luau-lang/luau.git deps/luau
git -C deps/luau checkout --detach 54426c4217740440c25d51fd579a4746028551c3
git clone https://github.com/godotengine/godot-cpp.git deps/godot-cpp
git -C deps/godot-cpp checkout --detach 78ffea5b136f3178c31cddb28f6b963ceaa89420
python -m pip install scons
```

```
python -m SCons -C native/luau_bridge platform=windows target=template_debug arch=x86_64
python -m SCons -C native/luau_bridge platform=windows target=template_release arch=x86_64
```
The output is the GDExtension in addons/luaAPI/bin. This example does not automatically download any dependency or query a server. Native binaries are not committed.

Verified from a clean directory with the two exact pinned upstream Git archives, MSVC Build Tools and SCons 4.11, target=template_debug, arch=x86_64, -j2. Real Godot 4.7 Luau probe passed. The fresh release target is a separate build and was not tested; no generated DLLs are shipped.
