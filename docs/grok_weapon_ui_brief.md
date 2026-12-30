# 《Tiny Soul》Grok 美術生圖交接單：武器切換輪盤、五大武器專屬資源 HUD 與技能圖示

> **用途**：本文件為玩家端戰鬥 UI／HUD 外包生圖規格書，所有項目均嚴格對應專案現已定案實作的機制（`ui/radial_weapon_wheel.gd` 與 `ui/battle_ui.gd`），可直接複製貼給 Grok 分批產出。

---

## 1. 全域 UI 美術風格與技術紅線（每張圖必遵守）

1. **統一畫風**：暗黑奇幻手繪金屬質感＋發光能量寶石風格（參考 LoL / Hades 動作遊戲 HUD），深黑曜石底框（`#12161F`）配古銅金／象牙白雕花細邊，輪廓清晰、**縮小至 `48×48 px` 仍一眼可辨識**。
2. **背景與去背規則**：
   - 所有圖示與 UI 組件統一使用**純平洋紅色 `#FF00FF`（或純黑 `#000000` 視透明度需求）**單一平底（**推薦 `#FF00FF` 便於一鍵無損去背且不傷暗色金屬框**），無漸層、無格線。
   - **嚴禁在圖片內繪製任何文字、數字、鍵位字母（如 `Q / E / R / F / C`、`3/3`、`1.5s`）**——所有文字、按鍵提示與倒數遮罩皆由 Godot 引擎即時疊加。
3. **尺寸規範**：
   - **方形圖示（武器／技能／藥瓶／充能珠）**：`256×256 px`（1:1 正方形，圖案居中佔比約 75%～80%）。
   - **圓形轉盤組件（底框／選中扇片）**：`512×512 px`（嚴格幾何置中，對應遊戲內外徑 `120px`、中心 `20px` 死區留空）。
   - **橫向專屬資源條／槽位組件**：`512×128 px`（拆分為「空底框」與「發光填充／亮起態」兩層，供 Godot `TextureProgressBar` 與程式動態控制）。

---

## 2. Batch 1｜三模共用切換輪盤 UI（`RadialWeaponWheel`）

對應遊戲內長按 `F`（ARPG 5 格武器輪盤 / RTS 5 格兵種共鳴輪盤）與按住 `C`（RTS 3 格絕對命令輪盤）：

| # | 建議檔名 | 尺寸 | 說明與視覺規格 |
| :-: | :--- | :-: | :--- |
| U1 | `ui_wheel_base_5.png` | `512×512` | **5 格圓形輪盤底框**（正上方為第 0 格，順時針 5 等分各 `72°`），暗金石雕環框＋細分隔線，中央保留直徑約 18% 圓形空心死區 |
| U2 | `ui_wheel_sector_5_highlight.png` | `512×512` | **單格 `72°` 選中高亮扇片**（朝正上方，亮金橘發光邊框與微透光暈，引擎旋轉 `72°×N` 疊加用） |
| U3 | `ui_wheel_base_3.png` | `512×512` | **3 格圓形命令底框**（順時針 3 等分各 `120°`），青藍戰術金屬風格（區隔 ARPG 金色武器輪盤） |
| U4 | `ui_wheel_sector_3_highlight.png` | `512×512` | **單格 `120°` 選中高亮扇片**（亮青色戰術光暈，引擎旋轉 `120°×N` 疊加用） |
| U5 | `icon_weapon_0_katana.png` | `256×256` | **#0 武士刀主圖示**：弧形武士刀身＋緋紅刀光殘影（赤鬼配色） |
| U6 | `icon_weapon_1_scepter_shield.png` | `256×256` | **#1 權杖+盾主圖示**：聖金十字權杖交叉於金白鳶盾前（金獅配色） |
| U7 | `icon_weapon_2_spear.png` | `256×256` | **#2 長矛主圖示**：修長銀藍長矛＋銳利金色鋒尖流光（銀狼配色） |
| U8 | `icon_weapon_3_crossbow.png` | `256×256` | **#3 十字弓主圖示**：精巧機關手弩＋側面掛載發光鍊金小瓶（紫荊棘配色） |
| U9 | `icon_weapon_4_rapier_buckler.png` | `256×256` | **#4 細劍+盾槍主圖示**：華麗護手細劍＋小圓盾槍口與暗紅煙絲（紅蓮配色） |
| U10 | `icon_rts_command_pack.png` | `768×256` (`1×3`) | **RTS 3 格命令圖示**：格 1 迴避優先（閃避殘影羽翼）、格 2 堅守陣地（鐵壁堡壘盾）、格 3 全軍攻擊（雙交叉戰旗利劍） |
| U11 | `icon_rts_resonance_pack.png` | `1280×256` (`1×5`) | **RTS 5 兵種共鳴徽章**：格 1 槍兵、格 2 弓兵、格 3 盾兵、格 4 騎兵、格 5 刺客（統一亮青色戰術剪影徽章） |

---

## 3. Batch 2｜五大武器專屬特色資源 HUD（核心重點）

