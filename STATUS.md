# Tiny Soul — 開發進度存檔（STATUS）

> 最後更新：2027-01-01（**引擎升級為 Godot 4.8**，`ENGINE-01` 待簽核；原 2026-12-31：引擎統一鎖定 Godot 4.3；Phase 3 `P12-08` RTS 指揮實戰化＋手把動態無縫切換已實裝待 F5 簽核；新首領石怪／黏液巨人 `P12-11` 已完成［含 P2 四招外觀與轉場保幀］，剩餘進階 VFX 接線統一列管於 `docs/VFX_TRACKING.md`；已完成 `STATUS.md`／`tasks.json`／`docs/VFX_TRACKING.md` 同步清理）

## 進度看板（給我看的）

| 階段 | 任務名稱 | 狀態 | 卡點／依賴 |
| :--- | :--- | :---: | :--- |
| **Phase 3** | RTS 指揮實戰化（`P12-08`：0.1x 慢動作、`F` 共鳴、`C` 絕對命令、集火敲石） | 🔄進行中 | 已實作並通過無頭驗證，**待 F5 簽核**（見下方簽核表 `P12-08`） |
| **Phase 3** | 手把控制（Gamepad）＋鍵鼠／手把動態無縫切換＋RTS 虛擬游標磁吸 | 🔄進行中 | 已併入 `P12-08` 實作（`InputDeviceManager`＋全 `InputMap` Action），**待 F5 簽核** |
| **Phase 5** | 五位武器大師重製（赤鬼／金獅／銀狼／紫荊棘／紅蓮：機制＋高流暢動作集） | ⏳待辦 | 依賴 Phase 4 動作集標準定型 |
| **Phase 5** | 中篇主線劇情補完（世界觀、武器大師與首領背景連結） | ⏳待辦 | 等你提供關鍵字後一起腦力激盪共創 |
| **Phase 5** | Grok 自主迭代平衡壓測（對標《魔物獵人：世界》＋《黑帝斯》） | ⏳待辦 | 待 Phase 3～5 系統與內容到位後再做總壓測 |
| **Phase 5** | 完整關卡迴圈、音效打擊感、存檔／教學／Boss Rush／結算（M-A～M-D）與總驗收（`P12-10`） | ⏳待辦 | 依賴 Phase 3～4 完成 |
| **Phase 1+2** | 雙模式輸入管線與五大武器技能化重構（`P12-01`～`P12-07`） | ✅完成 | 無（全 5 把武器 F5 實測結案） |
| **Phase 1+2** | 三測試模式＋獨立浮動測試閥＋MOBA 50/50 與 v5 平衡（`P12-09`） | ✅完成 | 現行數值表統一收斂至 `docs/balance/BALANCE_CURRENT.md`（v5 非首領 12 單位 HP 實裝完成） |
| **Phase 1+2** | 戰鬥手感、37 條逐格判定表（`hit_frame_pack`）、五大完美機制與 22 軌 SFX | ✅完成 | 37 條 `ATTACK_FRAME_TABLE` 已套用＋王的跳砸第 2 格起跳／第 4 格傷害分離＋專用技能動畫接線，**待 F5 0.25x 驗收** |
| **Phase 1+2** | 新首領《雙階段石怪／黏液巨人》（`P12-11`：6 招＋可破壞石頭＋5 層獨立計時） | ✅完成 | 技能邏輯、P2 四招外觀與轉場保幀均已完成；剩餘進階 VFX 接線列管於 `docs/VFX_TRACKING.md` |
| **Phase 4** | 自動化美術匯入腳本（`tools/import_unit_sheets.py`＋`--hero-wide` 模式） | ✅完成 | 支援標準 `192×192` 與主角 `512×320` 偏左 Pivot 批次匯入 |
| **Phase 4** | 11 隻單位 LoL 級多幀動作集替換（我方／隨從 5 ＋ 腐化怪 6，含 `enemy_wolf_2`） | ✅完成 | 44 條已匯入並修復聖盾近衛／祈光教士舊路徑；已套用全單位體型階級表 |
| **Phase 4** | 雙階段石怪／黏液巨人＋石頭 3 態正式美術（見 `docs/grok_boss_stone_slime_brief.md`） | ✅完成 | 17 條首領動作（含 P2 四招）＋2 條石頭 3 態已匯入 `assets/units/boss_stone_slime/` 並對接 |
| **Phase 4** | 武器切換輪盤、5 武器專屬 HUD 與 15 技能圖示（`batch1_wheel` / `batch2_hud` / `batch3_skills`） | ✅完成 | 33 張全數去背實裝完成（`RadialWeaponWheel` 旋轉高亮＋`BattleUI` 5 武器 14 張動態 HUD） |
| **Phase 4** | 主角 LoL 級寬幅 `512×320` 動作集＋五大武器「視覺延伸 vs. Hitbox 距離」校準 | ✅完成 | **F5 實測驗證 OK**；共載入 **82 組**動畫（含 24 條第九章 alias、`check_hero_anims.gd` `missing=0`、`x=160` 偏左 Pivot、`1.58x` 體型）；待補幀需求見 `docs/hero_wide_frame_request.md` |
| **Phase 4** | 橢圓皇家競技場場景（`TinySoul_Environment_Kit` 126 張＋`FIX_PLACEMENT.md` 14 項全修正） | ✅完成 | `arena_validator.gd` 實測 **`ERROR=0 WARN=0`**（舊草地隱藏、沙地繞序、雙排牆頂動態觀眾、14 道具剛體/導航障礙、3 門/4 旗/6 火把/7 貼花/前景 `layer=0`），**待 F5 跑圈驗收** |

## 簽核表（並行基建批次驗收）

