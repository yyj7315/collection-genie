"""从 1024×1024 源图标生成收藏夹精灵的全套应用图标资源。

用法：
  python scripts/generate_app_icon.py [源图标.png]

默认源图标：assets/app-icon-source.png（紫色星芒精灵）。

生成内容：
  AppScope/resources/base/media/collection_icon.png  （完整图标，RGBA 1024）
  AppScope/resources/base/media/background.png       （分层图标背景，不透明 1024）
  AppScope/resources/base/media/foreground.png       （分层图标前景，透明通道 1024）
  entry/src/main/resources/base/media/ 下同名文件，以及 startIcon.png（512）

依赖 Pillow 与 numpy。
"""

import os
import sys

import numpy as np
from PIL import Image, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
APPSCOPE_MEDIA = os.path.join(ROOT, 'AppScope', 'resources', 'base', 'media')
ENTRY_MEDIA = os.path.join(ROOT, 'entry', 'src', 'main', 'resources', 'base', 'media')


def extend_edges(rgba: Image.Image) -> Image.Image:
    """把透明圆角外的像素按最近不透明像素向四周扩散，得到满幅不透明图。"""
    arr = np.array(rgba.convert('RGBA')).astype(np.float32)
    rgb = arr[:, :, :3].copy()
    known = arr[:, :, 3] > 127
    height, width = known.shape
    for _ in range(max(height, width)):
        if known.all():
            break
        padded_rgb = np.pad(rgb, ((1, 1), (1, 1), (0, 0)), mode='edge')
        padded_mask = np.pad(known.astype(np.float32), ((1, 1), (1, 1)), mode='edge')
        acc = np.zeros_like(rgb)
        count = np.zeros((height, width), dtype=np.float32)
        for dy in (0, 1, 2):
            for dx in (0, 1, 2):
                if dy == 1 and dx == 1:
                    continue
                neighbor_mask = padded_mask[dy:dy + height, dx:dx + width]
                neighbor_rgb = padded_rgb[dy:dy + height, dx:dx + width, :]
                acc += neighbor_rgb * neighbor_mask[:, :, None]
                count += neighbor_mask
        fill_mask = (~known) & (count > 0)
        rgb[fill_mask] = acc[fill_mask] / count[fill_mask][:, None]
        known = known | fill_mask
    filled = Image.fromarray(np.clip(rgb + 0.5, 0, 255).astype(np.uint8), 'RGB')
    return filled


def main() -> None:
    if len(sys.argv) > 2:
        print(__doc__)
        sys.exit(1)
    source_path = sys.argv[1] if len(sys.argv) == 2 else os.path.join(ROOT, 'assets', 'app-icon-source.png')
    source = Image.open(source_path).convert('RGBA')
    if source.size != (1024, 1024):
        source = source.resize((1024, 1024), Image.LANCZOS)

    full_bleed = extend_edges(source)
    background = full_bleed.filter(ImageFilter.GaussianBlur(radius=180))
    foreground = source
    start_icon = source.resize((512, 512), Image.LANCZOS)

    for media_dir in (APPSCOPE_MEDIA, ENTRY_MEDIA):
        os.makedirs(media_dir, exist_ok=True)
        full_bleed.save(os.path.join(media_dir, 'collection_icon.png'), optimize=True)
        background.save(os.path.join(media_dir, 'background.png'), optimize=True)
        foreground.save(os.path.join(media_dir, 'foreground.png'), optimize=True)
    start_icon.save(os.path.join(ENTRY_MEDIA, 'startIcon.png'), optimize=True)
    print('icons generated from', source_path)


if __name__ == '__main__':
    main()
