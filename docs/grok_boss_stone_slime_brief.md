# 《Tiny Soul》Grok 美術生圖交接單：雙階段首領「石怪／黏液巨人」與可破壞石頭

> **用途**：本文件為專用美術生圖規格書，可直接整份或分段貼給 Grok 批次產出首領動作表與石頭物件圖；產出後解壓丟進 `_incoming_art/`，即可由 `uv run tools/import_unit_sheets.py` 自動去背、切格與對齊匯入 Godot 4。

---

## 1. 全域畫風與技術紅線（每張圖必遵守）

1. **美術風格**：Q 版比例、2.5D 微俯視斜角（約 45°～50°）、手繪賽璐璐厚塗、**明確粗黑外輪廓線（2～3 px）**，對齊《Tiny Soul》第二批腐化系列怪物風格（非寫實 3D、無環境光照）。
2. **背景色（極重要）**：統一使用**純平淺灰色 `#CCCCCC`**（RGB `204, 204, 204`），無漸層、無雜訊、**嚴禁繪製地面陰影／腳底灰圈**。
3. **朝向與對齊**：
   - 所有動作影格一律**面朝右側（`+X`）**（引擎端自動處理 `flip_h`）。
   - 輸出為**等寬水平橫條圖（Horizontal Sprite Sheet）**，單行排列（`1×6` 或 `1×8`），每格寬高比接近 `1:1`。
   - 同張橫條內每格角色大小一致、**雙腳對齊同一水平基準線**、四周保留安全留白（武器／舉手不切邊）。
4. **嚴禁繪製清單（已由 Godot 程式 3D 特效處理，畫進去會重疊穿幫）**：
   - ❌ 禁止畫地面紅圈預警、扇形範圍框
   - ❌ 禁止畫地面黏液池
   - ❌ 禁止畫首領與石頭之間的長條白絲連線雷射
   - ❌ 禁止畫頭頂血條、暈眩條、文字或格線框

---

## 2. 雙階段角色視覺設計（Character Bible）

### Phase 1：石怪巨人（Stone Giant，`HP > 50%`）
- **剪影與體態**：寬肩厚實的巨大雙足岩石怪物，雙臂粗壯如石柱、大拳頭；比一般腐化怪大 `1.5×`。
- **配色與材質**：主體冷灰岩塊（`#7A7F8A` / `#555A64`）帶銳利稜角與裂痕；**胸口與關節岩縫深處微露發光乳白色黏液絲線（`#F4FAFF`）**，作為 Phase 2 內核伏筆。
- **頭部**：低沉岩盔狀頭顱，兩道微亮白青色光縫為雙眼。

### Phase 2：黏液巨人（White-Silk Slime Giant，`HP <= 50%`）
- **剪影與體態**：外層灰岩崩裂後露出的**巨大乳白色半透明黏稠巨人**，輪廓呈液態起伏、雙臂與肩背垂掛拉絲狀白絲觸鬚。
- **配色與材質**：發光乳白／淡冰青色（`#EEF7FF` / `#CDE8F6`），胸腹內部可見一顆**高亮度純白核心球**與幾塊漂浮殘留的暗灰碎岩片（保留外圍粗黑線確保在 `#CCCCCC` 背景上邊界清晰不吃邊）。
- **表情與壓迫感**：頭部略為融化拉長，張口時露出拉絲白液，視覺侵略性明顯高於 Phase 1。

---

## 3. 完整動作表與逐幀拆解清單（共 13 條動作 ＋ 2 組石頭 3 態）

### Batch A｜Phase 1 石怪巨人（7 條，優先度 P0）

