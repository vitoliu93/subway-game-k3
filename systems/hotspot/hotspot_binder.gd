class_name HotspotBinder
extends RefCounted
## 按热点表的 node 路径给场景部件挂上 Hotspot。
## 行里可选 also：再匹配一组节点，路径每一段可用 * 通配（如 Train/Car*/Door*）。
## 匹配到的节点（node 本身除外）各挂一个同 id 的附加 Hotspot：点哪个都算这个热点，弹跳的是被点的那个。


static func bind(scene_root: Node, rows: Array[Dictionary]) -> Dictionary[String, Hotspot]:
	var bound: Dictionary[String, Hotspot] = {}
	for row: Dictionary in rows:
		var id := str(row["id"])
		var target := scene_root.get_node_or_null(NodePath(str(row["node"]))) as Node3D
		if target == null:
			push_error("HotspotBinder: %s -> node %s not found" % [id, row["node"]])
			continue
		bound[id] = Hotspot.attach(target, id)
	return bound


## 每行 also 匹配到的节点各挂一个附加 Hotspot。主节点不存在的行跳过。
static func bind_also(scene_root: Node, rows: Array[Dictionary]) -> Array[Hotspot]:
	var extras: Array[Hotspot] = []
	for row: Dictionary in rows:
		if not row.has("also"):
			continue
		var main := scene_root.get_node_or_null(NodePath(str(row["node"])))
		if main == null:
			continue
		for node: Node3D in match_nodes(scene_root, str(row["also"])):
			if node != main:
				extras.append(Hotspot.attach(node, str(row["id"]), true))
	return extras


## 按路径找节点，每一段可用 * 通配。返回的顺序按场景树顺序。
static func match_nodes(scene_root: Node, pattern: String) -> Array[Node3D]:
	var current: Array[Node] = [scene_root]
	for part: String in pattern.split("/", false):
		var next: Array[Node] = []
		for node: Node in current:
			for child: Node in node.get_children():
				if String(child.name).match(part):
					next.append(child)
		current = next
	var result: Array[Node3D] = []
	for node: Node in current:
		if node is Node3D:
			result.append(node as Node3D)
	return result


static func missing_anims(scene_root: Node, rows: Array[Dictionary]) -> PackedStringArray:
	var known := {}
	for node: Node in scene_root.find_children("*", "AnimationPlayer", true, false):
		for anim: StringName in (node as AnimationPlayer).get_animation_list():
			known[String(anim)] = true
	var missing: PackedStringArray = []
	for row: Dictionary in rows:
		for layer: Dictionary in row["layers"]:
			if layer.has("anim") and not known.has(str(layer["anim"])):
				missing.append("%s -> anim %s" % [row["id"], layer["anim"]])
	return missing


static func missing_nodes(scene_root: Node, rows: Array[Dictionary]) -> PackedStringArray:
	var missing: PackedStringArray = []
	for row: Dictionary in rows:
		if scene_root.get_node_or_null(NodePath(str(row["node"]))) is not Node3D:
			missing.append("%s -> %s" % [row["id"], row["node"]])
		elif row.has("also") and match_nodes(scene_root, str(row["also"])).is_empty():
			missing.append("%s -> also %s" % [row["id"], row["also"]])
	return missing
