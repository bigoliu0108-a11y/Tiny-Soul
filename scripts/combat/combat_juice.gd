extends Node
## 《Tiny Soul》戰鬥手感、打擊感、精準格擋與斬殺衝擊幀中樞 (Autoload: CombatJuice)
## 對齊 `.agents/skills/combat-juice-and-parry/SKILL.md` 第 1、2 節規範：
## - 所有手感常數集中於此設定檔，禁止散落寫死於各武器腳本。
## - Hitstop、輸入緩衝、閃白與斬殺慢動作計時一律使用 Unscaled Real Time，不受 Engine.time_scale（0.70x / 0.1x）影響。
## - 預留 VFX 掛點插槽（vfx_hit_spark_light / vfx_hit_spark_heavy / vfx_parry_spark / vfx_enemy_glint）。

signal screen_shake_requested(direction: Vector3, intensity: float, duration: float)
signal zoom_punch_requested(zoom_ratio: float, duration: float)
signal debug_frame_logged(msg: String)

# ==============================================================================
# 集中化可調手感常數區塊（F5 實測微調請直接修改此區）
# ==============================================================================
## 1. 動作絲滑度
const INPUT_BUFFER_SEC: float = 0.15            # 輸入緩衝（Unscaled Real Time）
const RECOVERY_CANCEL_RATIO: float = 0.65       # 攻擊進入後搖比例（允許閃避／格擋／連擊無縫取消）

## 2. 打擊感（Unscaled Hitstop / Hit Flash / Screen Shake）
const HITSTOP_LIGHT_SEC: float = 0.03           # 普攻命中頓幀（Unscaled）
const HITSTOP_HEAVY_SEC: float = 0.06           # 重擊／技能暴擊頓幀（Unscaled）
const HITSTOP_PARRY_SEC: float = 0.12           # 完美格擋（Parry）頓幀（Unscaled）
const HIT_FLASH_SEC: float = 0.08               # 受擊閃白秒數（Unscaled）

const SHAKE_LIGHT_AMP: float = 0.14             # 輕擊方向性微震幅度
const SHAKE_LIGHT_DUR: float = 0.10
const SHAKE_HEAVY_AMP: float = 0.30             # 重擊／技能方向性微震幅度
const SHAKE_HEAVY_DUR: float = 0.16
const SHAKE_PARRY_AMP: float = 0.42             # 完美格擋方向性微震幅度
const SHAKE_PARRY_DUR: float = 0.22
const SHAKE_KILL_AMP: float = 0.55              # 首領斬殺衝擊震動幅度
const SHAKE_KILL_DUR: float = 0.32

## 3. 精準格擋（Perfect Parry / Deflect）與不對稱接觸幀判定窗（以 hit_frame 為中心）
const PARRY_EARLY_TOLERANCE_SEC: float = 0.12   # 早按寬容 120ms（100～150ms，Unscaled）
const PARRY_LATE_TOLERANCE_SEC: float = 0.04    # 晚按寬容 40ms（30～50ms，Unscaled）
const PARRY_WINDOW_SEC: float = 0.16            # 總判定窗寬度（早 120ms + 晚 40ms）
const PARRY_STAGGER_SEC: float = 1.25           # 完美格擋目標失衡時間（1.0～1.5s）
const GLINT_LEAD_MIN_SEC: float = 0.25          # 敵方前搖預警閃星提前下限
const GLINT_LEAD_MAX_SEC: float = 0.35          # 敵方前搖預警閃星提前上限

## 3B. 敵方與首領「動畫判定幀驅動 ＋ Anticipation Hold（慢蓄、快打）」集中資料表
## 幀號採 Godot AnimatedSprite3D 0-based（hold_frame=舉手蓄力停格，hit_frame=接觸觸發，active_frames=約 2 格 80~120ms）
const ATTACK_FRAME_TABLE: Dictionary = {
	"default_melee": {
		"hold_frame": 1, "hold_sec": 0.34, "hit_frame": 2, "active_frames": [2, 3],
		"snap_speed": 1.60, "vfx_type": "slash", "counterable": true,
	},
	"default_ranged": {
		"hold_frame": 1, "hold_sec": 0.36, "hit_frame": 2, "active_frames": [2, 3],
		"snap_speed": 1.50, "vfx_type": "whip", "counterable": true,
	},
	"enemy_villager": {
		"hold_frame": 1, "hold_sec": 0.34, "hit_frame": 2, "active_frames": [2, 3],
		"snap_speed": 1.60, "vfx_type": "slash", "counterable": true,
	},
	"enemy_plant": {
		"hold_frame": 1, "hold_sec": 0.42, "hit_frame": 2, "active_frames": [2, 3],
		"snap_speed": 1.50, "vfx_type": "whip", "counterable": true,
	},
	"enemy_wolf": {
		"hold_frame": 1, "hold_sec": 0.18, "hit_frame": 2, "active_frames": [2, 3],
		"snap_speed": 2.00, "vfx_type": "slash", "counterable": true,
	},
	"boss_stone_slam_spray": {
		"hold_frame": 1, "hold_sec": 0.50, "hit_frame": 3, "active_frames": [3, 4],
		"snap_speed": 1.80, "vfx_type": "slash", "counterable": true,
	},
	"boss_boulder_throw": {
		"hold_frame": 2, "hold_sec": 0.46, "hit_frame": 3, "active_frames": [3, 4],
		"snap_speed": 1.60, "vfx_type": "none", "counterable": false,
	},
	"boss_leap_crush": {
		"hold_frame": 0, "hold_sec": 0.48, "hit_frame": 4, "active_frames": [4],
		"snap_speed": 1.50, "vfx_type": "none", "counterable": false,
	},
	"boss_roar_detonate": {
		"hold_frame": 1, "hold_sec": 0.45, "hit_frame": 2, "active_frames": [2, 3],
		"snap_speed": 1.60, "vfx_type": "none", "counterable": false,
	},
	"boss_slime_spray": {
		"hold_frame": 1, "hold_sec": 0.42, "hit_frame": 2, "active_frames": [2, 3],
		"snap_speed": 1.80, "vfx_type": "whip", "counterable": false,
	},
	"enemy_shield": {
		"hold_frame": 1, "hold_sec": 0.44, "hit_frame": 2, "active_frames": [2, 3],
		"snap_speed": 1.60, "vfx_type": "slash", "counterable": true,
	},
	"enemy_lancer": {
		"hold_frame": 1, "hold_sec": 0.34, "hit_frame": 2, "active_frames": [2, 3],
		"snap_speed": 1.60, "vfx_type": "slash", "counterable": true,
	},
	"enemy_mage": {
		"hold_frame": 1, "hold_sec": 0.38, "hit_frame": 2, "active_frames": [2, 3],
		"snap_speed": 1.50, "vfx_type": "whip", "counterable": true,
	},
	"ally_spearman": {
		"hold_frame": 1, "hold_sec": 0.30, "hit_frame": 2, "active_frames": [2, 3],
		"snap_speed": 1.60, "vfx_type": "slash", "counterable": false,
	},
	"ally_archer": {
		"hold_frame": 1, "hold_sec": 0.30, "hit_frame": 2, "active_frames": [2, 3],
		"snap_speed": 1.60, "vfx_type": "none", "counterable": false,
	},
	"ally_shield": {
		"hold_frame": 1, "hold_sec": 0.40, "hit_frame": 2, "active_frames": [2, 3],
		"snap_speed": 1.60, "vfx_type": "slash", "counterable": false,
	},
	"ally_assassin": {
		"hold_frame": 1, "hold_sec": 0.20, "hit_frame": 2, "active_frames": [2, 3],
		"snap_speed": 1.80, "vfx_type": "slash", "counterable": false,
	},
	"ally_cavalry": {
		"hold_frame": 1, "hold_sec": 0.38, "hit_frame": 3, "active_frames": [3],
		"snap_speed": 1.60, "vfx_type": "slash", "counterable": false,
	},
	"ally_holy_mage": {
		"hold_frame": 1, "hold_sec": 0.32, "hit_frame": 2, "active_frames": [2, 3],
		"snap_speed": 1.60, "vfx_type": "whip", "counterable": false,
	},
	"boss_stone_slime": {
		"hold_frame": 1, "hold_sec": 0.50, "hit_frame": 3, "active_frames": [3, 4],
		"snap_speed": 1.80, "vfx_type": "slash", "counterable": true,
	},
	# 專用技能與召喚物逐格對照項目（透過 "<unit_id>__<anim_name>" 自動查表）
	"enemy_shield__skill_corrupt_guard": {
		"hold_frame": 0, "hold_sec": 0.44, "hit_frame": 2, "active_frames": [2, 3, 4],
		"snap_speed": 1.50, "vfx_type": "none", "counterable": false,
	},
	"enemy_shield__skill_shield_slam": {
		"hold_frame": 0, "hold_sec": 0.46, "hit_frame": 2, "active_frames": [2, 3],
		"snap_speed": 1.60, "vfx_type": "slash", "counterable": true,
	},
	"enemy_lancer__skill_stab_spike_burst": {
		"hold_frame": 4, "hold_sec": 0.14, "hit_frame": 6, "active_frames": [5, 6, 7],
		"snap_speed": 1.50, "vfx_type": "slash", "counterable": true,
	},
	"enemy_mage__skill_corrupt_burst": {
		"hold_frame": 1, "hold_sec": 0.40, "hit_frame": 2, "active_frames": [2, 3],
		"snap_speed": 1.50, "vfx_type": "whip", "counterable": true,
	},
	"enemy_mage__skill_corrupt_bolt": {
		"hold_frame": 4, "hold_sec": 0.05, "hit_frame": 5, "active_frames": [5],
		"snap_speed": 1.00, "vfx_type": "none", "counterable": true,
	},
	"enemy_mage__skill_corrupt_burst_charge": {
		"hold_frame": 6, "hold_sec": 1.50, "hit_frame": 9, "active_frames": [9],
		"snap_speed": 1.00, "vfx_type": "none", "counterable": false,
	},
	"enemy_mage__skill_corrupt_blink": {
		"hold_frame": 2, "hold_sec": 0.13, "hit_frame": 3, "active_frames": [3],
		"snap_speed": 1.00, "vfx_type": "none", "counterable": false,
	},
	"enemy_mage__skill_corrupt_mire": {
		"hold_frame": 4, "hold_sec": 0.13, "hit_frame": 6, "active_frames": [6],
		"snap_speed": 1.00, "vfx_type": "none", "counterable": false,
	},
	"enemy_mage__skill_empower": {
		"hold_frame": 1, "hold_sec": 0.34, "hit_frame": 2, "active_frames": [2, 3, 4],
		"snap_speed": 1.40, "vfx_type": "none", "counterable": false,
	},
	"enemy_wolf__skill_pounce": {
		"hold_frame": 0, "hold_sec": 0.50, "hit_frame": 2, "active_frames": [2, 3],
		"snap_speed": 1.80, "vfx_type": "slash", "counterable": true,
	},
	"boss_stone_slime__p2_devour": {
		"hold_frame": 0, "hold_sec": 0.00, "hit_frame": 1, "active_frames": [1, 2, 3, 4, 5],
		"snap_speed": 1.00, "vfx_type": "none", "counterable": false,
	},
	"boss_stone_slime__p2_attack": {
		"hold_frame": 1, "hold_sec": 0.42, "hit_frame": 2, "active_frames": [2, 3],
		"snap_speed": 1.80, "vfx_type": "slash", "counterable": false,
	},
	"ally_shield__skill_shield_bash": {
		"hold_frame": 1, "hold_sec": 0.42, "hit_frame": 2, "active_frames": [2, 3],
		"snap_speed": 1.60, "vfx_type": "slash", "counterable": false,
	},
	"ally_shield__skill_shield_raise": {
		"hold_frame": 1, "hold_sec": 0.36, "hit_frame": 2, "active_frames": [2, 3, 4],
		"snap_speed": 1.40, "vfx_type": "none", "counterable": false,
	},
	"ally_assassin__skill_ambush": {
		"hold_frame": 1, "hold_sec": 0.22, "hit_frame": 6, "active_frames": [6, 7],
		"snap_speed": 1.80, "vfx_type": "none", "counterable": false,
	},
	"ally_assassin__skill_shadowstep": {
		"hold_frame": 1, "hold_sec": 0.20, "hit_frame": 2, "active_frames": [2],
		"snap_speed": 1.80, "vfx_type": "slash", "counterable": false,
	},
	"ally_cavalry__skill_breakout": {
		"hold_frame": 1, "hold_sec": 0.40, "hit_frame": 2, "active_frames": [2, 3],
		"snap_speed": 1.60, "vfx_type": "slash", "counterable": false,
	},
	"ally_cavalry__skill_charge": {
		"hold_frame": 0, "hold_sec": 0.40, "hit_frame": 1, "active_frames": [1, 2, 3, 4],
		"snap_speed": 1.40, "vfx_type": "slash", "counterable": false,
	},
	"ally_holy_mage__skill_beam_cast": {
		"hold_frame": 0, "hold_sec": 0.30, "hit_frame": 1, "active_frames": [1, 2, 3, 4, 5],
		"snap_speed": 1.00, "vfx_type": "none", "counterable": false,
	},
	"scepter_cleric__attack": {
		"hold_frame": 1, "hold_sec": 0.30, "hit_frame": 2, "active_frames": [2, 3],
		"snap_speed": 1.60, "vfx_type": "none", "counterable": false,
	},
	"scepter_cleric__skill_heal": {
		"hold_frame": 1, "hold_sec": 0.30, "hit_frame": 2, "active_frames": [2, 3],
		"snap_speed": 1.40, "vfx_type": "none", "counterable": false,
	},
	"scepter_guardian__attack": {
		"hold_frame": 1, "hold_sec": 0.40, "hit_frame": 2, "active_frames": [2, 3],
		"snap_speed": 1.60, "vfx_type": "none", "counterable": false,
	},
	"scepter_guardian__skill_shield_bash": {
		"hold_frame": 1, "hold_sec": 0.42, "hit_frame": 2, "active_frames": [2, 3],
		"snap_speed": 1.60, "vfx_type": "none", "counterable": false,
	},
	"scepter_guardian__skill_shield_raise": {
		"hold_frame": 1, "hold_sec": 0.40, "hit_frame": 2, "active_frames": [2, 3, 4],
		"snap_speed": 1.40, "vfx_type": "none", "counterable": false,
	},
}

