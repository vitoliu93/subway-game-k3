import { z } from "zod";

const Id = z.string().regex(/^[A-Za-z0-9_]+$/);
const Release = z.enum(["v1", "v2", "v3"]);
export const AssetPath = z
  .string()
  .regex(/^(?!\/)(?!res:\/\/)[A-Za-z0-9_\/.-]+$/, "relative to assets/");

export const Line = z.strictObject({
  id: Id,
  number: z.number().int().positive().nullable(),
  name_zh: z.string().min(1),
  color: z.string().regex(/^#[0-9A-F]{6}$/),
  color_name_zh: z.string().min(1),
  release: Release,
});

export const Vehicle = z.strictObject({
  id: Id,
  line_id: Id,
  name_zh: z.string().min(1),
  nickname_zh: z.string().min(1).optional(),
  car_type: z.enum(["A", "C", "APM"]),
  real_formation: z.number().int().positive(),
  game_cars: z.number().int().positive(),
  model: AssetPath.regex(/\.glb$/).optional(),
  head_style: z.enum(["round", "flat", "wedge", "trapezoid", "apm"]),
  head_color: z.enum(["line", "white"]),
  doors_per_side: z.number().int().min(1).max(6),
  driverless: z.boolean(),
  hotspot_set: Id,
  release: Release,
});

const Layer = z
  .strictObject({
    voice: AssetPath.optional(),
    sfx: AssetPath.optional(),
    anim: z.string().min(1).optional(),
    text_zh: z.string().min(1).max(10).optional(),
  })
  .refine((l) => l.voice || l.sfx || l.anim, "empty layer")
  .refine((l) => !l.voice || l.text_zh, "voice needs text_zh for TTS");

export const HubIcon = z.enum(["platform", "train", "museum", "drive", "count", "match", "puzzle", "linemap", "sandbox", "wash"]);

// 驾驶场景的车站。摆放位置由代码定，最多 3 个。
export const MAX_STATIONS = 3;
export const Station = z.strictObject({
  id: Id,
  name_zh: z.string().min(1).max(5),
});

// 找一找和小任务。支持找一找的场景至少 MIN_QUIZ 道题。
export const Mode = z.enum(["quiz", "task"]);
export const MIN_QUIZ = 6;
export const TaskAction = z.enum(["close_doors", "depart", "arrive", "open_doors", "pass_gate", "wait_line", "board"]);
export const TaskStep = z.strictObject({
  hotspot: Id,
  action: TaskAction,
  voice: Id,
});
// 一个场景可以有几个小任务，每个一个模式按钮。模式台词 mode_<id>，完成台词 <id>_done。
// on_wrong：点错时 prompt 重播提示，name 报点到的东西的名字。
export const TaskIcon = z.enum(["flag", "rider"]);
export const Task = z.strictObject({
  id: Id,
  icon: TaskIcon,
  on_wrong: z.enum(["prompt", "name"]),
  steps: z.array(TaskStep).min(1),
});
export const taskVoiceIds = (id: string): string[] => [`mode_${id}`, `${id}_done`];
export const modeVoiceIds = (modes: string[], taskIds: string[] = []): string[] => [
  "mode_explore",
  ...(modes.includes("quiz") ? ["mode_quiz", ...QUIZ_FOUND_VOICES] : []),
  ...(modes.includes("task") ? taskIds.flatMap(taskVoiceIds) : []),
];
export const QUIZ_FOUND_VOICES = ["quiz_found_1", "quiz_found_2", "quiz_found_3"];
export const CHEER_SFX = "cheer";
// 图鉴的车型题按线路出。
export const museumQuizVoiceId = (lineId: string): string => `museum_quiz_${lineId}`;

// 数一数：每轮上车、下车人数的范围 [最少, 最多]。第 n 轮取第 n 行，超出用最后一行。
export const MAX_COUNT = 10;
const Range = (min: number) =>
  z
    .tuple([z.number().int().min(min).max(MAX_COUNT), z.number().int().min(min).max(MAX_COUNT)])
    .refine(([lo, hi]) => lo <= hi, "range min > max");
export const CountRound = z.strictObject({
  board: Range(1),
  alight: Range(0),
});
// 数一数提问的难度：重数后上方数字留着（show_after_recount），干扰项离答案至少 min_gap，只有第一次就答对才升一轮（first_try_advance）。
// min_gap 最多 4：答案是 5 时，差 5 以上的数只剩 10 一个。
export const MAX_COUNT_GAP = 4;
export const CountAsk = z.strictObject({
  show_after_recount: z.boolean(),
  min_gap: z.number().int().min(1).max(MAX_COUNT_GAP),
  first_try_advance: z.boolean(),
});
export const COUNT_SCENE = "count";
export const countVoiceIds = (): string[] => [
  ...Array.from({ length: MAX_COUNT }, (_, i) => `count_${i + 1}`),
  ...Array.from({ length: MAX_COUNT }, (_, i) => `count_right_${i + 1}`),
  "count_ask",
  "count_again",
  "count_board",
  "count_off",
];

// 配对：每轮挑 3 条线路。前 far_rounds 轮两两颜色距离（RGB，0–1 刻度）不小于 far_gap，之后随机挑。
// 可选线路要有线路号，还要有一辆非 APM 车型。
export const MATCH_SCENE = "match";
export const MATCH_PAIRS = 3;
export const MatchPick = z.strictObject({
  far_rounds: z.number().int().min(0),
  far_gap: z.number().min(0).max(1.7),
});
export const matchVoiceIds = (): string[] => ["match_start", "match_done"];
export const matchLineVoiceIds = (lineId: string): string[] => [`sign_${lineId}`, `match_right_${lineId}`];

// 轨道块：格子、端口（格子某条边的中点，朝向是这条边的外法线）、相通的端口对。
// 网格 x 朝右、y 朝屏幕下方；rot 是俯视顺时针 90° 的次数。道岔是 3 个端口、2 条 route。
export const Side = z.enum(["N", "E", "S", "W"]);
const Cell = z.tuple([z.number().int(), z.number().int()]);
export const TrackPiece = z
  .strictObject({
    id: Id,
    name_zh: z.string().min(1),
    voice: Id,
    color: z.string().regex(/^#[0-9A-F]{6}$/),
    cells: z.array(Cell).min(1),
    ports: z.array(z.strictObject({ cell: Cell, side: Side })).min(2),
    routes: z
      .array(
        z.strictObject({
          ports: z.tuple([z.number().int().min(0), z.number().int().min(0)]),
          bend: z.number().positive().optional(),
        }),
      )
      .min(1),
    release: Release,
  })
  .refine((p) => p.routes.every((r) => r.ports[0] !== r.ports[1] && r.ports.every((i) => i < p.ports.length)), "route ports out of range")
  .refine((p) => p.ports.every((q) => p.cells.some((c) => c[0] === q.cell[0] && c[1] === q.cell[1])), "port cell not in cells");

// 拼轨关卡：槽位、已摆好的槽、托盘里的块。一个环 3–4 段，托盘最多多给 1 块干扰块。
export const PUZZLE_SCENE = "puzzle";
export const MIN_SLOTS = 3;
export const MAX_SLOTS = 4;
export const MAX_EXTRA = 1;
export const Puzzle = z
  .strictObject({
    id: Id,
    slots: z
      .array(z.strictObject({ piece: Id, at: Cell, rot: z.number().int().min(0).max(3) }))
      .min(MIN_SLOTS)
      .max(MAX_SLOTS),
    fixed: z.number().int().min(0),
    tray: z.array(Id).min(1),
  })
  .refine((p) => p.fixed < p.slots.length, "fixed out of range");
export const puzzleVoiceIds = (): string[] => ["puzzle_start", "puzzle_snap", "puzzle_go", "puzzle_done"];
export const PUZZLE_SFX = ["snap", "horn", "run", "cheer"];

// 线路图：坐地铁的地图（route）和搭线路的站位（build）。坐标是 1440×1080 设计像素。
export const LINEMAP_SCENE = "linemap";
export const StationIcon = z.enum(["house", "tree", "star", "tower", "boat", "sun", "flower"]);
export const CardSide = z.enum(["N", "E", "S", "W", "NE", "NW", "SE", "SW"]);
export const MAP_LINES = 2;
export const MIN_LINE_STATIONS = 3;
export const MAX_LINE_STATIONS = 5;
export const MIN_BUILD_STATIONS = 4;
export const MAX_BUILD_STATIONS = 6;
const Point = z.tuple([z.number().min(80).max(1360), z.number().min(80).max(1000)]);
// 地图背景：只画不点，可以伸出安全区和画面。河和街道是有宽度的折线（画的时候圆滑），绿地是多边形。
const MapPoint = z.tuple([z.number().min(-200).max(1640), z.number().min(-200).max(1280)]);
const Stroke = z.strictObject({ width: z.number().positive().max(160), points: z.array(MapPoint).min(2) });
export const Backdrop = z.strictObject({
  river: Stroke,
  parks: z.array(z.array(MapPoint).min(3)).min(1),
  streets: z.array(Stroke),
});
// 河要从轮船站旁边流过，大树站、花朵站旁边要有绿地：离站点不超过 NEAR 像素；河也不能压住站点。
export const BACKDROP_NEAR = 160;
export const BACKDROP_DOT = 24;
export const RouteMap = z.strictObject({
  id: Id,
  kind: z.literal("route"),
  stations: z
    .array(z.strictObject({ id: Id, name_zh: z.string().min(1).max(5), icon: StationIcon, at: Point, card: CardSide }))
    .min(MIN_LINE_STATIONS),
  lines: z
    .array(
      z.strictObject({
        id: Id,
        line_id: Id,
        stations: z.array(Id).min(MIN_LINE_STATIONS).max(MAX_LINE_STATIONS),
        signals: z.array(z.strictObject({ section: z.number().int().min(0), at: Point })),
      }),
    )
    .length(MAP_LINES),
  auto_train: z
    .strictObject({ line: Id, start: z.number().int().min(0), speed: z.number().positive(), dwell: z.number().min(0) })
    .optional(),
  quests: z.array(z.strictObject({ from: Id, to: Id })).min(1),
  backdrop: Backdrop.optional(),
});
export const BuildBoard = z.strictObject({
  id: Id,
  kind: z.literal("build"),
  map: Id,
  stations: z.array(z.strictObject({ station: Id, at: Point, card: CardSide })).min(MIN_BUILD_STATIONS).max(MAX_BUILD_STATIONS),
  pens: z.array(Id).length(MAP_LINES),
  stations_per_line: z.number().int().min(2),
  backdrop: Backdrop.optional(),
});
export const Linemap = z.discriminatedUnion("kind", [RouteMap, BuildBoard]);
export const linemapStationVoiceIds = (stationId: string): string[] => [`linemap_name_${stationId}`, `linemap_ask_${stationId}`];
export const linemapVoiceIds = (): string[] => [
  "linemap_mode_route",
  "linemap_mode_build",
  "linemap_transfer_here",
  "linemap_transfer_done",
  "linemap_arrive",
  "linemap_red",
  "linemap_green",
  "linemap_signal",
  "linemap_build_start",
  "linemap_build_transfer",
  "linemap_build_next",
  "linemap_build_done",
];
export const LINEMAP_SFX = ["horn", "run", "snap", "signal", "hop", "cheer"];

// 轨道沙盒：底板格数、托盘里的块、车库（固定起点）、车型和节数。车库块的第 0 条 route 是出库方向。
export const SANDBOX_SCENE = "sandbox";
export const MIN_BOARD = [4, 3] as const;
export const MAX_BOARD = [6, 4] as const;
export const SandboxSetup = z.strictObject({
  board: z.tuple([z.number().int().min(MIN_BOARD[0]).max(MAX_BOARD[0]), z.number().int().min(MIN_BOARD[1]).max(MAX_BOARD[1])]),
  tray: z.array(Id).min(1),
  garage: z.strictObject({ piece: Id, at: Cell, rot: z.number().int().min(0).max(3) }),
  vehicle: Id,
  cars: z.number().int().min(1).max(3),
});
export const sandboxVoiceIds = (): string[] => [
  "sandbox_start",
  "sandbox_switch",
  "sandbox_busy",
  "sandbox_dead_end",
  "sandbox_go",
  "sandbox_stop",
  "sandbox_reverse",
];
export const SANDBOX_SFX = ["snap", "turn", "throw", "horn", "run", "remove"];

// 洗车：车头车上 8–10 块泥点，分在几个部件上。node 相对 Train，每段可用 *；hotspot 是 metro 套的热点 id，用来取「X干净啦」。
export const WASH_SCENE = "wash";
export const WASH_SPOTS = [8, 10] as const;
export const WASH_SFX = ["scrub", "pop", "splash", "horn", "run", "cheer"];
export const WASH_SET = "metro";
export const WashSetup = z.strictObject({
  vehicles: z.array(Id).min(1),
  brush_px: z.number().positive().max(200),
  parts: z.array(z.strictObject({ hotspot: Id, node: z.string().min(1), spots: z.number().int().min(1).max(4) })).min(1),
});
export const washVoiceIds = (parts: string[]): string[] => ["wash_start", "wash_done", ...parts.map((p) => `wash_clean_${p}`)];

export const Scene = z
  .strictObject({
    id: Id,
    release: Release,
    name_zh: z.string().min(1).max(10),
    hub_icon: HubIcon.optional(),
    hub_color: z.string().regex(/^#[0-9A-F]{6}$/).optional(),
    miss_sfx: z.array(AssetPath),
    sfx: z.record(Id, AssetPath).optional(),
    vehicle_id: Id.optional(),
    set_hotspots: z.array(Id).min(1).optional(),
    // 热点 id 到一组附加节点（路径每段可用 * 通配）。点到这些节点也算这个热点。
    hotspot_also: z.record(Id, z.string().min(1)).optional(),
    stations: z.array(Station).min(1).max(MAX_STATIONS).optional(),
    modes: z.array(Mode).min(1).optional(),
    tasks: z.array(Task).min(1).optional(),
    vehicles: z.array(Id).min(1).optional(),
    rounds: z.array(CountRound).min(1).optional(),
    ask: CountAsk.optional(),
    pick: MatchPick.optional(),
    sandbox: SandboxSetup.optional(),
    wash: WashSetup.optional(),
    // 驾驶辅助停站：离停车位 zone 米内松手或下拉就接管；停着没碰推杆 idle_hint 秒提示；连续冲过 hint_after_pass 站提示松手。
    assist: z.strictObject({ zone: z.number().positive(), idle_hint: z.number().positive(), hint_after_pass: z.number().int().min(1) }).optional(),
  })
  .refine((s) => !s.hub_icon || s.hub_color, "hub_icon needs hub_color")
  .refine((s) => !s.set_hotspots || s.vehicle_id, "set_hotspots needs vehicle_id")
  .refine((s) => !s.modes?.includes("task") || s.tasks, "task mode needs tasks")
  .refine((s) => new Set(s.tasks?.map((t) => t.id)).size === (s.tasks?.length ?? 0), "task ids must be unique")
  .refine((s) => new Set(s.tasks?.map((t) => t.icon)).size === (s.tasks?.length ?? 0), "task icons must be unique")
  .refine((s) => !s.modes?.length || s.sfx?.[CHEER_SFX], "modes need sfx.cheer");

export const VoiceLine = z.strictObject({
  id: Id,
  text_zh: z.string().min(1).max(10),
  voice: AssetPath,
});

// 驾驶场景：每站「前方到站」「X 站到了」，加一条「可以开车了」。
export const DRIVE_GO_VOICE = "drive_go";
export const DRIVE_ASSIST_VOICES = ["drive_hint_push", "drive_hint_release"];
export const stationVoiceIds = (stationId: string): string[] => [`drive_next_${stationId}`, `drive_arrive_${stationId}`];

export const hubVoiceId = (sceneId: string): string => `go_${sceneId}`;

// 带车的场景（站台）按线路播的台词：进站播报、站牌第二层。
export const lineVoiceIds = (lineId: string): string[] => [`arrive_${lineId}`, `sign_${lineId}`];

// 图鉴点车三层台词：名字按车型，线路和颜色按线路。
export const MUSEUM_SCENE = "museum";
export const museumVoiceIds = (vehicleId: string, lineId: string): string[] => [
  `museum_name_${vehicleId}`,
  `museum_line_${lineId}`,
  `museum_color_${lineId}`,
];

export const Hotspot = z
  .strictObject({
    id: Id,
    scene: Id.optional(),
    set: Id.optional(),
    node: z.string().min(1),
    name_zh: z.string().min(1),
    layers: z.array(Layer).min(2).max(3),
    quiz: z
      .strictObject({
        text_zh: z.string().min(1).max(10),
        voice: AssetPath,
      })
      .optional(),
  })
  .refine((h) => (h.scene === undefined) !== (h.set === undefined), "needs exactly one of scene or set");

// 真人录音登记：content/recordings.json，每行一个真人录的语音文件，gen-audio --force 跳过它们。
export const Recording = z.strictObject({
  voice: z.string().regex(/^voice\/.+\.ogg$/),
  by: z.enum(["reader", "guide"]),
});
