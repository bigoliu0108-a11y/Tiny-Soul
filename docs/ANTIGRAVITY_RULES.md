# ANTIGRAVITY_RULES — 給 antigravity 的永久規則

版本 1.1.0（2026-12-31）。這份文件是自足的：不需要讀 README 或 DESIGN.md 就能照做。

> **引擎版本鎖定**：本專案統一使用 **Godot 4.8（GL Compatibility）**（2027-01-01 由 4.3 升級），嚴禁以 Godot 4.3／4.4／4.7 等其他版本開啟或 `--import`（混用會導致 `.godot/global_script_class_cache.cfg` 失效）。腳本旁的 `.uid` 檔是 4.4 起的正常檔案，須保留並隨 repo commit。

## 1. 必讀檔案（都在本 repo）

| 檔案 | 用途 |
|---|---|
| `docs/ENGINE_ART_SPEC.md` | 引擎美術與物理參數規範（人讀） |
| `docs/env_spec.json` | 同一套參數（機器讀；與文件衝突時以 JSON 為準） |
| `docs/FIX_PLACEMENT.md` | 目前競技場的問題與逐項修正，含修正後座標表 |
| `docs/tools/arena_validator.gd` | 檢查工具參考實作（未掛入任何場景或 autoload） |
| `docs/patches/placement_fix.patch` | 修正參考 patch，**未套用**，只供對照 |
| `docs/images/before_after.png` | 目前 vs 修正預覽 |
| `docs/images/user_screenshot_annotated.jpg`、`docs/images/user_screenshot_gate.jpg` | 使用者標註的問題截圖 |

## 2. 規則提示詞（可直接貼給 antigravity）

```
你是 Tiny Soul 的開發代理。從現在起，所有美術素材的匯入、擺放、縮放、排序與碰撞，都必須遵守 docs/ENGINE_ART_SPEC.md 與 docs/env_spec.json。

1. 不得自行決定 pixel_size、scale、render_priority、錨點或碰撞。一律查 docs/env_spec.json 中該類別的值。
2. 直立 sprite 的錨點必須使用 asset_manifest 的 pivot_px：
   底邊錨點 node.y = ground_y + (pivot_y - tex_height/2) * pixel_size
   頂端錨點 node.y = top_y + (pivot_y - tex_height/2) * pixel_size
   不可用「貼圖底邊對地」。
3. 每一件實體道具都必須有 StaticBody3D + CylinderShape3D，collision_layer = 1（Environment）、mask = 0，半徑依 S/M/L 規則。
4. 戰鬥區 r < 0.70 不放實體道具。邊緣帶道具中心 r 0.88–0.93，相鄰間距 >= 2.5m，距三座門 >= 4m。擺放用固定座標表或固定種子。
5. 城門頂端不得高於牆：BOSS 門 <= 0.90 × 後牆高，側門 <= 0.95 × 牆高。旗幟、火把必須在牆面內。觀眾腳底必須在後牆牆頂看台（牆高 + 0.24），不得放在牆外後方。
6. 地面必須顯示 sand_macro_512_low_repeat，舊草地 GroundVisual 必須隱藏，沙地不可被背面剔除。
7. 火把光暈直徑 <= 1.6m、alpha <= 0.45；牆面光斑寬 <= 4.0m、alpha <= 0.35。
8. 前景 CanvasLayer 必須低於 UI（layer 0）。
9. 每次新增或修改環境物件後，執行：
   godot --headless --path . --script res://docs/tools/arena_validator.gd
   必須 0 個 ERROR 才能 commit。WARN 要逐條說明。
10. 目前競技場的修正請依 docs/FIX_PLACEMENT.md 逐項實作，完成後回報驗證器輸出與 RTS、ARPG 兩張截圖。
11. 如果規範沒有涵蓋某個新物件，先提出建議參數並等待確認，不要自行猜測。
```

## 3. 新增物件的工作流程

1. 分類：角色、道具 S/M/L、牆、門、旗幟、火把、觀眾、前景、貼花、陰影、VFX。
2. 放入 `assets/arena/env/<分類>/`，檔名符合 `<分類>_<名稱>[_<變體>][_shadow].png`。
3. 匯入：Lossless、mipmaps 關、fix_alpha_border 開；材質 Nearest。
4. 在 manifest 記錄 `pivot_px`、`content_bbox`、`anchor`。
5. 依 JSON 設定 pixel_size、billboard、alpha_cut、render_priority。
6. 依 pivot 設定錨點。
7. 實體道具加 StaticBody3D + CylinderShape3D（layer 1），必要時加 NavigationObstacle3D。
8. 檢查分區、間距、離門距離、與牆高的比例。
9. 加接觸陰影（或使用已烘焙陰影的 `*_shadow.png`）。
10. 執行驗證器，0 ERROR。
11. 截 RTS 與 ARPG 圖，連同驗證器輸出一起回報。

## 4. 如何掛入驗證器

`docs/tools/arena_validator.gd` 是 `SceneTree` 腳本，可直接從命令列執行，不需要改專案設定：

```
godot --headless --path . --script res://docs/tools/arena_validator.gd
```

結束碼：0 = 無錯誤，1 = 有 ERROR，2 = 規格或場景載入失敗。

若要在 debug 版遊戲啟動時檢查，可由 antigravity 自行決定是否掛入（本 commit 沒有掛入）：
- 建立一個 Node 腳本，把 `_check_all()` 與其輔助函式搬過去；
- 在 `_ready()` 中若 `OS.is_debug_build()` 為真，等待數個 frame 後對競技場根節點呼叫檢查；
- 不要在 release 版執行，也不要讓檢查結果改變遊戲行為。

## 5. 驗證器目前的限制

- 門與旗幟的「頂端」以整張貼圖的上緣計算，包含透明留白，所以數值會比實際內容頂端高約 0.5–0.9m。超過上限時請再以 manifest 的 `content_bbox` 確認。
- 火把 OmniLight 若有閃爍動畫，取樣瞬間 energy 可能略高於 1.6（目前量到 1.66–1.79）。
- 道具是否有碰撞，以水平距離 0.6m 內是否有含 CollisionShape3D 的 StaticBody3D 判斷。
- 沒有檢查 navmesh 是否重新烘焙（目前場景沒有可偵測的烘焙紀錄）。
- 在 `aa828dd` 上執行結果：ERROR=43、WARN=23，涵蓋草地未隱藏、門與旗幟超高、14 件道具無碰撞、觀眾在牆外、包廂過高、光暈與光斑過大、前景 layer 5 等。