| 編號 | 類別 | Item 敘述 | F5 怎麼測 | 狀態 |
| :--- | :--- | :--- | :--- | :---: |
| **INF-01** | 自動化回歸 | 一鍵回歸測試腳本 `tools/run_regression_checks.ps1`（整合 `check_hero_anims.gd` + `arena_validator.gd` + `check_balance_dynamic.gd`），Godot 4.3 實測 3/3 全過（0 error） | 終端機執行 `powershell -ExecutionPolicy Bypass -File tools/run_regression_checks.ps1`，確認 3 項皆 `[PASS] exit=0` | 待簽核 |
| **INF-02** | 戰鬥日誌 | `ArenaManager` 新增預設關閉之一般戰鬥 CSV 日誌匯出開關（`csv_battle_log_enabled = false`，寫入 `user://battle_logs/battle_history.csv`）並於 F1 測試面板提供勾選框 | F5 按 `Tab` 展開左上測試面板 → 勾選「匯出一般戰鬥 CSV 日誌」→ 打完一場陣列配置或首領戰 → 檢查 `user://battle_logs/battle_history.csv` | 待簽核 |
| **INF-03** | 音訊與濾波 | 新增 `AudioManager`（`Master/BGM/SFX` 匯流排自動接管 22 軌 SFX；確認第 23 軌 `sfx_preview_demo` 為展示串燒略過不接入）；建立 `arena`/`boss_p1`/`boss_p2` BGM 切換接口與 **RTS `0.1x` 低通濾波（780Hz）＋降調（0.82x）** | F5 進場揮刀聽原音 → 按 `Shift` 切入 RTS `0.1x` 確認音效變悶降調（按 `ESC` 也可看「RTS 低通濾波: 開啟」狀態）→ 再按 `Shift` 切回 ARPG 恢復原音 | 待簽核 |
| **INF-04** | UI / QoL | 稽核 `BattleUI` / `F1` / `F2` `MOUSE_FILTER_STOP` 防穿透；新增 `SettingsManager`（`user://settings.cfg` 記憶主音量／BGM／SFX／視窗模式）與 `ESC` 暫停選單（繼續／一鍵重開競技場／音量滑桿／視窗模式／離開） | F5 點擊 F1/F2 面板不穿透攻擊；按 `ESC` 暫停 → 調音量與視窗模式 → 點「一鍵重開競技場」確認乾淨重置；重開 F5 確認設定有記住 | 待簽核 |
| **INF-05** | 效能體檢 | 新增 `tools/perf_stress_test.gd` 完成 50 隻（25v25）與 60 隻（30v30）無頭壓測（只測不改，產出 FPS 與熱點報告） | 終端機執行 `Godot_v4.3_console.exe --headless --path . --script res://tools/perf_stress_test.gd` 對照報告數值 | 待簽核 |
| **VFX-01** | 破圖修正 | **F01 / F02 根治**：修復 `ai_unit.gd` 中 `_add_unit_contact_shadow()` 誤嵌 `match data.placeholder_style:` 導致首領與全單位罩著淡藍／閃白十字方塊群的 Bug | F5 進首領模式確認 P1/P2 石怪身上完全沒有淡藍方塊群，且 PARRY／受擊時不會閃實心白方塊 | 待簽核 |
| **VFX-02** | 揮砍分色 | **F12 + 接線 #2/#3**：`CombatJuice` 新增 `vfx_enemy_slash_yellow`／`vfx_enemy_slash_red`，`ai_unit.gd` 依 `ATTACK_FRAME_TABLE["counterable"]` 讓敵方與首領 P2 揮砍／閃星／時機圈分黃／紅 | F5 觀察敵方一般攻擊（黃色可格擋）與首領 P2 不可格擋攻擊（紅色），確認顏色一致 | 待簽核 |
| **VFX-03** | 動作接線 | **F04 + 接線 #5/#6/#7/#8/#10**：武士刀 1/2/3 段切 `attack/attack2/attack3`、E 飛梭改播 `katana_shuttle_slash`、權杖 1/2/3 段切段、細劍 R 改播 `rapier_shadow_waltz`、村民撲擊修正 `attack2` 缺名 | F5 切武士刀／權杖連砍確認三段不同動作，施放武士刀 E 與細劍 R 確認播專屬技能動作 | 待簽核 |
| **VFX-04** | Sprite 接線 | **F10 + F11 + 接線 #14/#15**：首領受擊補命中火花、`PARRY!` 加大亮金描邊、`AiProjectile` 5 種投射物與命中改用 `gapfill` sprite、`SlimePool` 改用 `vfx_slime_splat_1x6`、`DestructibleStone` 落地塵與警示脈衝 sprite | F5 實測打首領有火花、弓箭/法球/骨刺皆為像素精靈圖且命中爆散、黏液池與石頭落地顯示 sprite | 待簽核 |
| **VFX-05** | 文件同步 | 以 `docs/VFX_TRACKING.md` 取代 `docs/vfx_todo.md`（csv/json 放 `docs/`），更新 `docs/animation_request_list.md` 第五節為「特效統一用 Sprite」 | 檢視 `docs/VFX_TRACKING.md` 與 `docs/animation_request_list.md` 第五節 | 待簽核 |
| **WL6-7** | 戰鬥紀錄 | 首領模式 Telemetry 補強（不改數值）：P1/P2 分段傷與 `p2_duration_sec`、`hero_dmg_by_source`、`minion_dmg_by_unit`、`hero_dps`／`minion_dps`／`hero_uptime_pct`、`boss_heal_total` 與 `>10%` `warn,damage_mismatch` 校驗、HUD 與 CSV 單一資料來源對齊 | F5 進首領模式（S4）打完一場 → 對照畫面摘要與 `user://boss_mode_logs/*.csv` 的主角傷／小兵傷／DPS／在場率完全一致 | 待簽核 |
| **VFX-06** | 首領 P2 外觀 | 匯入 `p2_slam`/`p2_throw`/`p2_leap`/`p2_roar`（4608×480, 6f @10fps, 不循環）並註冊至 `tiny_swords_sprite_factory.gd`；`ai_unit.gd` 新增 `_phase_anim()`（P2 絕不退回 P1 或 `p2_devour`）、`_play_sprite_anim()` 與 `_resolve_attack_anim_name()` 串接，並修正 `switch_stone_slime_to_phase2_visual()` 出招中途轉階保留幀號／暫停／`speed_scale`；同步更新 `docs/VFX_TRACKING.md` 已修項目為 ✅ | F5 進首領模式將石怪打入 P2（含出招中途壓血轉階），確認 P1 四招為石巨人、P2 四招／普攻／蓄力停格全程為黏液巨人且判定與跳砸時機不變 | 待簽核 |
| **ACT-01** | 手感 | Action：黑帝斯式長距爆發翻滾（`5.2m` / `0.45s` Ease-Out 80%+20% 曲線 / `0.30s` 無敵 / `Dust_01.png` 塵煙＋4 殘影） | F5 測試衝刺距離、爆發感、無敵與 airwall 阻擋（並確認十字弓翻滾裝填窗 `0.25s～0.50s` 是否需前移） | 待簽核 |
| **P12-08** | RTS／手把 | Phase 3 RTS 指揮實戰化（`Shift` 0.1x Unscaled、`F` 5 兵種共鳴點地施放／右鍵取消、`C` 15m/8s 絕對命令與左鍵集火含 `DestructibleStone`、選中光環／目標連線、`Q/E/R` 預留格）＋手把控制動態無縫切換（`InputDeviceManager` `deadzone=0.20`、UI 鍵帽動態切換、RTS 虛擬游標＋石頭／首領磁吸） | F5 依回報之 RTS 與手把驗收步驟實測共鳴施放／取消、絕對命令與集火拆石、以及鍵鼠↔手把切換與鍵帽更新 | 待簽核 |
| **VFX-07** | Sprite 接線 | 依 `docs/VFX_TRACKING.md` 接線主角 **#0 武士刀** 現成 `assets/vfx/gapfill/` 素材（V005～V013：劍切塵土、氣刃環繞、飛燕斬飛行半月氣刃、居合閃光等），移除對應純色 Mesh／圓盤／beam 暫代 | F5 切武士刀依序施放 RMB／Q／E／R，確認顯示 sprite 序列幀特效且無純色方塊／圓盤殘留，並觀察氣刃層數環繞顯示 | 待簽核 |
| **VFX-08** | Sprite 接線 | 依 `docs/VFX_TRACKING.md` 接線主角 **#1 權杖+盾與雙隨從** 現成 `gapfill/` 素材（V015～V022：舉盾聖光護罩、精準格擋環波、常規格擋護罩、近衛跳砸／嘲諷標記、教士雙子聖域、天降審判光柱、聖光化身光環），並修正近衛 `leap_slam` 與教士 `cast_aura` 載入新版橫條 | F5 切權杖+盾依序測 RMB／Q／E／R 與聖光化身，確認護罩、光環、光柱與隨從動作皆為 sprite 動畫，無純色 Torus／disc 暫代 | 待簽核 |
| **VFX-09** | Sprite 接線 | 依 `docs/VFX_TRACKING.md` 接線主角 **#2 長矛** 現成 `gapfill/` 素材（V023～V030：節拍火花、柄擊衝擊、裂空矛氣、遊龍突進塵土、旋風大風車環繞），移除對應純色 beam／扇形／disc 暫代 | F5 切長矛測 LMB 1～3 拍、RMB／Q／E／R，確認矛尖火花、矛氣、衝刺塵煙與旋風皆顯示 sprite 特效 | 待簽核 |
| **VFX-10** | Sprite 接線 | 依 `docs/VFX_TRACKING.md` 接線主角 **#3 十字弓** 現成 `gapfill/` 素材（V031～V041、V043：弩箭、霰彈寬錐白煙、7 種鍊金反應爆破與餘燼、火／毒／冰藥瓶飛行與爆散、切瓶小特效），並修正弩箭命中火花路徑 | F5 切十字弓測貫穿／霰彈、拋火毒冰瓶與長按瞄準引爆 7 種反應，確認投射物、落地爆散與命中火花皆為 sprite | 待簽核 |
| **VFX-11** | Sprite 接線 | 依 `docs/VFX_TRACKING.md` 接線主角 **#4 細劍+盾槍** 現成 `gapfill/` 素材（V046～V052：前刺火花、穿身塵土／暗影斬痕、煙霧圈 loop、響指爆破），移除對應純色 Cylinder／Torus／beam 暫代 | F5 切細劍+盾槍測 LMB 點按／長按、RMB 招架落地迷你黑煙、Q 煙霧彈、E 響指爆破、R 暗影圓舞曲，確認煙霧與爆破皆為 sprite | 待簽核 |
| **INF-06** | 輸入稽核 | 掃描 `scripts/` 與 `ui/` 全目錄：已將 `hero_controller.gd:712`（放置模式退出）與 `pause_menu.gd:33`（暫停選單）之 `KEY_ESCAPE` 改為 `ui_cancel` Action；戰鬥流程 **0 殘留寫死 `KEY_*`**（僅留開發用 `F1/F2/Tab` 與離線預覽腳本） | 檢視稽核清單；F5 確認 `ESC`（或手把 `B`/`Start`）可開關暫停選單與退出放置模式，鍵盤操作不變 | 待簽核 |
| **INF-07** | 效能優化 | 針對 50v50／60 隻混戰熱點實作 3 組物件池：`FloatingTextLayer` Label 池（上限 96）、`CombatJuice` Sprite3D VFX 池（上限 64）、`AiProjectile` 投射物池（上限 48，重複利用 `_anim_sprite` 零子節點重配），不改動任何戰鬥數值 | 終端機執行 `Godot_v4.3_console.exe --headless --path . --script res://tools/perf_stress_test.gd` 對照優化前後數據，並於 F5 觀察混戰跳字／投射物／火花無殘影 | 待簽核 |
| **INF-08** | 存檔框架 | 建立 M-A 本機進度存檔底層框架 `SaveManager`（`scripts/autoload/save_manager.gd`，寫入 `user://save.json`＋寫前備份 `.bak`＋暫存檔驗證＋`schema_version = 1`＋損毀自動回退備份），與 `user://settings.cfg` 完全隔離 | 已通過 `test_inf_batch.gd`（寫入／讀取／主檔損毀回退 `.bak`／雙損毀安全預設全過），不影響 `settings.cfg` | 待簽核 |
| **INF-09** | 數據收集 | 建立 M-D 戰後結算統計資料收集層 `BattleStatsCollector`（掛載於 `ArenaManager.battle_stats`），監聽 `GameEvents` 累計單場 DPS、承傷、反制成功次數、敲石數、擊殺數與通關時間，並發送 `GameEvents.battle_stats_finalized`（未實作評級公式與結算 UI） | F5 打完一場首領或陣列戰鬥，確認 Console 印出 `[BattleStats]` 摘要且與實際戰鬥紀錄一致 | 待簽核 |
| **DOC-01** | 文件稽核 | 已清除 `DESIGN.md`（L34／L115）最後 2 處 `docs/vfx_todo.md` 殘留引用並同步作廢「程式生成暫代」舊說法；盤點尚未匯入 repo 的美術目錄（`enemy_attack_vfx/` 未在專案內、`_assets_unused/角色立繪_小人圖/`）與 `docs/VFX_TRACKING.md` 8 項 `🔴` 缺件清單 | 檢視 `DESIGN.md`／`STATUS.md`／`tasks.json` 無殘留 `vfx_todo.md` 死連結，並通過 `tools/run_regression_checks.ps1` 3/3 `[PASS]` | 待簽核 |
| **RTS-v5.1** | RTS 共鳴 | **RTS 共鳴策略 v5.1**：6 格順時針輪盤（槍 30 `◎`／弓 30 `◯`／聖焰法師 45 `◯`／盾 45 `⟶`／騎 45 `⟶`／刺 45 `◎`）、極簡 4 元素格＋中心單行加成＋底部極簡 HUD 瞄準條；統一防二次方膨脹疊加（`k=min(max(N-1,0),4)` 最高 `140%` 均分，排除死亡／`DISABLED`、`N==0` 鎖死）；2-step 路徑預覽與 `rts_cancel` 逐層退回（`②→①→退出` 不扣共鳴）；聖焰噴柱 `4.0m` 圓內追蹤與盾陣減傷 `60%` 硬上限；補登 2 項缺圖至 `docs/VFX_TRACKING.md` | F5 進場切 `Shift` 進入 RTS `0.1x` → 長按 `F` 測 6 格輪盤（含 `N=0` 鎖死與 `N>=5` 金框 `+40%`）、3 種操作模式（◎/◯/⟶ 兩段預覽）、`rts_cancel` 逐層退回不扣共鳴、6 兵種實戰施放與 `3/3` 回歸測試通過 | 待簽核 |
| **RTS-MAG-01** | RTS 魔法／手把 | **RTS 主動魔法 Q/E/R v1.1 ＋ Xbox 手把全按鍵映射定案**：① `project.godot`／`InputDeviceManager`／`HeroController`／`RadialWeaponWheel`／`PauseMenu` 全套 Xbox 鍵位對齊（移除舊 `A→rts_confirm`/`B→rts_cancel`、`RT` 閾值 `0.5`＋hysteresis edge-trigger、`RB+左蘑菇頭` 攔截移動改選格、`R3` `lock_target`、`View` 切 RTS、`Menu` `pause`、雙向互斥與戰鬥焦點隔離）；② RTS 主動魔法 `Q` 戰場號令（`6m/6s/50s` +25% 移攻速＋鎖 1 HP）、`E` 治癒之泉（`5.5m/4s/30s` 專屬 `20%` 護盾＋8 跳 `+3.75%` 第 8 跳後清盾）、`R` 時間凝滯（`5m/45s` 獨立 `time_stasis` 敵 3s/王 2s/倒數石暫停 3s＋首領轉階保護）；空放防呆、CD 不清 `F` 瞄準、`0.25s` Unscaled `0.05x` 純 Sprite 演出；補登 3 項魔法缺圖至 `docs/VFX_TRACKING.md` | F5 進 RTS `0.1x` 依序測 `Q/E/R`（含空放不扣 CD、CD 中按不取消 `F`、重按取消／跨鍵切換、0.25s 0.05x 演出、鎖 1 HP／護盾順序／王延後轉階／倒數石暫停），並接 Xbox 手把測全按鍵與 `RB+左搖桿`／`RT` 單層取消 | 待簽核 |
| **GAUNTLET-v1.1** | 10 關闖關／遙測 | **競技場 Demo 10 關測試闖關模式＋CSV Telemetry v1.1**：① `ArenaManager.TestMode.GAUNTLET` 與 F1 選關／重試／自訂陣容（`1/3` 點計費、`is_custom_lineup`）／`ignore_hero_death`（第 1 關 0 兵仍判負）／`p2_reinforce_delay_sec`（乘算 `time_scale` 且重試切關自動取消）；② 第 4/7/9 關敵方人類軍陣營與碰撞層反轉（暗紫紅描邊＋紅血條）與全 6 兵種角色對稱索敵；③ 第 10 關 `10` 隻截斷（先槍後弓）＋ P2 單次援軍豁免上限不重置 `25s`；④ `ArenaStageTelemetry` 寫出 `user://arena_logs/stage<N>_<weapon>_<ts>.csv`（排除 overkill 含護盾、meta/config/result＋5 張固定 Header 明細表） | F5 展開 F1 切「10關闖關」→ 測第 1 關開啟「主角陣亡不判負」陣亡仍判 `DEFEAT`、第 4/7/9 關敵方人類軍紫紅描邊與反轉索敵、第 5 關通關檢查 `user://arena_logs/` CSV、第 10 關設 P2 延遲後重試確認無殘留刷兵 | 待簽核 |
| **VFX-12** | enemy_attack／三輪修正 | **enemy_attack 6 貼圖匯入＋第三輪實測修正**：① 解壓並以 Lossless/Nearest 匯入 6 張 PNG 至 `assets/vfx/enemy_attack/`，`CombatJuice` 補齊 `timing_ring_yellow`（取代純色 Torus，紅版染紅）、`boss_slam_arc_yellow`、`boss_slam_heavy_red`、`plant_whip_yellow` 4 組 slot；② 首領 P1→P2 出招中改設 `_pending_shatter` 待該招結束/中斷再播完整 `phase2_shatter`（播期間 `is_busy=true` 鎖移動與出招）；③ `SlimePool` 改 12fps 播一次 frame 0→5 停末格＋最後 0.3s 淡出；④ `DestructibleStone` 空中 `render_priority=20` / `sorting_offset=4.0` 蓋過小兵、落地恢復；⑤ `AIUnit` 改前後幀位置差驅動 `run` 防滑行、`_die()` 依 `die` 幀數/fps 播完再淡出；同步 `VFX_TRACKING.md/.csv/.json` 並重算總計 | F5 進首領模式與一般戰鬥：確認敵方普攻黃、首領不可格擋紅、時機圈與植物鞭擊皆為 sprite；吼叫中打進 P2 會等吼完播完整崩解；黏液池攤開一次且末 0.3s 淡出；落石蓋在小兵上方；小兵走路不滑行且死亡播完才淡出 | 待簽核 |
| **QA-FIX-01** | 結算／遙測／同步 | **本輪 QA 邏輯 bug 修正與文件小同步**：① `ai_unit.gd` `_on_dot_tick` 改先扣 `magic_spring_shield` 再扣 HP（遵守 `battle_frenzy` 鎖 1 HP）並改讀 `StatusManager.get_status_applier()` 分帳（同步補齊 `weapon_crossbow.gd` 與 `ground_aoe_warning.gd` 施放者標記）；② `ai_unit.gd` 直傷 `effective_dmg` 改採 `absorbed + maxf(0.0, prev_hp - current_hp)` 消除鎖 1 HP 邊界多計；③ `arena_stage_telemetry.gd` 新增 `env_dmg_dealt` 收納無施放者／孤兒投射物對敵傷，確保不漏計；④ `arena_manager.gd` 檔名 `weapon` 欄位改取武器 `.tres` 檔名（全 ASCII，如 `katana`）；⑤ `ai_unit.gd` 補齊敵方 `ally_holy_mage` rank 1 納入 `ArenaManager.hero`，並移除 `enemy_lancer` 寫死 `unit_id` 後備條件改用 `(cud.faction != data.faction) and cud.is_ranged`；⑥ `docs/VFX_TRACKING.md/.csv/.json` 同步 V129 為 `✅`（`✅ 33 / 🟡 10 / 🔴 8 / ⚠️ 88 / 合計 139`，未動 `.translation`） | 執行 `tools/run_regression_checks.ps1` 確認 3/3 `[PASS]`；無頭探針驗證 DoT 護盾與歸屬、鎖 1 HP 邊界、`stage7` `spawned - died == ally_alive_end` 與 `stage10` P2 援軍獨立記錄 `"P2"` 豁免上限 | 已簽核 |
| **WOLF-01** | 敵方單位重做 | **腐化狼（`enemy_wolf`）技能與定位重做（Rev R2 97% PASS）**：① 基礎移速 `3.5 → 5.25 m/s`（`1.5×`，`Run` 動畫 `speed_scale` 連動實速）；② `basic_claw` 改單體近戰並移除 `_spawn_wolf_cleave_vfx()` 7 段方塊改接 `vfx_enemy_slash_yellow` sprite；③ 新增「指定飛撲（`wolf_pounce`）」取代 `wolf_shuttle_slash`（`2.0～7.0m`、CD `6.0s`、優先鎖 AI 遠程不含主角、前搖 `0.50s` 黃色時機圈／小圓預警與全程霸體、前搖斷 CD `1.0s`／滯空斷 CD `6.0s`、起跳鎖點上限 `8.0m` 跨排躍撲、撞牆仍觸發 `2.0m` AOE `2.2x`、PARRY/看破取消全 AOE、翻滾閃避、流血 DoT `1.2x/3.0s` 2 層獨立計時覆蓋最短剩餘層＋僵直 `0.4s`＋緩速 `30%/2.0s` 僅非玩家有效）；④ `ArenaStageTelemetry` 新增 `wolf_pounce_casts`、`wolf_pounce_hits`、`bleed_dmg_total` 並同步 `DESIGN.md`／`Tiny_Soul企畫書v1.txt`／`docs/VFX_TRACKING.md`（V092/V093） | F5 進第 6 關或放置腐化狼＋我方弓兵／盾兵：確認移速與跑步協調、普攻僅打單體黃色揮砍、飛撲越過盾兵撲弓兵、翻滾可閃、PARRY 可取消全 AOE、流血／僵直／緩速與 CSV 3 新欄皆正常 | 待簽核 |
| **WOLF-02** | 敵方強化／關卡 | **腐化狼切排續航與防風箏強化（Rev R2 98% PASS）＋第 6 關陣容更新**：① 獵殺遠程增傷 `×1.8`（`basic_claw` 與 `wolf_pounce` 落地／撞牆 AOE 對敵對非主角 `is_ranged` 直傷 ×1.8，近戰／主角／DoT 不吃）；② `basic_claw` 鎖定短突進（`0.0～0.16s` 瞄準＋`0.16～0.32s` 等速 `7.5 m/s` 突進上限 `1.2m`，撞單位／正面牆／目標死即停，起手貼臉 `0m`，平行貼牆不誤停，無霸體）；③ 噬血續航 Option A（**限敵對非主角 `is_ranged`** 實扣 HP 回 `3%` `effective_max_hp`，飛撲上限 3 人次 `9%`／普攻 1 人次 `3%`；命中近戰／主角／護盾全吸／鎖 1 HP 扣 0／無敵／PARRY 皆不回血；擊殺敵對非主角遠程額外回 `20%`，多狼流血僅致命一跳 applier 得 `20%`）；④ CSV 新增 `wolf_lifesteal_heal`（`%.1f`）並修正 `_on_dot_tick` DoT 擊殺歸屬計入 `unit_stats.kills`；⑤ 第 6 關更新為我方 `5 槍＋3 弓＋1 盾`（11 點）vs 敵方 `8 村民＋3 植物＋2 狼＋1 術士`（14 隻），同步 `DESIGN.md` 與 `Tiny_Soul企畫書v1.txt` | F5 進第 6 關測新陣容（5 槍 3 弓 1 盾 vs 8 村 3 植 2 狼 1 術），觀察狼普攻小步貼近咬弓手、僅咬遠程回血（打盾兵／槍兵／主角 0 回血）、以及 `user://arena_logs/` CSV 出現 `wolf_lifesteal_heal` 與 `enemy_wolf` 完整 `kills` | 已簽核 |
| **BAL-HP2-01** | 平衡基準升格 | **全 14 種非玩家單位基礎 `HP × 2`、`enemy_wolf` 基礎 `ATK × 2`（`9.5 → 19.0`）正式寫入 `.tres`**：① 我方 6 種＋敵方 6 種＋首領 2 隻（`boss_warden` `4800`、`boss_stone_slime` `5200`）全部於 `resources/units/*.tres` 翻倍，主角 `hero` 維持 `900` 不變；② F1／F2 數值調整閥全 15 列預設鎖定 `100%` 防重複倍率；③ `boss_stone_slime` P1→P2 轉階依 `effective_max_hp * 0.5` 自動於 `2600` 觸發；④ 同步更新 `Tiny_Soul企畫書v1.txt` §6.1 與 `DESIGN.md` §6.5 | F5 開啟 F2 數值調整閥確認全 15 列預設 `100%`；實測 Stage 6 確認 `enemy_wolf ×2` 總血量 `540.0`、`ally_archer ×3` 總血量 `585.0`（`195 × 3`），以及首領石怪於 `2600 HP`（50%）觸發 P2 轉階 | 待簽核 |
| **ENV-01** | 場景素材接線與修正 | **競技場場景素材接線（Grok，2027-01-01）**：稽核報告 `docs/env/ENV-01_arena_env_audit.md`；已接入美術 env_v2 素材並修正擺法（`scripts/arena/arena_controller.gd`）。① 牆面改灰磚 `wall_brick_face_tile_gray.png`；牆帽頂面改頂視石板 `wall_cap_top_tile.png`（世界座標 UV，不再拉伸），側面沿用舊側邊橫條。② 門口牆端與高低牆交界補 3D 方柱端柱（灰磚＋頂視石板）；`wall_pillar_end.png` 為正面圖，直立放在側向牆端只剩頂蓋，保留素材但不引用。③ 東西側門改 `gate_side_blue.png`／`gate_side_red.png`，朝南固定、不 billboard，pixel_size 0.0069（高 2.65m ≤ 0.95×2.8m），往場內移到開口中；西側藍、東側紅不變。④ BOSS 門改 `gate_boss_wide.png`，pixel_size 0.0104（高 2.50m ≤ 0.90×2.8m）。⑤ 四面牆旗一律 `banner_wall_straight.png`，關閉 billboard，依牆面切線旋轉並貼近牆面。⑥ 觀眾改後牆後方連續看台：`bleacher_tier_strip.png` 在後、`crowd_stand_strip_1x6.png`（6 格歡呼）在前，依弧長排列，範圍 202°–250° 與 290°–338°。⑦ 地面光斑改 `wall_light_splash_warm.png`，加法混合、alpha 0.20。修改後截圖 `docs/env/ENV-01_shots_after/`。已知限制：側門圖縱軸是開口南北跨距，直立擺放受門頂高度上限限制，南北兩端與端柱之間仍有空隙；側門內緣小尖刺待美術確認。 | F5 進競技場：牆面無紅磚、牆頂石板不拉伸；三個門口與高低牆交界有端柱、無平切；側門在東西開口內且朝南（西藍東紅）；BOSS 門填滿北口；弧牆旗幟平貼牆面；後牆後方看台與觀眾連續、不浮空；火把地面光斑為柔和暖黃。對照 `docs/env/ENV-01_shots/` 與 `ENV-01_shots_after/` | 待簽核 |
| **ENGINE-01** | 引擎升級 | **引擎升級 Godot 4.3 → 4.8（Grok，2027-01-01）**：使用官方 Godot `4.8.stable.official.6b1d9928d`（Linux x86_64），渲染器維持 `gl_compatibility` 不變。① 以 4.8 編輯器開啟專案完成轉換：`project.godot` 的 `config/features` 由 `"4.3"` 改為 `"4.8"`；引擎自動加入相容設定 `[animation] compatibility/default_parent_skeleton_in_mesh_instance_3d=true`（保留舊版行為）；輸入映射 `events` 由引擎改寫成多行格式，內容不變。② 新增 48 個腳本／著色器 `.uid` 檔（4.4 起的正常檔案，納入版控）。③ 沒有任何 GDScript 需要修改：4.3→4.8 沒有出現 API 破壞、解析錯誤或棄用警告；`weapon_katana.gd`、`ai_unit.gd`（狼）、QA-FIX-01 相關程式與 `.translation` 都沒動。④ 版本標示由 4.3 改為 4.8：`README.md`、`DESIGN.md`、`docs/ANTIGRAVITY_RULES.md`、`docs/ENGINE_ART_SPEC.md`、`docs/env_spec.json`、`Tiny_Soul企畫書v1.txt`、本檔頁首，以及 `tools/run_regression_checks.ps1`、`tools/perf_stress_test.gd`、`tools/check_balance_dynamic.gd` 的註解／輸出文字。驗證：匯入 0 ERROR、143 WARNING（全部是既有的 `invalid UID ... using text path instead`，與 4.3 相同）；回歸 `check_hero_anims.gd`（required=63 missing=0）、`arena_validator.gd`（ERROR=0 WARN=0）、`check_balance_dynamic.gd`（errors=0）皆 exit 0；主場景 `--quit-after 600` 冒煙測試 exit 0、0 SCRIPT ERROR（4.3 在 headless 下原有 16 次 `Parameter "m" is null`，4.8 不再出現）。截圖 `docs/env/GODOT48_shots/`（7 張，與 `ENV-01_shots_after/` 同視角另加預設視角），與 4.3 同視角比對：色調、光照、透明度、Sprite3D、UI 無明顯差異，平均像素差約 0.13～0.18／255，差異只在 HUD 文字邊緣與動畫影格。已知差異：`tools/run_regression_checks.ps1` 內建的 Windows 候選路徑仍指向 Godot 4.3 執行檔，在 Windows 上請用 `-GodotExe` 指定 4.8。 | 用 Godot 4.8 開啟專案，確認專案版本顯示 4.8、渲染器為 GL Compatibility；F5 進競技場看畫面與 4.3 時一致；執行三支回歸腳本皆 exit 0 | 待簽核 |
| **ENV-02** | 場景 3D 結構改造 | **競技場 3D 碗狀看台、立體東西側門與北牆 3D BOSS 骷髏拱門（Grok，2027-01-01，Godot 4.8）**：① 18 層 360° 3D 圓弧階梯碗狀看台（內 2 層避讓門洞＋外 16 層 360° 連續環繞，合併為 `BowlTiers`＋`BowlCrowd` 2 個 `ArrayMesh` 節點，共用 `ShaderMaterial` 播 `crowd_stand_strip_1x6.png` 6 影格動畫並快取 `_last_crowd_frame` 降 `_process` 開銷，南側平滑降高不遮視角），外圍全滿無漏黑（涵蓋預設、RTS 全覽及 NW/NE/SW/SE/N 相機極限）；② 東西 3D 門樓（雙石柱＋弧形門楣屋頂＋南側翼牆封縫＋滿洞寬 4.1m 內縮 `portcullis_grille_front.png` 鐵柵門＋黑石隧道＋藍／紅燕尾旗掛柱）；③ 北牆 3D BOSS 出口（`gate_boss_arch_front.png` `pixel_size=0.0065` 骷髏拱框＋後縮 0.04m 鐵柵門＋0.58m 拱門厚度側壁＋深色隧道＋弧形石砌門楣銜接看台，保留雙火把，停用 `gate_boss_wide.png`）；④ 移除舊牆頂城垛消除看台接縫鋸齒。效能（1280×720 opengl3 軟體渲染）：draw calls `610 → 654`（+44）、nodes `950 → 967`（+17）、static mem `118.00 → 118.52 MB`。14 角度截圖存 `docs/env/ENV-02_shots/`；Godot 4.8 匯入 0 ERROR、三支回歸 exit 0、600 幀冒煙 0 SCRIPT ERROR。 | F5 進競技場實測預設視角、RTS 視角與相機四角落極限，確認無漏黑洞、3D 碗狀看台弧度與觀眾動畫自然、東西門藍紅旗與鐵柵門銜接無縫、北牆骷髏 BOSS 門立體感與火把正常 | 待簽核 |
| **FORM-HUMAN-01** | 陣列模式 | **陣列模式敵方清單新增「敵方人類軍（反轉陣營）」6 種（Grok，2027-01-01，Godot 4.8）**：① `ui/battle_ui.gd` 在三列陣型配置下方新增摺疊區塊「敵方人類軍（反轉陣營）」（預設收合），含 `enemy_human_spearman`／`archer`／`shield`／`cavalry`／`assassin`／`holy_mage` 6 個獨立 key，預設皆 0，「歸零(空場)」一併歸零；② `arena_manager.gd` `_spawn_faction_formation("enemy")` 遇 `enemy_human_*` 去掉前綴換成 `ally_*`，依該 `ally_*` 的 `formation_row` 分列（盾／騎前排、槍／刺中排、弓／聖焰法師後排），複用 GAUNTLET `_spawn_gauntlet_enemy_unit(ally_id, pos, true)` 生成（暗紫紅描邊、紅血條、敵方碰撞層與群組）；同列已有怪物時接在怪物之後，不移動既有站位；③ 登錄於 `active_enemies`，計入 `initial_enemy_count` 與「敵方剩餘」，全滅判定 VICTORY，一鍵開始／一鍵清除沿用既有清除流程無殘留；④ F1 倍率沿用 GAUNTLET 路徑，以 `ally_*` 的 `unit_id` 單次套用。自動驗收 `tools/check_form_human_01.gd` 125/125 PASS；匯入 0 ERROR、回歸 3/3 exit 0、600 幀冒煙 0 SCRIPT ERROR；截圖存 `docs/form/FORM-HUMAN-01_shots/`。本機 commit，未 push。 | F5 → Tab 展開測試面板 → 切「陣列」→ 展開「敵方人類軍（反轉陣營）」→ 我方放 0 或任意兵種，敵方放 2 敵方槍兵 + 1 敵方聖焰法師（或 6 種各 1）→ 一鍵開始，確認暗紫紅描邊、紅血條、雙方對打、遠程射箭／施法 → 清光敵方跳 VICTORY → 一鍵清除無殘留 | 待簽核 |
| **FORM-LOG-01** | 陣列模式遙測 | **陣列模式沿用 ArenaStageTelemetry 輸出 CSV v1.1 完整紀錄（Grok，2027-01-01，Godot 4.8）**：① 新增 ArenaManager.is_stage_telemetry_active()，ai_unit.gd 6 處、hero_controller.gd 3 處、notify_unit_died 1 處的「GAUNTLET 且 active」判斷改呼叫此 helper（ai_unit 狼相關只改啟用判斷）；② 陣列「一鍵開始」於生成前 start_stage（stage="formation"、雙方陣容、武器 .tres ASCII 名），每隻生成（含 enemy_human_*）記錄 record_unit_spawned，雙方各記 1 波 record_wave_spawned，_process 累計時長與 hero_uptime；③ VICTORY／DEFEAT、一鍵清除、重置波次、戰鬥中再按一鍵開始、切換模式、開始闖關時結算寫檔，finalize_and_write 會關閉 active 故同一場只寫一次，未啟動時清除不寫檔；④ 檔名 user://arena_logs/formation_<weapon>_<ts>.csv，meta,stage=formation，預設寫出不受「匯出一般戰鬥 CSV 日誌」開關影響，寫出後於陣列面板顯示完整路徑並印 log；闖關 stage<N>_*.csv 檔名與欄位不變。敵方人類兵統計 key 沿用闖關既有的 enemy 側 ally_*（以 side 區分）。自動驗收 tools/check_form_log_01.gd 57/57 PASS。本機 commit，未 push。 | F5 → 陣列模式擺 ally_shield、enemy_wolf、enemy_human_* → 一鍵開始打到結束（或中途一鍵清除）→ 檢查 user://arena_logs/formation_*.csv 與面板顯示的路徑；再跑一關 10 關闖關確認 stage<N>_*.csv 不變 | 待簽核 |