## 3C. 除錯開關（可於 F1 / 左上測試面板或 F2 Debug Window 即時切換）
var debug_show_hitboxes: bool = false
var debug_log_hit_frames: bool = false
var debug_last_frame_log: String = ""

## 4. 首領斬殺衝擊幀（Impact Frame）
const IMPACT_FRAME_FLASH_SEC: float = 0.11      # 黑白高對比閃持續時間（Unscaled）
const IMPACT_FRAME_LINES_SEC: float = 0.48      # 放射集中線顯示時間（Unscaled）
const IMPACT_FRAME_SLOWMO_SCALE: float = 0.20   # 斬殺慢動作倍率
const IMPACT_FRAME_SLOWMO_SEC: float = 0.50     # 斬殺慢動作維持時間（Unscaled）

## 4B. 五大武器統一「完美機制回饋」集中常數表（全 Unscaled Real Time，不與 RTS 0.1x 打架）
const PERFECT_MECHANIC_SPECS: Dictionary = {
	"PARRY": {
		"hitstop": 0.12,
		"slowmo_scale": 0.25,
		"slowmo_sec": 0.30,
		"color": Color(1.0, 0.95, 0.65, 1.0),
		"label": "PARRY!",
		"sfx_id": "sfx_parry_clang",
		"shake_amp": 0.42,
		"shake_dur": 0.22,
		"zoom_punch": 0.91,
	},
	"DEFLECT": {
		"hitstop": 0.10,
		"slowmo_scale": 0.28,
		"slowmo_sec": 0.25,
		"color": Color(0.42, 0.95, 1.0, 1.0),
		"label": "DEFLECT!",
		"sfx_id": "sfx_deflect_ring",
		"shake_amp": 0.38,
		"shake_dur": 0.20,
		"zoom_punch": 0.92,
	},
	"FORESIGHT": {
		"hitstop": 0.08,
		"slowmo_scale": 0.22,
		"slowmo_sec": 0.35,
		"color": Color(1.0, 0.28, 0.68, 1.0),
		"label": "看破!",
		"sfx_id": "sfx_foresight_whoosh",
		"shake_amp": 0.34,
		"shake_dur": 0.18,
		"zoom_punch": 0.90,
	},
	"PERFECT_RELOAD": {
		"hitstop": 0.05,
		"slowmo_scale": 0.35,
		"slowmo_sec": 0.15,
		"color": Color(1.0, 0.72, 0.18, 1.0),
		"label": "PERFECT RELOAD!",
		"sfx_id": "sfx_perfect_reload",
		"shake_amp": 0.22,
		"shake_dur": 0.14,
		"zoom_punch": 0.95,
	},
	"STRONG_BEAT": {
		"hitstop": 0.06,
		"slowmo_scale": 0.40,
		"slowmo_sec": 0.15,
		"color": Color(0.92, 0.36, 1.0, 1.0),
		"label": "PERFECT BEAT!",
		"sfx_id": "sfx_strong_beat",
		"shake_amp": 0.26,
		"shake_dur": 0.15,
		"zoom_punch": 0.94,
	},
}