| # | 建議檔名 | 格數 | 循環 | 對應遊戲技能 | 逐幀關鍵姿態拆解（由左至右） |
| :-: | :--- | :-: | :-: | :--- | :--- |
| A1 | `boss_stone_slime_p1_idle.png` | `1×6` | 是 | P1 待機 | 重心微沉呼吸起伏：1-2 吸氣雙肩微抬、岩縫白絲微亮 → 3-4 頂點停頓 → 5-6 緩沉回位 |
| A2 | `boss_stone_slime_p1_walk.png` | `1×8` | 是 | P1 移動 | 沉重踏步循環：1 左腳邁出 → 2 落地微震 → 3-4 重心過渡 → 5 右腳邁出 → 6 落地微震 → 7-8 回位 |
| A3 | `boss_stone_slime_p1_slam.png` | `1×6` | 否 | 技能 1：135° 捶地噴石 | 1 雙拳高舉蓄力 → 2 舉至頂點岩縫發亮 → 3 猛力向下揮砸（加極簡白色速度線） → 4 雙拳砸地衝擊波壓低 → 5 砸地餘震 → 6 抬身收招 |
| A4 | `boss_stone_slime_p1_throw.png` | `1×6` | 否 | 技能 2：巨石投擲 | 1 彎腰抓地 → 2 雙手高舉一塊巨石於頭頂 → 3 後仰蓄力 → 4 向前猛力擲出（手離石＋極簡速度線） → 5 擲出跟隨慣性 → 6 收手回位 |
| A5 | `boss_stone_slime_p1_leap.png` | `1×6` | 否 | 技能 3：跳躍重壓 | 1 深蹲壓低蓄力 → 2 蹬地起跳伸展 → 3 空中蜷縮高舉雙拳 → 4 俯衝下墜 → 5 重壓落地雙拳撐地衝擊 → 6 起身回位 |
| A6 | `boss_stone_slime_p1_roar.png` | `1×6` | 否 | 技能 4：吼叫引爆 | 1 雙臂內收微蹲 → 2 挺胸仰頭張開巨口 → 3 爆發怒吼（周身白光震波＋岩縫劇烈發光） → 4 持續怒吼顫動 → 5 氣勢回落 → 6 收招 |
| A7 | `boss_stone_slime_phase2_shatter.png` | `1×6` | 否 | P1→P2 外殼崩解 | 1 抱胸蜷縮、裂縫爆亮白光 → 2 裂縫擴張膨脹 → 3 灰岩外殼四散炸裂飛出 → 4 乳白黏液核心衝出成型 → 5 黏液巨人伸展雙臂拉絲 → 6 定格進入 P2 姿態 |

### Batch B｜Phase 2 黏液巨人（6 條，優先度 P0）

| # | 建議檔名 | 格數 | 循環 | 對應遊戲技能 | 逐幀關鍵姿態拆解（由左至右） |
| :-: | :--- | :-: | :-: | :--- | :--- |
| B1 | `boss_stone_slime_p2_idle.png` | `1×6` | 是 | P2 待機 | 黏液身軀緩慢蠕動沸騰、垂掛白絲輕微搖曳、胸口白核明暗呼吸 |
| B2 | `boss_stone_slime_p2_walk.png` | `1×8` | 是 | P2 移動 | 半滑行半大步前進，下半身帶黏液拖曳拉絲感、雙臂前後擺動 |
| B3 | `boss_stone_slime_p2_slime_spray.png` | `1×6` | 否 | 技能 5：白絲黏液牽引 | 1 雙手合攏胸口聚液 → 2 鼓腹蓄勢 → 3 朝右前方張口／雙手猛噴扇形白絲黏液飛沫（僅畫身體近處噴口，勿畫遠處地板池） → 4 持續噴射 → 5 收束拉絲 → 6 回位 |
| B4 | `boss_stone_slime_p2_devour.png` | `1×6` | 是 | 技能 6：黏液吞噬導引 | 導引吸取循環：雙手向前張開成爪狀、身體後仰用力拉扯、胸口白核脈衝發光（勿畫長連線，僅表現拉扯發力與手心白絲起點） |
| B5 | `boss_stone_slime_p2_attack.png` | `1×6` | 否 | P2 普攻／捶地／跳砸共用 | 1 黏液右臂膨脹變大成巨錘 → 2 高舉蓄力 → 3 猛力向右前揮砸（極簡白青弧光） → 4 砸擊延展 → 5 黏液回彈 → 6 恢復雙臂 |
| B6 | `boss_stone_slime_die.png` | `1×6` | 否 | 死亡倒地 | 1 胸口白核裂開閃白 → 2 身軀失去支撐前傾 → 3 潰散成大灘黏液與碎石 → 4 攤平冒泡 → 5 殘絲蒸散 → 6 靜止殘骸 |

### Batch C｜可破壞石頭 3 態物件（2 張橫條，優先度 P0）

