class_name HotspotCursor
extends RefCounted
## 层级轮换：连点同一热点进入下一层，最后一层后回到第一层；换热点或点空白归零。

var current_id := ""
var layer := -1


func advance(id: String, layer_count: int) -> int:
	if id == current_id and layer_count > 0:
		layer = (layer + 1) % layer_count
	else:
		current_id = id
		layer = 0
	return layer


func reset() -> void:
	current_id = ""
	layer = -1
