import { expect, test } from "bun:test";
import { report, render } from "../src/play_report";

const touch = `unix_time,x,y,hit_id,nearest_id,nearest_px,scene,finger,edge_px
${Array.from({ length: 6 }, (_, i) => `${10 + i},1,1,,psd,90,platform,0,${10 + i}`).join("\n")}
16,1,1,psd,psd,0,platform,0,0
17,1,1,psd,psd,0,platform,1,0
18,1,1,,psd,90,platform,0,80
31,1,1,sh_01A05,sh_01A05,0,museum,0,0
32,1,1,sh_01A05,sh_01A05,0,museum,0,0
`;
const play = `unix_time,scene,event,detail
1,,app_start,latency_ms=12.5
2,platform,enter,from=hub
20,platform,home,secs=3.0
20,platform,leave,secs=3.0;to=hub
30,museum,enter,from=hub
30.5,museum,page,page=1
33,museum,leave,secs=3.0;to=hub
40,drive,enter,from=hub
45,drive,throttle_first,secs=5.0
60,drive,dock_open,station=a
230,drive,leave,secs=190;to=hub
240,count,count_answer,value=2;answer=3;right=0;first=1
241,count,count_answer,value=3;answer=3;right=1;first=0
250,match,match_drop,item=train:sh_L01;result=wrong
251,match,match_drop,item=train:sh_L01;result=snap
260,platform,quiz_found,target=signal;taps=5
`;

test("report computes per-scene and per-hotspot signals", () => {
  const r = report(touch, play);
  expect(r.latency_ms).toBe(12.5);
  const psd = r.scenes.platform.hotspots.psd;
  expect([psd.hits, psd.near, psd.sample]).toEqual([2, 6, 8]);
  expect(psd.near_rate).toBe(0.75);
  expect(psd.expand_px).toBe(14);
  expect(r.scenes.platform.second_finger_share).toBeCloseTo(1 / 9);
  expect(r.scenes.platform.home_within_5s).toBe(1);
  expect(r.drive.dock_open).toBe(1);
  expect(r.count["1-3"]).toEqual({ first: 1, right: 0, first_right_share: 0 });
  expect(r.drops.match.snap_share).toBe(0.5);
  expect(r.museum).toEqual({ page_visits: 1, taps_per_page: 2 });
  expect(r.quiz.platform.within_3_share).toBe(0);
  expect(r.flags.some((f) => f.startsWith("platform/psd"))).toBe(true);
  expect(r.flags.some((f) => f.includes("数一数"))).toBe(true);
  expect(render(r)).toContain("| platform | psd | 2 | 6 | 75% | 14 |");
});

test("empty logs give an empty report", () => {
  const r = report("", "");
  expect(r.flags).toEqual([]);
  expect(render(r)).toContain("- 无");
});

test("sim section flags low offset hit rates and zero drive docks", () => {
  const { renderSim } = require("../src/play_report");
  const text = renderSim({
    errors: [],
    random: { platform: { taps: 200, home_hits: 2, parent_opened: false, stuck: false } },
    offset: { platform: { psd: { hit_30: 0.44, hit_50: 0.4, low: true }, gate: { hit_30: 1, hit_50: 0.9, low: false } } },
    drive: { full: { dock_open: 0, overshoot: 9 }, pulse: { dock_open: 0, overshoot: 9 }, release_on_announce: { dock_open: 0, overshoot: 9 }, brake_on_announce: { dock_open: 0, overshoot: 9 } },
    wrong: { count: { ok: true, note: "" } },
  });
  expect(text).toContain("点击区外扩：platform/psd 偏 30 像素命中率 44%");
  expect(text).not.toContain("platform/gate 偏");
  expect(text).toContain("做「驾驶辅助停站」");
});