顯示於畫面底部中央（武器欄正上方），反映每把武器最核心的戰鬥循環：

### #0 武士刀（緋紅 × 熾金）
| # | 建議檔名 | 尺寸 | 對應機制與視覺設計 |
| :-: | :--- | :-: | :--- |
| W0-1 | `hud_katana_qi_slot.png` | `768×256` (`1×3`) | **氣刃槽 3 態（上限 3 層，滿層 `Q/E/R` 免 CD 免耐）**：<br>格 1 空刀鞘凹槽（暗鐵）<br>格 2 充能 1～2 層（亮緋紅劍氣珠）<br>格 3 滿 3 層爆發態（熾金紅燃燒刀紋火焰） |
| W0-2 | `hud_katana_charge_pip.png` | `512×256` (`1×2`) | **右鍵「劍切」3/3 充能珠**：格 1 冷卻空菱格 / 格 2 就緒發光銀紅劍芒菱晶 |

### #1 權杖+盾（聖金 × 乳白）
| # | 建議檔名 | 尺寸 | 對應機制與視覺設計 |
| :-: | :--- | :-: | :--- |
| W1-1 | `hud_scepter_holy_bar.png` | `512×256` (`2 行`) | **聖光能量條（0～100）**：<br>上行：古銅金聖堂雕花空槽底框<br>下行：流光聖金色填充條（滿 100 鎖定發亮） |
| W1-2 | `hud_scepter_avatar_frame.png` | `512×128` | **聖光化身（10.0s）啟動外框**：展開的發光聖金天使羽翼外框，疊加於能量條兩側 |
| W1-3 | `hud_scepter_minions.png` | `512×256` (`1×2`) | **雙無敵隨從狀態徽章**：格 1 聖盾近衛（藍金重盾徽）/ 格 2 祈光教士（白金聖光杖徽） |

### #2 長矛（銀藍 × 流金）
| # | 建議檔名 | 尺寸 | 對應機制與視覺設計 |
| :-: | :--- | :-: | :--- |
| W2-1 | `hud_spear_waltz_beats.png` | `768×256` (`1×3`) | **3 拍華爾滋節拍譜（`1 快刺 → 2 180°橫掃 → 3 ★終結強拍`）**：<br>格 1 一般拍未輪到（暗藍銀音符矛尖格）<br>格 2 當前節拍亮起（亮青藍流光格）<br>格 3 **第 3 拍 ★終結強拍**（華麗亮金星芒皇冠格，踩拍 0 耐＋`+30%` 爆發） |
| W2-2 | `hud_spear_beat3_perfect.png` | `256×256` | **第 3 拍精準踩拍窗閃光疊層**：金色綻放十字星環，於第 2 拍打完進入精準窗時脈衝高亮 |

### #3 十字弓（銀藍彈道 × 火橘／毒紫／冰青鍊金）
| # | 建議檔名 | 尺寸 | 對應機制與視覺設計 |
| :-: | :--- | :-: | :--- |
| W3-1 | `hud_xbow_ammo_pips.png` | `1024×256` (`1×4`) | **雙彈種彈匣組件（貫穿 5 發 / 霰彈 2 發）**：<br>格 1 貫穿弩箭空槽 / 格 2 貫穿弩箭滿彈（細長銀藍箭矢）<br>格 3 霰彈空槽 / 格 4 霰彈滿彈（粗短銅金散彈殼） |
| W3-2 | `hud_xbow_roll_empower.png` | `256×256` | **翻滾補彈「下發貫穿 +20%」強化徽章**：青金色高速穿透箭頭光印 |
| W3-3 | `hud_xbow_vials.png` | `768×256` (`1×3`) | **三色鍊金藥瓶獨立 4.0s CD 槽位**（冷卻遮罩由引擎繪製，僅需畫清澈發光藥瓶）：<br>格 1 火焰藥瓶（橘紅烈焰燒瓶）<br>格 2 劇毒藥瓶（亮紫毒泡燒瓶）<br>格 3 寒冰藥瓶（冰青結晶燒瓶） |
| W3-4 | `hud_xbow_vial_selected.png` | `256×256` | **當前選中藥瓶發光金框**（套在當前選中的火／毒／冰藥瓶外圍） |

### #4 細劍+盾槍（酒紅玫瑰 × 暗影黑煙）
| # | 建議檔名 | 尺寸 | 對應機制與視覺設計 |
| :-: | :--- | :-: | :--- |
| W4-1 | `hud_rapier_pierce_mark.png` | `768×256` (`1×3`) | **弱點穿刺印記（上限 6 層，顯示於敵人頭頂與鎖定）**：<br>格 1 `1～2 層`（暗紅尖銳小菱鑽）<br>格 2 `3～5 層`（燃燒緋紅交叉炸藥菱印，提示可觸發 `E` AOE 連鎖）<br>格 3 `6 層滿層`（耀眼金紅裂紋玫瑰印，提示再刺減 `E` CD） |
| W4-2 | `hud_rapier_smoke_charge.png` | `512×256` (`1×2`) | **`Q` 黑火藥煙霧彈 2/2 充能珠**：格 1 熄滅空彈殼 / 格 2 點燃火花黑火藥圓球 |
| W4-3 | `hud_rapier_stealth_eye.png` | `256×256` | **煙霧隱匿狀態標誌**：半閉暗紫銀色潛行之眼（玩家處於黑煙圈隱匿時亮起） |

