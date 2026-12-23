#!/usr/bin/env python3
"""Extract exact YoMiTsu fox mascot & monochrome icons from docs/branding/yomitsu_logo_sheet.png.

Outputs:
  - assets/yomitsu_mascot.png        (1024x1024 transparent PNG, full-color mascot)
  - assets/app_icon_monochrome.png   (1024x1024 transparent PNG, pure #FFFFFF @ 68%)
  - assets/app_icon.png              (1024x1024 full-bleed #0F111A, mascot @ 84%)
  - assets/app_icon_foreground.png   (1024x1024 transparent PNG, mascot @ 68%)
  - assets/tray_icon.png             (128x128 rounded #0F111A badge, mascot @ 90%)
  - assets/tray_icon.ico             (multi-size 16/32/48/256 ICO)
  - windows/runner/resources/app_icon.ico (multi-size 16/32/48/256 ICO from app_icon.png)
"""

from __future__ import annotations

import collections
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

BG_HEX = (15, 17, 26)  # #0F111A


def _border_flood_alpha(crop_rgb: Image.Image, bg_dist_lo: float = 28.0, bg_dist_hi: float = 56.0, feather: float = 1.5) -> Image.Image:
    """Border-seeded flood-fill + color-distance alpha matting with edge feathering."""
    arr = np.array(crop_rgb, dtype=np.float32)
    h, w, _ = arr.shape

    # Robust background sample from outer border pixels (ignoring faint grid lines via median).
    border = np.concatenate([
        arr[0:6, :, :].reshape(-1, 3),
        arr[h - 6 : h, :, :].reshape(-1, 3),
        arr[:, 0:6, :].reshape(-1, 3),
        arr[:, w - 6 : w, :].reshape(-1, 3),
    ], axis=0)
    bg_color = np.median(border, axis=0)

    dist = np.sqrt(((arr - bg_color) ** 2).sum(axis=2))
    # Border-seeded flood fill covers dark background and faint dark-blue grid lines.
    is_bg_cand = dist < bg_dist_hi
    visited = np.zeros((h, w), dtype=bool)
    q: collections.deque[tuple[int, int]] = collections.deque()

    for x in range(w):
        if is_bg_cand[0, x]:
            visited[0, x] = True
            q.append((0, x))
        if is_bg_cand[h - 1, x]:
            visited[h - 1, x] = True
            q.append((h - 1, x))
    for y in range(h):
        if is_bg_cand[y, 0]:
            visited[y, 0] = True
            q.append((y, 0))
        if is_bg_cand[y, w - 1]:
            visited[y, w - 1] = True
            q.append((y, w - 1))

    while q:
        cy, cx = q.popleft()
        for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
            if 0 <= ny < h and 0 <= nx < w and not visited[ny, nx] and is_bg_cand[ny, nx]:
                visited[ny, nx] = True
                q.append((ny, nx))

    # Color-distance alpha matting on boundary band so anti-aliased outlines blend cleanly.
    ramp = np.clip((dist - bg_dist_lo) / max(1.0, bg_dist_hi - bg_dist_lo), 0.0, 1.0)
    alpha = np.where(visited, ramp * 0.25, 1.0)
    # Force pure transparent background where very close to bg_color and edge-connected.
    alpha = np.where(visited & (dist < bg_dist_lo), 0.0, alpha)
    # Protect bright interior pixels (cyan glow, white fur, orange book, eyes).
    alpha = np.where(dist >= bg_dist_hi + 12.0, 1.0, alpha)

    alpha_u8 = (np.clip(alpha, 0.0, 1.0) * 255.0).astype(np.uint8)
    alpha_img = Image.fromarray(alpha_u8, mode="L").filter(ImageFilter.GaussianBlur(radius=feather * 0.65))
    # Tighten interior opacity back to 255 after light feathering so mascot stays punchy.
    a_final = np.array(alpha_img, dtype=np.float32)
    a_final = np.where(~visited & (dist >= bg_dist_lo), np.maximum(a_final, 240.0), a_final)
    a_final = np.where(dist >= bg_dist_hi + 16.0, 255.0, a_final)
    a_final = np.where(visited & (dist < bg_dist_lo * 0.85), 0.0, a_final)

    # Remove faint dark-blue grid lines & tiny specks outside the main mascot/radar shapes.
    solid = a_final > 110
    lbl_id = 0
    labels = np.zeros((h, w), dtype=np.int32)
    sizes: dict[int, int] = {}
    for sy in range(h):
        for sx in range(w):
            if solid[sy, sx] and labels[sy, sx] == 0:
                lbl_id += 1
                cnt = 0
                stack = [(sy, sx)]
                labels[sy, sx] = lbl_id
                while stack:
                    cy, cx = stack.pop()
                    cnt += 1
                    for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
                        if 0 <= ny < h and 0 <= nx < w and solid[ny, nx] and labels[ny, nx] == 0:
                            labels[ny, nx] = lbl_id
                            stack.append((ny, nx))
                sizes[lbl_id] = cnt
    keep = {k for k, v in sizes.items() if v >= 45}
    keep_mask = np.isin(labels, list(keep)) if keep else solid
    # Keep 2px halo around kept solid pixels for soft cyan glow & anti-aliasing.
    halo = np.array(
        Image.fromarray((keep_mask.astype(np.uint8) * 255), mode="L").filter(ImageFilter.MaxFilter(5))
    ) > 0
    a_final = np.where(halo, a_final, 0.0)
    # Remove faint grey/blue grid line tint outside high-saturation mascot pixels on outer ring.
    sat = np.max(arr, axis=2) - np.min(arr, axis=2)
    luma = arr.mean(axis=2)
    a_final = np.where(visited & (sat < 18.0) & (luma < 95.0), 0.0, a_final)

    out = crop_rgb.convert("RGBA")
    out.putalpha(Image.fromarray(np.clip(a_final, 0, 255).astype(np.uint8), mode="L"))
    return out