## 5. VFX 掛點插槽名稱常數（已對接 TinySoul_Master/06_vfx/ 正式去背精靈圖，亦可由外部 PackedScene 覆寫）
const VFX_SLOT_HIT_LIGHT: String = "vfx_hit_spark_light"
const VFX_SLOT_HIT_HEAVY: String = "vfx_hit_spark_heavy"
const VFX_SLOT_PARRY_SPARK: String = "vfx_parry_spark"
const VFX_SLOT_ENEMY_GLINT: String = "vfx_enemy_glint"
const VFX_SLOT_ENEMY_GLINT_YELLOW: String = "vfx_enemy_glint_yellow"
const VFX_SLOT_ENEMY_GLINT_WHITE: String = "vfx_enemy_glint_white"
const VFX_SLOT_SMEAR_GOLD: String = "vfx_smear_gold"
const VFX_SLOT_SMEAR_CYAN: String = "vfx_smear_cyan"
const VFX_SLOT_ENEMY_SLASH_YELLOW: String = "vfx_enemy_slash_yellow"
const VFX_SLOT_ENEMY_SLASH_RED: String = "vfx_enemy_slash_red"
const VFX_SLOT_TIMING_RING_YELLOW: String = "vfx_enemy_timing_ring_yellow"
const VFX_SLOT_BOSS_SLAM_ARC_YELLOW: String = "vfx_boss_slam_arc_yellow"
const VFX_SLOT_BOSS_SLAM_HEAVY_RED: String = "vfx_boss_slam_heavy_red"
const VFX_SLOT_PLANT_WHIP_YELLOW: String = "vfx_enemy_plant_whip_yellow"

## 正式 VFX 精靈表設定（格數、Unscaled FPS、尺寸、是否 Additive 發光混色）
const VFX_SHEET_SPECS: Dictionary = {
	"vfx_hit_spark_light": {"path": "res://assets/vfx/juice/vfx_hit_spark_light_1x4.png", "frames": 4, "fps": 22.0, "pixel_size": 0.0085, "additive": true},
	"vfx_hit_spark_heavy": {"path": "res://assets/vfx/juice/vfx_hit_spark_heavy_1x6.png", "frames": 6, "fps": 22.0, "pixel_size": 0.0110, "additive": true},
	"vfx_parry_spark": {"path": "res://assets/vfx/juice/vfx_parry_spark_1x6.png", "frames": 6, "fps": 20.0, "pixel_size": 0.0135, "additive": true},
	"vfx_enemy_glint": {"path": "res://assets/vfx/juice/vfx_enemy_glint_red_1x4.png", "frames": 4, "fps": 16.0, "pixel_size": 0.0115, "additive": true},
	"vfx_enemy_glint_yellow": {"path": "res://assets/vfx/juice/vfx_enemy_glint_white_1x4.png", "frames": 4, "fps": 15.0, "pixel_size": 0.0135, "additive": true, "tint": Color(1.35, 1.15, 0.22, 1.0)},
	"vfx_enemy_glint_white": {"path": "res://assets/vfx/juice/vfx_enemy_glint_white_1x4.png", "frames": 4, "fps": 16.0, "pixel_size": 0.0105, "additive": true},
	"vfx_smear_gold": {"path": "res://assets/vfx/juice/vfx_smear_slash_arc_gold_1x4.png", "frames": 4, "fps": 22.0, "pixel_size": 0.0085, "additive": true},
	"vfx_smear_cyan": {"path": "res://assets/vfx/juice/vfx_smear_slash_arc_white_cyan_1x4.png", "frames": 4, "fps": 22.0, "pixel_size": 0.0085, "additive": true},
	# 敵方可格擋黃色揮砍 / 不可格擋紅色揮砍（優先讀取 enemy_attack 專檔，未匯入前以 juice 揮砍弧精準分色）
	"vfx_enemy_slash_yellow": {"path": "res://assets/vfx/enemy_attack/vfx_enemy_slash_yellow_1x4.png", "fallback_path": "res://assets/vfx/juice/vfx_smear_slash_arc_gold_1x4.png", "frames": 4, "fps": 20.0, "pixel_size": 0.0095, "additive": true, "tint": Color(1.30, 1.12, 0.22, 1.0)},
	"vfx_enemy_slash_red": {"path": "res://assets/vfx/enemy_attack/vfx_enemy_slash_red_1x4.png", "fallback_path": "res://assets/vfx/juice/vfx_smear_slash_arc_white_cyan_1x4.png", "frames": 4, "fps": 20.0, "pixel_size": 0.0110, "additive": true, "tint": Color(1.40, 0.20, 0.18, 1.0)},
	"vfx_enemy_timing_ring_yellow": {"path": "res://assets/vfx/specials/vfx_timing_ring_yellow_3phase_1x10.png", "fallback_path": "res://assets/vfx/enemy_attack/vfx_enemy_timing_ring_yellow_1x6.png", "frames": 10, "fps": 20.0, "pixel_size": 0.00625, "additive": true},
	# ART-SP-P0-WIRE：待玩法實作之特種兵新招特效預先登記
	"vfx_telegraph_line_red_3phase": {"path": "res://assets/vfx/specials/vfx_telegraph_line_red_3phase_1x10.png", "frames": 10, "fps": 20.0, "pixel_size": 0.0080, "additive": true},
	"vfx_cavalry_sweep_arc_gold": {"path": "res://assets/vfx/specials/vfx_cavalry_sweep_arc_gold_1x10.png", "frames": 10, "fps": 24.0, "pixel_size": 0.0110, "additive": true},
	"vfx_assassin_spin_ring_gold": {"path": "res://assets/vfx/specials/vfx_assassin_spin_ring_gold_1x10.png", "frames": 10, "fps": 24.0, "pixel_size": 0.0110, "additive": true},
	"vfx_lancer_ground_spike_erupt": {"path": "res://assets/vfx/specials/vfx_lancer_ground_spike_erupt_1x12.png", "frames": 12, "fps": 20.0, "pixel_size": 0.0110, "additive": false},
	"vfx_boss_slam_arc_yellow": {"path": "res://assets/vfx/enemy_attack/vfx_boss_slam_arc_yellow_1x5.png", "frames": 5, "fps": 16.0, "pixel_size": 0.0165, "additive": true},
	"vfx_boss_slam_heavy_red": {"path": "res://assets/vfx/enemy_attack/vfx_boss_slam_heavy_red_1x6.png", "frames": 6, "fps": 16.0, "pixel_size": 0.0185, "additive": true},
	"vfx_enemy_plant_whip_yellow": {"path": "res://assets/vfx/enemy_attack/vfx_enemy_plant_whip_yellow_1x5.png", "frames": 5, "fps": 18.0, "pixel_size": 0.0110, "additive": true},
}

## 5B. 集中化音效設定表（對齊 TinySoul_SFX_Pack/README.md 建議 volume_db、變體與防爆音節流）
## AudioStreamPlayer 播放獨立於 Engine.time_scale，不受 Hitstop／子彈時間變形拖慢。
const SFX_POOL_SIZE: int = 12
const SFX_SPECS: Dictionary = {
	# 五大武器完美機制
	"sfx_parry_clang": {
		"paths": ["res://assets/sfx/sfx_parry_clang.wav"],
		"volume_db": -2.0, "pitch_min": 0.97, "pitch_max": 1.03, "min_interval": 0.05,
	},
	"sfx_deflect_ring": {
		"paths": ["res://assets/sfx/sfx_deflect_ring.wav"],
		"volume_db": -2.0, "pitch_min": 0.97, "pitch_max": 1.03, "min_interval": 0.05,
	},
	"sfx_foresight_whoosh": {
		"paths": ["res://assets/sfx/sfx_foresight_whoosh.wav"],
		"volume_db": -3.0, "pitch_min": 0.97, "pitch_max": 1.03, "min_interval": 0.06,
	},
	"sfx_perfect_reload": {
		"paths": ["res://assets/sfx/sfx_perfect_reload.wav"],
		"volume_db": -3.0, "pitch_min": 0.97, "pitch_max": 1.03, "min_interval": 0.05,
	},
	"sfx_strong_beat": {
		"paths": ["res://assets/sfx/sfx_strong_beat.wav"],
		"volume_db": -3.0, "pitch_min": 0.97, "pitch_max": 1.03, "min_interval": 0.05,
	},
	# 基礎打擊感（多變體隨機＋pitch_scale 0.95~1.05）
	"sfx_hit_light": {
		"paths": [
			"res://assets/sfx/sfx_hit_light_01.wav",
			"res://assets/sfx/sfx_hit_light_02.wav",
			"res://assets/sfx/sfx_hit_light_03.wav",
		],
		"volume_db": -8.0, "pitch_min": 0.95, "pitch_max": 1.05, "min_interval": 0.04,
	},
	"sfx_hit_heavy": {
		"paths": [
			"res://assets/sfx/sfx_hit_heavy_01.wav",
			"res://assets/sfx/sfx_hit_heavy_02.wav",
			"res://assets/sfx/sfx_hit_heavy_03.wav",
		],
		"volume_db": -5.0, "pitch_min": 0.95, "pitch_max": 1.05, "min_interval": 0.05,
	},
	"sfx_swing_whoosh": {
		"paths": [
			"res://assets/sfx/sfx_swing_whoosh_light_01.wav",
			"res://assets/sfx/sfx_swing_whoosh_light_02.wav",
			"res://assets/sfx/sfx_swing_whoosh_light_03.wav",
		],
		"volume_db": -10.0, "pitch_min": 0.95, "pitch_max": 1.05, "min_interval": 0.05,
	},
	"sfx_swing_whoosh_heavy": {
		"paths": [
			"res://assets/sfx/sfx_swing_whoosh_heavy_01.wav",
			"res://assets/sfx/sfx_swing_whoosh_heavy_02.wav",
			"res://assets/sfx/sfx_swing_whoosh_heavy_03.wav",
		],
		"volume_db": -7.0, "pitch_min": 0.95, "pitch_max": 1.05, "min_interval": 0.06,
	},
	"sfx_enemy_glint": {
		"paths": ["res://assets/sfx/sfx_enemy_glint.wav"],
		"volume_db": -6.0, "pitch_min": 0.97, "pitch_max": 1.03, "min_interval": 0.08,
	},
	# 首領與場地
	"sfx_boss_roar": {
		"paths": ["res://assets/sfx/sfx_boss_roar.wav"],
		"volume_db": -3.0, "pitch_min": 0.98, "pitch_max": 1.02, "min_interval": 0.25,
	},
	"sfx_rock_explode": {
		"paths": [
			"res://assets/sfx/sfx_rock_explode_01.wav",
			"res://assets/sfx/sfx_rock_explode_02.wav",
		],
		"volume_db": -4.0, "pitch_min": 0.95, "pitch_max": 1.05, "min_interval": 0.07,
	},
	"sfx_boss_kill_impact": {
		"paths": ["res://assets/sfx/sfx_boss_kill_impact.wav"],
		"volume_db": -2.0, "pitch_min": 1.00, "pitch_max": 1.00, "min_interval": 0.30,
	},
}

