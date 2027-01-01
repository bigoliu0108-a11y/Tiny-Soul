# Tiny Soul

> **2.5D（真 3D 場景＋俯視斜角鏡頭）類魂 ARPG × 即時戰略（RTS）專案**

## 引擎版本（嚴格鎖定）

- **Godot 4.8（GL Compatibility）**（2027-01-01 由 4.3 升級，見 `STATUS.md` `ENGINE-01`）
- **嚴禁與 Godot 4.3 / 4.4 / 4.7 等其他版本混用開啟或匯入本專案**，以免造成 `.godot/global_script_class_cache.cfg` 類別快取失效。
- Godot 4.4 起腳本的 `.uid` 檔（`*.gd.uid`、`*.gdshader.uid`）是正常檔案，**須隨 repo 一起 commit**，不要刪除。

## 目前專案狀態（2026-12-31 里程碑）

- **核心戰鬥與競技場就緒**：5 把武器（武士刀／權杖+盾／長矛／十字弓／細劍+盾槍）技能化重構完成；`40m × 40m` 橢圓皇家競技場完成 14 項空間與物理修正（`docs/tools/arena_validator.gd` 實測 `ERROR=0 WARN=0`）。
- **主角寬幅動畫 F5 驗證通過**：改採 `512×320` 寬幅動作集（`x=160` 偏左 Pivot）＋第九章正式名稱 alias 機制；硬檢查 `tools/check_hero_anims.gd` 實測 **`required=59` / `wide_total=82` / `missing=0`**。
- **環境、音效與逐格打擊感已接上**：已匯入 128 張環境素材（`assets/arena/`）、22/23 軌實戰 SFX（`assets/sfx/`）與 37 條逐格判定表（`CombatJuice.ATTACK_FRAME_TABLE`）。
- **測試調校介面完成**：支援三測試模式切換（`F1`：木頭人 / MOBA 週期出兵 / 陣列配置）與獨立浮動數值調整閥（`F2`：15 列［英雄主角＋14 種 AI 單位］、`25%～300%`、每格 `5%` 步進）。
- **新首領《雙階段石怪／黏液巨人》（`P12-11`）**：6 招技能邏輯、可破壞石頭雙向結算與 5 層獨立計時 **F5 機制驗證通過**。

## 目錄結構

| 路徑 | 說明 |
| :--- | :--- |
| `res://assets/` | 遊戲實際讀取之執行中資源（精靈圖、環境、音效、UI、VFX），**不可移動** |
| `_assets_used/` | 已匯入完畢之原始素材包與 `.zip` 歸檔（含 `.gdignore`，Godot 不掃描） |
| `_assets_unused/` | 尚未納入遊戲使用之立繪／設定參考圖歸檔（含 `.gdignore`，Godot 不掃描） |
| `scripts/`、`scenes/`、`ui/`、`resources/` | 遊戲邏輯、真 3D 場景、HUD／輪盤／數值閥與資料資源 |
| `docs/`、`tools/` | 企劃與規範文件、自動化匯入與無頭驗證腳本 |

### 常用無頭驗證指令（Godot 4.8）

```powershell
godot --headless --path . --script res://tools/check_hero_anims.gd
godot --headless --path . --script res://docs/tools/arena_validator.gd
```

## 下一步待辦

1. **石頭巨人首領（`P12-11`）外觀與特效補件**：修正本體建模／外觀異常，並依 [docs/vfx_todo.md](docs/vfx_todo.md) 補齊／接線 `BOSS-VFX-01～09` 專屬特效素材。
2. **Phase 3（`P12-08`）RTS 指揮實戰化＋手把輸入整合**：`0.1x` 戰術慢動作微操、`F` 兵種共鳴與 `C` 絕對命令／集火拆石，以及鍵鼠／手把動態無縫切換。
3. **主角寬幅專屬補幀**：依 [docs/hero_wide_frame_request.md](docs/hero_wide_frame_request.md) 優先補齊 4 條 P0 專屬動作。

## 主要文件索引

- 專案企劃總綱：[DESIGN.md](DESIGN.md)｜整合基準規格：[Tiny_Soul企畫書v1.txt](Tiny_Soul企畫書v1.txt)
- 開發進度存檔：[STATUS.md](STATUS.md)｜任務清單：[tasks.json](tasks.json)
- 美術與物理永久規則：[docs/ANTIGRAVITY_RULES.md](docs/ANTIGRAVITY_RULES.md)
