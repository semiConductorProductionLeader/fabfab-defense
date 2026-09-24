// 전작 원본(JSON) → 이번 게임 data/*.json (정수 전용). 사용: node convert.mjs <fab_raw.json> <out_dir>
import fs from 'node:fs';
import path from 'node:path';

const [, , rawPath, outDir] = process.argv;
const raw = JSON.parse(fs.readFileSync(rawPath, 'utf8'));

const r = (x) => Math.round(x);
const GRADES = ['Common', 'Uncommon', 'Rare', 'Unique', 'Legendary'];
const ATTACK = ['Single', 'AOE', 'Pierce', 'Support'];
const TILE_PX = 64;
const stripEnemy = (id) => id.replace(/^enemy_/, '');

// ── units.json ──
const units = raw.units.map((u) => ({
  id: u.id,
  name: u.displayName,
  grade: GRADES.indexOf(u.grade),
  attack_type: ATTACK.indexOf(u.attackType),
  damage: r(u.attackDamage),
  range: r(u.attackRange * 1000),
  attack_interval_ms: r(1000 / u.attackSpeed),
  pierce_chain: u.pierceChain ?? 1,
  pierce_decay_bp: r((u.pierceDecay ?? 1) * 10000),
  splash_radius: r((u.splashRadius ?? 0) * 1000),
  sell_price: u.sellPrice,
  skill_ids: u.skillIds ?? [],
}));

// ── recipes.json ──
const recipes = raw.recipes.map((rc) => ({ ingredients: rc.ingredients, result: rc.result }));

// ── enemies.json ──
const BOSS_IDS = new Set(['boss_scout', 'boss_splitter', 'boss_mini', 'boss_commander', 'boss_hacker']);
const gimmick = (g) => {
  if (!g) return null;
  switch (g.type) {
    case 'dash': return { type: 'dash', speed_bp: r(g.speedMult * 10000), duration_ms: g.duration };
    case 'armor': return { type: 'armor', reduction_bp: r(g.reduction * 10000), charges: g.charges };
    case 'regen': return { type: 'regen', hp_per_sec: g.hpPerSec };
    case 'phase2': return { type: 'phase2', threshold_bp: r(g.threshold * 10000), speed_bp: r(g.speedMult * 10000) };
    case 'split': return { type: 'split', child: stripEnemy(g.childId), count: g.count };
    case 'aura_regen': return { type: 'aura_regen', radius: r(g.radius * 1000), hp_per_sec: g.hpPerSec };
    case 'hack': return { type: 'hack', interval_ms: g.intervalMs, duration_ms: g.durationMs, speed_bp: r(g.speedMult * 10000) };
    default: throw new Error(`unknown gimmick ${g.type}`);
  }
};
const enemies = Object.values(raw.enemies).map((e) => ({
  id: stripEnemy(e.id),
  name: e.displayName,
  max_hp: e.maxHp,
  speed: r((e.moveSpeed / TILE_PX) * 1000),
  reward: e.reward,
  is_boss: BOSS_IDS.has(stripEnemy(e.id)),
  gimmick: gimmick(e.gimmick),
}));

// ── waves.json ── 전작 40웨이브 → 30웨이브 (구현사항 04 §3)
// 새 웨이브 번호 → 전작 웨이브 번호. HP 곡선은 전작 번호 기준 (1 + 0.07×(N-1)).
const WAVE_MAP = [
  1, 2, 3, 4, 5, 6, 7, 8, 9, 10,
  11, 12, 13, 14, 15, 16, 17, 18, 19, 20,
  22, 24, 26, 28, 31, 33, 35, 37, 38, 40,
];
const LAST_SPAWN_MAX_MS = 57000; // 일반 웨이브 제한 시간(60초) 안에 모두 스폰되도록
const oldWaves = new Map(raw.waves.map((w) => [w.waveNumber, w]));
const waves = WAVE_MAP.map((oldN, i) => {
  const w = oldWaves.get(oldN);
  const isBoss = w.entries.some((e) => BOSS_IDS.has(stripEnemy(e.enemyDataId)));
  let entries = w.entries.map((e) => ({
    enemy: stripEnemy(e.enemyDataId),
    count: e.count,
    interval_ms: r(e.interval * 1000),
    delay_ms: r(e.delay * 1000),
  }));
  if (!isBoss) {
    const last = Math.max(...entries.map((e) => e.delay_ms + (e.count - 1) * e.interval_ms));
    if (last > LAST_SPAWN_MAX_MS) {
      const k = LAST_SPAWN_MAX_MS / last;
      entries = entries.map((e) => ({ ...e, interval_ms: Math.floor(e.interval_ms * k), delay_ms: Math.floor(e.delay_ms * k) }));
    }
  }
  return { wave: i + 1, source_wave: oldN, is_boss: isBoss, hp_bp: 10000 + 700 * (oldN - 1), entries };
});

