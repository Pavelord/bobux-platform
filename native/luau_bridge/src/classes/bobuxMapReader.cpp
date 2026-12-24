#include "bobuxMapReader.h"

#include <godot_cpp/classes/json.hpp>
#include <godot_cpp/core/class_db.hpp>

#include <string>

using namespace godot;

namespace {

// Walk the two levels that contain the arrays of map records. Let Godot
// decode each complete value so the Variant and Unicode semantics stay
// consistent with the standard JSON reader.
class MapReader {
	const Ref<FileAccess> &file;
	const Callable &part_record;
	PackedByteArray chunk;
	const uint8_t *bytes = nullptr;
	int64_t offset = 0;
	int64_t length = 0;
	bool eof = false;
	Ref<JSON> json;
	std::string token;

	int peek() {
		if (offset == length) {
			if (eof) {
				return -1;
			}
			chunk = file->get_buffer(64 * 1024);
			length = chunk.size();
			if (length == 0) {
				eof = true;
				return -1;
			}
			bytes = chunk.ptr();
			offset = 0;
		}
		return bytes[offset];
	}

	static bool whitespace(int c) {
		return c == ' ' || c == '\r' || c == '\n' || c == '\t';
	}

	int next_nonspace() {
		int c = peek();
		while (whitespace(c)) {
			++offset;
			c = peek();
		}
		return c;
	}

	bool take(int expected) {
		if (next_nonspace() != expected) {
			return false;
		}
		++offset;
		return true;
	}

	bool read_value(Variant &value) {
		token.clear();
		int depth = 0;
		bool quoted = false;
		bool escaped = false;
		for (int c = next_nonspace(); c >= 0; c = peek()) {
			if (!quoted && depth == 0 && (c == ',' || c == ':' || c == '}' || c == ']' || whitespace(c))) {
				break;
			}
			token.push_back(static_cast<char>(c));
			++offset;
			if (quoted) {
				if (escaped) {
					escaped = false;
				} else if (c == '\\') {
					escaped = true;
				} else if (c == '"') {
					quoted = false;
				}
			} else if (c == '"') {
				quoted = true;
			} else if (c == '{' || c == '[') {
				++depth;
			} else if (c == '}' || c == ']') {
				--depth;
			}
		}
		if (quoted || depth != 0 || token.empty()) {
			return false;
		}
		if (json->parse(String::utf8(token.data(), token.size())) != OK) {
			return false;
		}
		value = json->get_data();
		return true;
	}

	bool read_array(Array &rows, const StringName &part_section) {
		if (!take('[')) {
			return false;
		}
		while (!take(']')) {
			Variant value;
			if (!read_value(value)) {
				return false;
			}
			if (!part_section.is_empty() && part_record.is_valid()) {
				value = part_record.call(part_section, value);
			}
			rows.push_back(value);
			if (take(']')) {
				return true;
			}
			if (!take(',')) {
				return false;
			}
		}
		return true;
	}

	bool read_object(Dictionary &fields, bool top_level, bool manifest = false) {
		if (!take('{')) {
			return false;
		}
		while (!take('}')) {
			Variant key;
			if (!read_value(key) || key.get_type() != Variant::STRING || !take(':')) {
				return false;
			}
			const int first = next_nonspace();
			if (first == '[') {
				Array rows;
				const String field = key;
				const StringName part_section = (top_level && field == "blocks") || (manifest && field == "instances")
						? StringName(field)
						: StringName();
				if (!read_array(rows, part_section)) {
					return false;
				}
				fields[key] = rows;
			} else if (first == '{' && top_level) {
				Dictionary children;
				if (!read_object(children, false, String(key) == "roblox_manifest")) {
					return false;
				}
				fields[key] = children;
			} else {
				Variant value;
				if (!read_value(value)) {
					return false;
				}
				fields[key] = value;
			}
			if (take('}')) {
				return true;
			}
			if (!take(',')) {
				return false;
			}
		}
		return true;
	}

public:
	MapReader(const Ref<FileAccess> &source, const Callable &mapper) : file(source), part_record(mapper) {
		json.instantiate();
		token.reserve(4096);
	}

	Variant read() {
		if (peek() == 0xef) {
			++offset;
			if (peek() != 0xbb) {
				return {};
			}
			++offset;
			if (peek() != 0xbf) {
				return {};
			}
			++offset;
		}
		Dictionary fields;
		if (!read_object(fields, true) || next_nonspace() != -1 || file->get_position() != file->get_length()) {
			return {};
		}
		return fields;
	}
};

} // namespace

void BobuxMapReader::_bind_methods() {
	ClassDB::bind_method(D_METHOD("read_dictionary", "file", "part_record"), &BobuxMapReader::read_dictionary, DEFVAL(Callable()));
}

Variant BobuxMapReader::read_dictionary(const Ref<FileAccess> &file, const Callable &part_record) {
	return file.is_valid() ? MapReader(file, part_record).read() : Variant();
}