### 本次進度變更紀錄（2027-01-01，Grok 接手）
- **1/1 FORM-LOG-01**：陣列模式接入 ArenaStageTelemetry，輸出 user://arena_logs/formation_<weapon>_<ts>.csv（CSV v1.1 三段扁平＋5 張明細表）。統一啟用條件為 is_stage_telemetry_active()。自動驗收 57/57 PASS；匯入 0 ERROR、回歸 3/3 exit 0、冒煙 0 SCRIPT ERROR、FORM-HUMAN-01 125/125 PASS。狀態 **待簽核**，本機 commit，未 push。
- **1/1 FORM-HUMAN-01**：陣列模式敵方清單新增摺疊區塊「敵方人類軍（反轉陣營）」6 種（獨立 key `enemy_human_*`，預設 0），生成時換回對應 `ally_*` 並複用 GAUNTLET `_spawn_gauntlet_enemy_unit(..., true)` 反轉陣營。自動驗收腳本 `tools/check_form_human_01.gd` 125/125 PASS（UI、反轉旗標、敵方陣營／碰撞層、紅血條、描邊、前中後排站位、攻擊主角與我方、遠程攻擊、敵方剩餘歸零與 VICTORY、一鍵開始／清除無殘留、F1 倍率單次乘算）。匯入 0 ERROR、回歸 3/3 exit 0、冒煙 0 SCRIPT ERROR；截圖 `docs/form/FORM-HUMAN-01_shots/`。狀態 **待簽核**，本機 commit，未 push。
- **1/1 13:10 ENV-02 推送**：擁有者看過截圖同意先推（`3635bd5`，仍「待簽核」）。已知待補美術素材：① 觀眾背影帶 `crowd_stand_strip_back_1x6.png`（2304×160、1×6，南側看台用）；② 正面藍／紅燕尾旗 `gate_banner_blue.png`／`gate_banner_red.png`（64×128、透明底、正交正面）；③ 門樓深灰粗石屋頂 `gate_roof_stone_tile.png`（256×256、四方無縫，對齊 `gate_boss_arch_front.png` 色調）。
- **1/1 ENV-02**：於 Godot 4.8 套回並重構完成競技場 3D 碗狀看台（18 層 360° 滿版無漏黑）、立體東西門樓（弧形門楣＋滿寬鐵柵門＋藍紅旗）與北牆 3D 骷髏 BOSS 門（`gate_boss_arch_front.png`＋內縮 `portcullis_grille_front.png`＋3D 厚度與門楣屋頂，保留火把）。依 `godot-ai-code-perf` 合併網格、共用材質與快取 shader frame 更新。Godot 4.8 匯入 0 ERROR、回歸 3/3 exit 0、600 幀冒煙 0 SCRIPT ERROR；14 視角截圖存 `docs/env/ENV-02_shots/`；狀態標「待簽核」（本機 commit，未 push）。
- **1/1 ENGINE-01**：立案並完成引擎升級 Godot 4.3 → 4.8（`4.8.stable.official.6b1d9928d`）。ENV-02 半成品先存入 stash `ENV-02 WIP (paused 2027-01-01)`，升級在乾淨的 `66696d0` 上進行。匯入 0 ERROR，回歸 3/3 exit 0，冒煙測試通過，截圖存 `docs/env/GODOT48_shots/`。只在本機 commit，未 push。狀態 **待簽核**。
- **1/1 上午**：Antigravity 額度用完，由 Grok 臨時接手 Godot 實作與回歸測試（基準 `be51466`，Godot 4.3 無頭版回歸 3/3 PASS）。立案 `ENV-01` 競技場場景素材稽核（含 `VFX-12` 左上角橘黑斜紋排查）。
- **1/1 11:00**：`ENV-01` 稽核完成；隱藏 `ArenaBorderLines` 修掉左上角斜線；素材缺口清單交美術。
- **1/1 ENV-01 接線**：接入美術 env_v2 的 9 張素材，完成牆面／牆頂、端柱、側門、BOSS 門、弧牆旗幟、後排看台觀眾、地面光斑修正；匯入 0 ERROR，回歸 3/3 exit 0；修改後截圖存 `docs/env/ENV-01_shots_after/`。狀態維持 **待簽核**。

