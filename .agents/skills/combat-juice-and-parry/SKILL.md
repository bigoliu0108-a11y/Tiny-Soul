---
name: combat-juice-and-parry
description: 通用動作遊戲（2D / 2.5D / 3D）戰鬥手感、打擊感（Game Feel / Juice）、動作取消（Animation Canceling）、精準格擋（Perfect Parry）與 3D 進階動作機制的統一術語字典與實作規範。當使用者提到「絲滑度、打擊感、頓幀、閃白、震動、刀光殘影、預警閃光、彈刀、精準格擋、斬殺衝擊幀、架勢條、色碼預警、動態運鏡」時觸發使用。
---

# 戰鬥手感與精準格擋通用規範（給人類與 Agent 的共通語言）

## 1. 核心手感：人類 ↔ Agent 術語對照表（2D / 2.5D / 3D 全通用）

| 玩家體感 | 專業術語 | 實作重點 |
| :--- | :--- | :--- |
| 按了不吃鍵 | Input Buffering（輸入緩衝） | 硬直尾端提前預讀普攻／閃避／格擋／技能（建議 `input_buffer_sec = 0.15s`，Unscaled Real Time） |
| 招式接招不卡 | Animation Canceling（動作取消） | 進入後搖幀（Recovery）允許直接中斷接 Dodge / Parry / 下一段連擊 |
| 砍到肉的停頓 | Hitstop / Hitlag（頓幀） | **必須使用 Unscaled 真實時間**短暫凍結雙方動畫與物理（不受遊戲內 `time_scale` 影響）：輕擊 `0.03s`、重擊／技能 `0.06s`、完美格擋 `0.12s` |
| 打到怪有反應 | Hit Flash（閃白）＋ Hit Spark（火花） | 受擊瞬間閃白（`0.08s`）＋在命中點生成隨機角度火花 |
| 畫面有衝擊力 | Directional Screen Shake（方向性微震） | 依攻擊向量震動鏡頭（橫砍左右、重砸上下） |
| 看得出要出招 | Telegraphing Glint（前搖預警閃星） | 敵方／首領判定生效前 `0.25s～0.35s` 於武器端或頭部亮起紅／白星芒 |
| 精準彈刀爽感 | Perfect Parry / Deflect（完美格擋） | 判定窗（`0.20s`）內零傷害、觸發大頓幀（`0.12s`）＋金白火花＋目標失衡（Stagger `1.0～1.5s`） |
| 斬殺／大招帥 | Impact Frame（衝擊幀）＋ Slow-Mo | 首領擊殺瞬間：黑白高對比閃＋放射集中線＋短暫慢動作（`0.2x` 維持 `0.5s`） |

## 2. 通用專案實作守則（Agent 必讀）

1. **時間軸分離**：Hitstop、UI 輪盤與輸入緩衝計時器一律使用 **Unscaled Real Time**，嚴禁直接乘上遊戲內的 `Engine.time_scale`（如 `0.70x` 或 RTS `0.1x`）。
2. **參數集中化**：所有秒數與強度常數統一集中於同一設定檔／常數區塊（本專案為 `scripts/combat/combat_juice.gd`），方便實測微調，禁止寫死散落在各支武器腳本裡。
3. **VFX 插槽預留**：程式邏輯與貼圖分離；若外部 VFX（如 `vfx_parry_spark`、`vfx_hit_spark_light`、`vfx_hit_spark_heavy`、`vfx_enemy_glint`）尚未匯入，先用簡易幾何／顏色閃光佔位並留好掛點。
4. **數字與回饋緩動**：浮動傷害數字（Floating Combat Text）需帶放大彈出後縮小上飄的 Easing 緩動曲線。

## 3. 3D 動作遊戲進階擴充（僅 3D 專案選用，參考《劍星》紅蓮戰）

- **Poise / Posture（架勢條／韌性）＋ Guard Break / Riposte（破防／處決）**
- **Color-Coded Telegraphing（色碼化預警）**：黃光＝必閃、藍光＝瞬閃反擊（Blink）、紫光＝後閃擊退（Repulse）
- **Dynamic Combat Camera（動態戰鬥運鏡）＋ Time Dilation（時間膨脹）**
- **Soft Lock-on / Magnetization（軟鎖定／攻擊吸附）＋ Root Motion（根骨骼位移）**
- **Animation Blending / Blend Tree（動畫混合）＋ IK（反向動力學）**
- **3D Ribbon Trail（刀光飄帶／網格拖尾）＋ Hit Reaction Additive（疊加受擊反應）**
