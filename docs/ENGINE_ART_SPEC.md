# Tiny Soul 引擎美術與物理參數規範（ENGINE_ART_SPEC）

- 版本：**1.0.0**
- 日期：2026-12-31
- 基準：repo `aa828dd`、Godot 4.8（2027-01-01 由 4.3 升級）、GL Compatibility、視窗 1280×720
- 機器可讀版本：`docs/env_spec.json`（數值以 JSON 為準，兩者衝突時以 JSON 為準並回報）
- 檢查工具：`docs/tools/arena_validator.gd`（參考實作，未掛入任何場景或 autoload）
- 本次修正：`docs/FIX_PLACEMENT.md`；開發代理規則：`docs/ANTIGRAVITY_RULES.md`

## 變更紀錄

| 版本 | 日期 | 內容 |
|---|---|---|
| 1.0.0 | 2026-12-31 | 初版：世界比例、匯入、Sprite3D、排序帶、分區、觀眾、地面、物理、比例規則、命名、常見錯誤 |

---

## 新增物件必做清單（1 頁）

1. **分類**：決定物件屬於哪一類（角色、道具 S/M/L、牆、門、旗幟、火把、觀眾、前景、貼花、陰影、VFX）。
2. **放置檔案**：放進 `assets/arena/env/<分類>/`，檔名符合命名規則（§14）。
3. **匯入設定**：Lossless、mipmaps 關、fix_alpha_border 開、Nearest（§3）。
4. **pixel_size**：使用該類別的固定值（§2），不得自行調整來「看起來差不多」。
5. **錨點**：用 manifest 的 `pivot_px`，底邊貼地或頂端掛點對齊（§4）。
6. **排序**：render_priority 落在該類別的帶內（§5）；前景 CanvasLayer 必須低於 UI。
7. **碰撞**：實體道具一定要 `StaticBody3D` + `CylinderShape3D`，layer 1（§9）。
8. **分區**：戰鬥區 r<0.70 不放實體道具；邊緣帶貼牆、間距 ≥2.5m、離門 ≥4m（§6）。
9. **比例**：門、旗幟、火把、觀眾、包廂遵守與牆高的比例（§7）。
10. **陰影**：每個落地道具都要有接觸陰影（烘焙或另加）。
11. **驗證**：執行 arena_validator，0 錯誤才能 commit（見 ANTIGRAVITY_RULES）。
12. **截圖**：附 RTS 與 ARPG 兩張截圖。

---

## 1. 座標與鏡頭

- 世界單位：1 = 1 公尺。x 向右，z 向下（畫面下方），y 向上。地面 y=0。
- 競技場橢圓：a = 19m，b = 11m。正規化半徑 `r = sqrt((x/19)^2 + (z/11)^2)`。
- 鏡頭：俯角 -50°，FOV 45°。ARPG 位移 (0, 12.5, 10.5)，RTS 位移 (0, 23.0, 19.3)。
- 直立 billboard 的垂直投影壓縮約 cos(50°) ≈ 0.643；高度比例以世界公尺計算，不以螢幕像素。
- 後牆高：**2.8m**（與程式 `WALL_BACK_HEIGHT = 2.8` 一致，以實際程式為準）。比例規則用「相對牆高」表示，牆高改變時等比換算。牆帽厚 0.24m，前牆高 0.80m，牆厚 1.15m。

## 2. 世界比例與 pixel_size

基準：主角身體高 **1.024m = 1.00x**（`unit_reference.unit_body_height_m`）。主角 VisualSprite 執行時 pixel_size ≈ 0.00785；素材基準 `base_unit_pixel_size = 0.0115`，寬幅 512 素材 0.00525。

