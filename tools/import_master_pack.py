# /// script
# requires-python = ">=3.10"
# dependencies = [
#   "pillow>=10.0.0",
#   "numpy>=1.26.0",
# ]
# ///
"""
Tiny Soul — TinySoul_Master 353 張正式美術資產批次匯入腳本

依據 TinySoul_Master/HANDOFF.md 與 asset_manifest.json 規格：
- 嚴格跳過 *.jpg 預覽圖與 *.gif。
- 去背規則：
  * #FFFFFF（主角、我方、隨從）：逐格邊界 BFS Flood-Fill（保護主角白髮、亮眼與內部白色）。
  * #CCCCCC（腐化單位、首領、石頭）：逐格邊界 BFS Flood-Fill（容差覆蓋 199~209 角落色偏）。
  * #FF00FF（VFX、UI v2）：洋紅 Chroma Key + Despill。
  * 08_arena：已是透明 RGBA，直接無損複製。
"""

from __future__ import annotations

import argparse
import json
import re
import shutil
from collections import deque
from pathlib import Path
from typing import Dict, List, Tuple

import numpy as np
from PIL import Image

PROJECT_ROOT = Path(__file__).resolve().parent.parent
MASTER_ROOT = PROJECT_ROOT / "_assets_used" / "TinySoul_Master"
ASSETS_ROOT = PROJECT_ROOT / "assets"

GRID_RE = re.compile(r"_(\d+)x(\d+)$", re.IGNORECASE)

HERO_COMPAT_ALIASES: Dict[str, str] = {
    "hero_idle_1x6.png": "hero_idle.png",
    "hero_walk_1x8.png": "hero_walk.png",
    "hero_dodge_1x6.png": "hero_dodge.png",
    "hero_die_1x6.png": "hero_die.png",
    "hero_katana_attack_1x6.png": "hero_katana_attack.png",
    "hero_scepter_attack_1x6.png": "hero_scepter_attack.png",
    "hero_spear_attack_1x8.png": "hero_spear_attack.png",
    "hero_crossbow_attack_1x6.png": "hero_crossbow_attack.png",
    "hero_rapier_attack_1x6.png": "hero_rapier_attack.png",
}

UNIT_DIR_MAP: Dict[str, Path] = {
    "ally_archer": ASSETS_ROOT / "units" / "ally_archer",
    "ally_assassin": ASSETS_ROOT / "units" / "ally_assassin",
    "ally_cavalry": ASSETS_ROOT / "units" / "ally_cavalry",
    "ally_holy_mage": ASSETS_ROOT / "units" / "ally_holy_mage",
    "ally_shield": ASSETS_ROOT / "units" / "ally_shield",
    "ally_spearman": ASSETS_ROOT / "units" / "ally_spearman",
    "summon_holy_shield_guard": ASSETS_ROOT / "minions" / "scepter_guardian",
    "summon_light_cleric": ASSETS_ROOT / "minions" / "scepter_cleric",
    "enemy_lancer": ASSETS_ROOT / "units" / "enemy_lancer",
    "enemy_mage": ASSETS_ROOT / "units" / "enemy_mage",
    "enemy_plant": ASSETS_ROOT / "units" / "enemy_plant",
    "enemy_shield": ASSETS_ROOT / "units" / "enemy_shield",
    "enemy_villager": ASSETS_ROOT / "units" / "enemy_villager",
    "enemy_wolf": ASSETS_ROOT / "units" / "enemy_wolf",
}

STD_ANIM_RENAME: Dict[str, str] = {
    "idle": "Idle.png",
    "walk": "Run.png",
    "run": "Run.png",
    "attack": "Attack.png",
    "die": "Die.png",
    "hit": "Hit.png",
}


def parse_grid(stem: str) -> Tuple[int, int]:
    m = GRID_RE.search(stem)
    if not m:
        return 1, 1
    return max(1, int(m.group(1))), max(1, int(m.group(2)))


def flood_key_cell(arr: np.ndarray, key_rgb: Tuple[int, int, int], tol: int) -> np.ndarray:
    """對單格 RGBA 陣列由四邊執行 BFS Flood-Fill 去背，完整保護角色內部白髮與亮色。"""
    h, w, _ = arr.shape
    rgb = arr[:, :, :3].astype(np.int16)
    kr, kg, kb = key_rgb
    dr = np.abs(rgb[:, :, 0] - kr)
    dg = np.abs(rgb[:, :, 1] - kg)
    db = np.abs(rgb[:, :, 2] - kb)
    is_bg_cand = (dr <= tol) & (dg <= tol) & (db <= tol)

    visited = np.zeros((h, w), dtype=bool)
    q: deque[Tuple[int, int]] = deque()

    for x in range(w):
        if is_bg_cand[0, x] and not visited[0, x]:
            visited[0, x] = True
            q.append((0, x))
        if is_bg_cand[h - 1, x] and not visited[h - 1, x]:
            visited[h - 1, x] = True
            q.append((h - 1, x))
    for y in range(h):
        if is_bg_cand[y, 0] and not visited[y, 0]:
            visited[y, 0] = True
            q.append((y, 0))
        if is_bg_cand[y, w - 1] and not visited[y, w - 1]:
            visited[y, w - 1] = True
            q.append((y, w - 1))

    while q:
        cy, cx = q.popleft()
        if cy > 0 and is_bg_cand[cy - 1, cx] and not visited[cy - 1, cx]:
            visited[cy - 1, cx] = True
            q.append((cy - 1, cx))
        if cy + 1 < h and is_bg_cand[cy + 1, cx] and not visited[cy + 1, cx]:
            visited[cy + 1, cx] = True
            q.append((cy + 1, cx))
        if cx > 0 and is_bg_cand[cy, cx - 1] and not visited[cy, cx - 1]:
            visited[cy, cx - 1] = True
            q.append((cy, cx - 1))
        if cx + 1 < w and is_bg_cand[cy, cx + 1] and not visited[cy, cx + 1]:
            visited[cy, cx + 1] = True
            q.append((cy, cx + 1))

    out = arr.copy()
    out[visited, 3] = 0
    return out


