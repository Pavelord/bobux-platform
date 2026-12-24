#ifndef BOBUX_CLASS_DB_H
#define BOBUX_CLASS_DB_H

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/dictionary.hpp>

class BobuxClassDB : public godot::RefCounted {
	GDCLASS(BobuxClassDB, godot::RefCounted);

protected:
	static void _bind_methods();

public:
	godot::Dictionary build_ancestry_index(const godot::Dictionary &catalog) const;
};

#endif
