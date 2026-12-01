# 录音清单

本文件由 `cd scripts-ts && bun run record-list` 生成，内容和 `record-sheet` 一样。台词改了以后重新生成，不要手改。两个人分开录：提示人 `guide`、点读人 `reader`。前半是第一批（`--batch first`），后半是全部（`--batch all`，第一批排在最前面）。已登记在 `content/recordings.json` 的句子不在清单里。

## 怎么录

1. 一个人一次录一整条：按清单从第 1 句念到最后一句，中间不停录。
2. 两句之间停至少 0.8 秒，一句话中间不要停这么久。念错了就整条重录：切分工具按停顿数段，多一段少一段都不写文件。
3. 找安静的房间，手机离嘴 20–30 厘米，用孩子听得清的语速。
4. 录好的文件放到电脑上，先试切，不写文件：

   ```
   cd scripts-ts
   bun run split-take <录音文件> --who guide --batch first --dry-run
   ```

   它会列出每一段对应哪句台词。段数和清单对不上就不写，按提示重录或调整停顿。
5. 对上了，去掉 `--dry-run` 再跑一次。工具按清单顺序写进同名 Ogg，登记到 `content/recordings.json`。之后 `gen-audio --force` 也不会覆盖它们。
6. 跑 `tools/check.sh`，确认校验通过。

第一批包含所有新玩法的台词：洗车 8 句、坐地铁 6 句、驾驶辅助停站 2 句。

## 第一批（--batch first）

### 提示人 guide，38 句

录入口、模式、提示、夸奖和各玩法流程里的话。

| 序号 | 台词 | 语音 id |
|---|---|---|
| 1 | 去站台 | `go_platform` |
| 2 | 拆开列车看看 | `go_train_explode` |
| 3 | 看好多地铁 | `go_museum` |
| 4 | 我来开地铁 | `go_drive` |
| 5 | 给列车洗澡 | `go_wash` |
| 6 | 我们来找一找 | `mode_quiz` |
| 7 | 随便点点吧 | `mode_explore` |
| 8 | 找到啦！ | `quiz_found_1` |
| 9 | 对啦，真棒！ | `quiz_found_2` |
| 10 | 就是它！ | `quiz_found_3` |
| 11 | 我们来开地铁 | `mode_task` |
| 12 | 先关上车门 | `task_close_doors` |
| 13 | 点车头，发车啦 | `task_depart` |
| 14 | 点站牌，车进站 | `task_arrive` |
| 15 | 车到啦，开车门 | `task_open_doors` |
| 16 | 完成啦，真棒！ | `task_done` |
| 17 | 我来坐地铁 | `mode_ride` |
| 18 | 先刷卡进站 | `ride_gate` |
| 19 | 站到黄线后面 | `ride_line` |
| 20 | 车来啦，开车门 | `ride_door` |
| 21 | 先下后上 | `ride_board` |
| 22 | 坐上地铁啦 | `ride_done` |
| 23 | 可以开车了 | `drive_go` |
| 24 | 前方到站上海火车站 | `drive_next_shanghai_station` |
| 25 | 上海火车站到了 | `drive_arrive_shanghai_station` |
| 26 | 前方到站人民广场 | `drive_next_people_square` |
| 27 | 人民广场站到了 | `drive_arrive_people_square` |
| 28 | 前方到站徐家汇 | `drive_next_xujiahui` |
| 29 | 徐家汇站到了 | `drive_arrive_xujiahui` |
| 30 | 往上推，开车啦 | `drive_hint_push` |
| 31 | 松手，车就停 | `drive_hint_release` |
| 32 | 列车脏啦，擦一擦 | `wash_start` |
| 33 | 洗干净啦，出发 | `wash_done` |
| 34 | 车头干净啦 | `wash_clean_train_head` |
| 35 | 车窗干净啦 | `wash_clean_window` |
| 36 | 车门干净啦 | `wash_clean_door` |
| 37 | 腰带干净啦 | `wash_clean_belt` |
| 38 | 车轮干净啦 | `wash_clean_wheel` |

### 点读人 reader，30 句

录热点各层、车名、车的线路和颜色、站牌、线路图站名、块名。

