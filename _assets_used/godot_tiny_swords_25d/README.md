# Tiny Swords 2.5D Forest Melee Demo (Godot 4)

## 直接匯入方式
1. 解壓縮本專案資料夾 `godot_tiny_swords_25d/`。
2. 開啟 Godot 4 -> **Import** -> 選擇裡面的 `project.godot`。
3. 按下 **F5** 即可直接執行「森林混戰 Demo」。

## 2.5D 遮蔽與碰撞設計重點
- **Y-Sorting 遮蔽**：所有樹木 (`Tree`)、石頭 (`Rock`)、灌木 (`Bush`) 與士兵 (`Unit`) 都放在同一個 `WorldYSort` 節點下，且開啟 `y_sort_enabled = true`。
- **原點對齊腳底**：所有物件的 `Sprite2D.offset` 皆已往上平移，讓節點 `(0, 0)` 對齊地面接觸點（樹幹底部／角色腳底），因此角色走到樹後方會被樹冠遮住、走到樹前方會擋住樹幹。
- **物理碰撞**：樹木與石頭使用 `StaticBody2D` + 底部小半徑 `CircleShape2D`（只擋樹幹／底座，不擋樹冠）；單位使用 `CharacterBody2D`。
- **箭矢遮擋**：弓箭手射出的 `Arrow` 屬於 `Area2D`，撞到敵方單位會扣血、撞到 `obstacles` 群組的樹幹或石頭會直接被擋下消失。

## 操作說明
- **方向鍵**：平移鏡頭觀察 2.5D 遮蔽與戰鬥。
- **R 鍵**：重新生成森林混戰。
