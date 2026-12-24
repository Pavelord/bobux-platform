#include "bobuxClassDB.h"

#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/array.hpp>

using namespace godot;

void BobuxClassDB::_bind_methods() {
	ClassDB::bind_method(D_METHOD("build_ancestry_index", "catalog"), &BobuxClassDB::build_ancestry_index);
}

Dictionary BobuxClassDB::build_ancestry_index(const Dictionary &catalog) const {
	Dictionary index;
	const Array classes = catalog.keys();
	for (int64_t i = 0; i < classes.size(); ++i) {
		const String name = classes[i];
		String current = name;
		Dictionary ancestors;
		while (!current.is_empty() && !ancestors.has(current)) {
			ancestors[current] = true;
			const Variant entry = catalog.get(current, Variant());
			if (entry.get_type() != Variant::ARRAY) {
				break;
			}
			const Array row = entry;
			current = row.is_empty() ? String() : String(row[0]);
		}
		index[name] = ancestors;
	}
	return index;
}
