class_name PassengerKit
extends RefCounted
## 数一数用的乘客：站在站台上的整个人，车窗里的半身（头和肩）。脚底或肩底在 y = 0。

const SHIRTS: Array[Color] = [Geo.SHIRT, Geo.LAMP_RED, Geo.LAMP_GREEN, Color("#FF8AD8"), Color("#9B6BFF"), Geo.SAFETY]


static func shirt(index: int) -> Color:
	return SHIRTS[posmod(index, SHIRTS.size())]


static func standing(parent: Node3D, node_name: String, color: Color, pos: Vector3, scale: float) -> Node3D:
	var person := Geo.group(parent, node_name, pos)
	person.scale = Vector3.ONE * scale
	Geo.box(person, "Legs", Vector3(0.3, 0.42, 0.2), Vector3(0.0, 0.21, 0.0), Geo.PANTS)
	Geo.capsule(person, "Body", 0.22, 0.7, Vector3(0.0, 0.72, 0.0), color)
	Geo.sphere(person, "Face", 0.2, Vector3(0.0, 1.27, 0.0), Geo.SKIN)
	Geo.sphere(person, "Hair", 0.205, Vector3(0.0, 1.33, -0.03), Geo.INK, false, 16, 4)
	return person


static func rider(parent: Node3D, node_name: String, color: Color, pos: Vector3) -> Node3D:
	var person := Geo.group(parent, node_name, pos)
	Geo.box(person, "Shoulders", Vector3(0.44, 0.2, 0.2), Vector3(0.0, 0.1, 0.0), color)
	Geo.sphere(person, "Face", 0.16, Vector3(0.0, 0.34, 0.0), Geo.SKIN)
	Geo.sphere(person, "Hair", 0.165, Vector3(0.0, 0.39, -0.03), Geo.INK, false, 16, 4)
	return person