### 本次進度變更紀錄（2026-12-30 ～ 2026-12-31）
- **✅ 12/31 下午整理（接手盤點與 F5 驗收收尾）**：
  - **首領模式（`WORKLIST_2026-12-31_v6`）實作與自動測試完成**：新增 `TestMode.BOSS`（僅我方定時刷兵＋P2 援軍、首領仇恨偏向玩家、小兵優先打小石頭、圍王扇形散開與紅圈躲避、脫戰回復／AOE 減傷微調開關、S0～S7 場景下拉選單與 `user://boss_mode_logs/` CSV telemetry），已完成 S0～S7 共 41 場 Godot 4.3 無頭自動測試，待大歐手動測試 S0／S4／S6。
  - **引擎版本定案為 Godot 4.3**（取代 4.7.2／4.8，寫入企劃書與 `docs/ANTIGRAVITY_RULES.md`，嚴禁再混用版本造成類別快取失效）；已清除 37 個 4.8 殘留 `.uid` 檔。
  - **根目錄原始素材歸檔**：建立 `_assets_used/`（10 項已匯入原始素材包與 `.zip`）與 `_assets_unused/`（`角色立繪_小人圖/`、`立繪範例.png`），兩資料夾皆置入 `.gdignore`，`res://assets/` 維持原位不動，並同步更新 `.gitignore`、`tools/import_master_pack.py` 與企劃書路徑。
  - **主角動畫 F5 驗證 OK**：寬幅 `512×320` 圖組補齊第九章正式名稱 alias（`HERO_CH9_ALIASES`，共 24 條，含 `rts_command`／`magic_1~3` 預留），總載入 **82 組**、缺名改為 `push_warning`；硬檢查 `tools/check_hero_anims.gd` 實測 `required=59, missing=0`；待補幀需求單 [docs/hero_wide_frame_request.md](docs/hero_wide_frame_request.md)（P0 4 條／P1 8 條／預留 3 條）。
  - **石頭巨人首領（`P12-11`）已完成**：6 招技能邏輯、可破壞石頭雙向結算、5 層獨立計時與 P2 四招外觀／轉場保幀均已完成；剩餘進階 VFX 接線列管於 [docs/VFX_TRACKING.md](docs/VFX_TRACKING.md)。
  - **文件全面同步**：同步 `DESIGN.md`、`Tiny_Soul企畫書v1.txt`、`docs/ANTIGRAVITY_RULES.md`、`docs/VFX_TRACKING.md`、`tasks.json`（含數值調整閥現行規格：**15 列［主角＋14 種 AI 單位］、`25%～300%`、每格 `5%`**）。
