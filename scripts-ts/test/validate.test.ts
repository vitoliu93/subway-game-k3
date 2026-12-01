import { expect, test } from "bun:test";
import { copyFileSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";
import { Hotspot } from "../src/schema";
import { pieceProblems } from "../src/track";

type Shape = Parameters<typeof pieceProblems>[0];
import { validate } from "../src/validate";

const root = resolve(import.meta.dir, "../..");

test("shipped content is clean", () => {
  expect(validate(join(root, "content"), join(root, "assets"))).toEqual([]);
});

test("fixture passes schema and reports every missing asset", () => {
  const errors = validate(join(root, "tests/fixtures/content"), join(root, "tests/fixtures/no_assets"));
  expect(errors).toHaveLength(7);
  expect(errors.every((e) => e.startsWith("missing asset"))).toBe(true);
});

test("hotspot needs exactly one of scene or set", () => {
  const base = { id: "h", node: "A", name_zh: "部件", layers: [{ anim: "a" }, { anim: "b" }] };
  expect(Hotspot.safeParse({ ...base, scene: "platform" }).success).toBe(true);
  expect(Hotspot.safeParse({ ...base, set: "metro_a_type" }).success).toBe(true);
  expect(Hotspot.safeParse({ ...base, scene: "platform", set: "metro_a_type" }).success).toBe(false);
  expect(Hotspot.safeParse(base).success).toBe(false);
});

test("museum needs three voice lines per vehicle", () => {
  const dir = mkdtempSync(join(tmpdir(), "museum-"));
  for (const f of ["lines.json", "vehicles.json", "hotspots.json", "scenes.json", "track_pieces.json", "puzzles.json", "linemap.json"]) copyFileSync(join(root, "content", f), join(dir, f));
  const voices = JSON.parse(readFileSync(join(root, "content/voice_lines.json"), "utf8")).filter((v: { id: string }) => v.id !== "museum_color_sh_L1");
  writeFileSync(join(dir, "voice_lines.json"), JSON.stringify(voices));
  expect(validate(dir, join(root, "assets"))).toEqual(["voice_lines.json: vehicle sh_01A05 needs voice line museum_color_sh_L1"]);
  rmSync(dir, { recursive: true });
});

test("drive stations need arrival voice lines and drive_go", () => {
  const dir = mkdtempSync(join(tmpdir(), "drive-"));
  for (const f of ["lines.json", "vehicles.json", "hotspots.json", "scenes.json", "track_pieces.json", "puzzles.json", "linemap.json"]) copyFileSync(join(root, "content", f), join(dir, f));
  const drop = new Set(["drive_arrive_xujiahui", "drive_go"]);
  const voices = JSON.parse(readFileSync(join(root, "content/voice_lines.json"), "utf8")).filter((v: { id: string }) => !drop.has(v.id));
  writeFileSync(join(dir, "voice_lines.json"), JSON.stringify(voices));
  expect(validate(dir, join(root, "assets"))).toEqual([
    "voice_lines.json: station xujiahui needs voice line drive_arrive_xujiahui",
    "voice_lines.json: scene drive needs voice line drive_go",
  ]);
  rmSync(dir, { recursive: true });
});

test("quiz scenes need six questions, task steps need own hotspots and voice lines", () => {
  const dir = mkdtempSync(join(tmpdir(), "quiz-"));
  for (const f of ["lines.json", "vehicles.json", "voice_lines.json", "track_pieces.json", "puzzles.json", "linemap.json"]) copyFileSync(join(root, "content", f), join(dir, f));
  const hotspots = JSON.parse(readFileSync(join(root, "content/hotspots.json"), "utf8")).map((h: { set?: string; quiz?: unknown }) => {
    if (h.set) delete h.quiz;
    return h;
  });
  writeFileSync(join(dir, "hotspots.json"), JSON.stringify(hotspots));
  const scenes = JSON.parse(readFileSync(join(root, "content/scenes.json"), "utf8"));
  const platform = scenes.find((s: { id: string }) => s.id === "platform");
  platform.tasks[0].steps[0] = { hotspot: "cab", action: "close_doors", voice: "no_such_voice" };
  writeFileSync(join(dir, "scenes.json"), JSON.stringify(scenes));
  expect(validate(dir, join(root, "assets"))).toEqual([
    "scenes.json platform: task task hotspot cab is not in this scene",
    "scenes.json platform: task task needs voice line no_such_voice",
    "scenes.json train_explode: quiz needs at least 6 hotspots with quiz, has 0",
  ]);
  rmSync(dir, { recursive: true });
});

test("hotspot_also keys must be hotspots of the scene", () => {
  const dir = mkdtempSync(join(tmpdir(), "also-"));
  for (const f of ["lines.json", "vehicles.json", "hotspots.json", "voice_lines.json", "track_pieces.json", "puzzles.json", "linemap.json"]) copyFileSync(join(root, "content", f), join(dir, f));
  const scenes = JSON.parse(readFileSync(join(root, "content/scenes.json"), "utf8"));
  scenes.find((s: { id: string }) => s.id === "platform").hotspot_also = { window: "Train/Car*/Windows" };
  writeFileSync(join(dir, "scenes.json"), JSON.stringify(scenes));
  expect(validate(dir, join(root, "assets"))).toEqual(["scenes.json platform: hotspot_also window is not a hotspot of this scene"]);
  rmSync(dir, { recursive: true });
});

test("count scene needs its voice lines and a sane rounds table", () => {
  const dir = mkdtempSync(join(tmpdir(), "count-"));
  for (const f of ["lines.json", "vehicles.json", "hotspots.json", "track_pieces.json", "puzzles.json", "linemap.json"]) copyFileSync(join(root, "content", f), join(dir, f));
  const voices = JSON.parse(readFileSync(join(root, "content/voice_lines.json"), "utf8")).filter((v: { id: string }) => v.id !== "count_7");
  writeFileSync(join(dir, "voice_lines.json"), JSON.stringify(voices));
  const scenes = JSON.parse(readFileSync(join(root, "content/scenes.json"), "utf8"));
  const count = scenes.find((s: { id: string }) => s.id === "count");
  count.vehicles.push("no_such_train", "sh_PJ01");
  writeFileSync(join(dir, "scenes.json"), JSON.stringify(scenes));
  expect(validate(dir, join(root, "assets"))).toEqual([
    "scenes.json count: unknown vehicle no_such_train",
    "voice_lines.json: scene count needs voice line count_7",
    "scenes.json count: vehicle sh_PJ01 is too short",
  ]);
  count.vehicles.splice(-2);
  count.rounds[0].board = [4, 2];
  writeFileSync(join(dir, "scenes.json"), JSON.stringify(scenes));
  expect(validate(dir, join(root, "assets"))).toContain("scenes.json 5.rounds.0.board: range min > max");
  count.rounds[0].board = [0, 11];
  writeFileSync(join(dir, "scenes.json"), JSON.stringify(scenes));
  expect(validate(dir, join(root, "assets")).length).toBeGreaterThan(0);
  rmSync(dir, { recursive: true });
});

test("match scene needs its voice lines, pick rules and enough v1 lines", () => {
  const dir = mkdtempSync(join(tmpdir(), "match-"));
  for (const f of ["hotspots.json", "track_pieces.json", "puzzles.json", "linemap.json"]) copyFileSync(join(root, "content", f), join(dir, f));
  const drop = new Set(["match_done", "match_right_sh_L12"]);
  const voices = JSON.parse(readFileSync(join(root, "content/voice_lines.json"), "utf8")).filter((v: { id: string }) => !drop.has(v.id));
  writeFileSync(join(dir, "voice_lines.json"), JSON.stringify(voices));
  const vehicles = JSON.parse(readFileSync(join(root, "content/vehicles.json"), "utf8")).map((v: { release: string; line_id: string }) => {
    if (!["sh_L1", "sh_L2"].includes(v.line_id)) v.release = "v2";
    return v;
  });
  writeFileSync(join(dir, "vehicles.json"), JSON.stringify(vehicles));
  copyFileSync(join(root, "content/lines.json"), join(dir, "lines.json"));
  const scenes = JSON.parse(readFileSync(join(root, "content/scenes.json"), "utf8"));
  delete scenes.find((s: { id: string }) => s.id === "match").pick;
  writeFileSync(join(dir, "scenes.json"), JSON.stringify(scenes));
  expect(validate(dir, join(root, "assets"))).toEqual([
    "voice_lines.json: scene match needs voice line match_done",
    "scenes.json match: needs pick",
    "voice_lines.json: vehicle sh_12A01 needs voice line match_right_sh_L12",
    "scenes.json match: v1 has 2 lines to match, needs 3",
  ]);
  rmSync(dir, { recursive: true });
});

test("puzzle levels need known pieces, a covering tray and a closed loop", () => {
  const dir = mkdtempSync(join(tmpdir(), "puzzle-"));
  for (const f of ["lines.json", "vehicles.json", "hotspots.json", "scenes.json", "voice_lines.json", "track_pieces.json", "linemap.json"]) copyFileSync(join(root, "content", f), join(dir, f));
  const puzzles = JSON.parse(readFileSync(join(root, "content/puzzles.json"), "utf8"));
  puzzles[0].slots[1].rot = 2;
  puzzles[1].tray = ["curve", "curve"];
  puzzles[2].tray.push("curve", "curve");
  puzzles[3].tray.push("no_such_piece");
  writeFileSync(join(dir, "puzzles.json"), JSON.stringify(puzzles));
  expect(validate(dir, join(root, "assets"))).toEqual([
    "puzzles.json ring: slots do not form a closed loop",
    "puzzles.json ring_u: tray needs 1 uturn",
    "puzzles.json oval: tray has 2 extra pieces, max 1",
    "puzzles.json ring_plus: unknown piece no_such_piece",
  ]);
  rmSync(dir, { recursive: true });
});

test("linemap needs one transfer station, reachable quests and its voice lines", () => {
  const dir = mkdtempSync(join(tmpdir(), "linemap-"));
  for (const f of ["lines.json", "vehicles.json", "hotspots.json", "scenes.json", "track_pieces.json", "puzzles.json"]) copyFileSync(join(root, "content", f), join(dir, f));
  const voices = JSON.parse(readFileSync(join(root, "content/voice_lines.json"), "utf8")).filter((v: { id: string }) => v.id !== "linemap_red");
  writeFileSync(join(dir, "voice_lines.json"), JSON.stringify(voices));
  const maps = JSON.parse(readFileSync(join(root, "content/linemap.json"), "utf8"));
  const city = maps.find((m: { kind: string }) => m.kind === "route");
  const green = city.lines[1];
  green.stations = green.stations.filter((id: string) => id !== "star");
  green.line_id = "no_such_line";
  green.signals.push({ section: 5, at: [500, 500] });
  maps.find((m: { kind: string }) => m.kind === "build").pens[0] = "nope";
  writeFileSync(join(dir, "linemap.json"), JSON.stringify(maps));
  expect(validate(dir, join(root, "assets"))).toEqual([
    "voice_lines.json: scene linemap needs voice line linemap_red",
    "linemap.json city green: unknown line_id no_such_line",
    "linemap.json city green: signal section 2 out of range",
    "linemap.json city green: signal section 5 out of range",
    "linemap.json city: needs exactly 1 transfer station, has 0",
    "linemap.json city quest 0: boat is not reachable from house",
    "linemap.json city quest 1: tower is not reachable from boat",
    "linemap.json city quest 2: sun is not reachable from tower",
    "linemap.json city quest 3: house is not reachable from sun",
    "linemap.json city quest 5: flower is not reachable from tower",
    "linemap.json board: unknown pen line nope",
  ]);
  rmSync(dir, { recursive: true });
});

test("track pieces: a switch has one point in two routes", () => {
  const pieces = JSON.parse(readFileSync(join(root, "content/track_pieces.json"), "utf8"));
  const byId = new Map<string, Shape>(pieces.map((p: Shape & { id: string }) => [p.id, p]));
  for (const p of pieces) expect(pieceProblems(p)).toEqual([]);
  const sw = byId.get("switch_right")!;
  expect(pieceProblems({ ports: sw.ports, routes: [...sw.routes, { ports: [1, 0] }] })).toEqual(["route 0,1 repeats", "port 0 is in 3 routes, max 2"]);
  expect(pieceProblems({ ports: sw.ports, routes: [sw.routes[0]] })).toEqual(["port 2 is in no route"]);
  expect(pieceProblems({ ports: sw.ports, routes: [{ ports: [0, 1] }, { ports: [1, 2] }, { ports: [2, 0] }] })).toEqual(["3 switch points, max 1"]);
});

test("sandbox needs its voice lines, known pieces and a garage on the board", () => {
  const dir = mkdtempSync(join(tmpdir(), "sandbox-"));
  for (const f of ["lines.json", "vehicles.json", "hotspots.json", "track_pieces.json", "puzzles.json", "linemap.json"]) copyFileSync(join(root, "content", f), join(dir, f));
  const voices = JSON.parse(readFileSync(join(root, "content/voice_lines.json"), "utf8")).filter((v: { id: string }) => v.id !== "sandbox_busy");
  writeFileSync(join(dir, "voice_lines.json"), JSON.stringify(voices));
  const scenes = JSON.parse(readFileSync(join(root, "content/scenes.json"), "utf8"));
  const sandbox = scenes.find((s: { id: string }) => s.id === "sandbox");
  sandbox.sandbox.tray.push("no_such_piece");
  sandbox.sandbox.garage.at = [6, 1];
  sandbox.sandbox.vehicle = "no_such_train";
  delete sandbox.sfx.throw;
  writeFileSync(join(dir, "scenes.json"), JSON.stringify(scenes));
  expect(validate(dir, join(root, "assets"))).toEqual([
    "voice_lines.json: scene sandbox needs voice line sandbox_busy",
    "scenes.json sandbox: needs sfx.throw",
    "scenes.json sandbox: unknown tray piece no_such_piece",
    "scenes.json sandbox: unknown vehicle no_such_train",
    "scenes.json sandbox: garage is outside the board",
  ]);
  rmSync(dir, { recursive: true });
});

test("linemap backdrop matches the station pictures", () => {
  const dir = mkdtempSync(join(tmpdir(), "backdrop-"));
  for (const f of ["lines.json", "vehicles.json", "hotspots.json", "scenes.json", "voice_lines.json", "track_pieces.json", "puzzles.json"]) copyFileSync(join(root, "content", f), join(dir, f));
  const maps = JSON.parse(readFileSync(join(root, "content/linemap.json"), "utf8"));
  const route = maps.find((m: { kind: string }) => m.kind === "route");
  route.backdrop.river.points = [[-100, 1200], [1500, 1200]];
  route.backdrop.parks = [[[0, 0], [10, 0], [10, 10]]];
  writeFileSync(join(dir, "linemap.json"), JSON.stringify(maps));
  expect(validate(dir, join(root, "assets"))).toEqual([
    "linemap.json city backdrop: no park near tree station tree",
    "linemap.json city backdrop: river is too far from boat station boat",
    "linemap.json city backdrop: no park near flower station flower",
  ]);
  route.backdrop.river.points = [[0, 270], [1440, 270]];
  writeFileSync(join(dir, "linemap.json"), JSON.stringify(maps));
  expect(validate(dir, join(root, "assets"))).toContain("linemap.json city backdrop: river covers boat station boat");
  rmSync(dir, { recursive: true });
});
