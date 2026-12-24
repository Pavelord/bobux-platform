extends RefCounted
## Detached Instance trees borrow Node hierarchy but own lifetime through proxies.
const ORPHAN_TREE := &"_bobux_orphan_tree"
const WRAPPER := &"_bobux_instance_wrapper"

static func configure(proxy: RefCounted, orphan: bool, wrap: Callable) -> void:
	var pending: Array[Node] = [proxy.node]
	# Retain materialized wrappers while changing their ownership. An untouched
	# descendant records its state on the Node until Lua first accesses it.
	var held: Array[RefCounted] = []
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		node.set_meta(ORPHAN_TREE, orphan)
		var cached: Variant = proxy if node == proxy.node else node.get_meta(WRAPPER, false)
		var current: Variant = cached.get_ref() if cached is WeakRef else cached
		if current is RefCounted:
			held.append(current)
			var parent := node.get_parent()
			current._owns_orphan_node = orphan and parent == null
			current._orphan_parent_proxy = wrap.call(parent) if orphan and parent != null else null
			node.set_meta(WRAPPER, weakref(current) if orphan else current)
		for child in node.get_children():
			if not str(child.get_meta("roblox_class", "")).is_empty():
				pending.append(child)