- **✅ 美術匯入與管線**：
  - 11 隻單位（我方 5＋腐化怪 6，含新版狼 `enemy_wolf_2`）44 條 LoL 級多幀動作集去背匯入；修復聖盾近衛／祈光教士誤讀舊 `*_frames.tres` 路徑改載入新版像素動作集。
  - 雙階段石怪／黏液巨人 13 條動作＋可破壞石頭 3 態 2 條去背匯入並對接階段轉換與技能動畫。
  - 主角 `hero` 9 條寬幅 `512×320` 高流暢動作集去背匯入（`x=160` 偏左 Pivot 動態鏡像防翻轉瞬移、`1.58x` 體型），並完成 5 把武器視覺延伸與 Hitbox 對齊校準（十字弓槍口移至 `dir*1.35`）。
  - 第三批 UI 33 張全數洋紅去背＋Despill 實裝：`ui/radial_weapon_wheel.gd`（3/5 格底盤＋中心旋轉高亮＋手把搖桿相容）與 `ui/battle_ui.gd`（5 把武器 14 張專屬動態資源 HUD＋15 技能圖示）。
- **✅ 戰鬥機制與數值修正**：
  - 腐化刺兵（`enemy_lancer`）改為命中前排後自目標背後扇形 `54°` 散射 4 發獨立飛行骨刺／毒綠投射物（`9.5m`、`16.5 m/s`、優先鎖遠程、移除舊版矩形光條）。
  - 套用全單位體型視覺階級表（小兵 `1.0x`、法師 `1.25x`、切後排 `1.3x`、騎兵 `1.5x`、主角 `1.58x`、盾兵／植物 `1.8x`、首領 `4.0x` 巨人），同步碰撞半徑並提升紅圈 `render_priority`＋`no_depth_test` 防遮擋。
  - 雙階段石怪／黏液巨人全技能 CD 乘以 `2.0`（`StoneSlimeBossBehavior.BOSS_CD_MULTIPLIER = 2.0`），並匯出 [docs/balance_snapshot_for_grok.md](docs/balance_snapshot_for_grok.md) 供外部模擬器壓測。
