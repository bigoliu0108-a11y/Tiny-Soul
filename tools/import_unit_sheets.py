# /// script
# requires-python = ">=3.10"
# dependencies = [
#   "pillow>=10.0.0",
#   "numpy>=1.26.0",
# ]
# ///
"""
Tiny Soul — 自動化單位動作表匯入腳本（備戰 Phase 4）

使用方式：
  uv run tools/import_unit_sheets.py
  uv run tools/import_unit_sheets.py --src _incoming_art --dry-run
  uv run tools/import_unit_sheets.py --src tiny_soul_ally_units --cols 1

功能規格：
1. 依檔名前綴自動辨識背景色與輸出路徑：
   - ally_* / summon_* -> 純白 #FFFFFF 去背（輸出至 assets/units/<id>/ 或 assets/minions/<id>/）
   - enemy_* / boss_*  -> 純淺灰 #CCCCCC 去背（輸出至 assets/units/<id>/）
2. 智慧邊緣 BFS Flood-Fill 去背：
   - 嚴禁全域色鍵暴力刪除，完整保護角色內部白色（如 enemy_villager）、粗黑輪廓線、
     彩色武器光效（低飽和度保護）與極簡黑色速度線。
   - 針對指定單位（ally_holy_mage、summon_holy_shield_guard、summon_light_cleric 等）
     自動清理腳底 12% 區域之淺灰接地陰影。
3. 動作格數自動辨識：
   - *_idle -> 1x6 | *_walk / *_run -> 1x8 | *_attack* -> 1x6 | *_die / *_death -> 1x6
   - 無動作後綴之單張立繪 -> 1x1（亦可 --cols N 覆寫）。
4. 基準線與比例對齊：
   - 自動量測 assets/units/blue_warrior/Warrior_Idle.png（192x192 單格）之角色像素高度與腳底基準線，
     將所有單位等比例縮放、水平置中、腳底對齊同一 baseline_y，並保留安全透明邊距防切邊。
   - 支援單位體型微調表（如 enemy_wolf 體型 x1.18、姿態壓低，確保與 enemy_villager 一眼區分）。
"""

from __future__ import annotations

import argparse
import os
import re
import sys
from collections import deque
from pathlib import Path
from typing import Dict, List, Optional, Tuple

import numpy as np
from PIL import Image

PROJECT_ROOT = Path(__file__).resolve().parent.parent
DEFAULT_SRC_DIR = PROJECT_ROOT / "_incoming_art"
REF_WARRIOR_STRIP = PROJECT_ROOT / "assets" / "units" / "blue_warrior" / "Warrior_Idle.png"

CELL_SIZE = 192
SAFE_MARGIN = 10  # 四周安全透明邊距（防受擊閃白或濾鏡切邊）

## 動作後綴 -> (標準輸出檔名, 預設水平格數)
ACTION_RULES: Dict[str, Tuple[str, int]] = {
    "idle": ("Idle.png", 6),
    "walk": ("Run.png", 8),
    "run": ("Run.png", 8),
    "attack": ("Attack.png", 6),
    "attack1": ("Attack1.png", 6),
    "attack2": ("Attack2.png", 6),
    "die": ("Die.png", 6),
    "death": ("Die.png", 6),
}

## 檔名對應標準目標目錄（相對 assets/）
UNIT_OUTPUT_MAP: Dict[str, Path] = {
    "ally_assassin": Path("units/ally_assassin"),
    "ally_cavalry": Path("units/ally_cavalry"),
    "ally_holy_mage": Path("units/ally_holy_mage"),
    "ally_shield": Path("units/ally_shield"),
    "ally_spearman": Path("units/ally_spearman"),
    "ally_archer": Path("units/ally_archer"),
    "summon_holy_shield_guard": Path("minions/scepter_guardian"),
    "summon_light_cleric": Path("minions/scepter_cleric"),
    "enemy_villager": Path("units/enemy_villager"),
    "enemy_plant": Path("units/enemy_plant"),
    "enemy_shield": Path("units/enemy_shield"),
    "enemy_lancer": Path("units/enemy_lancer"),
    "enemy_mage": Path("units/enemy_mage"),
    "enemy_wolf": Path("units/enemy_wolf"),
    "boss_warden": Path("units/boss_warden"),
    "boss_stone_slime": Path("units/boss_stone_slime"),
}