| 類別 | pixel_size | 目標尺寸 |
|---|---|---|
| 角色 | 0.0115（寬幅 0.00525） | 0.9–1.15x 主角 |
| Boss | 0.00265，節點 scale 4.0 | 2.5–4.0x 主角 |
| 道具 S / M / L | 0.0105 | 內容高 0.4–1.0 / 1.0–1.6 / 1.6–2.2m |
| 牆端帽 | 0.0175 | 與牆一致 |
| BOSS 門 | 由牆高推算：`0.85 × 牆高 / 內容高px` | 門頂 ≤ 0.90 × 牆高 |
| 側門 | `0.95 × 牆高 / 內容高px` | 門頂 ≤ 0.95 × 牆高 |
| 旗幟 | 0.0062 | 旗面高 ≤ 0.70 × 牆高 |
| 牆面火把 | 0.008 | 火焰中心 0.55 × 牆高 |
| 觀眾（歡呼條） | 0.0105 | 1.0–1.3x 主角 |
| 背景包廂 | 0.0062 | 頂端 ≤ 看台地面 + 2.2m |
| 貼花 | 0.012 | alpha 0.30–0.50 |
| 接觸陰影 S/M/L/Boss | 0.012 / 0.014 / 0.018 / 0.030 | — |
| 火把光暈 | 0.0062 | 直徑 ≤ 1.6m，alpha ≤ 0.45 |
| 牆面光斑 | 0.0052 | 寬 ≤ 4.0m，alpha ≤ 0.35 |

pixel_size 容許誤差 ±0.0005。

## 3. 匯入設定

| 項目 | 值 |
|---|---|
| compress/mode | 0（Lossless） |
| mipmaps/generate | false |
| process/fix_alpha_border | true |
| process/premult_alpha | false |
| detect_3d/compress_to | 0 |
| 材質 texture_filter | Nearest |
| repeat | 關閉；只有地面磚與環狀貼圖（`sand_*`、`stone_transition_*`、`wall_base_ao_*`）開啟 |
| 色彩空間 | 彩色貼圖為 sRGB；不開 hdr_as_srgb；本素材包沒有法線貼圖 |

## 4. Sprite3D / AnimatedSprite3D 預設

**直立物件**（角色、道具、門、旗幟、觀眾、火把）：
- `billboard = BILLBOARD_FIXED_Y`，`centered = true`，`shaded = false`，`double_sided = true`，`no_depth_test = false`。
- `alpha_cut = ALPHA_CUT_DISCARD`（寫入深度）；可用 `ALPHA_CUT_OPAQUE_PREPASS`。同一場景的單位與道具必須一致，否則前後遮擋會不一致。
- 底邊錨點（pivot_y 從貼圖頂端算，單位 px）：
  `node.y = ground_y + (pivot_y - tex_height / 2) * pixel_size`
- 頂端錨點（旗幟、鎖鏈）：
  `node.y = top_y + (pivot_y - tex_height / 2) * pixel_size`
- 錯誤做法：`node.y = ground_y + tex_height / 2 * pixel_size`（貼圖底邊對地）。`*_shadow.png` 的 pivot 是接地線，這樣會浮空 0.24–0.61m。

**地面平面物件**（貼花、接觸陰影、牆腳光斑、AO）：
- `billboard = DISABLED`，`rotation_degrees.x = -90`，`alpha_cut = DISABLED`。
- 高度：AO 0.005、陰影 0.006、貼花 0.008、光斑 0.009。

`no_depth_test = true` 只允許頭頂血條與 UI 類覆蓋物。

## 5. 排序帶（render_priority）

採用 repo 與環境素材指南已實作的數值：

| 類別 | 範圍 |
|---|---|
| 遠景背景（觀眾、包廂） | -30 ～ -26 |
| 地面 | -24 ～ -23 |
| 牆腳 AO | -22 |
| 地面貼花 | -20 |
| 地面光斑 | -18 |
| 接觸陰影 | -16 |
| AoE 預警（填充 / 環） | -15 / -14 |
| 牆、門、單位、道具 | 0（由深度決定） |
| 牆面裝飾（旗幟、火把） | 1 |
| 火把光暈、火焰 | 2 ～ 3 |
| 戰鬥 VFX | 45 ～ 60 |

註：曾有提案使用地面 -20、貼花 -18、陰影 -12、VFX +5、前景 +10。為了不和現有實作衝突，本規範沿用上表；若要改成提案值，必須一次改完整個場景並更新本表與 JSON。

前景：`CanvasLayer.layer = 0`，必須小於 BattleUI 的 layer 1。`aa828dd` 用 5，前景蓋住 UI。

## 6. 擺放分區