| # | 建議檔名 | 格數 | 尺寸比例 | 3 格內容定義（由左至右） |
| :-: | :--- | :-: | :--- | :--- |
| C1 | `prop_stone_small_states.png` | `1×3` | 約 1 名弓兵大小（半徑 `0.35m`） | **格 1（態 1 一般灰石）**：稜角冷灰岩塊<br>**格 2（態 2 白絲裹附）**：同顆灰石被亮白黏稠絲網緊緊包覆<br>**格 3（態 3 引爆閃光）**：同顆灰石裂縫爆出刺眼橘紅白高熱裂光（勿畫地面紅圈） |
| C2 | `prop_stone_giant_states.png` | `1×3` | 約小石頭 **4 倍體積**（半徑 `0.70m`） | **格 1（態 1 巨石）**：巨大厚重多面巨岩<br>**格 2（態 2 白絲裹附）**：巨岩纏滿粗白黏液絲帶<br>**格 3（態 3 引爆閃光）**：巨岩遍布橘紅高溫裂紋即將炸裂（勿畫地面紅圈） |

---

## 4. 可直接貼給 Grok 的英文 Prompt 範本

### ① 風格與技術鎖定前綴（每輪對話開頭先貼一次）
```text
Create a 2D hand-drawn chibi-proportioned cel-shaded game sprite sheet in a top-down 2.5D angled perspective (~45 degrees), matching League of Legends-level fluid animation clarity with bold clean black outlines (2-3px).
CRITICAL TECHNICAL RULES:
- Flat solid light gray background #CCCCCC (RGB 204,204,204) ONLY. No gradient, no floor texture, NO ground shadow beneath the feet.
- Character ALWAYS faces RIGHT (+X).
- Single horizontal row strip of equal-width square cells, no grid lines, no borders, no UI, no text.
- Keep consistent character scale and align feet to the exact same horizontal baseline across all frames, with safe padding around edges so nothing is clipped.
- Do NOT draw ground warning circles, HP bars, ground slime puddles, or long laser beams (those are rendered in-engine).
```

### ② Phase 1 單條動作生成模板（替換 `[ACTION]` 與 `[FRAMES]`）
```text
[Character: Phase 1 Stone Giant Boss]
A massive bulky bipedal rock golem boss with jagged cold-gray stone armor plates, huge boulder shoulders and heavy fists, and faint glowing milky-white viscous slime silk peeking through deep cracks in its chest and joints. Two pale cyan-white glowing eye slits.

Generate a 1x6 horizontal sprite sheet (6 equal square frames, left to right) for: [ACTION - e.g. Heavy 135-degree ground slam: Frame 1 raise both fists high, Frame 2 peak charge with glowing white cracks, Frame 3 smashing downward with crisp minimal speed lines, Frame 4 impact slam crouching low, Frame 5 ground shock recoil, Frame 6 recover to stance].
Strict flat #CCCCCC background, no ground shadow, facing right, bold black outlines.
```

### ③ Phase 2 單條動作生成模板（替換 `[ACTION]` 與 `[FRAMES]`）
```text
[Character: Phase 2 White-Silk Slime Giant Boss]
The same boss after its rock shell shattered: a towering translucent milky-white and pale-cyan viscous slime giant with dripping white silk tendrils, a bright pure-white glowing core sphere inside its torso, and a few small dark-gray rock shards floating inside the slime. Strong bold black outer outline so it reads clearly against the #CCCCCC background.

Generate a 1x6 horizontal sprite sheet (6 equal square frames, left to right) for: [ACTION - e.g. Slime Devour channeling loop: leaning slightly back, both clawed slime hands stretched right pulling energy inward, chest core pulsing brightly with swirling white silk at palms, no long beams].
Strict flat #CCCCCC background, no ground shadow, facing right, bold black outlines.
```

### ④ 石頭 3 態物件生成模板
```text
Generate a 1x3 horizontal sprite sheet (3 equal square frames, left to right) of a destructible [SMALL BOULDER / MASSIVE 4X GIANT BOULDER] prop in the same chibi cel-shaded bold-black-outline 2.5D style on a flat #CCCCCC background with NO ground shadow and NO red ground rings:
- Frame 1: Plain jagged cold-gray rock boulder.
- Frame 2: The exact same boulder wrapped tightly in glossy white sticky slime silk strands.
- Frame 3: The exact same boulder glowing intensely with bright orange-red and white molten cracks about to explode.
```