## 可選外部 PackedScene 與音效覆寫註冊表
var vfx_scene_overrides: Dictionary = {}
var sfx_stream_overrides: Dictionary = {}
var _vfx_tex_cache: Dictionary = {}
var _sfx_stream_cache: Dictionary = {}
var _sfx_pool: Array[AudioStreamPlayer] = []
var _sfx_pool_cursor: int = 0
var _sfx_last_played_usec: Dictionary = {}

## 完美機制排程子彈時間狀態（Hitstop 結束後切入 Slow-Mo，再平滑恢復，全 Unscaled）
var _pm_delay_rem: float = 0.0
var _pm_slowmo_rem: float = 0.0
var _pm_slowmo_max: float = 0.0
var _pm_slowmo_scale: float = 1.0

# ==============================================================================
# 執行期狀態（全 Unscaled Real Time）
# ==============================================================================
## 單體頓幀表：instance_id -> {"node": Node, "remaining": float, "sprites": Array[AnimatedSprite3D]}
var _frozen_entities: Dictionary = {}
var _vfx_anims: Array[Dictionary] = []
var _sprite_vfx_pool: Array[Sprite3D] = []
const MAX_SPRITE_VFX_POOL: int = 64
var _last_tick_usec: int = 0

## 首領斬殺衝擊幀狀態
var _impact_slowmo_remaining: float = 0.0
var _impact_flash_remaining: float = 0.0
var _impact_lines_remaining: float = 0.0
var _impact_layer: CanvasLayer = null
var _impact_overlay: _ImpactFrameOverlay = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_last_tick_usec = Time.get_ticks_usec()
	_ensure_impact_overlay()
	_init_sfx_pool()


func _init_sfx_pool() -> void:
	if not _sfx_pool.is_empty():
		return
	var has_sfx_bus: bool = AudioServer.get_bus_index("SFX") >= 0
	for i in range(SFX_POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.name = "CombatJuiceSfx_%d" % i
		p.bus = &"SFX" if has_sfx_bus else &"Master"
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(p)
		_sfx_pool.append(p)


func _process(_delta: float) -> void:
	var now_usec: int = Time.get_ticks_usec()
	var real_dt: float = clampf(float(now_usec - _last_tick_usec) / 1000000.0, 0.0, 0.05)
	_last_tick_usec = now_usec

	_tick_hitstops(real_dt)
	_tick_vfx_anims(real_dt)
	_tick_perfect_mechanic_slowmo(real_dt)
	_tick_impact_frame(real_dt)


## 取得目前幀的 Unscaled 真實時間步長（供任意腳本安全換算）
func get_unscaled_dt(scaled_delta: float) -> float:
	return clampf(scaled_delta / maxf(Engine.time_scale, 0.001), 0.0, 0.05)


# ==============================================================================
# Unscaled Per-Entity Hitstop（凍結攻擊者與受擊者動畫與物理）
# ==============================================================================
func trigger_hitstop(duration_sec: float, participants: Array) -> void:
	if duration_sec <= 0.0:
		return
	for raw in participants:
		if raw == null or not is_instance_valid(raw) or not (raw is Node):
			continue
		var node: Node = raw as Node
		var iid: int = node.get_instance_id()
		if _frozen_entities.has(iid):
			var entry: Dictionary = _frozen_entities[iid]
			entry["remaining"] = maxf(float(entry["remaining"]), duration_sec)
		else:
			var sprites: Array[AnimatedSprite3D] = _collect_playing_sprites(node)
			for sp in sprites:
				sp.pause()
			_frozen_entities[iid] = {
				"node": node,
				"remaining": duration_sec,
				"sprites": sprites,
			}


func is_node_frozen(node: Node) -> bool:
	if node == null or not is_instance_valid(node):
		return false
	return _frozen_entities.has(node.get_instance_id())


func _tick_hitstops(real_dt: float) -> void:
	if _frozen_entities.is_empty():
		return
	var expired: Array[int] = []
	for iid in _frozen_entities.keys():
		var entry: Dictionary = _frozen_entities[iid]
		var node: Variant = entry.get("node", null)
		if node == null or not is_instance_valid(node):
			expired.append(iid)
			continue
		var rem: float = float(entry["remaining"]) - real_dt
		entry["remaining"] = rem
		if rem <= 0.0:
			var sprites: Array = entry.get("sprites", [])
			for sp in sprites:
				if is_instance_valid(sp):
					(sp as AnimatedSprite3D).play()
			expired.append(iid)
	for iid in expired:
		_frozen_entities.erase(iid)


func _collect_playing_sprites(root: Node) -> Array[AnimatedSprite3D]:
	var result: Array[AnimatedSprite3D] = []
	if root is AnimatedSprite3D and (root as AnimatedSprite3D).is_playing():
		result.append(root as AnimatedSprite3D)
	for child in root.get_children():
		if child is AnimatedSprite3D and (child as AnimatedSprite3D).is_playing():
			result.append(child as AnimatedSprite3D)
		elif child.get_child_count() > 0:
			for sub in child.get_children():
				if sub is AnimatedSprite3D and (sub as AnimatedSprite3D).is_playing():
					result.append(sub as AnimatedSprite3D)
	return result


# ==============================================================================
# Directional Screen Shake（方向性微震）
# ==============================================================================
func trigger_directional_shake(direction: Vector3, intensity: float, duration: float) -> void:
	var dir: Vector3 = direction
	if dir.length_squared() < 0.0001:
		dir = Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0))
	dir = dir.normalized()
	screen_shake_requested.emit(dir, intensity, duration)


## 統一命中打擊感封裝：Hitstop + Directional Shake + Hit Spark 插槽
func play_hit_juice(
	attacker: Variant,
	target: Variant,
	hit_world_pos: Vector3,
	hit_dir: Vector3,
	is_heavy: bool = false
) -> void:
	var hs_dur: float = HITSTOP_HEAVY_SEC if is_heavy else HITSTOP_LIGHT_SEC
	var participants: Array = []
	if attacker != null and is_instance_valid(attacker):
		participants.append(attacker)
	if target != null and is_instance_valid(target):
		participants.append(target)
	trigger_hitstop(hs_dur, participants)

	var shake_amp: float = SHAKE_HEAVY_AMP if is_heavy else SHAKE_LIGHT_AMP
	var shake_dur: float = SHAKE_HEAVY_DUR if is_heavy else SHAKE_LIGHT_DUR
	trigger_directional_shake(hit_dir, shake_amp, shake_dur)

	var slot: String = VFX_SLOT_HIT_HEAVY if is_heavy else VFX_SLOT_HIT_LIGHT
	spawn_vfx_slot(slot, hit_world_pos, hit_dir)
	play_sfx_slot("sfx_hit_heavy" if is_heavy else "sfx_hit_light")


## 統一完美格擋回饋封裝：導向共用 trigger_perfect_mechanic("PARRY")
func play_parry_juice(defender: Variant, attacker: Variant, spark_world_pos: Vector3, _hit_dir: Vector3) -> void:
	trigger_perfect_mechanic("PARRY", spark_world_pos, defender, attacker)