| 序号 | 台词 | 语音 id |
|---|---|---|
| 1 | 屏蔽门 | `psd_1` |
| 2 | 屏蔽门保护我们 | `psd_3` |
| 3 | 站牌 | `station_sign_1` |
| 4 | 看颜色认线路 | `station_sign_3` |
| 5 | 闸机 | `gate_1` |
| 6 | 刷卡才能进站 | `gate_3` |
| 7 | 自动扶梯 | `escalator_1` |
| 8 | 站稳扶好扶手 | `escalator_3` |
| 9 | 乘客 | `passenger_1` |
| 10 | 先下车再上车 | `passenger_3` |
| 11 | 车头 | `train_head_1` |
| 12 | 车头开在最前面 | `train_head_3` |
| 13 | 车门 | `door_1` |
| 14 | 等车停稳再上车 | `door_3` |
| 15 | 车轮 | `wheel_1` |
| 16 | 车轮在铁轨上跑 | `wheel_3` |
| 17 | 车灯 | `headlight_1` |
| 18 | 车灯照亮隧道 | `headlight_3` |
| 19 | 司机 | `driver_1` |
| 20 | 司机在开地铁 | `driver_3` |
| 21 | 1号线列车，胖头鱼 | `museum_name_sh_01A05` |
| 22 | 2号线列车，绿灯侠 | `museum_name_sh_02A05` |
| 23 | 这是3号线列车 | `museum_name_sh_03A01` |
| 24 | 这是4号线列车 | `museum_name_sh_04A01` |
| 25 | 这是7号线列车 | `museum_name_sh_07A01` |
| 26 | 这是8号线列车 | `museum_name_sh_08C01` |
| 27 | 这是9号线列车 | `museum_name_sh_09A02` |
| 28 | 这是10号线列车 | `museum_name_sh_10A01` |
| 29 | 14号线列车，高达 | `museum_name_sh_14A01` |
| 30 | 这是15号线列车 | `museum_name_sh_15A01` |

## 全部（--batch all）

### 提示人 guide，166 句

录入口、模式、提示、夸奖和各玩法流程里的话。

