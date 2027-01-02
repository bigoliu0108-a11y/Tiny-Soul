# Tiny Soul 交接文件（交給 Antigravity）

- 撰寫：2027-01-02（UTC+8）
- 引擎：Godot 4.8 stable（GL Compatibility），執行檔 /home/box/godot48/Godot_v4.8-stable_linux.x86_64
- 唯一真實來源：GitHub repo 的 main。平衡檔只放 docs/balance/，美術檔只放 docs/art/。

## 1. 目前 main 狀態

- origin/main = 3271179（MAGE-03 已推送）。
- 本機 main 在其上有 CAVALRY-02 三個 commit（已 rebase 到 3271179），加上本次交接 commit。**尚未 push**。
- CAVALRY-02 依設計指示停止調參，**目標未達成**（見第 6 節）。

## 2. c711128（SHIELD-01-HF2）之後的 commit

| 項目 | commit | 一行摘要 | 狀態 |
| :--- | :--- | :--- | :---: |
| SHIELD-01-HF2 | c711128 | 腐化光環改繪於單位下方並對齊可見半徑，270° 預警改接正式扇形圖 | 待簽核 |
| （企畫書同步） | 8f85ba0 | 企畫書同步 ART-SP-P0-WIRE、SHIELD-01-HF2 | 待簽核 |
| MAGE-02 | 255586d、b1d5c1a | 腐化術士剋坦調整（坦第 2 層 6.5s、burst 1.2s、bolt 優先無毒、泥沼 AI -30% 攻速、DoT 計入 dmg_dealt）＋4×4 交叉對照報告 | 待簽核 |
| CAVALRY-01 v2 | df4fdc4、55c233d | 騎兵二連折返破陣衝鋒＋突圍整隊、折返動畫、check_cavalry_02、換邊 A/B（CAVALRY02_AB.md） | 待簽核 |
| SPITTER-01 v2 | 39ba56c、afbeb31、753d30a | 腐化刺兵重做（貫穿主刺＋背後 4 發骨刺＋撤退整隊）、共用 special_parry_override、check_spitter_02、A/B（SPITTER02_AB.md） | 待簽核 |
| UI-PAD-01 v2 | a05c0ef、2578235、15377b7、da4952b、2b42ace | FormationController.start API、InputMap 與 Xbox/Switch、3-Tab 手把選單、check_ui_pad_01、實體手把清單 | 待簽核 |
| SIDE-BIAS-01 | 6d1b788、cd7f78d | 雙陣營攻速停頓與繞行移速對稱化、場景樹隨機打散、刺客陣營硬編碼修復；純鏡像 40 場 21-19；新 4×4（MATRIX_4x4_v2.md） | 待簽核 |
| MAGE-03 | abc779e、4da0c94、61fefcb、3271179 | 泥沼 CD 7s＋離圈 2s 殘留 corrupt_mire_linger、blink 落點修復、burst 起手算 CD、腐蝕破甲 +25%、check_mage_03、MAGE03.md | 待簽核 |
| CAVALRY-02 | 3327355、cf34568、873470a（rebase 後） | 騎兵切後排加強步驟 1～5、check_cavalry_02 更新；目標未達 | 待簽核 |

所有項目都仍是 **待簽核**，沒有任何項目已簽核。

## 3. 硬規則

1. VFX 只能用精靈圖序列幀，洋紅 #FF00FF 去背；面向 +X；格式 1×N。不可用 Mesh／純色幾何佔位。
2. DoT 一律經 StatusManager，由 _on_dot_tick 結算。
3. 遙測 CSV 用 v1.1 扁平格式。
4. hero_dmg_share_pct 的分母規則沿用現有實作，不要改。
5. 絕不手動編輯 .translation 檔。
6. 不動 weapon_katana.gd。
7. 不改 QA-FIX-01／WOLF-02 核心邏輯，唯一例外是腐化狼撲擊期間免疫嘲諷。
8. STATUS.md 只能標 **待簽核**。
9. 每次 push 都要同步 Tiny_Soul企畫書v1.txt。
10. 平衡檔只放 docs/balance/，美術檔只放 docs/art/。
11. 規格變更若影響美術，先通知美術。

## 4. 驗收腳本與執行方式（Godot 4.8 headless，於 repo 根目錄）

~~~bash
G=/home/box/godot48/Godot_v4.8-stable_linux.x86_64
$G --headless --path . --import
$G --headless --path . --quit-after 300                      # smoke：確認 0 SCRIPT ERROR
$G --headless --path . --script res://tools/check_hero_anims.gd
$G --headless --path . --script res://docs/tools/arena_validator.gd
$G --headless --path . --script res://tools/check_balance_dynamic.gd
$G --headless --path . --script res://tools/check_mage_01.gd
$G --headless --path . --script res://tools/check_mage_03.gd
$G --headless --path . --script res://tools/check_shield_01.gd   # 建議 timeout 240s
$G --headless --path . --script res://tools/check_shield_02.gd   # 建議 timeout 240s
$G --headless --path . --script res://tools/check_form_human_01.gd
$G --headless --path . --script res://tools/check_form_log_01.gd
$G --headless --path . --script res://tools/check_cavalry_02.gd
$G --headless --path . --script res://tools/check_spitter_02.gd
$G --headless --path . --script res://tools/check_ui_pad_01.gd
~~~

