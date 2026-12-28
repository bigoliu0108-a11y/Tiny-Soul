# Tiny Soul — 狀態視覺特效待補清單（Post-Phase 1 VFX Backlog）

> **說明**：Phase 1 原型開發期間為優先驗證戰鬥手感與數值管線，下列狀態目前僅以 `StatusManager.get_temporary_modulate_tint()` 提供最簡臨時 `modulate` 疊色（絕不覆蓋原始立繪材質，狀態結束自動還原為 `Color.WHITE`）。待 Phase 1 實機驗收完成後，依本清單逐項補齊正式粒子／貼圖／Shader 特效。

## 狀態視覺特效待補項目

| 狀態 ID | 中文名稱 | 目前臨時表現（Phase 1） | 正式版待補 VFX 規格 | 狀態 |
| :--- | :--- | :--- | :--- | :---: |
| `burn` | **燃燒** | 微橘紅 `modulate` 疊色 | 角色周身火焰粒子（`GPUParticles3D`）＋每 `0.5s` 跳傷火星閃爍 | `[ ]` 待補 |
| `poison` | **中毒** | 微紫 `modulate` 疊色 | 角色上升紫綠色毒霧泡泡粒子＋毒液滴落特效 | `[ ]` 待補 |
| `chill` | **冰緩** | 微藍 `modulate` 疊色 | 腳底寒氣霜霧貼花／微弱飄雪粒子 | `[ ]` 待補 |
| `freeze` | **冰凍** | 冰藍 `modulate` ＋ `frozen` 靜止幀 | 半透明冰塊外殼包覆模型／冰晶碎裂解除特效 | `[ ]` 待補 |
| `stun` | **暈眩** | 微金黃 `modulate` ＋ `stunned` 動畫 | 頭頂旋轉金星／暈眩光環粒子 | `[ ]` 待補 |
| `regen_aura` | **恢復光環** | 微綠 `modulate` 疊色 | 地面 `4.0m～5.0m` 圓形聖光恢復貼花（跟隨英雄移動）＋友軍上升綠光粒子 | `[ ]` 待補 |
| `haste` | **加速光環／加速** | 微亮金 `modulate` 疊色 | 地面 `4.0m～5.0m` 圓形疾風加速貼花＋腳底殘影／氣流線粒子 | `[ ]` 待補 |

## 延伸戰鬥回饋 VFX（後續一併評估）
* `frost_armor`（冰霜護甲）：周身淡青冰盾環繞貼圖／解除燃燒瞬間白霧特效（目前暫用淡冰青 `modulate`）。
* `potion_hot` / `antidote_hot`（藥劑回復／解毒）：腳底柔和綠光粒子（目前暫用微綠 `modulate`）。
* `empower`（增幅／腐化增幅）：肩部或武器紅金氣焰粒子（目前暫用微暖紅金 `modulate`）。
* 反制瞬間（`FORESIGHT` / `PERFECT GUARD` / `PARRY`）：金光閃爆與短暫衝擊波。

## 未來技能與擴充待辦（Future Skill Backlog）
* **我方刺客「煙霧彈（Smoke Bomb）」**：原設計為持續 `3.0s` 煙霧範圍與排除鎖定隱身，Phase 1 平衡重構時暫由被動「影步閃避（30%）」與遠程限定閃現背刺「突襲」取代，保留至後續版本搭配正式煙霧粒子特效評估實裝。