# ==============================================================================
# 五大武器共用「完美機制回饋」統一觸發管線（Unscaled Real Time）
# ==============================================================================
func trigger_perfect_mechanic(
	mechanic_type: String,
	world_pos: Vector3,
	actor: Variant = null,
	target: Variant = null
) -> void:
	var key: String = mechanic_type.to_upper()
	var spec: Dictionary = PERFECT_MECHANIC_SPECS.get(key, PERFECT_MECHANIC_SPECS["PARRY"]) as Dictionary

	var hs_sec: float = float(spec.get("hitstop", 0.08))
	var sm_scale: float = float(spec.get("slowmo_scale", 0.30))
	var sm_sec: float = float(spec.get("slowmo_sec", 0.20))
	var col: Color = spec.get("color", Color(1.0, 0.95, 0.65, 1.0)) as Color
	var label_txt: String = str(spec.get("label", key + "!"))
	var sfx_id: String = str(spec.get("sfx_id", ""))
	var shake_amp: float = float(spec.get("shake_amp", 0.30))
	var shake_dur: float = float(spec.get("shake_dur", 0.18))
	var zoom_ratio: float = float(spec.get("zoom_punch", 0.93))

	# 1. 時間軸：Unscaled Hitstop → Slow-Mo → 平滑還原（絕不與 RTS 0.1x 或首領斬殺慢動作衝突）
	var participants: Array = []
	if actor != null and is_instance_valid(actor):
		participants.append(actor)
	if target != null and is_instance_valid(target):
		participants.append(target)
	trigger_hitstop(hs_sec, participants)
	_schedule_perfect_slowmo(hs_sec, sm_scale, sm_sec)

	# 2. 強視覺：2.0x 放大置頂圖層（render_priority = 60, no_depth_test = true）閃光＋衝擊波環
	_spawn_perfect_mechanic_burst(world_pos, col)
	if _impact_overlay != null:
		_impact_overlay.trigger_vignette_pulse(col, maxf(0.24, hs_sec + sm_sec))

	# 3. 鏡頭微幅推進回彈（Zoom Punch）＋方向性震動
	var dir: Vector3 = Vector3.RIGHT
	if actor is Node3D and target is Node3D and is_instance_valid(actor) and is_instance_valid(target):
		dir = (target as Node3D).global_position - (actor as Node3D).global_position
		dir.y = 0.0
	trigger_directional_shake(dir, shake_amp, shake_dur)
	zoom_punch_requested.emit(zoom_ratio, maxf(0.20, hs_sec + sm_sec))

	# 4. 專屬浮動大字（防重疊）與音效插槽
	GameEvents.counter_triggered.emit(label_txt, world_pos + Vector3(0.0, 0.95, 0.0))
	play_sfx_slot(sfx_id)


func register_sfx_override(sfx_id: String, stream: AudioStream) -> void:
	if stream != null:
		sfx_stream_overrides[sfx_id] = stream
	else:
		sfx_stream_overrides.erase(sfx_id)


func play_sfx_slot(sfx_id: String) -> void:
	if sfx_id.is_empty() or _sfx_pool.is_empty():
		return
	var spec: Dictionary = SFX_SPECS.get(sfx_id, {}) as Dictionary
	var now_usec: int = Time.get_ticks_usec()
	var min_int: float = float(spec.get("min_interval", 0.04))
	var last_usec: int = int(_sfx_last_played_usec.get(sfx_id, 0))
	if last_usec > 0 and float(now_usec - last_usec) / 1000000.0 < min_int:
		return

	var stream: AudioStream = sfx_stream_overrides.get(sfx_id, null) as AudioStream
	if stream == null:
		var paths: Array = spec.get("paths", []) as Array
		if not paths.is_empty():
			var chosen_path: String = str(paths[randi() % paths.size()])
			stream = _load_sfx_stream(chosen_path)
		else:
			for ext in [".wav", ".ogg"]:
				var fallback_path: String = "res://assets/sfx/%s%s" % [sfx_id, ext]
				stream = _load_sfx_stream(fallback_path)
				if stream != null:
					break
	if stream == null:
		return

	var player: AudioStreamPlayer = _acquire_sfx_player()
	player.stream = stream
	player.volume_db = float(spec.get("volume_db", -4.0))
	var pmin: float = float(spec.get("pitch_min", 0.95))
	var pmax: float = float(spec.get("pitch_max", 1.05))
	player.pitch_scale = randf_range(pmin, pmax) if pmax > pmin else pmin
	player.play()
	_sfx_last_played_usec[sfx_id] = now_usec


func _load_sfx_stream(path: String) -> AudioStream:
	if path.is_empty():
		return null
	if _sfx_stream_cache.has(path):
		return _sfx_stream_cache[path] as AudioStream
	if ResourceLoader.exists(path):
		var st: AudioStream = load(path) as AudioStream
		if st != null:
			_sfx_stream_cache[path] = st
			return st
	return null


func _acquire_sfx_player() -> AudioStreamPlayer:
	for p in _sfx_pool:
		if not p.playing:
			return p
	var chosen: AudioStreamPlayer = _sfx_pool[_sfx_pool_cursor % _sfx_pool.size()]
	_sfx_pool_cursor += 1
	return chosen


func _schedule_perfect_slowmo(delay_sec: float, target_scale: float, duration_sec: float) -> void:
	if duration_sec <= 0.0 or is_impact_slowmo_active():
		return
	# RTS 0.1x 期間不覆蓋為較快倍率
	if is_instance_valid(ArenaManager.hero) and bool(ArenaManager.hero.get("is_rts_mode")):
		return
	_pm_delay_rem = maxf(0.0, delay_sec)
	_pm_slowmo_scale = clampf(target_scale, 0.12, 0.95)
	_pm_slowmo_max = duration_sec
	_pm_slowmo_rem = duration_sec


func _tick_perfect_mechanic_slowmo(real_dt: float) -> void:
	if _pm_slowmo_rem <= 0.0:
		return
	if is_impact_slowmo_active():
		_pm_slowmo_rem = 0.0
		_pm_delay_rem = 0.0
		return
	if is_instance_valid(ArenaManager.hero) and bool(ArenaManager.hero.get("is_rts_mode")):
		_pm_slowmo_rem = 0.0
		_pm_delay_rem = 0.0
		return
	if _pm_delay_rem > 0.0:
		_pm_delay_rem = maxf(0.0, _pm_delay_rem - real_dt)
		if _pm_delay_rem <= 0.0:
			Engine.time_scale = _pm_slowmo_scale
		return
	_pm_slowmo_rem = maxf(0.0, _pm_slowmo_rem - real_dt)
	var base_scale: float = ArenaManager.debug_time_scale
	if _pm_slowmo_rem <= 0.0:
		Engine.time_scale = base_scale
	else:
		# 後半段平滑插值回原 debug_time_scale
		var progress: float = 1.0 - (_pm_slowmo_rem / maxf(0.01, _pm_slowmo_max))
		if progress > 0.55:
			var blend: float = (progress - 0.55) / 0.45
			Engine.time_scale = lerpf(_pm_slowmo_scale, base_scale, blend * blend)
		else:
			Engine.time_scale = _pm_slowmo_scale


func _spawn_perfect_mechanic_burst(world_pos: Vector3, col: Color) -> void:
	var host: Node = get_tree().current_scene
	if host == null or not is_instance_valid(host):
		return
	# 1. 放大 2.0x 置頂正式彈刀火花（若存在）
	var sp: Node3D = spawn_vfx_slot(VFX_SLOT_PARRY_SPARK, world_pos, Vector3.RIGHT, host)
	if sp != null and is_instance_valid(sp):
		sp.scale = Vector3.ONE * 2.0
		if sp is Sprite3D:
			var sp3: Sprite3D = sp as Sprite3D
			sp3.modulate = Color(col.r * 1.2, col.g * 1.2, col.b * 1.2, 1.0)
			sp3.render_priority = 60
			sp3.no_depth_test = true

	# 2. 置頂 2.0x 專屬色光衝擊波環（絕不被單位與石頭遮擋）
	var ring_root := Node3D.new()
	ring_root.name = "PerfectMechanicRing"
	host.add_child(ring_root)
	ring_root.global_position = world_pos
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.55
	torus.outer_radius = 0.74
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true
	mat.render_priority = 58
	mat.albedo_color = Color(col.r, col.g, col.b, 0.96)
	torus.material = mat
	ring.mesh = torus
	ring.rotation_degrees.x = 90.0
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring_root.add_child(ring)
	_vfx_anims.append({
		"kind": "parry_ring",
		"node": ring_root,
		"mat": mat,
		"start_alpha": 0.96,
		"elapsed": 0.0,
		"duration": 0.28,
		"free_on_end": true,
	})


# ==============================================================================
# VFX 掛點插槽（若外部 VFX 尚未匯入，使用簡易幾何閃光佔位）
# ==============================================================================
func register_vfx_override(slot_id: String, scene: PackedScene) -> void:
	if scene != null:
		vfx_scene_overrides[slot_id] = scene
	else:
		vfx_scene_overrides.erase(slot_id)


func get_attack_frame_spec(key: String, is_ranged: bool = false, anim_name: String = "") -> Dictionary:
	if not anim_name.is_empty():
		var composite: String = "%s__%s" % [key, anim_name]
		if ATTACK_FRAME_TABLE.has(composite):
			return ATTACK_FRAME_TABLE[composite] as Dictionary
	if ATTACK_FRAME_TABLE.has(key):
		return ATTACK_FRAME_TABLE[key] as Dictionary
	return ATTACK_FRAME_TABLE["default_ranged" if is_ranged else "default_melee"] as Dictionary