- 不要同時跑兩個會寫 arena_logs 的 Godot 程序；form_log_01 曾因此失敗，單獨重跑即通過。
- 上次完整回歸基準：hero_anims missing=0、arena_validator ERROR=0 WARN=0、balance_dynamic errors=0、mage_01 56/56、mage_03 25/25、shield_02 67/67、form_human_01 125/125、form_log_01 57/57、cavalry_02 61/61、spitter_02 44/44、ui_pad_01 61/61。

### 本次（rebase 後）回歸結果
- import exit=0，無 SCRIPT ERROR／Parse Error
- smoke exit=0，0 SCRIPT ERROR
- hero_anims：missing=0
- arena_validator：ERROR=0 WARN=0
- balance_dynamic：errors=0
- check_cavalry_02：61/61
- check_mage_01：56/56
- check_mage_03：25/25

## 5. 已知不穩定檢查與既有錯誤

- check_shield_01 第 10c、check_shield_02 第 8d：M2 選招率樣本太小，偶爾失敗，屬隨機波動，單獨重跑通常通過。
- 既有錯誤：AiProjectile._acquire「Trying to cast a freed object」與後續 attacker 指派錯誤（scripts/ai/ai_projectile.gd），在戰鬥切換時出現；SIDE-BIAS 基線日誌也有，非 CAVALRY-02 引入。
- 矩陣腳本注意：陣列模式在我方小兵全滅時不會發出 defeat（只有主角死亡才判敗）。若主角被移出場外且無敵，敵方獲勝的場次會拖到逾時。判定勝負時要看存活數（我方存活 0 且敵方存活 >0 即敵方勝）。

## 6. 未解平衡問題（數字）

1. **盾兵偏強**：MATRIX_4x4_v2（SIDE-BIAS 後）我方盾兵 vs 人類騎兵 5/5、vs 人類刺客 5/5、vs 腐化術士 5/5。
2. **術士仍打不過盾兵**：MAGE-03 後盾兵 vs 術士 10 場仍是盾兵 10/0。術士輸出有提升（burst 1.90→2.70、對坦 DoT 678.1→903.7），但不足。建議下一個槓桿：corrupt_dot.tank_pct 0.06 → 0.085～0.09（**未驗證**）。
3. **CAVALRY-02 目標未達**：我方盾兵 vs 敵方騎兵，目標由 5/5 降到約 3/5（10 場約 5～7/10）。
   - 步驟 1～4 後：盾兵 10/10。
   - 步驟 5（max_hp 550→620、move 4.5→4.8）後：盾兵 10/10；之後重跑的前 8 場也全是盾兵勝。
   - 診斷：敵方騎兵起手衝鋒時目標是我方弓兵，但當時我方盾兵尚未舉盾（起手與去程開始時 guard 都是 false），所以步驟 1 的避盾路線在實戰中從未觸發。騎兵每場只衝鋒 1 次，約 9～13.6s 被我方槍兵擊殺。
   - 騎兵列部分結果（各 5 場，我方騎兵勝場）：vs 人類盾兵 0/5、vs 人類騎兵 3/5、vs 人類刺客 2/5。vs 腐化術士只跑了 2 場（皆勝）就中止；刺客 vs 敵方騎兵沒跑。
   - 建議（全部 **未驗證**，需大歐決定）：
     a. 步驟 1 的觸發條件改為「路線上有盾兵且騎兵位於其正面 ≤105°」，不要求盾兵當下已舉盾；或把盾兵視為正面防線。
     b. 讓騎兵優先鎖定後排遠程，並在衝鋒 CD 中繞開前排，而不是和槍兵纏鬥到死。
     c. 檢查騎兵被槍兵集火的存活問題（例如衝鋒後的位置），而不是再加 HP。
4. **聖焰法師尚未重做**：相關格子不要拿來下結論。
5. **腐化刺兵 A/B 需要重跑**：SPITTER02_AB.md 是在 SIDE-BIAS 修正前跑的，當時有陣營偏差。
6. **docs/balance/BALANCE_CURRENT.md 已過時**：最後更新於 be51466，之後的數值變更（含騎兵 620／4.8、術士 MAGE-03）沒有反映。

## 7. 待大歐目視確認

- 騎兵折返轉身 f3–f5 馬匹後仰幅度、f4 之後翻面、回程從 f7 貼地幀起接是否跳動。
- 轉身期間地面回程預警線是否太淡。
- 腐化刺兵時機圈是否太細。
- ART-SP-91 尺寸。
- 腐化光環橢圓。
- 270° 預警扇形填充。
- 泥沼 f7–f9。
- 實體手把：依 docs/UI_PAD_TEST_CHECKLIST.md 逐項測試。