---

## 4. Batch 3｜通用生存與 15 枚 `Q / E / R` 技能圖示（選配，可緊接 Batch 2 後做）

- **通用生存（3 枚，`256×256`）**：
  1. `icon_potion_heal.png`：`C` 鍵恢復藥劑（翠綠發光生命藥瓶）
  2. `icon_mode_arpg.png`：ARPG 動作模式徽章（金橘交叉劍）
  3. `icon_mode_rts.png`：RTS 0.1x 戰術慢動作徽章（冰藍沙漏＋指揮旗）
- **五大武器 `Q / E / R` 技能圖示（每把 3 枚，共 15 枚，建議拆成 5 張 `768×256` `1×3` 橫條一次產出）**：
  - `icons_skills_katana.png` (`1×3`)：Q 飛燕斬（半月飛斬波）、E 飛梭斬（高速殘影突刺）、R 居合單體斬（收刀金紅一閃）
  - `icons_skills_scepter.png` (`1×3`)：Q 近衛突襲（飛躍盾砸）、E 雙子聖域（雙環光陣）、R 天降審判（神聖光柱天降）
  - `icons_skills_spear.png` (`1×3`)：Q 疾風三連突（三道裂空矛氣）、E 遊龍突進（銀龍穿陣）、R 旋風大風車（高速迴旋龍捲矛）
  - `icons_skills_crossbow.png` (`1×3`)：Q 切換貫穿彈（單發穿透箭）、E 切換霰彈（扇形爆散彈片）、R 切藥瓶（三色鍊金循環箭頭）
  - `icons_skills_rapier.png` (`1×3`)：Q 黑火藥煙霧彈（爆散黑煙球）、E 原地響指爆破（打響指與連鎖火花）、R 暗影圓舞曲（多段暗紅折線背刺殘影）

---

## 5. 可直接貼給 Grok 的英文 Prompt 範本

### ① UI 總風格鎖定前綴（每輪開頭先貼一次）
```text
Create crisp 2D hand-painted dark-fantasy action-RPG HUD UI icons and gauge assets (inspired by League of Legends and Hades UI clarity).
CRITICAL TECHNICAL RULES:
- Flat solid magenta background #FF00FF (RGB 255,0,255) ONLY for clean chroma-keying. No gradients, no checkerboard, no drop shadow onto the background.
- NO text, NO numbers, NO keyboard letters (never draw Q, E, R, F, C, or cooldown numbers).
- High contrast dark obsidian metal frames (#12161F) with antique gold / ivory highlights and vivid glowing energy accents so every icon reads cleanly even when scaled down to 48x48 pixels.
- Equal-width square cells in a single horizontal strip when multiple icons are requested, centered with clean padding.
```

### ② 圓形切換輪盤模板（Batch 1）
```text
Generate a 512x512 top-down circular weapon-switch radial wheel base UI (5 equal 72-degree sectors starting straight up at 12 o'clock) on flat #FF00FF background:
- Ornate dark obsidian and antique-gold fantasy ring with subtle sector dividers and a clean hollow circular deadzone in the exact center (18% diameter).
- No icons, no text, no numbers, perfectly centered geometry.
```

### ③ 武器專屬資源 HUD 模板（Batch 2 — 以長矛 3 拍華爾滋為例，替換括號即可產其他 4 把）
```text
Generate a 1x3 horizontal strip (3 equal 256x256 square cells, left to right) of custom HUD rhythm-beat slots for a Spear weapon ("3-Beat Waltz") on flat #FF00FF background, NO text or numbers:
- Cell 1: Inactive dark silver-blue ornate diamond beat slot with subtle spearhead motif.
- Cell 2: Active glowing cyan-blue energized beat slot with crisp metallic trim.
- Cell 3: Climax Strong Beat 3 slot — radiant golden crown-starburst ornate diamond frame with brilliant gold glow.
```

### ④ 單把武器 `Q/E/R` 技能圖示 3 合 1 模板（Batch 3 — 以細劍為例）
```text
Generate a 1x3 horizontal strip (3 equal 256x256 square skill icons inside matching ornate dark-metal beveled frames) for a Rapier & Buckler Duelist (crimson rose & black-powder smoke theme) on flat #FF00FF background, NO text or letters:
- Cell 1 (Smoke Bomb): Ignited round black-powder bomb bursting with dark swirling smoke and crimson sparks.
- Cell 2 (Snap Detonation): Gloved hand snapping fingers with a sharp golden-crimson shockwave spark and chain explosion burst.
- Cell 3 (Shadow Waltz): Sleek rapier dashing through multiple crimson-violet zigzag afterimage slash lines.
```