- **🔄 進行中 / ⏳ 待辦**：橢圓皇家競技場等圖、Grok 自主平衡壓測（對標 MHW＋Hades）、Phase 3 RTS `0.1x` 實戰指揮與手把動態無縫切換。

---

## 專案階段總覽
- **已完成底層與 Phase 1 基礎版（`P1-S1-01`～`P1-S5-17`，含 `P1-S5-06` `blue_lancer` 精靈圖到位，全數通過）**：已可直接沿用於 v4 整合版。
- **當前階段：Phase 1+2 競技場整合版＋新首領實裝＋Phase 3～5 基建就緒（下一步：F5 驗證石怪／黏液巨人 → 進入 `P12-08` RTS 指揮實戰化）**：
  - 權威企劃書已擴充建立 [DESIGN.md](DESIGN.md)（承接 `Tiny_Soul企畫書v1.txt`，補齊 Phase 3～5、五大武器大師重製、主角美術與視覺／判定距離落差表、中篇劇情共創區與 4 項架構里程碑 M-A～M-D）。
  - 自動化美術管線已就緒：`tools/import_unit_sheets.py`（BFS 邊緣洪泛去背、保護白軀體／粗黑邊／光效／速度線、腳底陰影清理、`192×192` 基準線對齊）＋ `_incoming_art/` 資料夾（待 Grok 動態動作集產出後批次匯入）。

## 已完成且可沿用之底層系統（Phase 1 Step 1～5）
- **競技場與 2.5D 基礎（Step 1）**：標準目錄、`40m × 40m` 真 3D 競技場（草地、空氣牆、場內 `NavigationRegion3D`、牆外樹石 `hframes=8` + `BILLBOARD_FIXED_Y`）、50° 斜角跟隨鏡頭、主角 `protagonist_frames.tres`（39 組動畫）與 `Plane(Vector3.UP, 0.9)` 瞄準。
- **共用戰鬥管線與生存機制（Step 2）**：`DamagePacket`（水平來源反推擊退）、`StatusManager`（`0.5s` 週期、冰火共存／友軍冰解燃、`8.0s` 冰控遞減、`3.0s` 鍊金反應冷卻、臨時 `modulate` 疊色＋`docs/VFX_TRACKING.md`）、`StunComponent`（**20% Max HP 門檻、每秒自動衰減 2%、三層防連控：`4.0s` 暈眩免疫期／暈眩中不預先累暈／Tier 1 小兵 `0.5x` 削韌**）、耐力負債出招、閃避無敵幀、恢復藥劑與共鳴槽。
- **12 種 AI 單位與戰場物理（Step 4～5）**：
  - **物理碰撞等級（`P1-S5-07`）**：`玩家 (4) > 首領 (3) > 特種兵 (2) > 小兵 (1)`，`ArenaManager.resolve_tier_push()` + 分層 RVO。
  - **正式基礎 HP 定案（`P1-S5-13`）**：小兵 `100%`（120/100/100/140）、特種兵 `250%`（600/500/350/650/400/350/400）、首領 `2400 HP`（半血狂暴 `<= 1200`）、玩家 `900 HP`（耐力 `100`）。
  - **非首領紅圈反制與攻擊前搖（`P1-S5-01`）**：僅首領「腐化守將」紅圈不可反制；全 AI 具 `0.45s～0.65s` 橘金前搖提示。
  - **特化兵種 AI（`P1-S5-09`～`P1-S5-17`）**：腐化術士 30% 直擊＋70% `4.0s` 地面 DoT、騎兵（`6.5m`）與腐化盾兵（`5.0m`＋`2.6m` `3/sec` 腐化光環）指向衝鋒、我方刺客偷襲部隊狀態機（`1.3x` 鎖敵、開戰前潛行跟隨、`30%` 影步閃避、`80%` 紅圈單次側步閃避、`10.0s` CD 突襲切遠程後排）。
  - **單位精靈圖配置**：`ally_shield` = `blue_warrior`、`ally_archer` = `blue_archer`、`enemy_villager` = `red_warrior`、`ally_spearman` = `blue_lancer`（已到位自動載入正式精靈圖）。

