#pragma once

#include <godot_cpp/classes/file_access.hpp>
#include <godot_cpp/classes/ref_counted.hpp>

namespace godot {

class BobuxMapReader : public RefCounted {
	GDCLASS(BobuxMapReader, RefCounted);

protected:
	static void _bind_methods();

public:
	Variant read_dictionary(const Ref<FileAccess> &file, const Callable &part_record);
};

} // namespace godot
