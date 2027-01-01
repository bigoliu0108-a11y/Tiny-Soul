# UI-PAD-01 v2 實體手把實機驗證清單（給大歐）

> **說明**：本機無實體手把，以下所有標示 **[需實體手把實測]** 之項目皆無法於 headless 環境驗證，請於 Windows／macOS 實機啟動 Godot 4.8（F5）逐項核對。

---

## 一、Godot 4.8（SDL3）`JOY_BUTTON_A` 鍵位語意（位置 vs 印刷標籤）核心確認 [需實體手把實測]

Godot 4.8 底層採用 SDL3 gamepad mapping。不同連線方式與 Steam Input 設定下，SDL3 對 Nintendo 系手把的 `JOY_BUTTON_A` 可能是：
- **位置語意（Positional）**：下方鍵（Switch 印刷 `B`）= `JOY_BUTTON_A`、右側鍵（Switch 印刷 `A`）= `JOY_BUTTON_B`。
- **標籤語意（Labeled / Nintendo Layout）**：右側鍵（Switch 印刷 `A`）= `JOY_BUTTON_A`、下方鍵（Switch 印刷 `B`）= `JOY_BUTTON_B`。

> 目前程式預設假設 **位置語意**（`XBOX` 預設 `confirm_position = SOUTH` → 綁 `JOY_BUTTON_A`；`SWITCH` 預設 `confirm_position = EAST` → 綁 `JOY_BUTTON_B`），並提供獨立的 **「確認鍵位置（獨立覆蓋）：AUTO / SOUTH / EAST」** 讓玩家一鍵修正。

### 驗證步驟（每種連線方式各測一次）
1. 進入遊戲，按手把 `+`（Switch）或 `Menu`（Xbox）開啟 **3-Tab 戰術選單**。
2. 切至 **分頁 3「系統設定」**，觀察第一列括號內顯示的 `Input.get_joy_name()` 字串與 `生效` 設定檔。
3. 將 `手把設定檔` 設為 `AUTO`、`確認鍵位置` 設為 `AUTO`。
4. 在選單中分別按下 **實體下方鍵** 與 **實體右側鍵**：
   - **預期結果（若 SDL3 為位置語意）**：
     - Switch 手把：按 **實體右側鍵（印刷 A）** 進入編輯／確認；按 **實體下方鍵（印刷 B）** 取消／關閉。
     - Xbox 手把：按 **實體下方鍵（印刷 A）** 進入編輯／確認；按 **實體右側鍵（印刷 B）** 取消／關閉。
   - **若實測發現 Switch 按實體右側鍵反而關閉選單**：表示該連線層已先將 A/B 轉為標籤語意；此時將 `確認鍵位置` 手動改為 `SOUTH` 並確認立即恢復正常，同時記錄在下方表格以便調整預設值。

---

## 二、各手把 × 連線方式矩陣實測表 [需實體手把實測]

### 2.1 Nintendo Switch Pro Controller
| 連線方式 | 檢查項目 | 操作步驟 | 預期結果 | 實測記錄（OK / 異常） |
| :--- | :--- | :--- | :--- | :---: |
| **藍牙 (Bluetooth)** | AUTO 偵測與鍵名 | 配對藍牙後進分頁 3「系統設定」 | 顯示含 `Nintendo` / `Pro Controller`，`AUTO` 解析為 `SWITCH` | [ ] |
| **藍牙 (Bluetooth)** | SDL3 `JOY_BUTTON_A` 語意 | `AUTO/AUTO` 下按實體右側 `A` 與下方 `B` | 右側 `A` = 確認/編輯，下方 `B` = 取消/關閉（若相反請註記） | [ ] |
| **藍牙 (Bluetooth)** | 選單＋戰鬥快捷鍵 | 按 `+` 開關選單、`L/R` 切分頁、`D-Pad ↑` 開戰、`D-Pad ↓` 長按 0.6s 清空 | 皆觸發對應功能，無雙重觸發或延遲 | [ ] |
| **USB 有線** | AUTO 偵測與鍵名 | USB 直連（關閉 Steam）進分頁 3 | 顯示含 `Nintendo` / `Pro Controller`，`AUTO` 解析為 `SWITCH` | [ ] |
| **USB 有線** | SDL3 `JOY_BUTTON_A` 語意 | `AUTO/AUTO` 下按實體右側 `A` 與下方 `B` | 右側 `A` = 確認，下方 `B` = 取消（確認是否與藍牙一致） | [ ] |
| **Steam Input 開啟** | 虛擬化名稱與鍵位 | 透過 Steam 啟動並啟用 Steam Input（含/不含「使用任天堂按鍵配置」） | 觀察 `joy_name` 是否變為 `Xbox 360` 虛擬手把；驗證手動切 `SWITCH` 與 `確認鍵位置` 覆蓋可正確對應 | [ ] |