def _fit_centered(src: Image.Image, canvas_size: int, fill_ratio: float, bg: tuple[int, int, int, int] = (0, 0, 0, 0)) -> Image.Image:
    bb = src.split()[3].point(lambda p: 255 if p > 64 else 0).getbbox()
    trimmed = src.crop(bb) if bb else src
    cw, ch = trimmed.size
    scale = (canvas_size * fill_ratio) / max(cw, ch)
    nw, nh = max(1, round(cw * scale)), max(1, round(ch * scale))
    resized = trimmed.resize((nw, nh), Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", (canvas_size, canvas_size), bg)
    x = (canvas_size - nw) // 2
    y = (canvas_size - nh) // 2
    canvas.alpha_composite(resized, (x, y))
    return canvas


def main() -> None:
    repo_root = Path(__file__).resolve().parent.parent
    sheet_path = repo_root / "docs" / "branding" / "yomitsu_logo_sheet.png"
    assets_dir = repo_root / "assets"
    assets_dir.mkdir(parents=True, exist_ok=True)

    sheet = Image.open(sheet_path).convert("RGB")
    sw, sh = sheet.size
    print(f"Loaded logo sheet: {sw}x{sh}")

    # 1. Centered full-color fox mascot (above "YoMiTsu" wordmark)
    color_box = (
        int(sw * 0.34),
        int(sh * 0.09),
        int(sw * 0.665),
        int(sh * 0.64),
    )
    color_crop = sheet.crop(color_box)
    color_rgba = _border_flood_alpha(color_crop, bg_dist_lo=36.0, bg_dist_hi=68.0, feather=1.5)
    # Remove any isolated grid specks outside main mascot bbox by masking pixels with tiny alpha.
    mascot_1024 = _fit_centered(color_rgba, 1024, 0.92, bg=(0, 0, 0, 0))
    mascot_1024.save(assets_dir / "yomitsu_mascot.png", optimize=True)

    # 2. Right-side white monochrome line-art mascot (above the 3 colored dots)
    mono_box = (
        int(sw * 0.725),
        int(sh * 0.21),
        int(sw * 0.935),
        int(sh * 0.565),
    )
    mono_crop = sheet.crop(mono_box)
    mono_rgba = _border_flood_alpha(mono_crop, bg_dist_lo=28.0, bg_dist_hi=65.0, feather=1.2)
    # Convert strictly to pure #FFFFFF silhouette using luminance/alpha from the line art.
    lum = np.array(mono_crop.convert("L"), dtype=np.float32)
    fg_mask = np.array(mono_rgba.split()[3], dtype=np.float32) / 255.0
    # Keep bright white lines/pages opaque, dark visor/outlines crisp transparent cutouts!
    white_strength = np.clip((lum - 85.0) / 145.0, 0.0, 1.0)
    mono_alpha = (np.clip(white_strength * fg_mask, 0.0, 1.0) * 255.0).astype(np.uint8)
    pure_white = np.zeros((mono_crop.height, mono_crop.width, 4), dtype=np.uint8)
    pure_white[:, :, :3] = 255
    pure_white[:, :, 3] = mono_alpha
    mono_img = Image.fromarray(pure_white, mode="RGBA")
    mono_1024 = _fit_centered(mono_img, 1024, 0.68, bg=(0, 0, 0, 0))
    mono_1024.save(assets_dir / "app_icon_monochrome.png", optimize=True)

    # 3. Full-bleed #0F111A app_icon.png (84% fill, no pre-rounded corners)
    app_icon = _fit_centered(color_rgba, 1024, 0.84, bg=(*BG_HEX, 255))
    app_icon.convert("RGB").save(assets_dir / "app_icon.png", optimize=True)

    # 4. Android Adaptive Foreground (68% fill on transparent)
    fg_icon = _fit_centered(color_rgba, 1024, 0.68, bg=(0, 0, 0, 0))
    fg_icon.save(assets_dir / "app_icon_foreground.png", optimize=True)

    # 5. Tray icon (128x128 close crop @ 90% on rounded #0F111A badge)
    tray_bg = _fit_centered(color_rgba, 128, 0.90, bg=(*BG_HEX, 255))
    rmask = Image.new("L", (128, 128), 0)
    ImageDraw.Draw(rmask).rounded_rectangle((0, 0, 127, 127), radius=26, fill=255)
    tray_rounded = Image.new("RGBA", (128, 128), (0, 0, 0, 0))
    tray_rounded.paste(tray_bg, (0, 0), rmask)
    tray_rounded.save(assets_dir / "tray_icon.png", optimize=True)

    # 6. Multi-size Windows ICOs (16, 32, 48, 256)
    win_ico_dir = repo_root / "windows" / "runner" / "resources"
    win_ico_dir.mkdir(parents=True, exist_ok=True)
    ico_src = app_icon.convert("RGBA").resize((256, 256), Image.Resampling.LANCZOS)
    ico_src.save(win_ico_dir / "app_icon.ico", format="ICO", sizes=[(16, 16), (32, 32), (48, 48), (256, 256)])
    tray_rounded.resize((256, 256), Image.Resampling.LANCZOS).save(
        assets_dir / "tray_icon.ico",
        format="ICO",
        sizes=[(16, 16), (32, 32), (48, 48), (256, 256)],
    )

    print("Extracted all YoMiTsu mascot icons successfully!")


if __name__ == "__main__":
    main()