| 區域 | 範圍 | 規則 |
|---|---|---|
| 戰鬥區 | r < 0.70 | 實體道具 0 件；淺色貼花 ≤ 4 張，alpha ≤ 0.45 |
| 邊緣帶 | 0.70 ≤ r ≤ 0.97 | 貼牆裝飾，道具中心 r 0.88–0.93；實體道具 ≤ 16 件 |
| 牆線 | 0.97 ≤ r ≤ 1.10 | 牆、門、旗幟、牆面火把 |
| 牆頂看台 | 後弧牆頂 | 觀眾，腳底 = 牆帽頂（牆高 + 0.24） |
| 外圍 | r > 1.10 | 帳篷、鼓、遠景；純裝飾，無碰撞 |

- 相鄰道具中心距 ≥ 2.5m；同一處最多 2 件，且不同種類。
- 三座門（(0, -11.75)、(-19.75, 0)、(19.75, 0)）周圍 4m 內不放道具。
- 背景元素 HSV 飽和度 S ≤ 0.45。
- 擺放必須決定性：使用固定座標表或固定種子，不用每次不同的隨機。

## 7. 與牆高的比例規則

| 物件 | 規則 | aa828dd 現況 |
|---|---|---|
| BOSS 門 | 門頂 ≤ 0.90 × 後牆高，目標 0.85；牆帽／牆垛在門上方或兩側延續 | 頂端 ≈7.18m，牆 2.8m |
| 側門 | 門頂 ≤ 0.95 × 該側牆高 | 藍 ≈4.50m、紅 ≈4.04m |
| 王座包廂 | 背景看台層，在牆後，降飽和，頂端 ≤ 看台地面 + 2.2m；否則移除 | 頂端 ≈12.1m |
| 牆面火把 | 掛在牆面，火焰中心 0.55 × 牆高 | 底部在牆頂 2.8m |
| 旗幟 | 頂端錨在 0.92 × 牆高，底端 ≥ 0.20 × 牆高，完全在牆面內 | 旗桿頂 ≈3.63m |
| 觀眾 | 腳底在看台地面，頭頂 ≤ 看台地面 + 1.4m | 腳底 ≈2.46m，在牆後 z=-16.2 |
| 道具 | 高 ≤ 2.2m（約 2.1x 主角） | 符合 |
| 前景 | 畫面高度 ≤ 15%，只在底部兩角 | 尺寸符合，layer 錯 |

BOSS 門素材：目前內容寬高比約 1.10。縮到門頂 2.38m 時寬只有約 2.6m，填不滿約 6.6m 的開口。需要低矮寬幅版本：內容寬高比 ≥ 2.5，例如內容 640×238px。

## 8. 觀眾

- 位置：後弧牆頂看台，腳底 y = 牆帽頂。
- 角度 200°–340°，每公尺約 0.9 群，兩排，排距 0.9m。
- 使用 `anim_crowd_cheer_1x6` / `anim_crowd_cheer_b_1x6`（6 fps），以 `crowd_row_audience` 補底。
- 每個實例隨機起始格，固定種子 20261231。
- 降飽和至 S ≤ 0.45，建議 modulate (0.80, 0.78, 0.76)。
- 視差 1.0（跟著牆，不滑動）。
- BOSS 門後 |x| < 3.6 留空。

## 9. 物理

### 9.1 時間步
- `physics_ticks_per_second = 60`（project.godot 未覆寫，Godot 預設）。
- `physics_jitter_fix = 0.5`（預設）。
- 物理插值：關閉（未設定）。
- 重力預設 9.8 m/s²，但俯視遊戲中所有角色強制 `velocity.y = 0`、`global_position.y = 0`。

### 9.2 碰撞層（project.godot 名稱；常數在 `scripts/autoload/game_events.gd`）

| 層 | 名稱 | 位元值 | 用途 |
|---|---|---|---|
| 1 | Environment | 1 | 牆、邊界環、實體道具 |
| 2 | Player_Body | 2 | 英雄身體 |
| 3 | Ally_Body | 4 | 友軍身體 |
| 4 | Enemy_Body | 8 | 敵軍身體（DestructibleStone 目前也在此層） |
| 5 | Ally_Hurtbox | 16 | 友軍受擊框 |
| 6 | Enemy_Hurtbox | 32 | 敵軍受擊框 |
| 7 | Hitbox_Projectile | 64 | 攻擊框／投射物 |
| 8 | Solid_Prop（建議，尚未建立） | 128 | 若要把道具與牆分開再新增 |