## 單位體型縮放微調與接地陰影清理設定
UNIT_TUNING: Dict[str, Dict[str, object]] = {
    "ally_holy_mage": {"scale": 1.00, "foot_offset_px": 0, "clean_shadow": True},
    "summon_holy_shield_guard": {"scale": 1.05, "foot_offset_px": 0, "clean_shadow": True},
    "summon_light_cleric": {"scale": 1.00, "foot_offset_px": 0, "clean_shadow": True},
    "ally_cavalry": {"scale": 1.18, "foot_offset_px": 0, "clean_shadow": False},
    # 腐化狼體型比腐化村民略大 18%、姿態略壓低以利混戰區分
    "enemy_wolf": {"scale": 1.18, "foot_offset_px": 4, "clean_shadow": False},
    "enemy_shield": {"scale": 1.08, "foot_offset_px": 0, "clean_shadow": False},
    "boss_warden": {"scale": 1.45, "foot_offset_px": 0, "clean_shadow": False},
    "boss_stone_slime": {"scale": 1.50, "foot_offset_px": 0, "clean_shadow": False},
}


def measure_reference_metrics() -> Tuple[int, int]:
    """量測 blue_warrior 單格角色高度與腳底 baseline_y（預設 118px / y=162）。"""
    default_char_h = 118
    default_baseline_y = 162
    if not REF_WARRIOR_STRIP.is_file():
        return default_char_h, default_baseline_y

    img = Image.open(REF_WARRIOR_STRIP).convert("RGBA")
    w, h = img.size
    frames = max(1, round(w / max(1, h)))
    fw = w // frames
    heights: List[int] = []
    bottoms: List[int] = []
    for i in range(frames):
        cell = img.crop((i * fw, 0, (i + 1) * fw, h))
        bbox = cell.getbbox()
        if bbox is not None:
            heights.append(bbox[3] - bbox[1])
            bottoms.append(bbox[3])
    if not heights:
        return default_char_h, default_baseline_y

    ref_h = int(round(float(np.median(heights)) * (CELL_SIZE / float(h))))
    ref_baseline = int(round(float(np.median(bottoms)) * (CELL_SIZE / float(h))))
    ref_baseline = min(CELL_SIZE - SAFE_MARGIN, max(CELL_SIZE // 2, ref_baseline))
    return ref_h, ref_baseline


def parse_filename(path: Path) -> Tuple[str, Optional[str], int, str]:
    """
    解析檔名為 (unit_id, action_key_or_none, cols, out_filename)。
    支援 _1x6 / _1x8 網格後綴與版本後綴：
      ally_assassin_idle_1x6.png -> ("ally_assassin", "idle", 6, "Idle.png")
      enemy_wolf_2_walk_1x8.png  -> ("enemy_wolf", "walk", 8, "Run.png")
      enemy_wolf_.jpg            -> ("enemy_wolf", None, 1, "Idle.png")
    """
    stem = path.stem.lower().strip("_ ")
    explicit_cols = 0
    m_grid = re.search(r"_1x(\d+)$", stem)
    if m_grid:
        explicit_cols = int(m_grid.group(1))
        stem = stem[: m_grid.start()]
    # 移除常見版本尾碼如 _2 / _v2
    stem = re.sub(r"_v?\d+$", "", stem)

    action_key: Optional[str] = None
    for act in sorted(ACTION_RULES.keys(), key=len, reverse=True):
        if stem.endswith("_" + act):
            action_key = act
            stem = stem[: -(len(act) + 1)]
            break

    stem = re.sub(r"_v?\d+$", "", stem).strip("_")
    unit_id = stem
    if action_key is not None:
        out_name, cols = ACTION_RULES[action_key]
        if explicit_cols > 0:
            cols = explicit_cols
    else:
        out_name, cols = "Idle.png", (explicit_cols if explicit_cols > 0 else 1)
    return unit_id, action_key, cols, out_name


def get_bg_color_for_unit(unit_id: str) -> Tuple[int, int, int]:
    """依檔名前綴自動辨識去背背景色：我方/隨從 #FFFFFF，敵方/首領 #CCCCCC。"""
    if unit_id.startswith(("ally_", "summon_")):
        return (255, 255, 255)
    return (204, 204, 204)


def remove_background_bfs(
    cell_rgba: Image.Image,
    bg_rgb: Tuple[int, int, int],
    color_tol: int = 24,
    chroma_tol: int = 18,
    clean_ground_shadow: bool = False,
) -> Image.Image:
    """
    從單格四邊出發的 BFS Flood-Fill 去背：
    - 僅移除與邊界連通且為低飽和度之目標背景色，絕不傷及角色內部白衣、粗黑邊、彩色武器光效與速度線。
    - 可選清理底部 12% 區域之淺灰接地陰影。
    """
    arr = np.array(cell_rgba.convert("RGBA"), dtype=np.int16)
    h, w, _ = arr.shape
    rgb = arr[:, :, :3]
    alpha = arr[:, :, 3]

    # 計算與目標背景色距離 + 低飽和度判定（保護彩色刀光與光效）
    bg = np.array(bg_rgb, dtype=np.int16)
    dist = np.max(np.abs(rgb - bg), axis=2)
    chroma = np.max(rgb, axis=2) - np.min(rgb, axis=2)
    is_bg_candidate = (alpha <= 10) | ((dist <= color_tol) & (chroma <= chroma_tol))

    visited = np.zeros((h, w), dtype=bool)
    bg_mask = np.zeros((h, w), dtype=bool)
    q: deque[Tuple[int, int]] = deque()

    # 從四條邊界推入種子
    for x in range(w):
        for y in (0, h - 1):
            if is_bg_candidate[y, x] and not visited[y, x]:
                visited[y, x] = True
                q.append((y, x))
    for y in range(h):
        for x in (0, w - 1):
            if is_bg_candidate[y, x] and not visited[y, x]:
                visited[y, x] = True
                q.append((y, x))

    while q:
        cy, cx = q.popleft()
        bg_mask[cy, cx] = True
        for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
            ny, nx = cy + dy, cx + dx
            if 0 <= ny < h and 0 <= nx < w and not visited[ny, nx] and is_bg_candidate[ny, nx]:
                visited[ny, nx] = True
                q.append((ny, nx))

    out = arr.copy()
    out[bg_mask, 3] = 0

    # 邊緣輕微抗溢色：緊鄰去背區的極淺低飽和邊緣像素半透明柔化，避免白邊／灰邊毛刺
    padded = np.pad(bg_mask, 1, mode="constant", constant_values=True)
    touches_bg = (
        padded[:-2, 1:-1] | padded[2:, 1:-1] | padded[1:-1, :-2] | padded[1:-1, 2:]
    )
    fringe = (~bg_mask) & touches_bg & (dist <= color_tol + 16) & (chroma <= chroma_tol)
    out[fringe, 3] = np.minimum(out[fringe, 3], 64)

    # 選配：清除腳底淺灰圓形接地陰影（僅掃描非透明角色底部 14% 帶狀區之低飽和淺灰像素）
    if clean_ground_shadow:
        ys = np.where(out[:, :, 3] > 20)[0]
        if ys.size > 0:
            y_min, y_max = int(ys.min()), int(ys.max())
            foot_band_top = y_max - max(6, int((y_max - y_min) * 0.14))
            luma = (rgb[:, :, 0] * 3 + rgb[:, :, 1] * 6 + rgb[:, :, 2]) // 10
            shadow_cand = (
                (np.arange(h)[:, None] >= foot_band_top)
                & (out[:, :, 3] > 0)
                & (chroma <= 16)
                & (luma >= 155)
                & (luma <= 245)
            )
            # 僅從接觸背景的陰影外緣向內清除，保留被黑邊包圍的腳部反光
            sq: deque[Tuple[int, int]] = deque()
            svis = np.zeros((h, w), dtype=bool)
            seed_mask = shadow_cand & touches_bg
            sy_arr, sx_arr = np.where(seed_mask)
            for sy, sx in zip(sy_arr.tolist(), sx_arr.tolist()):
                svis[sy, sx] = True
                sq.append((sy, sx))
            while sq:
                cy, cx = sq.popleft()
                out[cy, cx, 3] = 0
                for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                    ny, nx = cy + dy, cx + dx
                    if 0 <= ny < h and 0 <= nx < w and not svis[ny, nx] and shadow_cand[ny, nx]:
                        svis[ny, nx] = True
                        sq.append((ny, nx))

    return Image.fromarray(np.clip(out, 0, 255).astype(np.uint8), mode="RGBA")


def normalize_sheet(
    src_path: Path,
    unit_id: str,
    cols: int,
    ref_char_h: int,
    ref_baseline_y: int,
    color_tol: int,
    chroma_tol: int,
) -> Tuple[Image.Image, Dict[str, object]]:
    """將輸入單幀或橫條動作表完成去背、等寬切格、縮放與統一腳底基準線對齊。"""
    img = Image.open(src_path).convert("RGBA")
    src_w, src_h = img.size
    bg_rgb = get_bg_color_for_unit(unit_id)
    tuning = UNIT_TUNING.get(unit_id, {})
    scale_mult = float(tuning.get("scale", 1.0))
    foot_offset = int(tuning.get("foot_offset_px", 0))
    clean_shadow = bool(tuning.get("clean_shadow", False))

    # 1. 等寬水平切格並逐格去背
    raw_frames: List[Image.Image] = []
    bboxes: List[Optional[Tuple[int, int, int, int]]] = []
    for i in range(cols):
        x0 = int(round(src_w * (i / cols)))
        x1 = int(round(src_w * ((i + 1) / cols)))
        cell = img.crop((x0, 0, x1, src_h))
        cleaned = remove_background_bfs(
            cell,
            bg_rgb=bg_rgb,
            color_tol=color_tol,
            chroma_tol=chroma_tol,
            clean_ground_shadow=clean_shadow,
        )
        raw_frames.append(cleaned)
        bboxes.append(cleaned.getbbox())

    # 2. 以整個動作組的中位高度統一縮放比例（避免同組動畫每幀忽大忽小）
    valid_heights = [b[3] - b[1] for b in bboxes if b is not None and (b[3] - b[1]) > 0]
    valid_widths = [b[2] - b[0] for b in bboxes if b is not None and (b[2] - b[0]) > 0]
    if not valid_heights:
        empty = Image.new("RGBA", (CELL_SIZE * cols, CELL_SIZE), (0, 0, 0, 0))
        return empty, {"unit_id": unit_id, "cols": cols, "warning": "empty_after_keying"}

    med_h = float(np.median(valid_heights))
    max_w = float(max(valid_widths))
    target_h = float(ref_char_h) * scale_mult
    scale = target_h / max(1.0, med_h)

    # 防止寬幅攻擊／武器光效超出 192px 單格邊界
    max_allowed = float(CELL_SIZE - SAFE_MARGIN * 2)
    if max_w * scale > max_allowed:
        scale = max_allowed / max_w
    max_frame_h = float(max(valid_heights))
    if max_frame_h * scale > max_allowed:
        scale = min(scale, max_allowed / max_frame_h)

    # 3. 重建標準 192x192 等寬橫條並對齊腳底基準線
    strip = Image.new("RGBA", (CELL_SIZE * cols, CELL_SIZE), (0, 0, 0, 0))
    baseline_y = min(CELL_SIZE - SAFE_MARGIN, ref_baseline_y + foot_offset)
    resample = Image.Resampling.LANCZOS

    for idx, (frame, bbox) in enumerate(zip(raw_frames, bboxes)):
        if bbox is None:
            continue
        cropped = frame.crop(bbox)
        nw = max(1, int(round(cropped.width * scale)))
        nh = max(1, int(round(cropped.height * scale)))
        resized = cropped.resize((nw, nh), resample)

        dest_x = idx * CELL_SIZE + (CELL_SIZE - nw) // 2
        dest_y = baseline_y - nh
        if dest_y < SAFE_MARGIN:
            dest_y = SAFE_MARGIN
        strip.alpha_composite(resized, (dest_x, dest_y))

    report = {
        "unit_id": unit_id,
        "bg": f"#{bg_rgb[0]:02X}{bg_rgb[1]:02X}{bg_rgb[2]:02X}",
        "cols": cols,
        "out_size": f"{CELL_SIZE * cols}x{CELL_SIZE}",
        "char_h_px": int(round(med_h * scale)),
        "baseline_y": baseline_y,
        "clean_shadow": clean_shadow,
        "recommended_pixel_size": 0.0115,
    }
    return strip, report


HERO_WIDE_CELL_W = 512
HERO_WIDE_CELL_H = 320
HERO_WIDE_PIVOT_X = 160


def process_hero_wide_sheet(
    src_path: Path,
    cols: int,
    color_tol: int,
    chroma_tol: int,
) -> Tuple[Image.Image, Dict[str, object]]:
    """處理主角寬幅 512x320 橫條動作集（偏左 Pivot x=160，嚴禁置中裁切）。"""
    img = Image.open(src_path).convert("RGBA")
    src_w, src_h = img.size
    cell_w = src_w // cols
    cell_h = src_h

    strip = Image.new("RGBA", (HERO_WIDE_CELL_W * cols, HERO_WIDE_CELL_H), (0, 0, 0, 0))
    frame_bottoms: List[int] = []
    frame_heights: List[int] = []
    frame_cxs: List[float] = []
    max_x_overall = 0
    burst_frame_idx = 0

    for i in range(cols):
        x0 = int(round(src_w * (i / cols)))
        x1 = int(round(src_w * ((i + 1) / cols)))
        cell = img.crop((x0, 0, x1, cell_h))
        cleaned = remove_background_bfs(
            cell,
            bg_rgb=(255, 255, 255),
            color_tol=color_tol,
            chroma_tol=chroma_tol,
            clean_ground_shadow=False,
        )
        if cleaned.size != (HERO_WIDE_CELL_W, HERO_WIDE_CELL_H):
            cleaned = cleaned.resize((HERO_WIDE_CELL_W, HERO_WIDE_CELL_H), Image.Resampling.LANCZOS)

        bbox = cleaned.getbbox()
        if bbox is not None:
            bx0, by0, bx1, by1 = bbox
            frame_bottoms.append(by1)
            frame_heights.append(by1 - by0)
            frame_cxs.append(0.5 * (bx0 + bx1))
            if bx1 > max_x_overall:
                max_x_overall = bx1
                burst_frame_idx = i

        strip.alpha_composite(cleaned, (i * HERO_WIDE_CELL_W, 0))

    med_h = int(round(float(np.median(frame_heights)))) if frame_heights else 0
    med_bot = int(round(float(np.median(frame_bottoms)))) if frame_bottoms else 0
    med_cx = int(round(float(np.median(frame_cxs)))) if frame_cxs else HERO_WIDE_PIVOT_X
    reach_px = max(0, max_x_overall - HERO_WIDE_PIVOT_X)

    return strip, {
        "cols": cols,
        "cell_size": f"{HERO_WIDE_CELL_W}x{HERO_WIDE_CELL_H}",
        "out_size": f"{HERO_WIDE_CELL_W * cols}x{HERO_WIDE_CELL_H}",
        "med_h_px": med_h,
        "med_baseline_y": med_bot,
        "med_cx": med_cx,
        "burst_frame": burst_frame_idx,
        "max_x_px": max_x_overall,
        "reach_px_from_160": reach_px,
    }


def collect_image_files(src_dir: Path) -> List[Path]:
    exts = {".png", ".jpg", ".jpeg", ".webp"}
    files: List[Path] = []
    if not src_dir.exists():
        return files
    for p in sorted(src_dir.rglob("*")):
        low = p.name.lower()
        if p.is_file() and p.suffix.lower() in exts and "preview" not in low and "_ref" not in low:
            files.append(p)
    return files


def main() -> int:
    parser = argparse.ArgumentParser(description="Tiny Soul 自動化單位動作表去背與匯入工具")
    parser.add_argument("--src", type=Path, default=DEFAULT_SRC_DIR, help="輸入圖片資料夾（預設 _incoming_art/）")
    parser.add_argument("--cols", type=int, default=0, help="強制指定水平格數（0 表示依檔名後綴自動判斷）")
    parser.add_argument("--tol", type=int, default=24, help="背景色容差（預設 24）")
    parser.add_argument("--chroma-tol", type=int, default=18, help="背景低飽和度容差（保護彩色光效，預設 18）")
    parser.add_argument("--hero-wide", action="store_true", help="啟用主角 512x320 寬幅偏左 Pivot (x=160) 模式，輸出至 assets/protagonist/wide/")
    parser.add_argument("--dry-run", action="store_true", help="僅預覽解析與縮放結果，不寫入檔案")
    args = parser.parse_args()

    if args.hero_wide:
        files = collect_image_files(args.src)
        if not files:
            print(f"[Info] 在 {args.src} 未找到主角動作 PNG。")
            return 0
        out_dir = PROJECT_ROOT / "assets" / "protagonist" / "wide"
        processed = 0
        for fp in files:
            m = re.search(r"_1x(\d+)$", fp.stem.lower())
            if not m:
                print(f"[SKIP] 非 1xN 動作條：{fp.name}")
                continue
            cols = args.cols if args.cols > 0 else int(m.group(1))
            clean_stem = re.sub(r"_1x\d+$", "", fp.stem.lower())
            out_path = out_dir / f"{clean_stem}.png"
            strip, rep = process_hero_wide_sheet(fp, cols=cols, color_tol=args.tol, chroma_tol=args.chroma_tol)
            if not args.dry_run:
                out_dir.mkdir(parents=True, exist_ok=True)
                strip.save(out_path, format="PNG")
            tag = "DRY-RUN" if args.dry_run else "SAVED"
            print(
                f"[{tag}] {fp.name} -> {out_path.relative_to(PROJECT_ROOT)} | "
                f"cols={rep['cols']} size={rep['out_size']} h={rep['med_h_px']}px "
                f"foot_y={rep['med_baseline_y']} cx={rep['med_cx']} "
                f"burst_f={rep['burst_frame']} max_x={rep['max_x_px']} reach_px={rep['reach_px_from_160']}"
            )
            processed += 1
        print(f"[Done Hero Wide] 共處理 {processed} 份主角寬幅動作集。")
        return 0

    ref_h, ref_baseline = measure_reference_metrics()
    print(f"[Ref blue_warrior] cell={CELL_SIZE}x{CELL_SIZE}, char_h={ref_h}px, baseline_y={ref_baseline}px")

    files = collect_image_files(args.src)
    if not files:
        print(f"[Info] 在 {args.src} 未找到任何圖片檔（支援 .png/.jpg/.webp）。")
        return 0

    processed = 0
    for fp in files:
        unit_id, action_key, auto_cols, out_name = parse_filename(fp)
        cols = args.cols if args.cols > 0 else auto_cols
        rel_out_dir = UNIT_OUTPUT_MAP.get(unit_id, Path("units") / unit_id)
        out_path = PROJECT_ROOT / "assets" / rel_out_dir / out_name

        strip, rep = normalize_sheet(
            src_path=fp,
            unit_id=unit_id,
            cols=cols,
            ref_char_h=ref_h,
            ref_baseline_y=ref_baseline,
            color_tol=args.tol,
            chroma_tol=args.chroma_tol,
        )

        if not args.dry_run:
            out_path.parent.mkdir(parents=True, exist_ok=True)
            strip.save(out_path, format="PNG")

        tag = "DRY-RUN" if args.dry_run else "SAVED"
        print(
            f"[{tag}] {fp.name} -> {out_path.relative_to(PROJECT_ROOT)} | "
            f"bg={rep.get('bg')} cols={rep['cols']} size={rep.get('out_size')} "
            f"h={rep.get('char_h_px')}px foot_y={rep.get('baseline_y')} "
            f"shadow_clean={rep.get('clean_shadow')} pixel_size={rep.get('recommended_pixel_size')}"
        )
        processed += 1

    print(f"[Done] 共處理 {processed} 份素材。")
    return 0


if __name__ == "__main__":
    sys.exit(main())
