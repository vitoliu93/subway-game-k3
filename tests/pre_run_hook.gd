extends GutHookScript
## 整轮测试前执行：触点日志和事件日志改写测试专用文件，不写进真实日志。

const TEST_LOG := "user://test_touch_log.csv"
const TEST_PLAY_LOG := "user://test_play_log.csv"


func run() -> void:
	TouchLog.default_log_path = TEST_LOG
	TouchLog.clear(TEST_LOG)
	PlayLog.path = TEST_PLAY_LOG
	PlayLog.clear(TEST_PLAY_LOG)
