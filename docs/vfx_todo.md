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

---

## 首領《雙階段石怪／黏液巨人》（`P12-11`）待修外觀與缺少特效清單

> **驗收狀態（2026-12-31）**：6 招技能邏輯、可破壞石頭雙向結算與 5 層獨立計時 F5 驗證**沒問題**；下列為視覺建模待修與缺件特效清單（`stone_slime_boss_behavior.gd`、`destructible_stone.gd`、`slime_pool.gd` 目前皆以程式生成 `MeshInstance3D` 暫代）。

### A. 建模／外觀異常（待修）
* `[ ]` **首領本體建模／外觀異常**：`boss_stone_slime` 實際顯示與造型需後續修正外觀／模型比例與視覺問題（含 P1 灰岩巨人 ↔ P2 白絲黏液巨人外觀過渡）。

### B. 缺少專屬特效素材（目前為純色 `MeshInstance3D` 圓環／方塊暫代）
| 編號 | 對應招式／物件 | 目前暫代表現 | 待補特效規格 | 狀態 |
| :--- | :--- | :--- | :--- | :---: |
| `BOSS-VFX-01` | P1→P2 階段轉換 | 僅切換動畫與文字提示 | 石殼崩解碎石噴散＋白絲黏液爆發特效 | `[ ]` 待補 |
| `BOSS-VFX-02` | 技能 1：135° 捶地噴石 | 地面扇形預警＋無落地煙塵 | 捶地裂紋衝擊波＋噴石揚塵粒子 | `[ ]` 待補 |
| `BOSS-VFX-03` | 技能 2：巨石投擲落地 | `_spawn_ring_vfx` 純色平環 | 巨石重砸塵爆＋碎石飛濺特效 | `[ ]` 待補 |
| `BOSS-VFX-04` | 技能 3：跳躍重壓落地 | 地面紅圈＋無震地特效 | 跳砸震地裂縫＋向外擴散衝擊塵浪 | `[ ]` 待補 |
| `BOSS-VFX-05` | 技能 4：吼叫引爆 | 無全場聲波特效 | 首領中心 18m 擴散聲波震盪環 | `[ ]` 待補 |
| `BOSS-VFX-06` | 技能 5：白絲黏液牽引／`SlimePool` | `CylinderMesh`＋`TorusMesh` 純色圓盤 | 黏液噴射軌跡、落地濺射與地面冒泡黏液池貼圖（註：`assets/vfx/gapfill/` 已有 `vfx_slime_glob_fly_1x4.png`、`vfx_slime_splat_1x6.png` 尚未接線） | `[ ]` 待補／接線 |
| `BOSS-VFX-07` | 技能 6：黏液吞噬連線 | `_devour_beams` 純色方條 `MeshInstance3D` | 脈動白絲牽引光束貼圖＋吸收完成回血／強化爆裂特效 | `[ ]` 待補 |
| `BOSS-VFX-08` | 可破壞石頭（`DestructibleStone`） | 3 態切換＋`_spawn_ring_vfx` 純色圓環 | 破石碎裂石塊粒子、破石 HoT 4.0m 綠光擴散波、引爆紅火爆炸特效（註：`assets/vfx/gapfill/vfx_rock_warning_pulse_1x6.png` 已有貼圖尚未接線） | `[ ]` 待補／接線 |
| `BOSS-VFX-09` | 首領專屬狀態回饋 | 僅 `modulate` 疊色 | `stone_break_hot`（回血綠光）、`stone_explode_dot`（爆石灼傷）、`slime_snare`（腳底白絲纏繞＋禁閃避提示） | `[ ]` 待補 |