| 序号 | 台词 | 语音 id |
|---|---|---|
| 1 | 去站台 | `go_platform` |
| 2 | 拆开列车看看 | `go_train_explode` |
| 3 | 看好多地铁 | `go_museum` |
| 4 | 我来开地铁 | `go_drive` |
| 5 | 给列车洗澡 | `go_wash` |
| 6 | 我们来找一找 | `mode_quiz` |
| 7 | 随便点点吧 | `mode_explore` |
| 8 | 找到啦！ | `quiz_found_1` |
| 9 | 对啦，真棒！ | `quiz_found_2` |
| 10 | 就是它！ | `quiz_found_3` |
| 11 | 我们来开地铁 | `mode_task` |
| 12 | 先关上车门 | `task_close_doors` |
| 13 | 点车头，发车啦 | `task_depart` |
| 14 | 点站牌，车进站 | `task_arrive` |
| 15 | 车到啦，开车门 | `task_open_doors` |
| 16 | 完成啦，真棒！ | `task_done` |
| 17 | 我来坐地铁 | `mode_ride` |
| 18 | 先刷卡进站 | `ride_gate` |
| 19 | 站到黄线后面 | `ride_line` |
| 20 | 车来啦，开车门 | `ride_door` |
| 21 | 先下后上 | `ride_board` |
| 22 | 坐上地铁啦 | `ride_done` |
| 23 | 可以开车了 | `drive_go` |
| 24 | 前方到站上海火车站 | `drive_next_shanghai_station` |
| 25 | 上海火车站到了 | `drive_arrive_shanghai_station` |
| 26 | 前方到站人民广场 | `drive_next_people_square` |
| 27 | 人民广场站到了 | `drive_arrive_people_square` |
| 28 | 前方到站徐家汇 | `drive_next_xujiahui` |
| 29 | 徐家汇站到了 | `drive_arrive_xujiahui` |
| 30 | 往上推，开车啦 | `drive_hint_push` |
| 31 | 松手，车就停 | `drive_hint_release` |
| 32 | 列车脏啦，擦一擦 | `wash_start` |
| 33 | 洗干净啦，出发 | `wash_done` |
| 34 | 车头干净啦 | `wash_clean_train_head` |
| 35 | 车窗干净啦 | `wash_clean_window` |
| 36 | 车门干净啦 | `wash_clean_door` |
| 37 | 腰带干净啦 | `wash_clean_belt` |
| 38 | 车轮干净啦 | `wash_clean_wheel` |
| 39 | 车头在哪里？ | `quiz_train_head` |
| 40 | 受电弓在哪里？ | `quiz_pantograph` |
| 41 | 车门在哪里？ | `quiz_door` |
| 42 | 车轮在哪里？ | `quiz_wheel` |
| 43 | 车灯在哪里？ | `quiz_headlight` |
| 44 | 司机在哪里？ | `quiz_driver` |
| 45 | 驾驶室在哪里？ | `quiz_cab` |
| 46 | 车窗在哪里？ | `quiz_window` |
| 47 | 彩色腰带在哪里？ | `quiz_belt` |
| 48 | 空调在哪里？ | `quiz_aircon` |
| 49 | 车钩在哪里？ | `quiz_coupler` |
| 50 | 转向架在哪里？ | `quiz_bogie` |
| 51 | 屏蔽门在哪里？ | `quiz_psd` |
| 52 | 安全线在哪里？ | `quiz_safety_line` |
| 53 | 信号灯在哪里？ | `quiz_signal` |
| 54 | 站牌在哪里？ | `quiz_station_sign` |
| 55 | 闸机在哪里？ | `quiz_gate` |
| 56 | 自动扶梯在哪里？ | `quiz_escalator` |
| 57 | 乘客在哪里？ | `quiz_passenger` |
| 58 | 站务员在哪里？ | `quiz_staff` |
| 59 | 红色1号线来啦 | `arrive_sh_L1` |
| 60 | 绿色2号线来啦 | `arrive_sh_L2` |
| 61 | 黄色3号线来啦 | `arrive_sh_L3` |
| 62 | 深紫色4号线来啦 | `arrive_sh_L4` |
| 63 | 橙色7号线来啦 | `arrive_sh_L7` |
| 64 | 蓝色8号线来啦 | `arrive_sh_L8` |
| 65 | 淡蓝色9号线来啦 | `arrive_sh_L9` |
| 66 | 淡紫色10号线来啦 | `arrive_sh_L10` |
| 67 | 橄榄绿色14号线来啦 | `arrive_sh_L14` |
| 68 | 香槟金色15号线来啦 | `arrive_sh_L15` |
| 69 | 1号线是哪辆？ | `museum_quiz_sh_L1` |
| 70 | 2号线是哪辆？ | `museum_quiz_sh_L2` |
| 71 | 3号线是哪辆？ | `museum_quiz_sh_L3` |
| 72 | 4号线是哪辆？ | `museum_quiz_sh_L4` |
| 73 | 5号线是哪辆？ | `museum_quiz_sh_L5` |
| 74 | 6号线是哪辆？ | `museum_quiz_sh_L6` |
| 75 | 7号线是哪辆？ | `museum_quiz_sh_L7` |
| 76 | 8号线是哪辆？ | `museum_quiz_sh_L8` |
| 77 | 9号线是哪辆？ | `museum_quiz_sh_L9` |
| 78 | 10号线是哪辆？ | `museum_quiz_sh_L10` |
| 79 | 11号线是哪辆？ | `museum_quiz_sh_L11` |
| 80 | 12号线是哪辆？ | `museum_quiz_sh_L12` |
| 81 | 13号线是哪辆？ | `museum_quiz_sh_L13` |
| 82 | 14号线是哪辆？ | `museum_quiz_sh_L14` |
| 83 | 15号线是哪辆？ | `museum_quiz_sh_L15` |
| 84 | 16号线是哪辆？ | `museum_quiz_sh_L16` |
| 85 | 17号线是哪辆？ | `museum_quiz_sh_L17` |
| 86 | 18号线是哪辆？ | `museum_quiz_sh_L18` |
| 87 | 浦江线是哪辆？ | `museum_quiz_sh_LPJ` |
| 88 | 数一数乘客 | `go_count` |
| 89 | 1 | `count_1` |
| 90 | 2 | `count_2` |
| 91 | 3 | `count_3` |
| 92 | 4 | `count_4` |
| 93 | 5 | `count_5` |
| 94 | 6 | `count_6` |
| 95 | 7 | `count_7` |
| 96 | 8 | `count_8` |
| 97 | 9 | `count_9` |
| 98 | 10 | `count_10` |
| 99 | 对啦，1个人 | `count_right_1` |
| 100 | 对啦，两个人 | `count_right_2` |
| 101 | 对啦，3个人 | `count_right_3` |
| 102 | 对啦，4个人 | `count_right_4` |
| 103 | 对啦，5个人 | `count_right_5` |
| 104 | 对啦，6个人 | `count_right_6` |
| 105 | 对啦，7个人 | `count_right_7` |
| 106 | 对啦，8个人 | `count_right_8` |
| 107 | 对啦，9个人 | `count_right_9` |
| 108 | 对啦，10个人 | `count_right_10` |
| 109 | 上车了几个人？ | `count_ask` |
| 110 | 我们再数一数 | `count_again` |
| 111 | 点一点，请上车 | `count_board` |
| 112 | 有人下车啦 | `count_off` |
| 113 | 车头找号码 | `go_match` |
| 114 | 把车头拖到牌子上 | `match_start` |
| 115 | 全都配对啦 | `match_done` |
| 116 | 对，红色1号线 | `match_right_sh_L1` |
| 117 | 对，绿色2号线 | `match_right_sh_L2` |
| 118 | 对，黄色3号线 | `match_right_sh_L3` |
| 119 | 对，深紫色4号线 | `match_right_sh_L4` |
| 120 | 对，紫红色5号线 | `match_right_sh_L5` |
| 121 | 对，品红色6号线 | `match_right_sh_L6` |
| 122 | 对，橙色7号线 | `match_right_sh_L7` |
| 123 | 对，蓝色8号线 | `match_right_sh_L8` |
| 124 | 对，淡蓝色9号线 | `match_right_sh_L9` |
| 125 | 对，淡紫色10号线 | `match_right_sh_L10` |
| 126 | 对，深棕红色11号线 | `match_right_sh_L11` |
| 127 | 对，深绿色12号线 | `match_right_sh_L12` |
| 128 | 对，粉色13号线 | `match_right_sh_L13` |
| 129 | 对，橄榄绿色14号线 | `match_right_sh_L14` |
| 130 | 对，香槟金色15号线 | `match_right_sh_L15` |
| 131 | 对，水绿色16号线 | `match_right_sh_L16` |
| 132 | 对，浅棕色17号线 | `match_right_sh_L17` |
| 133 | 对，土黄色18号线 | `match_right_sh_L18` |
| 134 | 来拼轨道 | `go_puzzle` |
| 135 | 把轨道拼成圈 | `puzzle_start` |
| 136 | 拼上啦 | `puzzle_snap` |
| 137 | 圈拼好啦，出发 | `puzzle_go` |
| 138 | 转了两圈啦 | `puzzle_done` |
| 139 | 看线路图 | `go_linemap` |
| 140 | 我们去有房子的站 | `linemap_ask_house` |
| 141 | 我们去有大树的站 | `linemap_ask_tree` |
| 142 | 我们去有星星的站 | `linemap_ask_star` |
| 143 | 我们去有高塔的站 | `linemap_ask_tower` |
| 144 | 我们去有船的站 | `linemap_ask_boat` |
| 145 | 我们去有太阳的站 | `linemap_ask_sun` |
| 146 | 我们去有花的站 | `linemap_ask_flower` |
| 147 | 我们坐地铁 | `linemap_mode_route` |
| 148 | 我们搭线路 | `linemap_mode_build` |
| 149 | 在这里换乘 | `linemap_transfer_here` |
| 150 | 换好车啦 | `linemap_transfer_done` |
| 151 | 到啦 | `linemap_arrive` |
| 152 | 红灯停 | `linemap_red` |
| 153 | 绿灯行 | `linemap_green` |
| 154 | 红灯停，绿灯行 | `linemap_signal` |
| 155 | 从一站拖到另一站 | `linemap_build_start` |
| 156 | 这是换乘站 | `linemap_build_transfer` |
| 157 | 再搭一条线 | `linemap_build_next` |
| 158 | 线路搭好啦 | `linemap_build_done` |
| 159 | 我们来搭铁路 | `go_sandbox` |
| 160 | 拖轨道，让车开 | `sandbox_start` |
| 161 | 道岔扳过去啦 | `sandbox_switch` |
| 162 | 车在上面 | `sandbox_busy` |
| 163 | 前面没路啦 | `sandbox_dead_end` |
| 164 | 出发啦 | `sandbox_go` |
| 165 | 停车啦 | `sandbox_stop` |
| 166 | 倒车啦 | `sandbox_reverse` |

