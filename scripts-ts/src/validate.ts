import { existsSync, readFileSync } from "node:fs";
import { join, resolve } from "node:path";
import { z } from "zod";
import { backdropProblems, route, transfers } from "./linemap";
import { RECORDINGS_FILE, speech } from "./recording";
import { cellsOf, isClosedLoop, pieceProblems } from "./track";
import { WASH_SCENE, WASH_SET, WASH_SFX, WASH_SPOTS, washVoiceIds, SANDBOX_SCENE, SANDBOX_SFX, sandboxVoiceIds, Linemap, LINEMAP_SCENE, LINEMAP_SFX, linemapStationVoiceIds, linemapVoiceIds, MAX_EXTRA, Puzzle, PUZZLE_SCENE, PUZZLE_SFX, puzzleVoiceIds, TrackPiece, COUNT_SCENE, countVoiceIds, MATCH_PAIRS, MATCH_SCENE, matchLineVoiceIds, matchVoiceIds, DRIVE_GO_VOICE, DRIVE_ASSIST_VOICES, Hotspot, hubVoiceId, stationVoiceIds, Line, lineVoiceIds, MIN_QUIZ, modeVoiceIds, MUSEUM_SCENE, museumQuizVoiceId, museumVoiceIds, Recording, Scene, Vehicle, VoiceLine } from "./schema";

function readTable<T extends z.ZodType>(dir: string, file: string, schema: T, errors: string[], optional = false): z.infer<T>[] {
  const path = join(dir, file);
  if (!existsSync(path)) {
    if (optional) return [];
    errors.push(`missing file: ${path}`);
    return [];
  }
  let raw: unknown;
  try {
    raw = JSON.parse(readFileSync(path, "utf8"));
  } catch (e) {
    errors.push(`${file}: invalid JSON (${(e as Error).message})`);
    return [];
  }
  const parsed = z.array(schema).safeParse(raw);
  if (!parsed.success) {
    for (const issue of parsed.error.issues) errors.push(`${file} ${issue.path.join(".")}: ${issue.message}`);
    return [];
  }
  const seen = new Set<string>();
  for (const row of parsed.data as { id?: string }[]) {
    if (row.id === undefined) continue;
    if (seen.has(row.id)) errors.push(`${file}: duplicate id ${row.id}`);
    seen.add(row.id);
  }
  return parsed.data;
}