### 9.3 遮罩
- 英雄：場景 layer 2、mask 13；執行時 `NORMAL_COLLISION_MASK` 與 `DODGE_COLLISION_MASK` 只含 Environment。
- AI 單位：場景 layer 4、mask 15；執行時友軍 layer 3、敵軍 layer 4，mask 只有 Environment。
- 牆：StaticBody3D，layer 1，mask 0。
- 實體道具：必須 layer 1、mask 0，單位才會被擋住。DestructibleStone 在 Enemy_Body 層，單位 mask 只有 Environment，所以石頭不會用物理擋住單位。
- 單位之間的分離不靠物理，而是 `ArenaManager.resolve_tier_push` 與 NavigationAgent3D 避障。

### 9.4 物體類型
| 物件 | 類型 |
|---|---|
| 牆 | StaticBody3D |
| 實體道具 | StaticBody3D |
| 可破壞道具 | StaticBody3D + HP（同 DestructibleStone）；碎片可選 RigidBody3D |
| 單位、英雄 | CharacterBody3D |
| 投射物 | 目前 Node3D 手動線段判定；建議 Area3D 或 ShapeCast3D |
| 攻擊框、受擊框 | Area3D |

### 9.5 碰撞形狀
- 落地占地用 `CylinderShape3D`，`position.y = 高度/2`。
- 半徑 = 貼圖底座半寬 × 0.80（S）或 × 0.85（M/L）。
- 半徑範圍：S 0.30–0.45m、M 0.50–0.75m、L 0.80–1.05m；容許誤差 20%。
- 高度：S 0.8m、M 1.2m、L 1.6m。
- safe_margin 0.04。

### 9.6 CharacterBody3D
- `motion_mode = MOTION_MODE_FLOATING`（俯視）。目前程式沒有設定，使用預設 GROUNDED。
- `wall_min_slide_angle = 0`，`max_slides = 4`，`floor_snap_length = 0`。
- 英雄閃避 3.5m / 0.55s ≈ 6.36 m/s，每 tick 約 0.106m，目前不會穿隧。若速度 × dt 超過最小道具半徑的一半，要拆子步或用 ShapeCast3D。
- 擊退與衝刺撞牆或道具時沿表面滑動，不穿過。

### 9.7 橢圓邊界
- 現況：36 個 StaticBody3D 方塊 `OvalBoundaryWall`（layer Environment）加上移動後的數學橢圓夾限（英雄邊距 0.65，單位 collision_radius + 0.25）。這是雙重限制。
- 目標：以牆碰撞為唯一依據；夾限只當安全網，邊距等於牆內側面距離減身體半徑。

### 9.8 投射物與 AoE
- 現況：`AiProjectile` 速度 16–18 m/s，只對群組的 collision_radius 判定；弩箭 28–34 m/s，以方形邊界移除；都不檢查牆或道具。
- 規則：箭與弩箭撞到實體道具或牆要停下；魔法彈可標記為穿透。AoE 傷害忽略道具，除非道具可破壞。AoE 顯示已被 `oval_aoe_clip.gdshader` 裁在橢圓內，環 priority -14、填充 -15。

### 9.9 剛體碎片
- PhysicsMaterial：friction 0.8、bounce 0.1；`can_sleep = true`；鎖定 x、z 軸旋轉。

### 9.10 導航
- NavigationAgent3D：避障開啟，半徑 = collision_radius + 0.04，neighbor_distance 2.6，max_neighbors 10。
- 實體道具加 `NavigationObstacle3D`，半徑 = 占地半徑 + 0.12；或烘焙 navmesh 時挖掉道具占地。
- 道具位置改變後要重新烘焙。

## 10. 地面

- 隱藏舊地板 `GroundVisual`（草地）。
- 使用 `ground/sand_macro_512_low_repeat.png`，UV 每 16m 重複一次，unshaded、Nearest、repeat 開。
- 材質必須 `cull_mode = CULL_DISABLED`，或三角形以順時針為正面；否則從上方看會被背面剔除。
- 變化磚 `sand_tile_a..d`：4m 格子混入 35–45%，隨機旋轉 0/90/180/270°，波紋磚 ≤ 15%。
- 外圈過渡 `stone_transition_a..d`。

