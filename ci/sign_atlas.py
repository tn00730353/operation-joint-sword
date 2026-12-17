"""Bake the shop-sign word atlas: made-up but ordinary Taiwanese shop names, white on black.
Each word takes 8 cells of 128 px in a row, two words per row of a 2048 px wide sheet."""
import json, sys
from PIL import Image, ImageDraw, ImageFont

WORDS = [
    "早餐店", "永和豆漿", "便當", "牛肉麵", "滷肉飯", "水餃鍋貼", "自助餐", "小吃部",
    "鹽酥雞", "米粉湯", "肉圓", "虱目魚粥", "麵包店", "冰店", "手搖飲", "咖啡",
    "火鍋", "燒肉", "海產", "黑輪", "茶行", "中藥行", "藥局", "牙醫診所",
    "眼科診所", "耳鼻喉科", "小兒科", "中醫診所", "復健科", "皮膚科", "機車行", "五金行",
    "文具", "眼鏡", "通訊行", "電器行", "洗衣店", "美髮", "彩券行", "房屋仲介",
    "補習班", "英文", "鐘錶", "銀樓", "書局", "服飾", "鞋店", "花店",
    "寵物美容", "刻印", "打鑰匙", "影印", "汽車美容", "腳踏車", "停車場", "旅社",
    "永興五金", "阿美早餐", "福記麵館", "新興診所", "大順機車", "金好眼鏡", "隆發藥局", "老王牛肉麵",
]

def main(font_path, out_png, out_json):
    assert len(WORDS) == 64
    cell = 128
    img = Image.new("L", (2048, 32 * cell), 0)
    d = ImageDraw.Draw(img)
    font = ImageFont.truetype(font_path, 108)
    for wi, w in enumerate(WORDS):
        assert len(w) <= 8, w
        ox = (wi % 2) * 8 * cell
        oy = (wi // 2) * cell
        for ci, ch in enumerate(w):
            x0, y0, x1, y1 = d.textbbox((0, 0), ch, font=font)
            cx = ox + ci * cell + (cell - (x1 - x0)) / 2 - x0
            cy = oy + (cell - (y1 - y0)) / 2 - y0
            # a thin extra pass makes the strokes a little bolder, like signboard lettering
            for dx in (0, 1, 2):
                d.text((cx + dx, cy), ch, font=font, fill=255)
    img.save(out_png, optimize=True)
    json.dump({"words": WORDS, "len": [len(w) for w in WORDS]}, open(out_json, "w", encoding="utf-8"), ensure_ascii=False)

if __name__ == "__main__":
    main(*sys.argv[1:4])