def key_image_flood(src: Path, dst: Path, key_rgb: Tuple[int, int, int], tol: int) -> None:
    img = Image.open(src).convert("RGBA")
    arr = np.array(img)
    rows, cols = parse_grid(src.stem)
    h, w, _ = arr.shape
    cw = w // cols
    ch = h // rows
    for r in range(rows):
        for c in range(cols):
            y0, y1 = r * ch, (r + 1) * ch if r + 1 < rows else h
            x0, x1 = c * cw, (c + 1) * cw if c + 1 < cols else w
            arr[y0:y1, x0:x1] = flood_key_cell(arr[y0:y1, x0:x1], key_rgb, tol)
    dst.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(arr, "RGBA").save(dst, optimize=True)


def key_image_magenta(src: Path, dst: Path, tol: int = 44) -> None:
    img = Image.open(src).convert("RGBA")
    arr = np.array(img)
    r = arr[:, :, 0].astype(np.float32)
    g = arr[:, :, 1].astype(np.float32)
    b = arr[:, :, 2].astype(np.float32)
    dist = np.sqrt((r - 255.0) ** 2 + g ** 2 + (b - 255.0) ** 2)
    mask = dist < float(tol)
    arr[mask, 3] = 0
    # 輕微 Despill：壓低殘留洋紅亮邊
    fringe = (~mask) & (r > 180.0) & (b > 180.0) & (g < 85.0) & (dist < float(tol + 36))
    if np.any(fringe):
        arr[fringe, 0] = np.minimum(arr[fringe, 0], np.maximum(arr[fringe, 1], 120)).astype(np.uint8)
        arr[fringe, 2] = np.minimum(arr[fringe, 2], np.maximum(arr[fringe, 1], 120)).astype(np.uint8)
    dst.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(arr, "RGBA").save(dst, optimize=True)


def import_batch_1() -> Dict[str, int]:
    counts = {"02_hero": 0, "06_vfx": 0}
    hero_dst_dir = ASSETS_ROOT / "protagonist" / "wide"
    hero_dst_dir.mkdir(parents=True, exist_ok=True)

    for src in sorted((MASTER_ROOT / "02_hero").rglob("*.png")):
        if src.name == "hero_pixel_ref.png":
            continue
        dst = hero_dst_dir / src.name
        key_image_flood(src, dst, (255, 255, 255), tol=22)
        counts["02_hero"] += 1
        if src.name in HERO_COMPAT_ALIASES:
            shutil.copy2(dst, hero_dst_dir / HERO_COMPAT_ALIASES[src.name])

    for jf in [
        MASTER_ROOT / "02_hero" / "hero_combo" / "combo_timing.json",
        MASTER_ROOT / "02_hero" / "hero_skills" / "skill_vfx_pairing.json",
    ]:
        if jf.is_file():
            shutil.copy2(jf, hero_dst_dir / jf.name)

    vfx_juice_dst = ASSETS_ROOT / "vfx" / "juice"
    vfx_gapfill_dst = ASSETS_ROOT / "vfx" / "gapfill"
    for src in sorted((MASTER_ROOT / "06_vfx" / "juice_vfx").glob("*.png")):
        key_image_magenta(src, vfx_juice_dst / src.name)
        counts["06_vfx"] += 1
    for src in sorted((MASTER_ROOT / "06_vfx" / "gapfill").glob("*.png")):
        key_image_magenta(src, vfx_gapfill_dst / src.name)
        counts["06_vfx"] += 1
    gf_json = MASTER_ROOT / "06_vfx" / "gapfill_manifest.json"
    if gf_json.is_file():
        (ASSETS_ROOT / "vfx").mkdir(parents=True, exist_ok=True)
        shutil.copy2(gf_json, ASSETS_ROOT / "vfx" / gf_json.name)

    return counts