// ── map_fig8.json ── 요구사항 01 §1-1 (8열×9행)
const COLS = 8, ROWS = 9, MID = 4;
const topPath = [];
for (let c = COLS - 1; c >= 0; c--) topPath.push([c, 0]);          // row0 ←
for (let rr = 1; rr < MID; rr++) topPath.push([0, rr]);            // col0 ↓
for (let c = 0; c < COLS; c++) topPath.push([c, MID]);             // row4 →
for (let rr = MID - 1; rr >= 1; rr--) topPath.push([COLS - 1, rr]); // col7 ↑
const bottomPath = topPath.map(([c, rr]) => [c, ROWS - 1 - rr]);   // 위아래 대칭
const zoneTiles = (r0, r1) => {
  const t = [];
  for (let rr = r0; rr <= r1; rr++) for (let c = 1; c <= COLS - 2; c++) t.push([c, rr]);
  return t;
};
const map = {
  cols: COLS,
  rows: ROWS,
  loops: [
    { id: 0, owner: 0, spawn_index: 0, path: topPath },
    { id: 1, owner: 1, spawn_index: 0, path: bottomPath },
  ],
  zones: [
    { owner: 0, tiles: zoneTiles(1, MID - 1) },
    { owner: 1, tiles: zoneTiles(MID + 1, ROWS - 2) },
  ],
};

// ── skills.json ── 구현사항 07 §1. 쓰지 않는 필드는 0
const TRIGGERS = ['OnAttack', 'EveryNAttacks', 'Periodic', 'OnKill'];
const EFFECTS = ['BURST_DAMAGE', 'CRIT', 'AOE_BURST', 'SELF_HASTE', 'LIFESTEAL_FAB', 'ALLY_BUFF', 'SLOW', 'STUN', 'GLOBAL_DAMAGE', 'CHAIN', 'EXECUTE'];
const bp = (x) => (x === undefined ? 0 : r(x * 10000));
const tiles = (x) => (x === undefined ? 0 : r(x * 1000));
const skills = raw.skills.map((s) => {
  const t = s.trigger;
  const e = s.effect;
  const trigger = TRIGGERS.indexOf(t.kind);
  const effect = EFFECTS.indexOf(e.kind);
  if (trigger < 0 || effect < 0) throw new Error(`unknown skill kind ${s.id}`);
  return {
    id: s.id,
    name: s.name,
    trigger,
    n: t.n ?? 0,
    interval_ms: t.intervalMs ?? 0,
    proc_bp: bp(s.procChance),
    effect,
    mult_bp: bp(e.multiplier ?? e.critMult),
    radius: tiles(e.radius),
    duration_ms: e.durationMs ?? 0,
    speed_bp: bp(e.speedMult ?? e.spdMult),
    dmg_bp: bp(e.dmgMult),
    hops: e.hops ?? 0,
    decay_bp: bp(e.decay),
    coin: e.coinPerHit ?? 0,
    threshold_bp: bp(e.hpThreshold),
  };
});

// ── rules.json ── 구현사항 04 §2 표 + 전작 GradeLevelManager
const rules = {
  counter_base: 100,
  difficulty_hp_bp: [10000, 15000],
  wave_count: 30,
  normal_wave_time_ms: 60000,
  boss_waves: [10, 20, 30],
  boss_time_limit_ms: 120000,
  boss_fast_kill_ms: 60000,
  start_coins: 25,
  slot_cost_base: 5,
  slot_cost_step: 3,
  slot_grade_bp: [7500, 2500],
  bench_size: 5,
  grade_upgrade_max: 5,
  grade_upgrade_bp: 1000,
  grade_upgrade_chip_costs: [
    [8, 12, 18, 26, 36],
    [12, 18, 26, 36, 50],
    [20, 30, 44, 60, 80],
    [30, 50, 72, 98, 128],
    [50, 80, 114, 152, 194],
  ],
  chip_drop: [1, 2, 4, 8, 16],
  default_speed: 2,
  free_max_speed: 2,
  pass_max_speed: 4,
  input_delay_turns: 3,
  reconnect_wait_ms: 60000,
  skill_proc_bp_per_level: 500,
  skill_power_bp_per_level: 1000,
};

fs.mkdirSync(outDir, { recursive: true });
const write = (name, obj) => fs.writeFileSync(path.join(outDir, name), JSON.stringify(obj, null, 2) + '\n');
write('units.json', units);
write('recipes.json', recipes);
write('enemies.json', enemies);
write('waves.json', waves);
write('map_fig8.json', map);
write('rules.json', rules);
write('skills.json', skills);
console.log(`units ${units.length}, recipes ${recipes.length}, enemies ${enemies.length}, waves ${waves.length}, skills ${skills.length}`);