export function validate(contentDir: string, assetsDir: string): string[] {
  const errors: string[] = [];
  const lines = readTable(contentDir, "lines.json", Line, errors);
  const vehicles = readTable(contentDir, "vehicles.json", Vehicle, errors);
  const hotspots = readTable(contentDir, "hotspots.json", Hotspot, errors);
  const scenes = readTable(contentDir, "scenes.json", Scene, errors);
  const voiceLines = readTable(contentDir, "voice_lines.json", VoiceLine, errors);
  // 轨道块和拼轨关卡可以没有；有 puzzle 场景时必须有。
  const pieces = readTable(contentDir, "track_pieces.json", TrackPiece, errors, true);
  const puzzles = readTable(contentDir, "puzzles.json", Puzzle, errors, true);
  const linemaps = readTable(contentDir, "linemap.json", Linemap, errors, true);
  const recordings = readTable(contentDir, RECORDINGS_FILE, Recording, errors, true);

  const lineIds = new Set(lines.map((l) => l.id));
  const assets: [string, string][] = [];
  for (const v of vehicles) {
    if (!lineIds.has(v.line_id)) errors.push(`vehicles.json ${v.id}: unknown line_id ${v.line_id}`);
    if (v.model) assets.push([v.id, v.model]);
  }
  const sceneIds = new Set(scenes.map((s) => s.id));
  const vehicleIds = new Set(vehicles.map((v) => v.id));
  for (const s of scenes) {
    if (s.vehicle_id && !vehicleIds.has(s.vehicle_id)) errors.push(`scenes.json ${s.id}: unknown vehicle_id ${s.vehicle_id}`);
  }
  for (const s of scenes) {
    for (const id of s.vehicles ?? []) if (!vehicleIds.has(id)) errors.push(`scenes.json ${s.id}: unknown vehicle ${id}`);
  }
  for (const s of scenes) for (const m of [...s.miss_sfx, ...Object.values(s.sfx ?? {})]) assets.push([s.id, m]);
  const hotspotSets = new Set(vehicles.map((v) => v.hotspot_set));
  const voiceIds = new Set(voiceLines.map((v) => v.id));
  for (const s of scenes) {
    if (s.hub_icon && !voiceIds.has(hubVoiceId(s.id))) errors.push(`scenes.json ${s.id}: hub entry needs voice line ${hubVoiceId(s.id)}`);
  }
  // 带车的场景会轮换同一版本的全部车型，每条线路都要有进站播报和站牌台词。
  const rotatingReleases = new Set(scenes.filter((s) => s.vehicle_id).map((s) => s.release));
  const rotatingLines = new Set(vehicles.filter((v) => rotatingReleases.has(v.release)).map((v) => v.line_id));
  for (const lineId of rotatingLines) {
    for (const id of lineVoiceIds(lineId)) if (!voiceIds.has(id)) errors.push(`voice_lines.json: line ${lineId} needs voice line ${id}`);
  }
  // 图鉴展出全部车型，每辆车都要有三层台词。
  if (sceneIds.has(MUSEUM_SCENE)) {
    for (const v of vehicles) {
      for (const id of museumVoiceIds(v.id, v.line_id)) if (!voiceIds.has(id)) errors.push(`voice_lines.json: vehicle ${v.id} needs voice line ${id}`);
    }
  }
  for (const s of scenes) {
    if (!s.stations) continue;
    const ids = new Set<string>();
    for (const st of s.stations) {
      if (ids.has(st.id)) errors.push(`scenes.json ${s.id}: duplicate station ${st.id}`);
      ids.add(st.id);
      for (const id of stationVoiceIds(st.id)) if (!voiceIds.has(id)) errors.push(`voice_lines.json: station ${st.id} needs voice line ${id}`);
    }
    if (!voiceIds.has(DRIVE_GO_VOICE)) errors.push(`voice_lines.json: scene ${s.id} needs voice line ${DRIVE_GO_VOICE}`);
    if (s.assist) for (const id of DRIVE_ASSIST_VOICES) if (!voiceIds.has(id)) errors.push(`voice_lines.json: scene ${s.id} assist needs voice line ${id}`);
  }
  // 数一数：数字、答对、提问等台词，难度表和车型表都要有，计数音效要有。
  const count = scenes.find((s) => s.id === COUNT_SCENE);
  if (count) {
    for (const id of countVoiceIds()) if (!voiceIds.has(id)) errors.push(`voice_lines.json: scene ${COUNT_SCENE} needs voice line ${id}`);
    if (!count.rounds) errors.push(`scenes.json ${COUNT_SCENE}: needs rounds`);
    if (!count.vehicles) errors.push(`scenes.json ${COUNT_SCENE}: needs vehicles`);
    // 2 节车要装下 10 个车窗乘客，APM 车厢太短。
    for (const id of count.vehicles ?? []) {
      if (vehicles.find((v) => v.id === id)?.car_type === "APM") errors.push(`scenes.json ${COUNT_SCENE}: vehicle ${id} is too short`);
    }
    if (!count.sfx?.count) errors.push(`scenes.json ${COUNT_SCENE}: needs sfx.count`);
  }
  for (const s of scenes) if (s.ask && s.id !== COUNT_SCENE) errors.push(`scenes.json ${s.id}: ask is only for ${COUNT_SCENE}`);
  // 配对：每条可选线路要有牌子名字和答对台词，每辆可选车型要有名字；V1 范围至少要能挑出一轮。
  const match = scenes.find((s) => s.id === MATCH_SCENE);
  if (match) {
    for (const id of matchVoiceIds()) if (!voiceIds.has(id)) errors.push(`voice_lines.json: scene ${MATCH_SCENE} needs voice line ${id}`);
    if (!match.pick) errors.push(`scenes.json ${MATCH_SCENE}: needs pick`);
    const numbered = new Map(lines.filter((l) => l.number !== null).map((l) => [l.id, l]));
    const pool = vehicles.filter((v) => v.car_type !== "APM" && numbered.has(v.line_id));
    for (const v of pool) {
      for (const id of [`museum_name_${v.id}`, ...matchLineVoiceIds(v.line_id)]) {
        if (!voiceIds.has(id)) errors.push(`voice_lines.json: vehicle ${v.id} needs voice line ${id}`);
      }
    }
    const firstRelease = new Set(pool.filter((v) => v.release === "v1").map((v) => v.line_id));
    if (firstRelease.size < MATCH_PAIRS) errors.push(`scenes.json ${MATCH_SCENE}: v1 has ${firstRelease.size} lines to match, needs ${MATCH_PAIRS}`);
  }
  // 拼轨：块名台词、关卡引用的块存在、托盘盖住空槽且最多多 MAX_EXTRA 块、整圈按端口配对闭合。
  const puzzle = scenes.find((s) => s.id === PUZZLE_SCENE);
  if (puzzle) {
    for (const id of puzzleVoiceIds()) if (!voiceIds.has(id)) errors.push(`voice_lines.json: scene ${PUZZLE_SCENE} needs voice line ${id}`);
    for (const key of PUZZLE_SFX) if (!puzzle.sfx?.[key]) errors.push(`scenes.json ${PUZZLE_SCENE}: needs sfx.${key}`);
    if (pieces.length === 0) errors.push(`track_pieces.json: scene ${PUZZLE_SCENE} needs track pieces`);
    if (puzzles.length === 0) errors.push(`puzzles.json: scene ${PUZZLE_SCENE} needs puzzles`);
  }
  for (const p of pieces) if (!voiceIds.has(p.voice)) errors.push(`track_pieces.json ${p.id}: unknown voice line ${p.voice}`);
  for (const p of pieces) for (const problem of pieceProblems(p)) errors.push(`track_pieces.json ${p.id}: ${problem}`);
  const pieceById = new Map(pieces.map((p) => [p.id, p]));
  // 洗车：车型是 metro 套的非 APM 车，部件热点属于 metro 套，泥点 8–10 块，台词和音效齐全。
  const wash = scenes.find((s) => s.id === WASH_SCENE);
  if (wash) {
    const setup = wash.wash;
    for (const key of WASH_SFX) if (!wash.sfx?.[key]) errors.push(`scenes.json ${WASH_SCENE}: needs sfx.${key}`);
    if (!setup) errors.push(`scenes.json ${WASH_SCENE}: needs wash`);
    else {
      for (const id of washVoiceIds(setup.parts.map((p) => p.hotspot))) if (!voiceIds.has(id)) errors.push(`voice_lines.json: scene ${WASH_SCENE} needs voice line ${id}`);
      for (const id of setup.vehicles) {
        const v = vehicles.find((x) => x.id === id);
        if (!v) errors.push(`scenes.json ${WASH_SCENE}: unknown vehicle ${id}`);
        else if (v.hotspot_set !== WASH_SET || v.car_type === "APM") errors.push(`scenes.json ${WASH_SCENE}: vehicle ${id} is not a ${WASH_SET} car`);
      }
      for (const p of setup.parts) {
        const h = hotspots.find((x) => x.id === p.hotspot);
        if (!h || h.set !== WASH_SET) errors.push(`scenes.json ${WASH_SCENE}: part ${p.hotspot} is not a ${WASH_SET} hotspot`);
      }
      const total = setup.parts.reduce((n, p) => n + p.spots, 0);
      if (total < WASH_SPOTS[0] || total > WASH_SPOTS[1]) errors.push(`scenes.json ${WASH_SCENE}: ${total} spots, want ${WASH_SPOTS[0]}–${WASH_SPOTS[1]}`);
    }
  }
  // 轨道沙盒：台词、音效、托盘块和车库块存在，车库整块在底板里，车型存在。
  const sandbox = scenes.find((s) => s.id === SANDBOX_SCENE);
  if (sandbox) {
    for (const id of sandboxVoiceIds()) if (!voiceIds.has(id)) errors.push(`voice_lines.json: scene ${SANDBOX_SCENE} needs voice line ${id}`);
    for (const key of SANDBOX_SFX) if (!sandbox.sfx?.[key]) errors.push(`scenes.json ${SANDBOX_SCENE}: needs sfx.${key}`);
    const setup = sandbox.sandbox;
    if (!setup) errors.push(`scenes.json ${SANDBOX_SCENE}: needs sandbox`);
    else {
      for (const id of setup.tray) if (!pieceById.has(id)) errors.push(`scenes.json ${SANDBOX_SCENE}: unknown tray piece ${id}`);
      if (new Set(setup.tray).size !== setup.tray.length) errors.push(`scenes.json ${SANDBOX_SCENE}: tray piece repeats`);
      if (!vehicleIds.has(setup.vehicle)) errors.push(`scenes.json ${SANDBOX_SCENE}: unknown vehicle ${setup.vehicle}`);
      const garage = pieceById.get(setup.garage.piece);
      if (!garage) errors.push(`scenes.json ${SANDBOX_SCENE}: unknown garage piece ${setup.garage.piece}`);
      else {
        const [w, h] = setup.board;
        const placed = { piece: garage, at: setup.garage.at, rot: setup.garage.rot };
        const outside = cellsOf(placed).some(([x, y]) => x < 0 || y < 0 || x >= w || y >= h);
        if (outside) errors.push(`scenes.json ${SANDBOX_SCENE}: garage is outside the board`);
      }
    }
  }
  for (const pz of puzzles) {
    const unknown = [...pz.slots.map((s) => s.piece), ...pz.tray].filter((id) => !pieceById.has(id));
    for (const id of unknown) errors.push(`puzzles.json ${pz.id}: unknown piece ${id}`);
    if (unknown.length) continue;
    const need = new Map<string, number>();
    pz.slots.forEach((s, i) => {
      if (i !== pz.fixed) need.set(s.piece, (need.get(s.piece) ?? 0) + 1);
    });
    const have = new Map<string, number>();
    for (const id of pz.tray) have.set(id, (have.get(id) ?? 0) + 1);
    for (const [id, n] of need) if ((have.get(id) ?? 0) < n) errors.push(`puzzles.json ${pz.id}: tray needs ${n} ${id}`);
    const extra = pz.tray.length - (pz.slots.length - 1);
    if (extra > MAX_EXTRA) errors.push(`puzzles.json ${pz.id}: tray has ${extra} extra pieces, max ${MAX_EXTRA}`);
    const placements = [pz.slots[pz.fixed], ...pz.slots.filter((_, i) => i !== pz.fixed)].map((s) => ({ piece: pieceById.get(s.piece)!, at: s.at, rot: s.rot }));
    if (!isClosedLoop(placements)) errors.push(`puzzles.json ${pz.id}: slots do not form a closed loop`);
  }
  // 线路图：有 linemap 场景时要有一张 route 地图和一张 build 站位，线路、站、题目、台词都要对得上。
  const linemap = scenes.find((s) => s.id === LINEMAP_SCENE);
  if (linemap) {
    for (const id of linemapVoiceIds()) if (!voiceIds.has(id)) errors.push(`voice_lines.json: scene ${LINEMAP_SCENE} needs voice line ${id}`);
    for (const key of LINEMAP_SFX) if (!linemap.sfx?.[key]) errors.push(`scenes.json ${LINEMAP_SCENE}: needs sfx.${key}`);
    for (const kind of ["route", "build"]) if (!linemaps.some((m) => m.kind === kind)) errors.push(`linemap.json: scene ${LINEMAP_SCENE} needs a ${kind} row`);
  }
  const routeMaps = new Map(linemaps.flatMap((m) => (m.kind === "route" ? [[m.id, m] as const] : [])));
  for (const m of routeMaps.values()) {
    const where = `linemap.json ${m.id}`;
    const stationIds = new Set<string>();
    for (const st of m.stations) {
      if (stationIds.has(st.id)) errors.push(`${where}: duplicate station ${st.id}`);
      stationIds.add(st.id);
      for (const id of linemapStationVoiceIds(st.id)) if (!voiceIds.has(id)) errors.push(`voice_lines.json: station ${st.id} needs voice line ${id}`);
    }
    const lineKeys = new Set<string>();
    for (const l of m.lines) {
      if (lineKeys.has(l.id)) errors.push(`${where}: duplicate line ${l.id}`);
      lineKeys.add(l.id);
      if (!lineIds.has(l.line_id)) errors.push(`${where} ${l.id}: unknown line_id ${l.line_id}`);
      if (new Set(l.stations).size !== l.stations.length) errors.push(`${where} ${l.id}: station repeats`);
      for (const id of l.stations) if (!stationIds.has(id)) errors.push(`${where} ${l.id}: unknown station ${id}`);
      const sections = new Set<number>();
      for (const sg of l.signals) {
        if (sg.section >= l.stations.length - 1) errors.push(`${where} ${l.id}: signal section ${sg.section} out of range`);
        if (sections.has(sg.section)) errors.push(`${where} ${l.id}: two signals on section ${sg.section}`);
        sections.add(sg.section);
      }
    }
    for (const st of m.stations) if (!m.lines.some((l) => l.stations.includes(st.id))) errors.push(`${where}: station ${st.id} is on no line`);
    const shared = transfers(m);
    if (shared.length !== 1) errors.push(`${where}: needs exactly 1 transfer station, has ${shared.length}`);
    if (m.auto_train) {
      const line = m.lines.find((l) => l.id === m.auto_train!.line);
      if (!line) errors.push(`${where}: auto_train on unknown line ${m.auto_train.line}`);
      else if (m.auto_train.start >= line.stations.length) errors.push(`${where}: auto_train start out of range`);
    }
    m.quests.forEach((q, i) => {
      if (!stationIds.has(q.from) || !stationIds.has(q.to)) errors.push(`${where} quest ${i}: unknown station`);
      else if (q.from === q.to) errors.push(`${where} quest ${i}: from equals to`);
      else if (!route(m, q.from, q.to)) errors.push(`${where} quest ${i}: ${q.to} is not reachable from ${q.from}`);
    });
  }
  for (const m of linemaps) {
    if (m.kind !== "build") continue;
    const where = `linemap.json ${m.id}`;
    const map = routeMaps.get(m.map);
    if (!map) {
      errors.push(`${where}: unknown map ${m.map}`);
      continue;
    }
    const ids = m.stations.map((s) => s.station);
    if (new Set(ids).size !== ids.length) errors.push(`${where}: station repeats`);
    for (const id of ids) if (!map.stations.some((s) => s.id === id)) errors.push(`${where}: unknown station ${id}`);
    for (const id of m.pens) if (!lineIds.has(id)) errors.push(`${where}: unknown pen line ${id}`);
    if (m.stations_per_line > ids.length) errors.push(`${where}: stations_per_line ${m.stations_per_line} > ${ids.length} stations`);
    if (m.backdrop) {
      const placed = m.stations.flatMap((s) => map.stations.filter((r) => r.id === s.station).map((r) => ({ id: r.id, icon: r.icon, at: s.at })));
      for (const problem of backdropProblems(m.backdrop, placed)) errors.push(`${where} backdrop: ${problem}`);
    }
  }
  for (const m of routeMaps.values()) {
    if (m.backdrop) for (const problem of backdropProblems(m.backdrop, m.stations)) errors.push(`linemap.json ${m.id} backdrop: ${problem}`);
  }
  for (const v of voiceLines) assets.push([v.id, v.voice]);
  // 真人录音：每条是某句台词的语音文件，不重复，文件要在。
  const spoken = new Set(speech({ hotspots, scenes, vehicles, voiceLines, recordings }).map((x) => x.voice));
  const recordedSeen = new Set<string>();
  for (const r of recordings) {
    if (!spoken.has(r.voice)) errors.push(`${RECORDINGS_FILE}: ${r.voice} is not a voice line`);
    if (recordedSeen.has(r.voice)) errors.push(`${RECORDINGS_FILE}: duplicate ${r.voice}`);
    recordedSeen.add(r.voice);
    assets.push([`recording by ${r.by}`, r.voice]);
  }
  for (const h of hotspots) {
    if (h.scene !== undefined && !sceneIds.has(h.scene)) errors.push(`hotspots.json ${h.id}: unknown scene ${h.scene}`);
    if (h.set !== undefined && !hotspotSets.has(h.set)) errors.push(`hotspots.json ${h.id}: unknown set ${h.set}`);
    for (const layer of h.layers) {
      if (layer.voice) assets.push([h.id, layer.voice]);
      if (layer.sfx) assets.push([h.id, layer.sfx]);
    }
    if (h.quiz) assets.push([h.id, h.quiz.voice]);
  }
  // 找一找：图鉴按线路出车型题，其他场景用本场景热点和所载车型那套热点的 quiz。
  const vehicleSetOf = new Map(vehicles.map((v) => [v.id, v.hotspot_set]));
  const sceneHotspots = (s: z.infer<typeof Scene>) => {
    const set = s.vehicle_id ? vehicleSetOf.get(s.vehicle_id) : undefined;
    return hotspots.filter((h) => h.scene === s.id || (set !== undefined && h.set === set && (!s.set_hotspots || s.set_hotspots.includes(h.id))));
  };
  for (const s of scenes) {
    if (!s.modes) continue;
    for (const id of modeVoiceIds(s.modes, (s.tasks ?? []).map((t) => t.id))) if (!voiceIds.has(id)) errors.push(`voice_lines.json: scene ${s.id} needs voice line ${id}`);
    if (s.modes.includes("quiz")) {
      if (s.id === MUSEUM_SCENE) {
        for (const v of vehicles) {
          const id = museumQuizVoiceId(v.line_id);
          if (!voiceIds.has(id)) errors.push(`voice_lines.json: vehicle ${v.id} needs voice line ${id}`);
        }
      } else {
        const count = sceneHotspots(s).filter((h) => h.quiz).length;
        if (count < MIN_QUIZ) errors.push(`scenes.json ${s.id}: quiz needs at least ${MIN_QUIZ} hotspots with quiz, has ${count}`);
      }
    }
    const own = new Set(sceneHotspots(s).map((h) => h.id));
    for (const task of s.tasks ?? []) {
      for (const step of task.steps) {
        if (!own.has(step.hotspot)) errors.push(`scenes.json ${s.id}: task ${task.id} hotspot ${step.hotspot} is not in this scene`);
        if (!voiceIds.has(step.voice)) errors.push(`scenes.json ${s.id}: task ${task.id} needs voice line ${step.voice}`);
      }
    }
  }
  // 场景的 set_hotspots 只能列本场景车型那套里的热点。
  const vehicleSet = new Map(vehicles.map((v) => [v.id, v.hotspot_set]));
  const hotspotSet = new Map(hotspots.map((h) => [h.id, h.set]));
  for (const s of scenes) {
    const set = s.vehicle_id ? vehicleSet.get(s.vehicle_id) : undefined;
    for (const id of s.set_hotspots ?? []) {
      if (!hotspotSet.has(id)) errors.push(`scenes.json ${s.id}: unknown set hotspot ${id}`);
      else if (hotspotSet.get(id) !== set) errors.push(`scenes.json ${s.id}: hotspot ${id} is not in set ${set}`);
    }
    const bound = new Set(sceneHotspots(s).map((h) => h.id));
    for (const id of Object.keys(s.hotspot_also ?? {})) {
      if (!bound.has(id)) errors.push(`scenes.json ${s.id}: hotspot_also ${id} is not a hotspot of this scene`);
    }
  }
  for (const [owner, path] of assets) {
    if (!existsSync(join(assetsDir, path))) errors.push(`missing asset (${owner}): ${path}`);
  }
  return errors;
}

if (import.meta.main) {
  const root = resolve(import.meta.dir, "../..");
  const errors = validate(join(root, "content"), join(root, "assets"));
  for (const e of errors) console.error(e);
  console.log(errors.length ? `FAIL: ${errors.length} error(s)` : "content OK");
  process.exit(errors.length ? 1 : 0);
}