### 点读人 reader，129 句

录热点各层、车名、车的线路和颜色、站牌、线路图站名、块名。

| 序号 | 台词 | 语音 id |
|---|---|---|
| 1 | 屏蔽门 | `psd_1` |
| 2 | 屏蔽门保护我们 | `psd_3` |
| 3 | 站牌 | `station_sign_1` |
| 4 | 看颜色认线路 | `station_sign_3` |
| 5 | 闸机 | `gate_1` |
| 6 | 刷卡才能进站 | `gate_3` |
| 7 | 自动扶梯 | `escalator_1` |
| 8 | 站稳扶好扶手 | `escalator_3` |
| 9 | 乘客 | `passenger_1` |
| 10 | 先下车再上车 | `passenger_3` |
| 11 | 车头 | `train_head_1` |
| 12 | 车头开在最前面 | `train_head_3` |
| 13 | 车门 | `door_1` |
| 14 | 等车停稳再上车 | `door_3` |
| 15 | 车轮 | `wheel_1` |
| 16 | 车轮在铁轨上跑 | `wheel_3` |
| 17 | 车灯 | `headlight_1` |
| 18 | 车灯照亮隧道 | `headlight_3` |
| 19 | 司机 | `driver_1` |
| 20 | 司机在开地铁 | `driver_3` |
| 21 | 1号线列车，胖头鱼 | `museum_name_sh_01A05` |
| 22 | 2号线列车，绿灯侠 | `museum_name_sh_02A05` |
| 23 | 这是3号线列车 | `museum_name_sh_03A01` |
| 24 | 这是4号线列车 | `museum_name_sh_04A01` |
| 25 | 这是7号线列车 | `museum_name_sh_07A01` |
| 26 | 这是8号线列车 | `museum_name_sh_08C01` |
| 27 | 这是9号线列车 | `museum_name_sh_09A02` |
| 28 | 这是10号线列车 | `museum_name_sh_10A01` |
| 29 | 14号线列车，高达 | `museum_name_sh_14A01` |
| 30 | 这是15号线列车 | `museum_name_sh_15A01` |
| 31 | 受电弓 | `pantograph_1` |
| 32 | 它从电线上取电 | `pantograph_3` |
| 33 | 你好呀 | `driver_2` |
| 34 | 驾驶室 | `cab_1` |
| 35 | 司机在这里开车 | `cab_3` |
| 36 | 车窗 | `window_1` |
| 37 | 从车窗看风景 | `window_3` |
| 38 | 彩色腰带 | `belt_1` |
| 39 | 颜色告诉你几号线 | `belt_3` |
| 40 | 空调 | `aircon_1` |
| 41 | 空调吹出凉风 | `aircon_3` |
| 42 | 车钩 | `coupler_1` |
| 43 | 车钩连起车厢 | `coupler_3` |
| 44 | 转向架 | `bogie_1` |
| 45 | 它帮列车转弯 | `bogie_3` |
| 46 | 安全线 | `safety_line_1` |
| 47 | 站在黄线后面 | `safety_line_3` |
| 48 | 信号灯 | `signal_1` |
| 49 | 绿灯亮了才能走 | `signal_3` |
| 50 | 你好 | `passenger_2` |
| 51 | 站务员 | `staff_1` |
| 52 | 有事找站务员 | `staff_3` |
| 53 | 这是红色1号线 | `sign_sh_L1` |
| 54 | 这是绿色2号线 | `sign_sh_L2` |
| 55 | 这是黄色3号线 | `sign_sh_L3` |
| 56 | 这是深紫色4号线 | `sign_sh_L4` |
| 57 | 这是橙色7号线 | `sign_sh_L7` |
| 58 | 这是蓝色8号线 | `sign_sh_L8` |
| 59 | 这是淡蓝色9号线 | `sign_sh_L9` |
| 60 | 这是淡紫色10号线 | `sign_sh_L10` |
| 61 | 这是橄榄绿色14号线 | `sign_sh_L14` |
| 62 | 这是香槟金色15号线 | `sign_sh_L15` |
| 63 | 这是5号线列车 | `museum_name_sh_05C01` |
| 64 | 这是6号线列车 | `museum_name_sh_06C01` |
| 65 | 这是11号线列车 | `museum_name_sh_11A01` |
| 66 | 这是12号线列车 | `museum_name_sh_12A01` |
| 67 | 这是13号线列车 | `museum_name_sh_13A02` |
| 68 | 这是16号线列车 | `museum_name_sh_16A01` |
| 69 | 17号线列车，西柚 | `museum_name_sh_17A01` |
| 70 | 18号线列车，闪电侠 | `museum_name_sh_18A01` |
| 71 | 这是浦江线列车 | `museum_name_sh_PJ01` |
| 72 | 它在1号线上跑 | `museum_line_sh_L1` |
| 73 | 它是红色的 | `museum_color_sh_L1` |
| 74 | 它在2号线上跑 | `museum_line_sh_L2` |
| 75 | 它是绿色的 | `museum_color_sh_L2` |
| 76 | 它在3号线上跑 | `museum_line_sh_L3` |
| 77 | 它是黄色的 | `museum_color_sh_L3` |
| 78 | 它在4号线上跑 | `museum_line_sh_L4` |
| 79 | 它是深紫色的 | `museum_color_sh_L4` |
| 80 | 它在7号线上跑 | `museum_line_sh_L7` |
| 81 | 它是橙色的 | `museum_color_sh_L7` |
| 82 | 它在8号线上跑 | `museum_line_sh_L8` |
| 83 | 它是蓝色的 | `museum_color_sh_L8` |
| 84 | 它在9号线上跑 | `museum_line_sh_L9` |
| 85 | 它是淡蓝色的 | `museum_color_sh_L9` |
| 86 | 它在10号线上跑 | `museum_line_sh_L10` |
| 87 | 它是淡紫色的 | `museum_color_sh_L10` |
| 88 | 它在14号线上跑 | `museum_line_sh_L14` |
| 89 | 它是橄榄绿色的 | `museum_color_sh_L14` |
| 90 | 它在15号线上跑 | `museum_line_sh_L15` |
| 91 | 它是香槟金色的 | `museum_color_sh_L15` |
| 92 | 它在5号线上跑 | `museum_line_sh_L5` |
| 93 | 它是紫红色的 | `museum_color_sh_L5` |
| 94 | 它在6号线上跑 | `museum_line_sh_L6` |
| 95 | 它是品红色的 | `museum_color_sh_L6` |
| 96 | 它在11号线上跑 | `museum_line_sh_L11` |
| 97 | 它是深棕红色的 | `museum_color_sh_L11` |
| 98 | 它在12号线上跑 | `museum_line_sh_L12` |
| 99 | 它是深绿色的 | `museum_color_sh_L12` |
| 100 | 它在13号线上跑 | `museum_line_sh_L13` |
| 101 | 它是粉色的 | `museum_color_sh_L13` |
| 102 | 它在16号线上跑 | `museum_line_sh_L16` |
| 103 | 它是水绿色的 | `museum_color_sh_L16` |
| 104 | 它在17号线上跑 | `museum_line_sh_L17` |
| 105 | 它是浅棕色的 | `museum_color_sh_L17` |
| 106 | 它在18号线上跑 | `museum_line_sh_L18` |
| 107 | 它是土黄色的 | `museum_color_sh_L18` |
| 108 | 它在浦江线上跑 | `museum_line_sh_LPJ` |
| 109 | 它是灰色的 | `museum_color_sh_LPJ` |
| 110 | 这是紫红色5号线 | `sign_sh_L5` |
| 111 | 这是品红色6号线 | `sign_sh_L6` |
| 112 | 这是深棕红色11号线 | `sign_sh_L11` |
| 113 | 这是深绿色12号线 | `sign_sh_L12` |
| 114 | 这是粉色13号线 | `sign_sh_L13` |
| 115 | 这是水绿色16号线 | `sign_sh_L16` |
| 116 | 这是浅棕色17号线 | `sign_sh_L17` |
| 117 | 这是土黄色18号线 | `sign_sh_L18` |
| 118 | 这是直道 | `piece_straight` |
| 119 | 这是弯道 | `piece_curve` |
| 120 | 这是大弯道 | `piece_uturn` |
| 121 | 小屋站 | `linemap_name_house` |
| 122 | 大树站 | `linemap_name_tree` |
| 123 | 星星站 | `linemap_name_star` |
| 124 | 高塔站 | `linemap_name_tower` |
| 125 | 轮船站 | `linemap_name_boat` |
| 126 | 太阳站 | `linemap_name_sun` |
| 127 | 花朵站 | `linemap_name_flower` |
| 128 | 道岔 | `piece_switch` |
| 129 | 车库 | `piece_garage` |