func log_hit_frame(unit_name: String, anim_name: String, frame_idx: int, active_frames: Array, detail: String = "") -> void:
	if not debug_log_hit_frames:
		return
	var msg: String = "[HIT_FRAME] %s | anim=%s | frame=%d | active=%s%s" % [
		unit_name, anim_name, frame_idx, str(active_frames), (" | " + detail) if not detail.is_empty() else ""
	]
	debug_last_frame_log = msg
	print(msg)
	debug_frame_logged.emit(msg)


func spawn_debug_hitbox_sector(origin: Vector3, forward: Vector3, radius: float, arc_deg: float, col: Color = Color(0.18, 1.0, 0.35, 0.38), duration: float = 0.16) -> void:
	if not debug_show_hitboxes:
		return
	var host: Node = get_tree().current_scene
	if host == null or not is_instance_valid(host):
		return
	var fwd := Vector3(forward.x, 0.0, forward.z).normalized()
	if fwd.length_squared() < 0.0001:
		fwd = Vector3.RIGHT
	var base_yaw: float = atan2(fwd.z, fwd.x)
	var half_rad: float = deg_to_rad(arc_deg * 0.5)
	var segs: int = 16
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(segs):
		var a0: float = base_yaw - half_rad + (float(i) / float(segs)) * (half_rad * 2.0)
		var a1: float = base_yaw - half_rad + (float(i + 1) / float(segs)) * (half_rad * 2.0)
		st.add_vertex(Vector3.ZERO)
		st.add_vertex(Vector3(cos(a1) * radius, 0.0, sin(a1) * radius))
		st.add_vertex(Vector3(cos(a0) * radius, 0.0, sin(a0) * radius))
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.no_depth_test = true
	mat.render_priority = 52
	mat.albedo_color = col
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(mi)
	mi.global_position = Vector3(origin.x, 0.10, origin.z)
	_vfx_anims.append({
		"kind": "parry_ring",
		"node": mi,
		"mat": mat,
		"start_alpha": col.a,
		"elapsed": 0.0,
		"duration": maxf(0.08, duration),
		"free_on_end": true,
	})


func spawn_debug_hitbox_circle(center: Vector3, radius: float, col: Color = Color(1.0, 0.28, 0.22, 0.34), duration: float = 0.18) -> void:
	if not debug_show_hitboxes:
		return
	var host: Node = get_tree().current_scene
	if host == null or not is_instance_valid(host):
		return
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = 0.04
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true
	mat.render_priority = 52
	mat.albedo_color = col
	cyl.material = mat
	mi.mesh = cyl
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(mi)
	mi.global_position = Vector3(center.x, 0.10, center.z)
	_vfx_anims.append({
		"kind": "parry_ring",
		"node": mi,
		"mat": mat,
		"start_alpha": col.a,
		"elapsed": 0.0,
		"duration": maxf(0.08, duration),
		"free_on_end": true,
	})


func _exit_tree() -> void:
	for sp in _sprite_vfx_pool:
		if is_instance_valid(sp):
			sp.free()
	_sprite_vfx_pool.clear()
	AiProjectile.clear_pool()


func _acquire_pooled_sprite(host: Node) -> Sprite3D:
	var sp: Sprite3D = null
	while not _sprite_vfx_pool.is_empty():
		var cand: Sprite3D = _sprite_vfx_pool.pop_back() as Sprite3D
		if is_instance_valid(cand):
			sp = cand
			break
	if sp == null:
		sp = Sprite3D.new()
	sp.visible = true
	sp.scale = Vector3.ONE
	sp.rotation = Vector3.ZERO
	sp.flip_h = false
	sp.modulate = Color.WHITE
	sp.shaded = false
	sp.no_depth_test = true
	sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	if sp.get_parent() != host:
		if sp.get_parent() != null:
			sp.get_parent().remove_child(sp)
		host.add_child(sp)
	return sp


func _release_pooled_sprite(sp: Sprite3D) -> void:
	if not is_instance_valid(sp):
		return
	sp.visible = false
	if sp.get_parent() != null:
		sp.get_parent().remove_child(sp)
	if _sprite_vfx_pool.size() < MAX_SPRITE_VFX_POOL:
		_sprite_vfx_pool.append(sp)
	else:
		sp.queue_free()


func spawn_vfx_slot(slot_id: String, world_pos: Vector3, direction: Vector3 = Vector3.RIGHT, parent: Node = null) -> Node3D:
	var host: Node = parent
	if host == null:
		host = get_tree().current_scene
	if host == null or not is_instance_valid(host):
		return null

	# 1. 若外部美術已掛載 PackedScene，優先實例化
	if vfx_scene_overrides.has(slot_id):
		var ps: PackedScene = vfx_scene_overrides[slot_id] as PackedScene
		if ps != null:
			var inst: Node = ps.instantiate()
			host.add_child(inst)
			if inst is Node3D:
				(inst as Node3D).global_position = world_pos
				return inst as Node3D
			return null

	if slot_id == VFX_SLOT_ENEMY_GLINT or slot_id == VFX_SLOT_ENEMY_GLINT_YELLOW:
		play_sfx_slot("sfx_enemy_glint")

	# 2. 優先使用 TinySoul_Master/06_vfx/ 正式去背像素 VFX 橫條（Nearest + Unscaled 播幀）
	if VFX_SHEET_SPECS.has(slot_id):
		var spec: Dictionary = VFX_SHEET_SPECS[slot_id] as Dictionary
		var tex_path: String = str(spec.get("path", ""))
		var tex: Texture2D = _load_vfx_tex(tex_path)
		if tex == null and spec.has("fallback_path"):
			tex = _load_vfx_tex(str(spec.get("fallback_path", "")))
		if tex != null:
			var sp: Sprite3D = _acquire_pooled_sprite(host)
			sp.name = slot_id
			sp.set_meta("vfx_slot_id", slot_id)
			sp.texture = tex
			var frames: int = int(spec.get("frames", 4))
			sp.hframes = maxi(1, frames)
			sp.vframes = 1
			sp.frame = 0
			sp.pixel_size = float(spec.get("pixel_size", 0.009))
			sp.render_priority = 55 if slot_id.begins_with("vfx_enemy_glint") else 45
			if spec.has("tint"):
				sp.modulate = spec["tint"] as Color
			elif bool(spec.get("additive", true)):
				sp.modulate = Color(1.15, 1.15, 1.15, 1.0)
			if direction.x < -0.01:
				sp.flip_h = true
			sp.global_position = world_pos
			var fps: float = maxf(1.0, float(spec.get("fps", 20.0)))
			_vfx_anims.append({
				"kind": "sprite_sheet",
				"node": sp,
				"frames": frames,
				"elapsed": 0.0,
				"duration": float(frames) / fps,
				"free_on_end": true,
				"pooled_sprite": true,
			})
			return sp

	# 3. 簡易幾何／顏色閃光佔位（保底回退）
	var root := Node3D.new()
	root.name = slot_id
	root.set_meta("vfx_slot_id", slot_id)
	host.add_child(root)
	root.global_position = world_pos

	match slot_id:
		VFX_SLOT_HIT_LIGHT:
			_build_placeholder_spark(root, Color(1.0, 0.96, 0.78, 0.95), 0.55, 4, 0.12)
		VFX_SLOT_HIT_HEAVY:
			_build_placeholder_spark(root, Color(1.0, 0.68, 0.18, 1.0), 0.95, 6, 0.18)
		VFX_SLOT_PARRY_SPARK:
			_build_placeholder_parry_burst(root, 0.24)
		VFX_SLOT_ENEMY_GLINT:
			_build_placeholder_glint(root, 0.26)
		_:
			_build_placeholder_spark(root, Color(1.0, 1.0, 1.0, 0.9), 0.5, 4, 0.12)

	if direction.length_squared() > 0.001:
		root.rotation.y = atan2(direction.x, direction.z)
	return root


func _build_placeholder_spark(root: Node3D, col: Color, radius: float, rays: int, duration: float) -> void:
	var base_angle: float = randf_range(0.0, TAU)
	for i in range(rays):
		var mi := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(radius, radius * 0.16)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.billboard_keep_scale = true
		mat.no_depth_test = true
		mat.render_priority = 40
		mat.albedo_color = col
		qm.material = mat
		mi.mesh = qm
		mi.rotation.z = base_angle + (float(i) / float(rays)) * PI
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)

	_vfx_anims.append({
		"kind": "spark",
		"node": root,
		"elapsed": 0.0,
		"duration": maxf(0.02, duration),
		"free_on_end": true,
	})


func _build_placeholder_parry_burst(root: Node3D, duration: float) -> void:
	# 金白雙十字星芒＋外擴光環
	_build_placeholder_spark(root, Color(1.0, 0.94, 0.42, 1.0), 1.35, 4, duration)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.35
	torus.outer_radius = 0.48
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true
	mat.render_priority = 42
	mat.albedo_color = Color(1.0, 0.98, 0.85, 0.95)
	torus.material = mat
	ring.mesh = torus
	ring.rotation_degrees.x = 90.0
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ring)

	_vfx_anims.append({
		"kind": "parry_ring",
		"node": ring,
		"mat": mat,
		"start_alpha": mat.albedo_color.a,
		"elapsed": 0.0,
		"duration": maxf(0.02, duration),
		"free_on_end": false,
	})


