#!/usr/bin/env python3
"""生成 iOS 的 AppIcon（1024×1024）。

几何直接照抄网页版 `site/assets/favicon.svg`：
  64×64 圆角矩形（rx15）+ 对角渐变 #3ad2b6→#1a9fb9，白色灯塔（陆地基线 +
  塔身 + 灯室 + 檐 + 一颗星）。不做任何「iOS 化」改写 —— 两端看起来是同一个
  东西，比重新设计一个更像样子的图标重要。

为什么不直接放大 site/assets/apple-touch-icon.png：
  那张只有 180×180（而且是「旅」字版本，跟当前 favicon 不是同一套），
  拉到 1024 会糊。这里按 SVG 的路径重画，4 倍超采样再缩，边缘是干净的。

用法：python scripts/make_icon.py
输出：App/Assets.xcassets/AppIcon.appiconset/icon-1024.png
"""

import os
from PIL import Image, ImageDraw

SS = 4                      # 超采样倍数
SIZE = 1024
W = SIZE * SS
U = W / 64.0                # SVG 用户单位 → 像素

# 渐变两端（favicon.svg 的 <stop>）
C0 = (0x3A, 0xD2, 0xB6)
C1 = (0x1A, 0x9F, 0xB9)

# 灯塔那一组的变换：transform="translate(8.5 2) scale(2.6)"
GS = 2.6
GX, GY = 8.5, 2.0


def g(pts):
    """组内坐标 → 画布像素"""
    return [(((x * GS + GX) * U), ((y * GS + GY) * U)) for x, y in pts]


def gradient():
    """对角渐变：SVG 是 x1,y1=(0,0) → x2,y2=(1,1) 的 objectBoundingBox，
    所以 t 就是 (x+y)/(2*(n-1))，不必做旋转。

    渐变是线性的，先在 512 上算再双三次放大 —— 纯 Python 逐像素算 4096²
    太慢，而平滑渐变放大不会有可见损失。造型那层才需要真的 4096。
    """
    n = 512
    img = Image.new("RGB", (n, n))
    px = img.load()
    denom = 2.0 * (n - 1)
    lut = []
    for i in range(2 * n):
        t = min(1.0, i / denom)
        lut.append((
            int(round(C0[0] + (C1[0] - C0[0]) * t)),
            int(round(C0[1] + (C1[1] - C0[1]) * t)),
            int(round(C0[2] + (C1[2] - C0[2]) * t)),
        ))
    for y in range(n):
        for x in range(n):
            px[x, y] = lut[x + y]
    return img.resize((W, W), Image.BICUBIC)


def main():
    # iOS 图标是**满幅方形**：系统自己加圆角。所以不做 favicon 那个 rx=15 的
    # 圆角遮罩，也不留透明通道 —— 带 alpha 的图标资产目录直接报错。
    canvas = gradient().convert("RGBA")
    d = ImageDraw.Draw(canvas)
    white = (255, 255, 255, 255)

    # 1) 陆地基线：M5.2 21.7h13.6，stroke-width 1.6，圆头，opacity .32
    lw = 1.6 * U * GS
    faint = (255, 255, 255, int(255 * 0.32))
    (x0, y0), (x1, _) = g([(5.2, 21.7), (18.8, 21.7)])
    d.line([x0, y0, x1, y0], fill=faint, width=int(lw))
    for x in (x0, x1):                      # 圆头
        d.ellipse([x - lw / 2, y0 - lw / 2, x + lw / 2, y0 + lw / 2], fill=faint)

    # 2) 塔身：M7.4 21 9.9 11h4.2L16.6 21Z
    d.polygon(g([(7.4, 21), (9.9, 11), (14.1, 11), (16.6, 21)]), fill=white)

    # 3) 檐下那道横梁：M9.1 9.3h5.8v1.8H9.1Z
    d.polygon(g([(9.1, 9.3), (14.9, 9.3), (14.9, 11.1), (9.1, 11.1)]), fill=white)

    # 4) 灯室：M10.3 9.3V6.4a1.7 1.7 0 0 1 3.4 0v2.9Z
    #    竖条 + 半圆顶。半圆用整圆补，下半圆正好落在竖条里，不会溢出去。
    d.polygon(g([(10.3, 9.3), (10.3, 6.4), (13.7, 6.4), (13.7, 9.3)]), fill=white)
    cx, cy = (10.3 + 13.7) / 2, 6.4
    r = 1.7
    a, b = g([(cx - r, cy - r)])[0], g([(cx + r, cy + r)])[0]
    d.ellipse([a[0], a[1], b[0], b[1]], fill=white)

    # 5) 顶檐：M9.6 5.1h4.8v1.4H9.6Z
    d.polygon(g([(9.6, 5.1), (14.4, 5.1), (14.4, 6.5), (9.6, 6.5)]), fill=white)

    # 6) 星：M4.8 1.4 L5.59 3.51 L7.84 3.61 L6.08 5.02 L6.68 7.19
    #        L4.8 5.95 L2.92 7.19 L3.52 5.02 L1.76 3.61 L4.01 3.51 Z
    d.polygon(g([
        (4.8, 1.4), (5.59, 3.51), (7.84, 3.61), (6.08, 5.02), (6.68, 7.19),
        (4.8, 5.95), (2.92, 7.19), (3.52, 5.02), (1.76, 3.61), (4.01, 3.51),
    ]), fill=white)

    out = canvas.resize((SIZE, SIZE), Image.LANCZOS)
    rgb = out.convert("RGB")

    here = os.path.dirname(os.path.abspath(__file__))
    dest = os.path.join(here, "..", "App", "Assets.xcassets", "AppIcon.appiconset")
    os.makedirs(dest, exist_ok=True)
    path = os.path.join(dest, "icon-1024.png")
    # 图标不能有 alpha：App Store / 资产目录都不接受透明通道
    rgb.save(path, "PNG", optimize=True)
    print("wrote", os.path.normpath(path), rgb.size)

    # App 内的品牌标记（登录页 / 启动页）：同一份几何，只是缩小
    mark = os.path.join(here, "..", "App", "Assets.xcassets", "AppMark.imageset")
    os.makedirs(mark, exist_ok=True)
    mpath = os.path.join(mark, "appmark.png")
    rgb.resize((512, 512), Image.LANCZOS).save(mpath, "PNG", optimize=True)
    print("wrote", os.path.normpath(mpath), (512, 512))


if __name__ == "__main__":
    main()