### 2.2 Nintendo Switch Joy-Con（L+R 合併／單支）
| 連線方式 | 檢查項目 | 操作步驟 | 預期結果 | 實測記錄（OK / 異常） |
| :--- | :--- | :--- | :--- | :---: |
| **藍牙 (Bluetooth)** | AUTO 偵測（合併配對） | 藍牙連接 Joy-Con 後進分頁 3 | `joy_name` 含 `Joy-Con` / `Nintendo`，`AUTO` 解析為 `SWITCH` | [ ] |
| **藍牙 (Bluetooth)** | SDL3 `JOY_BUTTON_A` 語意與 D-Pad | 測試 `+`、`L/R`、左 Joy-Con 方向鍵、右 Joy-Con `A/B` | 方向鍵可導覽／長按清空，右側 `A` 確認、下方 `B` 取消 | [ ] |
| **USB（含轉接／充電握把）** | 系統辨識與回退 | 若作業系統支援 USB 連線，確認是否辨識為 `SWITCH` 或通用手把 | 若辨識為通用手把，手動切 `SWITCH` 並驗證存檔重開後記憶 | [ ] |
| **Steam Input 開啟** | 合併 Joy-Con 映射 | 透過 Steam 合併雙 Joy-Con 啟動 | 確認 `+` / `L/R` / D-Pad / A / B 運作正常，無漂移或誤觸 | [ ] |

### 2.3 Xbox Wireless Controller（Xbox Series / Xbox One）
| 連線方式 | 檢查項目 | 操作步驟 | 預期結果 | 實測記錄（OK / 異常） |
| :--- | :--- | :--- | :--- | :---: |
| **藍牙 (Bluetooth)** | AUTO 偵測與鍵位 | 藍牙連線進分頁 3 | `AUTO` 解析為 `XBOX`，確認鍵 `SOUTH`（下方 `A` 確認、右側 `B` 取消） | [ ] |
| **USB 有線** | 選單＋戰鬥快捷鍵 | 測 `Menu`、`LB/RB`、`D-Pad ↑/↓`、`A/B` | 所有操作即時反應，提示列顯示 `A (下)` / `B (右)` | [ ] |
| **Steam Input 開啟** | 覆蓋設定與重啟持久性 | 手動將 `確認鍵位置` 改為 `EAST`，關遊戲重開 | 重開後仍維持 `EAST`（讀取 `user://formation_presets.json`） | [ ] |

---

## 三、通用功能與手感實機核對 [需實體手把實測]

1. **NAVIGATE ↔ EDIT 雙狀態視覺與手感**：
   - 在陣列分頁選中「我方 槍兵」，按確認鍵進入 **EDIT（金色亮框）**，按左／右增減數量，按確認或取消鍵退回 **NAVIGATE（藍色亮框）**；確認退出 EDIT 時不會順便關閉整個選單。
2. **三種模式切換與動態欄位**：
   - 模式切至 **週期出兵**：確認動態出現「週期出兵間隔」與「週期出兵波數」，開戰後確認第 2 波按間隔刷出。
   - 模式切至 **首領**：確認顯示首領場景（S4～S7）與「無限耐力／技能無冷卻」作弊開關；開啟任一作弊開戰後，檢查輸出 CSV 含 `config,cheats,1`。
3. **5 槽存檔與跨重啟持久化**：
   - 在槽 2 存「週期出兵」、槽 3 存「首領」，關閉遊戲重開後載入槽 2／槽 3，確認模式、兵種數量、手把設定檔皆正確還原。
4. **戰鬥中 F5 / D-Pad ↑ 與 F6 / D-Pad ↓ 長按**：
   - 戰鬥進行中按 `D-Pad ↑`（或 `F5`）：立刻重開並於 `user://arena_logs/` 寫出 `result,outcome,ABORTED`。
   - 戰鬥中短按 `D-Pad ↓`（<0.6s）：**不可**清空場地；持續長按 ≥0.6s：上方進度條跑滿後清空場地。
5. **木樁 3.0s 黃閃反擊 PARRY 練習**：
   - 分頁 2「木樁練習」點選「生成 3.0s 黃閃反擊木樁」，貼近觀察每 3.0s 揮擊前 `0.30s` 出現黃色精靈圖閃光（無幾何圓環／方塊），依閃光時機按格擋驗證可成功 PARRY 斷招。
6. **焦點隔離確認**：
   - 關閉 3-Tab 選單回到戰鬥後，按手把 A/B 攻擊與技能，確認不會誤觸任何殘留 UI 焦點。