func _build_placeholder_glint(root: Node3D, duration: float) -> void:
	# 紅白前搖預警四角閃星（0.25s～0.35s 判定前提示）
	var specs: Array = [
		{"size": Vector2(1.15, 0.14), "rot": 0.0, "col": Color(1.0, 0.22, 0.22, 0.98)},
		{"size": Vector2(0.14, 1.15), "rot": 0.0, "col": Color(1.0, 0.22, 0.22, 0.98)},
		{"size": Vector2(0.70, 0.12), "rot": PI * 0.25, "col": Color(1.0, 0.98, 0.96, 1.0)},
		{"size": Vector2(0.12, 0.70), "rot": PI * 0.25, "col": Color(1.0, 0.98, 0.96, 1.0)},
	]
	for sp in specs:
		var mi := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = sp["size"] as Vector2
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.billboard_keep_scale = true
		mat.no_depth_test = true
		mat.render_priority = 45
		mat.albedo_color = sp["col"] as Color
		qm.material = mat
		mi.mesh = qm
		mi.rotation.z = float(sp["rot"])
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)

	root.scale = Vector3.ONE * 0.25
	_vfx_anims.append({
		"kind": "glint",
		"node": root,
		"elapsed": 0.0,
		"duration": maxf(0.02, duration),
		"free_on_end": true,
	})


## 通用 Sprite 序列幀生成接口（供 gapfill / enemy_attack 1×N 橫條統一取代程式 Mesh 暫代）
func spawn_sprite_vfx(
	tex_path: String,
	world_pos: Vector3,
	frames: int = 6,
	fps: float = 16.0,
	pixel_size: float = 0.010,
	direction: Vector3 = Vector3.RIGHT,
	parent: Node = null,
	tint: Color = Color.WHITE,
	flat_ground: bool = false,
	loop_duration: float = 0.0
) -> Sprite3D:
	var host: Node = parent if (parent != null and is_instance_valid(parent)) else get_tree().current_scene
	if host == null or not is_instance_valid(host):
		return null
	var tex: Texture2D = _load_vfx_tex(tex_path)
	if tex == null:
		return null
	var sp: Sprite3D = _acquire_pooled_sprite(host)
	sp.texture = tex
	sp.hframes = maxi(1, frames)
	sp.vframes = 1
	sp.frame = 0
	sp.pixel_size = pixel_size
	sp.transparent = true
	sp.modulate = tint
	sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not sp.is_in_group("arena_transient_fx"):
		sp.add_to_group("arena_transient_fx")
	if flat_ground:
		sp.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		sp.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		sp.no_depth_test = true
		sp.render_priority = 12
	else:
		sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sp.rotation = Vector3.ZERO
		sp.no_depth_test = true
		sp.render_priority = 44
		sp.flip_h = direction.x < -0.01
	sp.global_position = world_pos
	var dur: float = loop_duration if loop_duration > 0.0 else (float(maxi(1, frames)) / maxf(1.0, fps))
	_vfx_anims.append({
		"kind": "sprite_sheet",
		"node": sp,
		"frames": maxi(1, frames),
		"fps": maxf(1.0, fps),
		"loop": loop_duration > 0.0,
		"elapsed": 0.0,
		"duration": dur,
		"free_on_end": true,
		"pooled_sprite": true,
	})
	return sp


func _load_vfx_tex(tex_path: String) -> Texture2D:
	if tex_path.is_empty():
		return null
	if _vfx_tex_cache.has(tex_path):
		return _vfx_tex_cache[tex_path] as Texture2D
	if ResourceLoader.exists(tex_path):
		var t: Texture2D = load(tex_path) as Texture2D
		if t != null:
			_vfx_tex_cache[tex_path] = t
			return t
	return null


## 由外向內縮小的倒數時機圈（Timing Ring）：正式採用 vfx_enemy_timing_ring_yellow_1x6.png 精靈圖（紅色版同圖染紅）
func spawn_parry_timing_ring(
	world_pos: Vector3,
	game_lead_sec: float = 0.28,
	col: Color = Color(1.0, 0.90, 0.20, 0.92),
	start_radius: float = 1.25
) -> Node3D:
	var host: Node = get_tree().current_scene
	if host == null or not is_instance_valid(host):
		return null
	var real_dur: float = clampf(game_lead_sec / maxf(Engine.time_scale, 0.1), 0.14, 1.5)
	var ring_path: String = "res://assets/vfx/specials/vfx_timing_ring_yellow_3phase_1x10.png"
	var ring_frames: int = 10
	if not ResourceLoader.exists(ring_path):
		ring_path = "res://assets/vfx/enemy_attack/vfx_enemy_timing_ring_yellow_1x6.png"
		ring_frames = 6
	if ResourceLoader.exists(ring_path):
		var tex: Texture2D = load(ring_path) as Texture2D
		if tex != null:
			var sp := Sprite3D.new()
			sp.name = "ParryTimingRingSprite"
			sp.texture = tex
			sp.hframes = ring_frames
			sp.vframes = 1
			sp.frame = 0
			sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			sp.shaded = false
			sp.transparent = true
			sp.no_depth_test = true
			sp.render_priority = 54
			sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var cell_w: float = maxf(1.0, float(tex.get_width()) / float(ring_frames))
			sp.pixel_size = (start_radius * 2.0) / cell_w
			# 黃色版保留原圖色澤，紅色版同圖染紅
			var is_red_tint: bool = col.r > 0.75 and col.g < 0.45
			sp.modulate = Color(1.45, 0.22, 0.18, col.a) if is_red_tint else Color(1.0, 1.0, 1.0, col.a)
			host.add_child(sp)
			sp.global_position = world_pos
			_vfx_anims.append({
				"kind": "sprite_sheet",
				"node": sp,
				"frames": ring_frames,
				"fps": float(ring_frames) / real_dur,
				"loop": false,
				"elapsed": 0.0,
				"duration": real_dur,
				"free_on_end": true,
			})
			return sp
	return null


func _tick_vfx_anims(real_dt: float) -> void:
	if _vfx_anims.is_empty():
		return
	for i in range(_vfx_anims.size() - 1, -1, -1):
		var anim: Dictionary = _vfx_anims[i]
		var node: Variant = anim.get("node", null)
		if node == null or not is_instance_valid(node):
			_vfx_anims.remove_at(i)
			continue
		var elapsed: float = float(anim["elapsed"]) + real_dt
		anim["elapsed"] = elapsed
		var dur: float = float(anim["duration"])
		var t: float = clampf(elapsed / dur, 0.0, 1.0)
		var kind: String = str(anim.get("kind", "spark"))
		var n3: Node3D = node as Node3D

		match kind:
			"sprite_sheet":
				if n3 is Sprite3D:
					var sp3: Sprite3D = n3 as Sprite3D
					var total_f: int = maxi(1, int(anim.get("frames", 4)))
					if bool(anim.get("loop", false)):
						var lfps: float = maxf(1.0, float(anim.get("fps", 12.0)))
						sp3.frame = int(elapsed * lfps) % total_f
					else:
						sp3.frame = clampi(int(floor(t * float(total_f))), 0, total_f - 1)
			"spark":
				if t < 0.45:
					var u: float = t / 0.45
					var ease_out: float = 1.0 - (1.0 - u) * (1.0 - u)
					n3.scale = Vector3.ONE * lerpf(1.0, 1.45, ease_out)
				else:
					var u2: float = (t - 0.45) / 0.55
					var ease_in: float = u2 * u2
					n3.scale = Vector3.ONE * lerpf(1.45, 0.15, ease_in)
			"timing_ring":
				var shrink_s: float = lerpf(1.0, 0.12, t)
				n3.scale = Vector3.ONE * shrink_s
				var tmat: StandardMaterial3D = anim.get("mat", null) as StandardMaterial3D
				if tmat != null:
					var tc: Color = tmat.albedo_color
					tc.a = lerpf(float(anim.get("start_alpha", 0.92)), 1.0, t) if t < 0.85 else lerpf(1.0, 0.0, (t - 0.85) / 0.15)
					tmat.albedo_color = tc
			"parry_ring":
				var ease_cubic: float = 1.0 - pow(1.0 - t, 3.0)
				n3.scale = Vector3.ONE * lerpf(1.0, 2.4, ease_cubic)
				var mat: StandardMaterial3D = anim.get("mat", null) as StandardMaterial3D
				if mat != null:
					var col: Color = mat.albedo_color
					col.a = lerpf(float(anim.get("start_alpha", 0.95)), 0.0, t)
					mat.albedo_color = col
			"glint":
				if t < 0.42:
					var u: float = t / 0.42
					var overshoot: float = 1.0 + 1.70158 * pow(u - 1.0, 3.0) + 0.70158 * pow(u - 1.0, 2.0)
					n3.scale = Vector3.ONE * maxf(0.05, lerpf(0.25, 1.25, overshoot))
				else:
					var u2: float = (t - 0.42) / 0.58
					var ease_in: float = u2 * u2
					n3.scale = Vector3.ONE * lerpf(1.25, 0.08, ease_in)

		if t >= 1.0:
			if bool(anim.get("pooled_sprite", false)) and is_instance_valid(n3) and n3 is Sprite3D:
				_release_pooled_sprite(n3 as Sprite3D)
			elif bool(anim.get("free_on_end", false)) and is_instance_valid(n3):
				n3.queue_free()
			_vfx_anims.remove_at(i)


