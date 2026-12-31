# Tiny Soul — 五大武器大師 Godot 4 動作素材包

依據《Tiny Soul 遊戲企劃書 v1》之五大武器設定與角色立繪製作，所有角色皆嚴格維持原始立繪設計（臉型、髮型、服裝、武器與畫風一致）。

## 目錄結構
```text
Tiny_Soul_WeaponMasters_Godot4/
├── assets/masters/
│   ├── katana_master/           # 0: 武士刀大師（雙手）
│   ├── scepter_shield_master/   # 1: 權杖+盾大師
│   ├── spear_master/            # 2: 長矛大師
│   ├── crossbow_master/         # 3: 十字弓大師
│   └── rapier_buckler_master/   # 4: 細劍+盾槍大師
│       ├── frames/              # 8 張獨立透明 PNG (320×320 RGBA，腳底基準線對齊)
│       ├── <id>_sheet_4x2.png   # 4×2 整合精靈圖 (1280×640 RGBA)
│       ├── <id>_strip_8x1.png   # 8×1 單列橫條圖 (2560×320 RGBA，適合 hframes = 8)
│       ├── <id>_frames.tres     # Godot 4 SpriteFrames 資源檔
│       └── <id>_stats.json      # 企劃書招式倍率與共鳴回饋數值參考
├── scenes/weapon_master_preview.tscn
├── scripts/weapon_master_preview.gd
└── previews/all_masters_overview.png
```

## 快速匯入 Godot 4（2.5D 俯視斜角專案）
1. 將 `assets/`、`scenes/`、`scripts/` 直接複製到你的 Godot 4 專案根目錄（`res://`）。
2. 開啟 `res://scenes/weapon_master_preview.tscn` 並按 `F6` 執行測試：
   - 按 `1`～`5` 切換五大武器大師。
   - 按 `Space` 依序播放待機、移動、防禦/閃避與招牌技能動作。
   - 按 `R` 循環播放連段展示（`combo_showcase`）。
3. 正式整合進英雄角色時：
   - 建議 `AnimatedSprite3D` 設定：`pixel_size = 0.007`、`billboard = Fixed Y` 或 `Enabled`、`texture_filter = Linear`（保持手繪漫畫線條清晰）。
   - 角色面朝方向預設朝右（`+X`），向左移動或瞄準時將 `flip_h = true` 即可。

## 各大師動作清單（每組 8 幀）
- **0. 武士刀大師**：`idle`、`run_1`、`run_2`、`dodge`、`light_attack (1.0x)`、`foresight_cut 劍切 (0.7x)`、`swallow_slash 飛燕斬 (0.8x)`、`iai_slash 居合斬 (2.0x)`
- **1. 權杖+盾大師**：`idle`、`run_1`、`run_2`、`guard 舉盾`、`light_attack (0.9x)`、`holy_sweep 橫掃聖擊 (1.0x)`、`war_cry 激勵戰吼 (0.6x)`、`holy_prayer 聖光祈禱 (1.4x)`
- **2. 長矛大師**：`idle`、`run_1`、`run_2`、`backstep 退步閃避`、`light_attack (1.0x)`、`butt_sweep 柄擊拒止 (0.6x)`、`waltz_thrust 華爾滋退刺 (1.1x)`、`finale_thrust 圓舞終曲 (2.0x)`
- **3. 十字弓大師**：`idle`、`run_1`、`run_2`、`dodge_roll 翻滾裝填`、`poison_throw 毒瓶拋投 (0.1x)`、`aim_reload 蓄力上弦`、`pierce_shot 貫穿弩箭 (1.4x)`、`frost_mode 寒冰藥劑`
- **4. 細劍+盾槍大師**：`idle`、`run_1`、`run_2`、`parry 主動招架`、`thrust_1 連刺起手 (0.8x)`、`thrust_lunge 突刺終段 (1.1x)`、`shield_gun_blast 貼胸開槍 (1.8x)`、`recoil_step 後座力滑退`
