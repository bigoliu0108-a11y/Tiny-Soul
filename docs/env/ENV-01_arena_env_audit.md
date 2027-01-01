# ENV-01 競技場場景素材與 3D 擺設稽核報告

- 基準：repo \`/workspace/Tiny-Soul\` main \`be51466\`（之後只有 \`7943da6\` 在 STATUS.md 立案 ENV-01，程式與素材沒變）
- 方式：唯讀檢查 \`scripts/arena/arena_controller.gd\`、\`scenes/arena.tscn\`、\`assets/arena/**\`、\`docs/ENGINE_ART_SPEC.md\`、\`docs/FIX_PLACEMENT.md\`、\`docs/env_spec.json\`、\`DESIGN.md\` 第 3 章；另外把 repo 複製到 \`/workspace/tinysoul/env_audit/render_copy\`，用 Godot 4.3 在 Xvfb 渲染 1280×720 截圖（RTS 全景、西北牆、西側門、東側門、BOSS 門、北牆），並和使用者的 7 張截圖比對。原 repo 沒有任何修改（\`git status\` 乾淨）。
- 渲染截圖：\`/workspace/tinysoul/env_audit/shots/\`

## 0. 總結

場景是「2.5D」做法：**牆是真的 3D BoxMesh**（36 段），但**觀眾、城門、旗幟、火把、道具全部是直立的 Sprite3D 廣告牌**（\`BILLBOARD_FIXED_Y\`，永遠轉向鏡頭、保持直立）。鏡頭固定朝北、俯角 50°（\`arena_camera.gd:5,41\`），所以：

- 在**後牆（北牆）**，牆面朝南、正對鏡頭，廣告牌和牆面平行 → 看起來「貼在牆上」，BOSS 門、北牆旗幟、火把相對正常。
- 在**東西兩側**，牆面朝東／西，和鏡頭方向垂直，廣告牌卻仍然面向南方 → 側門變成一片橫放在通道上的平面卡片，看起來浮在地上。
- 觀眾素材本身就是**橢圓形的人群團塊**（四邊是圓弧、透明），擺在牆頂就成了一團團浮在牆上方的橢圓貼紙，而且沒有任何看台／階梯幾何。
- 牆頂用的 \`wall_brick_cap_tile.png\` 是一條「正面看的牆帽側邊」圖（318×38），被貼到 BoxMesh 的頂面，深度方向被拉大約 3.5 倍 → 大塊、模糊、奶油白色。
- 牆面的粉色方塊**是畫在 \`wall_brick_face_tile.png\` 裡的紅色磚**，不是透明或渲染錯誤。
- 地面橘光是火把的地面光斑 sprite \`wall_light_splash.png\`。
- VFX-12 左上角斜線：是舊方形競技場留下的 \`ArenaBorderLines\`（半透明卡其色邊線，±20m 正方形）。把 \`ArenaBorderLines\` 隱藏後重渲染，斜線就消失了（已驗證）。

所以使用者的兩個猜測都成立一部分：**側門、旗幟、牆頂 UV、舊邊線是程式／3D 擺法問題**；**觀眾橢圓團塊、牆頂貼圖視角、粉色磚、彎曲旗幟是素材本身的問題**。

## 1. 逐項結果

| # | 元素 | 現象 | 實作方式（file:line、節點型別、貼圖） | 根因分類 | 建議修法（程式） | 需要的新素材 |
|---|---|---|---|---|---|---|
| 1 | 觀眾席 | 橢圓形人群團塊浮在後牆頂上方，邊緣是圓弧鋸齒，沒有坐在看台上，團與團之間有空隙 | \`arena_controller.gd:542-598\` \`_build_wall_top_animated_crowd()\`：Sprite3D，\`hframes=6\`，\`BILLBOARD_FIXED_Y\`（:589），Nearest，\`ALPHA_CUT_DISCARD\`，priority -28（:594），pixel_size 0.0105，腳底 y=3.04（第二排 +0.35）。貼圖 \`assets/arena/anim/anim_crowd_cheer_1x6.png\`、\`anim_crowd_cheer_b_1x6.png\`（1920×136，6 格，每格 320×136）。兩排各 15 個，沿 202°–338°，位置橢圓 a+0.95 / a+1.45（:560-562） | **(ii) 素材為主**，加上 (i) 沒有看台幾何、排法沒有依實際間距排 | ① 依弧長等距排，不要依角度等距（目前相鄰距離 2.36～3.27m，越靠兩端越密）；② 在牆後外側加一圈階梯式看台（可用 3D BoxMesh 階梯＋石材貼圖，或看台 sprite），讓觀眾「坐在」看台上；③ 若沿用橢圓團塊，無法靠程式變成連續觀眾席 | 需要：連續可拼接的「看台觀眾橫條」，正面略俯視（配合 50° 俯角），左右邊緣可無縫相接，底部是階梯或欄杆，不含橢圓外框。可參考 repo 內未使用的 \`assets/arena/env/crowd_bg/crowd_row_audience.png\`（1435×391，背面一排觀眾，本身是橫條）與 \`crowd_bleacher_steps.png\`（245×162 階梯看台），以及概念圖 \`assets/arena/arena_stands_crowd.png\`（2560×1600，含遮棚、看台、觀眾的完整後弧） |
| 2 | 東西側鐵柵門（藍／紅旗） | 像一片平面卡片橫放在通道上，沒有嵌進牆裡；門兩側牆端是平切的方塊斷面 | \`arena_controller.gd:352-353\`：\`_add_upright_sprite_pivot()\` → Sprite3D \`BILLBOARD_FIXED_Y\`（:688），\`gate_army_blue.png\`（332×292，px 0.0096）、\`gate_army_red.png\`（298×263，px 0.0106），位置 (±(a+0.75), 0, 0)。牆開口由 :312-315 跳過 \`abs(mid.z)<2.8\` 的牆段形成，開口沿 Z 方向，寬約 5.6m | **(iii) 兩者都有**：程式把側門當面向鏡頭的廣告牌；素材是「正面視角」的門，若改成貼齊側牆方向（門面朝東／西），從朝北的鏡頭看會變成側面、幾乎看不到 | ① 側門不要用 billboard，改成固定方向的門：需要「側面開口專用」的門圖（見右欄），或 ② 用 3D 幾何做門框：在開口兩端補門柱（BoxMesh＋牆面貼圖），門洞內側加深色，柵門用 sprite 但畫成符合側視角 | 需要：側門專用圖，畫成「從南側 50° 俯角看到的東西向開口」——門的寬度沿 Z 軸（畫面上下方向），能看到門框的厚度與門柱頂面，藍／紅旗各一。或者提供門柱＋鐵柵分開的元件 |
| 3 | 牆面旗幟 | 彎曲處的旗幟像歪掉的緞帶，部分看起來離開牆面；火把旁那面特別歪 | \`arena_controller.gd:359-386\`：Sprite3D \`BILLBOARD_FIXED_Y\`（:379），px 0.0062，頂端鎖 2.58m（:385）。4 面：\`banner_wall_curve_left.png\` (-11.82,-8.94)、\`banner_wall_straight.png\` (±4.64,-10.97)、\`banner_wall_curve_right.png\` (11.82,-8.94)（:360-365） | **(iii)**：彎曲旗的素材本身就畫成 S 形扭動的緞帶（\`curve_left/right\`），加上 billboard 讓旗面永遠朝南，在弧形牆段上和牆面不平行，邊緣會插進或離開牆面 | ① 旗幟改成固定方向：\`billboard = DISABLED\`，\`rotation.y\` 設成該處牆面的切線方向，並沿牆面法線往內推 0.02～0.05m 避免 z-fighting；② 弧形段改用 \`banner_wall_straight.png\`（直式旗），或請美術出「貼合弧面、但不扭成緞帶」的版本 | 可選：弧牆用的旗幟，旗面平直下垂、只有輕微透視彎曲，不要 S 形飄帶。若程式改成直式旗即可，則不需要新素材 |
| 4 | 城牆頂面 | 大塊亮奶油白石塊，被拉伸、模糊，像素被抹開；牆頂在開口與高低牆交界處突然切斷 | \`arena_controller.gd:271-276\` cap_mat 用 \`walls/wall_brick_cap_tile.png\`（318×38），沒有設 \`uv1_scale\`；:329-336 每個牆段上方一個 BoxMesh 牆帽 \`seg_len+0.08 × 0.24 × 1.31\`；:338-346 牆垛 merlon 也用同一個 cap_mat。牆段在三個門口被跳過（:311-315），留下 BoxMesh 平切端面；後牆 2.8m 與前牆 0.8m 在 \`sin(t)<=0.10\` 交界（:317-318）直接落差 | **(iii)**：素材是「正面看的牆帽側邊」橫條（上方亮、下方有暗邊），不是頂視圖；程式把它整張 0–1 貼到頂面，頂面深 1.31m 只分到 38px，沿深度方向被拉大約 3.5 倍；端面沒有收頭 | ① 短期：牆帽改用 \`StandardMaterial3D.uv1_triplanar = true\` 並設定 \`uv1_scale\`，讓頂面和側面的像素密度一致；或把牆帽頂面改貼牆面磚 \`wall_brick_face_tile\` 並調暗；② 門口端面補門柱／端帽（3D 方柱＋側面貼圖），高低牆交界補一段斜坡或階梯牆帽；③ 牆帽側面（0.24m 厚）應使用側邊圖，頂面用頂視圖，兩者分開材質 | 需要：\`wall_cap_top_tile.png\` 頂視（或 50° 俯視可見的頂面）石板貼圖，正方形可平鋪，例如 128×128 或 256×256，色調比現在暗一點、和牆面灰石一致；另需 \`wall_cap_side_tile.png\` 沿用現有側邊橫條即可 |
| 5 | 牆面粉色／紅色方塊 | 牆面上半透明感的粉紅方塊 | 牆面材質 \`back_mat\`/\`front_mat\`（:262-292）貼 \`walls/wall_brick_face_tile.png\`（318×100），\`uv1_scale\` (1.2,1.4) / (1.2,0.55)。直接打開貼圖就看得到兩塊紅色磚 | **(ii) 素材本身**：是畫進去的紅色磚塊，不是透明度問題 | 若不喜歡，程式可暫時把牆面 \`albedo_color\` 調低飽和，但會影響整面牆；正解是換貼圖 | 需要：同尺寸 318×100（或 256×128）可平鋪的灰石磚牆面，拿掉紅色磚，風格與現有灰石一致 |
| 5b | 地面橘色光團 | 牆腳附近地面有橘色橢圓光暈 | \`arena_controller.gd:441-454\`：Sprite3D 平躺（\`rotation_degrees.x=-90\`），\`wall_light_splash.png\`（755×257），px 0.005 → 寬約 3.78m，modulate (1,0.82,0.48,0.32)，一般混合（非加法）。另有火把光暈 \`torch_glow_halo_a.png\` billboard（:412-424） | **(i)/(ii) 輕微**：這是火把地面光斑，素材本身是粉橘橢圓加亮點；FIX_PLACEMENT §7 曾要求縮小，目前尺寸合規但顏色偏橘紅、橢圓感明顯 | 改加法混合 \`BLEND_MODE_ADD\`、alpha 降到 0.2 左右、顏色改暖黃，或往牆面方向壓扁 | 可選：柔和的暖黃地面光斑，邊緣更淡 |
| 6 | 地面石台／石盆 | 看起來像平面 sprite | \`arena_controller.gd:497-515\` \`_build_perimeter_props()\`：Sprite3D \`BILLBOARD_FIXED_Y\`，\`props/brazier_spent_a_shadow.png\`（141×180，px 0.0105），位置 (-16.25, 3.42) | **(ii) 輕微**：素材本身是 3/4 俯視的石盆，畫得有立體感；因為是直立廣告牌，沒有厚度、不會被牆或其他物件正確遮擋側面，和其他 3D 牆放在一起顯得扁 | 可接受為 2.5D 風格；若要更立體，可把道具改成固定方向（不 billboard）並確認與 50° 鏡頭角度一致 | 可選：若要統一，道具統一以 50° 俯角繪製；不列為必要 |
| 7 | 主門（骷髏拱門、鎖鏈、兩側火把） | 相對正常，嵌在北牆開口中，但門寬只有約 2.4m，開口約 6.6m，兩側露出低矮石檻；門兩側牆端平切 | \`arena_controller.gd:351\` BossGate12：Sprite3D billboard，\`gate_boss_corrupted.png\`（498×461，px 0.0060，pivot 410）；:356-357 門側 \`wall_end_cap.png\` 只放在北門兩側。火把 :409 \`torch_spent_a.png\`＋火焰 \`torch_flame_strip_1x6.png\` | **(i)+(ii) 輕微**：朝向正確（北牆面向鏡頭），所以看起來合理；寬度不足是素材比例問題（ENGINE_ART_SPEC §7 已記載需要寬幅門） | 開口兩端補 3D 門柱；門後加深色門洞底 | 可選：低矮寬幅 BOSS 門，內容寬高比 ≥ 2.5（規格已提出，例如內容 640×238px） |
| 8 | VFX-12 左上角斜向線 | 畫面左上角有一條卡其色斜線，接到水平線形成轉角 | \`scenes/arena.tscn:43-46\` 材質 \`StandardMaterial3D_border\` 顏色 (0.92,0.86,0.65,0.65) 半透明；:115-135 \`ArenaBorderLines\` 下有 BorderNorth/South/West/East 四條 BoxMesh，位於 ±20m 的正方形邊。\`arena_controller.gd\` 沒有隱藏它（只隱藏了 GroundVisual 等，:70-73）。西側邊 x=-20 在透視投影下，離畫面中心越遠越往中間收，所以看起來是斜的 | **(i) 程式／場景殘留**：舊方形競技場的邊界線，橢圓場地不需要 | 在 \`_build_oval_royal_arena()\` 隱藏清單加入 \`ArenaBorderLines\`，或從 \`arena.tscn\` 刪除該節點。已在複本中隱藏並重渲染，斜線消失 | 不需要 |

## 2. 補充觀察

- 所有環境貼圖都已是 alpha 透明（沒有殘留 #FF00FF），匯入為 Lossless、mipmap 關，程式指定 Nearest，過濾不是問題。
- \`assets/arena/\` 內有完整概念大圖 \`arena_stands_crowd.png\`、\`arena_walls_and_gates.png\`、\`arena_wall_back.png\`、\`arena_wall_front.png\`、\`arena_royal_box.png\`，目前程式都沒有使用；\`crowd_bg/\` 的 \`crowd_bleacher_steps\`、\`crowd_row_audience\`、帳篷、鼓、旗也都沒被使用。可以先請美術確認這些能不能直接拿來補看台。
- \`DESIGN.md\` 第 3 章只談單位、首領、UI、VFX，沒有場景規格；場景規格在 \`docs/ENGINE_ART_SPEC.md\` 與 \`docs/FIX_PLACEMENT.md\`。規格本身就把環境定為 2.5D 直立 billboard，所以「平面感」有一部分是規格選擇，但側門與牆頂的問題超出規格預期。
- 牆面火把：\`torch_spent_a.png\` 是木架火盆造型，掛在牆面上（火焰中心 y=1.54），在北牆看起來正常。

## 3. 需請美術產生的素材清單

環境素材規則建議：PNG、透明背景直接用 alpha（若交付時用 #FF00FF 底也可以，匯入時去背），像素風、Nearest、不要 mipmap。環境貼圖不需要「朝 +X」，那是 VFX 序列幀規則。

| 優先 | 建議檔名 | 內容 | 尺寸 | 視角 | 可平鋪 | 幀數 | 背景 |
|---|---|---|---|---|---|---|---|
| 高 | \`assets/arena/env/crowd_bg/crowd_stand_strip_1x6.png\` | 連續看台觀眾橫條：前排觀眾＋腳下 2～3 階石階或木階，左右兩端可無縫相接，不要橢圓外框、不要透明圓角 | 單格 384×160（或 320×160），整條 2304×160 | 正面略俯視，配合鏡頭俯角 50°，能看到頭頂與肩膀 | 左右可拼接 | 6 幀歡呼循環，1×6 橫條 | alpha 透明 |
| 高 | \`assets/arena/env/crowd_bg/bleacher_tier_strip.png\` | 看台階梯本體（無人），放在觀眾後方墊底，形成第二、三層 | 384×96 | 同上 | 左右可拼接 | 1 | alpha 透明 |
| 高 | \`assets/arena/env/walls/wall_cap_top_tile.png\` | 牆頂石板頂視貼圖，灰石色、和牆面一致，不要奶油白大塊 | 128×128 或 256×256 | 頂視 | 四向可平鋪 | 1 | 不透明 |
| 高 | \`assets/arena/env/walls/wall_brick_face_tile_gray.png\` | 灰石磚牆面，拿掉紅色／粉色磚 | 318×100（與現有相同）或 256×128 | 正面 | 左右可平鋪（上下也最好可接） | 1 | 不透明 |
| 高 | \`assets/arena/env/gate/gate_side_blue.png\`、\`gate_side_red.png\` | 東西側開口專用門：門寬沿畫面上下（Z 軸），畫出門框厚度、門柱頂面與側面，鐵柵在門洞內，藍／紅旗掛在門柱上 | 約 256×384（直向） | 從南側 50° 俯角看東西向的門，能看到門洞側面 | 否 | 1 | alpha 透明 |
| 中 | \`assets/arena/env/walls/wall_pillar_end.png\` | 牆端門柱／端帽，用在三個門口的平切端面與高低牆交界 | 約 96×224 | 正面略俯視，含頂面 | 否 | 1 | alpha 透明 |
| 中 | \`assets/arena/env/walls/banner_wall_curve_left_flat.png\`、\`banner_wall_curve_right_flat.png\` | 弧牆旗幟，旗面平直下垂，只有輕微弧度，不要 S 形緞帶（若程式改用直式旗可不做） | 與現有相同約 240×420 | 正面 | 否 | 1 | alpha 透明 |
| 低 | \`assets/arena/env/gate/gate_boss_wide.png\` | 低矮寬幅 BOSS 門，內容寬高比 ≥ 2.5，填滿約 6.6m 開口（規格已提出） | 內容約 640×238 | 正面 | 否 | 1 | alpha 透明 |
| 低 | \`assets/arena/env/vfx_light/wall_light_splash_warm.png\` | 柔和暖黃地面光斑，邊緣淡出 | 約 512×256 | 頂視 | 否 | 1 | alpha 透明 |

先請美術確認：\`crowd_bg/crowd_row_audience.png\`、\`crowd_bleacher_steps.png\`、\`arena_stands_crowd.png\` 能否直接改成可拼接橫條，能的話可省一部分重畫。

## 4. 建議的程式修正順序（尚未動工）

1. 隱藏 \`ArenaBorderLines\`（VFX-12），一行修正。
2. 牆帽頂面改 triplanar 或換頂視貼圖；門口端面補門柱。
3. 旗幟改固定方向並貼齊牆面切線。
4. 側門等美術出側門專用圖後改成非 billboard、沿 Z 軸擺放。
5. 觀眾換成可拼接橫條並補看台，依弧長等距排列。
6. 牆面換灰磚貼圖。