## 下一步待辦（Phase 1+2 整合版：`P12-08`～`P12-10`）
1. **已完成並通過驗證**：
   - 外包動作需求單：[docs/animation_request_list.md](docs/animation_request_list.md)；三個 P0 壓縮包已解壓重編：`blue_lancer`、`scepter_guardian` / `scepter_cleric` 獨立 `SpriteFrames`、`protagonist_frames.tres`（升級至 45 組動畫，含 `spear_whirlwind`、`spear_counter_lunge`、`scepter_sanctuary`、`katana_rush_slash`、`xbow_shotgun_blast`、`rapier_feint_step`、`rapier_powder_scatter`）。
   - `P12-01`（F5 通過）：全域輸入重映射（`Q/E/R`、`F`、`C`、`Shift`）、ARPG (`1.0x` / 寬 `22～26m`) ↔ RTS (`0.1x` / 寬 `42～46m`) 雙模式與真實時間管線、三模共用 `RadialWeaponWheel`。
   - `P12-02`（F5 通過）：`WeaponData`、`WeaponBase` 與 5 份 `.tres` 全面升級（`LMB/RMB/Q/E/R` 統一輸入、擊發起算 `time_scale` 同步 CD、未裝備武器背景冷卻、左鍵取消後搖、左下 `BattleUI` 動態技能格與模式標籤）。
   - `P12-03`（F5 通過）：武士刀（#0）技能化重構（含 `Q` 2.0x 朝前凸出半月圓弧斬波與右鍵劍切 3/3 充能制）。
   - `P12-04`（F5 通過）：權杖+盾（#1）雙隨從 4 層 AI 狀態機、舉盾防連點重舉冷卻＋精準格擋清 CD／`3.2m` 360° 擊退硬直波／`+8` 耐／連彈半能、聖光化身（即時扣能＋周身金白光環粒子＋額外 `20%` 減傷／免暈／`30%` Max HP 護盾）與能量 `×0.5` 平衡；`E` 已對接新動畫 `scepter_sanctuary`。
   - `P12-05`（F5 通過）：長矛（#2）v4 重構升級——射程 `4.5m`（外圈 `70%～100%` `1.5x` / 中圈 `35%～70%` `1.0x` / 內圈 `0%～35%` 保底 `0.6x`）；左鍵簡化為 **3 拍華爾滋招式變化**（第 1 拍快刺 → 第 2 拍 `180°` 半月大橫掃掃出內圈 → 第 3 拍 `1.2x` 超長貫穿長突 `5.4m`，精準踩拍 `+30%` 傷＋火花＋Hitstop＋回 `25` 耐）並同步將腳邊 3D 節拍弧與 `BattleUI` 節拍譜改為 **3 拍**；右鍵「柄擊微撤」新增 **保齡球碰撞效應**（`0.5s` 擊飛沿途撞敵造成 `0.3x` 傷＋`0.6s` 硬直＋`40%` 緩速）；`E` 遊龍突進改為**一律朝滑鼠準星方向**（重疊回退主角面朝）、距離 `3.0x`（`12.0m`）、無視小兵碰撞穿陣並對沿途敵人施加 **`40%` 緩速（`2.0s`）**；`R` 旋風大風車重構為 **`3.0s` 霸體高速移動控場絞肉機**（`spear_whirlwind` 循環動畫、18 段高頻切割、`4.5m` 持續向外推敵至外圈）。
   - `P12-06`（**F5 實測正式結案**）：十字弓（#3）FPS 雙彈種與瞄準引爆定案規格——
     - **左鍵快射 vs 瞄準引爆**：點按（`<=0.25s`，`0.5s` 間隔）一般快射不引爆（`Q` 貫穿彈 `5` 發 / `E` 霰彈 `2` 發播 `xbow_shotgun_blast`＋三段衰減＋白名單擴散）；長按（`>0.25s`）移速 `65%` 顯示收束瞄準線，放開射出金色「引爆彈」（可隨時 `Space` 翻滾取消）；**瞄準引爆優先消耗貫穿彈**（停在霰彈 `0/2` 或換彈中只要貫穿 `>0` 即自動切貫穿進入瞄準蓄力；僅雙彈匣皆 `0` 時才觸發 `xbow_reload`）。
     - **翻滾固定補彈 & 取消背景裝填**：翻滾 `0.25s～0.50s` 固定補充 **貫穿 `+2` / 霰彈 `+1`**；取消背景自動偷補，補滿須走可見 `2.0s` `xbow_reload`（`loop=true`）。
     - **藥瓶獨立 `4.0s` CD ＋ 火毒自動互切 ＋ 冰霜 A+B 彈回**：右鍵瞬發拋瓶無地板池（火/毒 **`12.0s`**、冰 **`4.0s`** 隔離長矛 `slow_40`）；火/毒/冰各自獨立 `4.0s` CD 並於 `BattleUI` 獨立顯示遮罩倒數；丟火自動切毒、丟毒自動切火；長按 `R > 0.2s` 記憶 `last_main_potion` 秒切冰，丟冰自動彈回、未丟點按 `R` 立即手動退回 `last_main_potion`（非冰狀態點按 `R` 火↔毒對切）。
     - **單獨毒引爆（方案 A）與連鎖反應**：單獨毒引爆立即結算剩餘毒傷 DoT 並附加 **`4.0s` 脆化（`+15%` 易傷）**同時清毒；保留火／冰與多屬性連鎖爆破（含三重煉獄崩解 `3.2x`）。
     - **霰彈防貼臉純短距擊退**：霰彈命中淨距 **`< 3.5m`** 附加純短距擊退（`<=1.8m` 為 `2.0m`、`1.8m～3.5m` 為 `1.6m`）與 `0.20s` 極短硬直，不觸發長矛保齡球碰撞與 `slow_40`，首領無位移。
   - **共通戰鬥與視覺手感強化（F5 同步完成）**：
     - 全單位 **Ground Facing Indicator**（純 3D 貼地加粗弧線＋深色底襯描邊＋腳底像素對齊＋玩家亮金橘雙弧渲染置頂 `y=0.042, priority 20..24`）。
     - 玩家 **受擊硬直防無限僵直**（`0.8s` Stagger ICD 期間照常扣血閃紅不中斷、`Space` 翻滾取消硬直、一般小怪輕擊不重置硬直僅菁英／首領重擊可突破）。
     - 敵方非首領小怪群 **去黏人拉打調校**（追擊移速 `0.86x`、收招停頓 `0.32s`、攻速錯峰、同陣營分離推力與 4 槽外圈待機）。
   - `P12-07`（**F5 實測正式結案**）：細劍+盾槍（#4）重構為 **「陰險決鬥・穿刺疊層 → 煙霧暗殺 → 響指連鎖爆破」**（已移除舊高壓彈／彈倉階梯系統）：
     - **被動「弱點穿刺（上限 6 層 / 8.0s 刷新＋滿層溢出減 E CD）」**：於 `StatusManager` 新增疊層型 `pierce_mark`（`add_stacking_status` / `get_status_stacks` / `consume_status_stacks`）與敵人頭頂 `♦×1..♦×6` 3D 標記；正面（`±60°`）`+1` 層，側面／背面（依單位 `_facing_dir`）或身處煙霧圈內固定 `+2` 層；命中**已達 6 層上限**之敵人時直接縮短 `E` 剩餘冷卻（正面 `-0.5s` / 側背或煙霧 `-1.0s`）。
     - **左鍵「單點前刺 / 長按穿身繞背（統一 `1.0x`、無三連段、耗耐 `3.5`）」**：移除三段連擊與倍率階梯；長按門檻 `@export lmb_hold_threshold = 0.24s`（蓄勢不穿透）；未滿門檻放開走單點前刺（`1.0x`、接觸或命中即刻歸零位移停在敵人正面）；按住達 `0.24s` 進長按穿身繞背（`1.0x`、`4.0m`、**位移期間 `0.26s` 短暫無敵幀**、`rapier_feint_step`）必拿 `+2` 層背刺穿刺；打出側背判定（`+2` 層）額外回復 **`+5` 耐力**；全程走 `move_and_slide` 防穿牆。
     - **右鍵「精準招架（`0.00s～0.50s` 真實時間、`0` 耐力）」**：`0` 耐力且可強制中斷左鍵後搖立即舉劍；不受 RTS `0.1x` 影響；成功斷敵招含首領、立即給滿 `0.38s` 真實無敵幀、額外回復 **`+20` 耐力**、透過 `move_and_slide` 瞬步滑至敵人正後方 **`1.75m`** 明確空間並於**落地位置自動生成 `2.0s` 迷你黑煙**（不耗 `Q` 充能，落地直接隱匿防圍毆），並將右鍵 CD 縮短至 **`0.30s`** 便於連架首領連擊。
     - **`Q` 鍵「黑火藥煙霧彈（2 層充能 `2/2`）」**：投擲 `4.0s` 地板煙霧圈（乘算 `Engine.time_scale`）；圈內非首領小怪無法索敵（首領除外）、全攻擊視為背刺（`+2` 層）、攻擊瞬間短暫現形 `0.5s`（仍享背刺加成）停手立刻重隱。
     - **`E` 鍵「原地響指・連鎖爆破（單體集中 +50%）」**：引爆 `9.0m` 內帶穿刺敵人（每引爆 1 名帶穿刺敵人回復 `+5` 耐力）——`1～2` 層清層單體爆破（`0.85x / 1.65x`）；`3～6` 層清層觸發 `2.2m` AOE 爆破（`2.40x～4.50x`）並延遲 **`0.08s`**（乘算 `Engine.time_scale`）自動連鎖引爆附近帶穿刺敵人（單次引爆鏈每敵限爆 1 次防無窮迴圈）；**若本次響指僅引爆 1 名敵人且未觸發任何連鎖跳躍，自動套用 `+50%` 單體集中爆破增傷**。
     - **`R` 鍵「暗影圓舞曲」**：起手 `0.12s` 蓄力暗環微預告 → 全程無敵逐一間隔 `0.06s`（`@export` 可調、總跳躍上限 `0.90s` 自適應微縮）瞬移背刺 `8.5m` 內全員（`0.85x`、全員 `+2` 層穿刺；**單體目標補償：僅 1 名敵人時高速交錯來回瞬移背刺 `3` 次直疊 `+6` 層滿層**），每次瞬移留下持續 `0.40s` 雙層折線刀光與半透明角色殘影 → 滑回原地收刀時同步高亮閃爍全員穿刺印記並提示無縫接 `E` 響指爆破（全計時乘算 `Engine.time_scale`）。
   - `P12-09`（**已完成實作、v3 平衡鎖定與 F5／無頭驗收結案**）：三種測試模式切換（`[F1]` 或左上按鈕，切換乾淨重置）、獨立可拖曳浮動 `DebugValveWindow`（`[F2]`，`MOUSE_FILTER_STOP` 防穿透）、基礎小兵推線平衡與 v3 全單位／五大武器絕對數值定案——
     - **三種測試模式**：木頭人模式（原地站樁不移不反擊、HP 歸零或 3.5s 回滿、無限耐力／0 CD／滿資源開關）、MOBA 模式（每 `20.0s` 我方 `5 槍 + 1 弓` vs 敵方 `8 腐化村民 + 1 腐化植物`，單邊常規兵上限 `50` 隻，特種空投 `is_special_unit = true` 豁免上限）、陣列配置模式（保留 14 單位三列配置與單點放置）。
     - **獨立浮動 Debug Window（`ui/debug_valve_window.gd`）**：
       - **全域預設時間閥 `0.70`（70%）**，範圍 `10%～200%`、**所有滑桿統一改為 `5%` 一格（`0.05` 步進）**，退出 RTS 還原至此值且不影響 Unscaled 真實時間招架／看破／UI 操作。
       - **15 單位（英雄主角＋14 種 AI 單位）獨立 HP / ATK / SPD 調整閥**（`25%～300%`，`step 5%`，精確整數 `5%` 顯示防浮點誤差，含全部重置與陣營批量調幅）。
       - **特種兵空投（7 種）與一鍵清場／重置波次**：我方（藍甲重盾衛 / 精銳長槍兵 / 治療牧師 / **聖焰法師**）、敵方（腐化重斧兵 / 腐化投手 / 腐化巨獸首領）。
     - **基礎小兵收尾修正**：
       - **徹底關閉基礎小兵受擊暈眩與硬直**：`StunComponent.enabled = false`、`StatusManager.immune_to_stun = true`，基礎小兵受擊不再累積暈眩、不進 `0.20s` 硬直、不套用 `"stun"`，且頭頂不再建立黃色暈眩條。
       - **左下角血條標示微調**：`BattleUI` 左下角固定顯示主角數值之血條改標為 `主角 HP 900 / 900`，避免選中出兵卡時被誤認為選中單位血量。
     - **特種兵二次重構與 v3 絕對數值定案（已鎖入 `.tres` 並匯出 `tools/tiny_soul_balance_export.json`）**：
       - **雙陣營尋路分離**：`ai_unit.gd` 補強同陣營＋敵我分離推力、側翼包抄與 RVO 防發呆繞行。
       - **破坦 DoT 統一公式（腐化術士 & 聖焰法師）**：每 `0.5s` 結算 `min(2.5 + 0.025 * target.max_hp, 30.0)`，離圈殘留 `2.0s`（上限 `30.0/跳` 保護 2400 HP 首領上限 60 DPS）。
       - **腐化術士（`150 HP` / `16.5 ATK`，v5 更新）**：取消吟唱改為直接發射腐化投射物（優先鎖定我方盾兵），命中直擊 `0.55x` 並爆開生成腐化池套用破坦 DoT。
       - **聖焰法師（`210 HP` / `27 ATK` / `2.2 SPD`，v5 更新）**：重構為 `4.0s` 引導型追蹤火焰噴槍（CD `6.0s`，優先追蹤敵方盾兵），每 `0.5s` `0.34x`＋`armor_break`＋破坦 DoT。
       - **腐化狼（`135 HP` / `9.5 ATK`，v5 更新）**：攻速提升 `2.0x`、普攻 `0.6x`、移除撲擊與嚎叫，新增「武士穿梭斬」（CD `4.5s` / `2.2x` / `7.5m`，最多穿透 3 名敵人並優先鎖定遠程）。
       - **腐化刺兵（`480 HP` / `30 ATK`，v5 更新）**：貫穿尖刺（CD `1.8s` / 主目標 `1.2x` / 身後 4 發散射 `1.4x` / `9.5m`）；盾兵 `690 HP`／腐化盾兵 `720 HP`（架盾 CD `5.8s` / 持續 `2.8s`、腐化光環 `2.0/s`）；騎兵 `232.5 HP` / 刺客 `270 HP` / 槍兵 `180 HP` / 弓兵 `97.5 HP` / 腐化村民 `115.5 HP` / 腐化植物 `97.5 HP`（完整最新數值以 `docs/balance/BALANCE_CURRENT.md` 為準）。
       - **五大武器 vs. 首領 v3 平衡（收斂 TTK 至 50～60s）**：同步寫入 `#0 武士刀`、`#1 權杖+盾`、`#2 長矛`、`#3 十字弓`、`#4 細劍+盾槍` 的 `.tres` 與腳本耗耐／倍率／冷卻。
   - **第五輪平衡微調（已完成實作與靜態檢查）**：
     - 盾兵／腐化盾兵「反圍毆被動」：每有 1 名敵方近戰貼身，受到基礎小兵非 DoT 傷害額外減免 `10%`（上限 `40%`）。
     - 武士刀看破窗口調升至 `0.35s`；十字弓翻滾裝填後下一發貫穿彈 `+20%` 傷害。
   - **`P12-11` 新首領《雙階段石怪／黏液巨人》（已完成實作與靜態檢查，待 F5 實測）**：
     - `StatusManager` 新增獨立計時 5 層疊層陣列（`stone_break_hot` `+2% Max HP / s`、`stone_explode_dot` `-1% Max HP / s`，每層獨立 `2.0s`、`0.5s` 週期乘算 `Engine.time_scale`，滿 5 層覆蓋剩餘時間最短一層）與 `slime_snare`（`-55%` 移速＋壓制主角閃避）。
     - 新建 `DestructibleStone`（小石頭 `r=0.35m / 55 HP`、4 倍大巨石 `r=0.70m / 130 HP`、`Layer 6` 受擊、3 態視覺［灰石／白絲裹附／`3.0s` 閃光紅圈］、打碎即取消爆炸並賦予 `4.0m` 破石 HoT、吼叫引爆造成紅圈傷＋全場爆石 DoT＋白絲石頭原地生黏液池）、`SlimePool` 與 `StoneSlimeBossBehavior`（P1 灰石 1～4 招 → HP `<= 50%` 切 P2 白絲黏液巨人解鎖 5、6 招［白絲黏液牽引、黏液吞噬可打斷白絲連線］），並完整接入 15 單位測試閥、特種空投與首領血條階段標題。
   - **規劃與自動化基建（已完成）**：建立 [DESIGN.md](DESIGN.md)（完整 5 章含 Phase 3～5、五大武器大師重製、主角美術與視距校準表、中篇劇情共創與 M-A～M-D 建議里程碑）、實作 `tools/import_unit_sheets.py` 並預建 `_incoming_art/`。
