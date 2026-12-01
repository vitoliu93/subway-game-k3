class_name DrivePhysics
extends RefCounted
## 推杆档位到速度。档位 -1..1：正数加速，负数刹车，死区里惰行慢慢减速。速度夹在 0 到 MAX_SPEED，车不倒退。

const MAX_SPEED := 7.0
const ACCEL := 1.8
const BRAKE := 3.5
const COAST := 0.35
const DEAD_ZONE := 0.1
## 辅助停站时车速太慢就加到这么快，不停在半路。
const ASSIST_CRUISE := 4.0
## 辅助刹车最多比拉满再重一半：孩子在离站很近时才松手，也尽量停得住。
const ASSIST_BRAKE := BRAKE * 1.5


static func accel(notch: float, speed: float) -> float:
	var n := clampf(notch, -1.0, 1.0)
	if absf(n) < DEAD_ZONE:
		return -COAST if speed > 0.0 else 0.0
	if n > 0.0:
		return ACCEL * n if speed < MAX_SPEED else 0.0
	return BRAKE * n if speed > 0.0 else 0.0


static func next_speed(speed: float, notch: float, delta: float) -> float:
	return clampf(speed + accel(notch, speed) * delta, 0.0, MAX_SPEED)


## 辅助停站：离停车位 dist 米时，从现在起匀减速，正好停在停车位（减速度 v² / 2d，最多 ASSIST_BRAKE）。
## 太慢、离得还远（匀减速用不到拉满的一半）就按推满的加速度加到 ASSIST_CRUISE，不会停在半路。
## 开过了停车位（dist ≤ 0）就一直刹到停，交给吸附拉回来。
static func assist_speed(speed: float, dist: float, delta: float) -> float:
	if dist <= 0.0:
		return maxf(0.0, speed - ASSIST_BRAKE * delta)
	var need := speed * speed / (2.0 * dist)
	if speed < ASSIST_CRUISE and need < BRAKE * 0.5:
		return minf(ASSIST_CRUISE, speed + ACCEL * delta)
	return maxf(0.0, speed - minf(need, ASSIST_BRAKE) * delta)