def _import_unit_folder(root: Path, key_rgb: Tuple[int, int, int], tol: int) -> int:
    count = 0
    for unit_dir in sorted(root.iterdir()):
        if not unit_dir.is_dir():
            continue
        unit_id = unit_dir.name
        dst_dir = UNIT_DIR_MAP.get(unit_id)
        if dst_dir is None:
            continue
        dst_dir.mkdir(parents=True, exist_ok=True)
        prefix = unit_id + "_"
        for src in sorted(unit_dir.glob("*.png")):
            stem = GRID_RE.sub("", src.stem)
            anim_key = stem[len(prefix):] if stem.startswith(prefix) else stem
            out_name = STD_ANIM_RENAME.get(anim_key, f"{anim_key}.png")
            key_image_flood(src, dst_dir / out_name, key_rgb, tol=tol)
            count += 1
    return count


def import_batch_2() -> Dict[str, int]:
    counts = {
        "03_allies": _import_unit_folder(MASTER_ROOT / "03_allies", (255, 255, 255), tol=22),
        "04_enemies": _import_unit_folder(MASTER_ROOT / "04_enemies", (204, 204, 204), tol=28),
        "05_boss": 0,
    }
    boss_dst = ASSETS_ROOT / "units" / "boss_stone_slime"
    boss_dst.mkdir(parents=True, exist_ok=True)
    boss_prefix = "boss_stone_slime_"
    for src in sorted((MASTER_ROOT / "05_boss" / "boss_stone_slime").glob("*.png")):
        stem = GRID_RE.sub("", src.stem)
        anim_key = stem[len(boss_prefix):] if stem.startswith(boss_prefix) else stem
        key_image_flood(src, boss_dst / f"{anim_key}.png", (204, 204, 204), tol=28)
        counts["05_boss"] += 1

    rocks_dst = boss_dst / "rocks"
    rocks_dst.mkdir(parents=True, exist_ok=True)
    for src in sorted((MASTER_ROOT / "05_boss" / "rocks").glob("*.png")):
        key_image_flood(src, rocks_dst / src.name, (204, 204, 204), tol=28)
        counts["05_boss"] += 1

    # 同步合成 destructible_stone.gd 既有的 3 態橫條（idle / slimed / warning）
    for kind, out_strip in [
        ("rock_big", boss_dst / "prop_stone_giant_states.png"),
        ("rock_small", boss_dst / "prop_stone_small_states.png"),
    ]:
        imgs = [Image.open(rocks_dst / f"{kind}_{st}.png").convert("RGBA").resize((256, 256), Image.NEAREST) for st in ("idle", "slimed", "warning")]
        strip = Image.new("RGBA", (256 * 3, 256), (0, 0, 0, 0))
        for idx, im in enumerate(imgs):
            strip.paste(im, (idx * 256, 0))
        strip.save(out_strip, optimize=True)

    return counts


def import_batch_3() -> Dict[str, int]:
    counts = {"07_ui": 0, "08_arena": 0}
    ui_map = {
        "batch1_wheel": ASSETS_ROOT / "ui" / "wheel",
        "batch2_hud": ASSETS_ROOT / "ui" / "hud",
        "batch3_skills": ASSETS_ROOT / "ui" / "skills",
    }
    for sub, dst_dir in ui_map.items():
        src_dir = MASTER_ROOT / "07_ui" / sub
        if not src_dir.is_dir():
            continue
        for src in sorted(src_dir.glob("*.png")):
            key_image_magenta(src, dst_dir / src.name)
            counts["07_ui"] += 1

    arena_src = MASTER_ROOT / "08_arena"
    arena_dst = ASSETS_ROOT / "arena"
    arena_dst.mkdir(parents=True, exist_ok=True)
    for src in sorted(arena_src.rglob("*.png")):
        rel = src.relative_to(arena_src)
        dst = arena_dst / rel
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(src, dst)
        counts["08_arena"] += 1
    pl = arena_src / "anim" / "placements.json"
    if pl.is_file():
        (arena_dst / "anim").mkdir(parents=True, exist_ok=True)
        shutil.copy2(pl, arena_dst / "anim" / "placements.json")

    return counts


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--batch", choices=["1", "1vfx", "2", "3", "all"], default="all")
    args = parser.parse_args()
    summary: Dict[str, int] = {}
    if args.batch in ("1", "all"):
        summary.update(import_batch_1())
    elif args.batch == "1vfx":
        vfx_juice_dst = ASSETS_ROOT / "vfx" / "juice"
        vfx_gapfill_dst = ASSETS_ROOT / "vfx" / "gapfill"
        c = 0
        for src in sorted((MASTER_ROOT / "06_vfx" / "juice_vfx").glob("*.png")):
            key_image_magenta(src, vfx_juice_dst / src.name)
            c += 1
        for src in sorted((MASTER_ROOT / "06_vfx" / "gapfill").glob("*.png")):
            key_image_magenta(src, vfx_gapfill_dst / src.name)
            c += 1
        summary["06_vfx_rekey"] = c
    if args.batch in ("2", "all"):
        summary.update(import_batch_2())
    if args.batch in ("3", "all"):
        summary.update(import_batch_3())
    print("IMPORT_SUMMARY:", json.dumps(summary, ensure_ascii=False))


if __name__ == "__main__":
    main()