## 11. 光照上限

- 火把 OmniLight：energy ≤ 1.6，range ≤ 5.5。
- 火把數量 ≤ 8。
- 光暈直徑 ≤ 1.6m、alpha ≤ 0.45；牆面光斑寬 ≤ 4.0m、alpha ≤ 0.35；兩者用加法混合。

## 12. 驗證器檢查項目

`docs/tools/arena_validator.gd` 讀取 `docs/env_spec.json`，檢查：
pixel_size 不符、實體道具在戰鬥區、實體道具缺碰撞、道具間距小於 2.5m、離門小於 4m、缺接觸陰影、render_priority 不在帶內、貼圖過濾不是 Nearest、落地道具浮空或陷入（接地誤差 > 0.05m）、火把光源過大、門或牆掛物頂端超過牆頂、碰撞形狀與貼圖占地不符、碰撞層／遮罩錯誤、CharacterBody3D 不是 FLOATING、前景 CanvasLayer 不低於 UI、舊草地地板仍可見。

## 13. 常見錯誤（本次實例）

1. **觀眾浮在牆外**
   ❌ 觀眾列放在 z=-16.2、y=0.8，位於後牆後方與上方。
   ✅ 觀眾腳底放在牆頂看台 y = 牆高 + 0.24，視差 1.0。
2. **觀眾稀疏且靜態**
   ❌ 4 張靜態 `crowd_row_audience`。
   ✅ 沿後弧兩排鋪滿 `anim_crowd_cheer(_b)_1x6`，隨機起始格，降飽和。
3. **岩石沒有碰撞與遮擋**
   ❌ 只有 Sprite3D，英雄穿過並站進占地。
   ✅ `StaticBody3D` + `CylinderShape3D`，layer 1；alpha_cut DISCARD。
4. **木箱、木桶沒有碰撞**
   ❌ 同 3，且間距 1.20m。
   ✅ 加碰撞，間距 ≥ 2.5m。
5. **地面貼圖沒套用**
   ❌ `GroundVisual` 不在隱藏清單，沙地又被背面剔除。
   ✅ 隱藏 `GroundVisual`，沙地材質 `cull_mode = CULL_DISABLED`。
6. **火把光暈巨大**
   ❌ 光暈 3.86m、alpha 0.62。
   ✅ pixel_size 0.0062（≈1.6m）、alpha ≤ 0.45、加法混合。
7. **牆腳橘色光斑**
   ❌ 光斑 13.59m × 4.63m、alpha 0.55。
   ✅ pixel_size 0.0052（寬 ≈3.9m）、alpha ≤ 0.35。
8. **中央貼花太多太暗**
   ❌ 戰鬥區內 scorch_a，alpha 0.55–0.68。
   ✅ 戰鬥區 ≤ 4 張淺色貼花，alpha ≤ 0.45。
9. **城門高過城牆**
   ❌ BOSS 門頂 ≈7.18m，牆 2.8m。
   ✅ 門頂 ≤ 0.90 × 牆高，pixel_size 由牆高推算；必要時換低矮寬幅門圖。
10. **王座包廂過大**
    ❌ 包廂頂端 ≈12.1m，在門後高聳。
    ✅ 移除，或縮為背景看台元素，頂端 ≤ 看台地面 + 2.2m。
11. **道具浮空**
    ❌ 以貼圖底邊對地，忽略 pivot。
    ✅ `node.y = (pivot_y - tex_h/2) * pixel_size`。
12. **前景蓋住 UI**
    ❌ 前景 CanvasLayer 5。
    ✅ 前景 layer 0，低於 UI 的 1。

## 14. 命名與資料夾

- 檔名：`<分類>_<名稱>[_<變體>][_shadow].png`，分類：wall、banner、gate、prop、decal、shadow、ground、crowd、fg、vfx。
- 資料夾：`assets/arena/env/{walls,gate,props,decals,shadows,ground,crowd_bg,foreground,vfx_light}/`，動畫條在 `assets/arena/anim/`。
- 節點 metadata（建議）：`env_class`（類別）、`solid`（是否實體）、`size_class`（S/M/L）。驗證器優先讀 metadata，沒有時依名稱與貼圖路徑判斷。