# ==============================================================================
# 首領斬殺衝擊幀（黑白高對比閃＋CanvasItem 放射集中線＋0.2x 慢動作 0.5s）
# ==============================================================================
func trigger_boss_impact_frame(boss_world_pos: Vector3 = Vector3.ZERO) -> void:
	_ensure_impact_overlay()
	_impact_flash_remaining = IMPACT_FRAME_FLASH_SEC
	_impact_lines_remaining = IMPACT_FRAME_LINES_SEC
	_impact_slowmo_remaining = IMPACT_FRAME_SLOWMO_SEC

	Engine.time_scale = IMPACT_FRAME_SLOWMO_SCALE
	play_sfx_slot("sfx_boss_kill_impact")
	trigger_directional_shake(Vector3(0.0, 1.0, 0.35), SHAKE_KILL_AMP, SHAKE_KILL_DUR)

	var screen_center := Vector2(0.5, 0.5)
	var vp: Viewport = get_viewport()
	if vp != null:
		var cam: Camera3D = vp.get_camera_3d()
		var vp_size: Vector2 = vp.get_visible_rect().size
		if cam != null and vp_size.x > 1.0 and vp_size.y > 1.0 and not cam.is_position_behind(boss_world_pos):
			var sp: Vector2 = cam.unproject_position(boss_world_pos + Vector3(0.0, 1.6, 0.0))
			screen_center = Vector2(clampf(sp.x / vp_size.x, 0.15, 0.85), clampf(sp.y / vp_size.y, 0.15, 0.85))
	if _impact_overlay != null:
		_impact_overlay.start_effect(screen_center, IMPACT_FRAME_FLASH_SEC, IMPACT_FRAME_LINES_SEC)


func is_impact_slowmo_active() -> bool:
	return _impact_slowmo_remaining > 0.0


func _tick_impact_frame(real_dt: float) -> void:
	if _impact_flash_remaining > 0.0:
		_impact_flash_remaining = maxf(0.0, _impact_flash_remaining - real_dt)
	if _impact_lines_remaining > 0.0:
		_impact_lines_remaining = maxf(0.0, _impact_lines_remaining - real_dt)
	if _impact_overlay != null:
		_impact_overlay.tick_unscaled(real_dt)

	if _impact_slowmo_remaining > 0.0:
		_impact_slowmo_remaining = maxf(0.0, _impact_slowmo_remaining - real_dt)
		if _impact_slowmo_remaining <= 0.0:
			_restore_time_scale_after_impact()


func _restore_time_scale_after_impact() -> void:
	var target_scale: float = ArenaManager.debug_time_scale
	if is_instance_valid(ArenaManager.hero) and bool(ArenaManager.hero.get("is_rts_mode")):
		target_scale = 0.1
	Engine.time_scale = target_scale


func _ensure_impact_overlay() -> void:
	if _impact_layer != null and is_instance_valid(_impact_layer):
		return
	_impact_layer = CanvasLayer.new()
	_impact_layer.name = "CombatJuiceImpactLayer"
	_impact_layer.layer = 95
	add_child(_impact_layer)

	_impact_overlay = _ImpactFrameOverlay.new()
	_impact_overlay.name = "ImpactFrameOverlay"
	_impact_layer.add_child(_impact_overlay)


# ==============================================================================
# 內部 CanvasItem：黑白高對比閃＋放射集中線（完全 Unscaled 驅動）
# ==============================================================================
class _ImpactFrameOverlay extends Control:
	var _flash_rem: float = 0.0
	var _flash_max: float = 0.11
	var _lines_rem: float = 0.0
	var _lines_max: float = 0.48
	var _center_norm: Vector2 = Vector2(0.5, 0.5)
	var _vignette_rem: float = 0.0
	var _vignette_max: float = 0.25
	var _vignette_col: Color = Color(1.0, 0.95, 0.65, 1.0)
	var _line_angles: PackedFloat32Array = PackedFloat32Array()
	var _line_widths: PackedFloat32Array = PackedFloat32Array()
	var _line_inners: PackedFloat32Array = PackedFloat32Array()

	func _ready() -> void:
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		visible = false

	func start_effect(center_norm: Vector2, flash_dur: float, lines_dur: float) -> void:
		_center_norm = center_norm
		_flash_rem = flash_dur
		_flash_max = maxf(0.01, flash_dur)
		_lines_rem = lines_dur
		_lines_max = maxf(0.01, lines_dur)
		_line_angles.clear()
		_line_widths.clear()
		_line_inners.clear()
		var count: int = 44
		for i in range(count):
			var ang: float = (float(i) / float(count)) * TAU + randf_range(-0.045, 0.045)
			_line_angles.append(ang)
			_line_widths.append(randf_range(2.2, 6.5))
			_line_inners.append(randf_range(0.18, 0.34))
		visible = true
		queue_redraw()

	func trigger_vignette_pulse(col: Color, duration: float) -> void:
		_vignette_col = col
		_vignette_max = maxf(0.08, duration)
		_vignette_rem = _vignette_max
		visible = true
		queue_redraw()

	func tick_unscaled(real_dt: float) -> void:
		if _flash_rem <= 0.0 and _lines_rem <= 0.0 and _vignette_rem <= 0.0:
			return
		_flash_rem = maxf(0.0, _flash_rem - real_dt)
		_lines_rem = maxf(0.0, _lines_rem - real_dt)
		_vignette_rem = maxf(0.0, _vignette_rem - real_dt)
		if _flash_rem <= 0.0 and _lines_rem <= 0.0 and _vignette_rem <= 0.0:
			visible = false
		queue_redraw()

	func _draw() -> void:
		if not visible:
			return
		var sz: Vector2 = size
		if sz.x <= 1.0 or sz.y <= 1.0:
			return
		var center := Vector2(sz.x * _center_norm.x, sz.y * _center_norm.y)
		var max_r: float = sz.length()

		# 0. 完美機制螢幕邊緣色光暗角脈衝（Screen Flash / Vignette）
		if _vignette_rem > 0.0:
			var va: float = clampf(_vignette_rem / maxf(0.01, _vignette_max), 0.0, 1.0)
			var edge_w: float = minf(sz.x, sz.y) * 0.09
			var edge_c := Color(_vignette_col.r, _vignette_col.g, _vignette_col.b, va * 0.34)
			draw_rect(Rect2(0.0, 0.0, sz.x, edge_w), edge_c)
			draw_rect(Rect2(0.0, sz.y - edge_w, sz.x, edge_w), edge_c)
			draw_rect(Rect2(0.0, edge_w, edge_w, sz.y - edge_w * 2.0), edge_c)
			draw_rect(Rect2(sz.x - edge_w, edge_w, edge_w, sz.y - edge_w * 2.0), edge_c)

		# 1. 黑白高對比閃（前 45% 純白高光閃 → 後 55% 反相深黑瞬間切回）
		if _flash_rem > 0.0:
			var t: float = 1.0 - (_flash_rem / _flash_max)
			if t < 0.45:
				draw_rect(Rect2(Vector2.ZERO, sz), Color(1.0, 1.0, 1.0, 0.88))
			else:
				var dark_a: float = clampf(1.0 - (t - 0.45) / 0.55, 0.0, 1.0) * 0.78
				draw_rect(Rect2(Vector2.ZERO, sz), Color(0.03, 0.03, 0.04, dark_a))

		# 2. 放射集中線（黑白雙層高對比速度線）
		if _lines_rem > 0.0:
			var alpha: float = clampf(_lines_rem / _lines_max, 0.0, 1.0)
			var is_white_phase: bool = _flash_rem > (_flash_max * 0.55)
			var primary_col: Color = Color(0.04, 0.04, 0.05, alpha * 0.92) if is_white_phase else Color(1.0, 1.0, 1.0, alpha * 0.92)
			var edge_col: Color = Color(1.0, 1.0, 1.0, alpha * 0.45) if is_white_phase else Color(0.05, 0.05, 0.06, alpha * 0.55)
			for i in range(_line_angles.size()):
				var ang: float = _line_angles[i]
				var dir := Vector2(cos(ang), sin(ang))
				var p0: Vector2 = center + dir * (max_r * _line_inners[i])
				var p1: Vector2 = center + dir * (max_r * 1.08)
				var w: float = _line_widths[i]
				draw_line(p0, p1, edge_col, w + 2.5, true)
				draw_line(p0, p1, primary_col, w, true)