2. **下一步（Next Step）**：
   - F5 驗證新首領《雙階段石怪／黏液巨人》（捶地噴 8 小石頭、巨石投擲、3.0s 內打碎取消爆炸拿 HoT、5 層獨立計時覆蓋最短層、HP `<= 50%` 切 P2 解鎖白絲連動、RTS `0.1x` 計時同步）。
   - 接著正式進入 **`P12-08`：RTS 指揮實戰化＋手把輸入整合**（`0.1x` 戰術慢動作與 Unscaled 對齊、`F` 5 兵種共鳴策略點地施放＋`C` 3 格絕對命令／集火含優先敲碎場上石頭、選中光環與目標線視覺回饋、`Q/E/R` 獨立 CD 預留格，以及**手把（Gamepad）控制與鍵鼠／手把動態無縫切換**［`deadzone = 0.2` 自動切換、UI 鍵帽動態切換、RTS `Unscaled` 虛擬游標＋石頭／首領目標磁吸，所有輸入嚴格走 Godot `InputMap` Action 禁止寫死 Keycode］）。
   - 完成 `P12-08` 後執行 **`P12-10`：Phase 1+2 全專案總驗收**，並於 Grok 動態素材到位後展開 Phase 4 批次匯入與主角／武器大師重製。
3. **長期素材待補**：
   - P1/P2 主角普攻與副技能補幀素材，以及 `docs/VFX_TRACKING.md` 特效待辦。
