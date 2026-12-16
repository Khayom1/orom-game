"""Generate original OROM J4 SVG icons. Python 3 standard library only."""
import json
from pathlib import Path
from xml.sax.saxutils import escape
ROOT = Path(__file__).resolve().parents[3]
ICONS = json.loads("[[\"home\",\"Home\",\"Хона\",\"M3 11L12 3L21 11M5 10V21H10V15H14V21H19V10\"],[\"talk\",\"Talk\",\"Суҳбат\",\"M3 5H21V16H10L5 20V16H3ZM7 10H17\"],[\"door\",\"Door\",\"Дар\",\"M4 21H20M7 21V3H17V21M13 12H14\"],[\"shop\",\"Shop\",\"Мағоза\",\"M3 10L5 4H19L21 10V13H3ZM5 13V21H19V13M10 21V16H14V21\"],[\"school\",\"School\",\"Мактаб\",\"M3 10L12 4L21 10M5 10V21H19V10M12 4V2H16M10 21V15H14V21\"],[\"clinic\",\"Clinic\",\"Дармонгоҳ\",\"M4 4H20V20H4ZM12 8V16M8 12H16\"],[\"map\",\"Map\",\"Харита\",\"M3 6L9 3L15 6L21 3V18L15 21L9 18L3 21ZM9 3V18M15 6V21\"],[\"settings\",\"Settings\",\"Танзимот\",\"M4 6H20M4 12H20M4 18H20M8 4V8M16 10V14M10 16V20\"],[\"back\",\"Back\",\"Бозгашт\",\"M10 5L3 12L10 19M3 12H21\"],[\"help\",\"Help\",\"Кумак\",\"M21 12A9 9 0 1 1 3 12A9 9 0 1 1 21 12ZM9 9A3 3 0 1 1 14 11L12 13V14M12 17H12.1\"],[\"inventory\",\"Inventory\",\"Ҷузвдон\",\"M3 8L12 3L21 8V18L12 22L3 18ZM3 8L12 12L21 8M12 12V22M7 6L16 10\"],[\"pause\",\"Pause\",\"Таваққуф\",\"M7 4H10V20H7ZM14 4H17V20H14Z\"]]")
PALETTES = {"light": ("#17212c", "#ffffff"), "dark": ("#ffffff", "#17212c")}
def render(title, path, fg, bg):
    return (
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" role="img">\n'
        f'  <title>{escape(title)}</title>\n'
        f'  <rect width="24" height="24" rx="2" fill="{bg}"/>\n'
        f'  <path d="{path}" fill="none" stroke="{fg}" stroke-width="1.8" '
        'stroke-linecap="round" stroke-linejoin="round"/>\n</svg>\n'
    )
def generate(out):
    out.mkdir(parents=True, exist_ok=True)
    labels = {}
    for key, en, tg, path in ICONS:
        labels[key] = {"en": en, "tg": tg}
        for variant, (fg, bg) in PALETTES.items():
            (out / f"{key}-{variant}.svg").write_text(render(tg, path, fg, bg), encoding="utf-8")
    (out / "labels.json").write_text(json.dumps(labels, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
if __name__ == "__main__":
    generate(ROOT / "assets/jarvis4/j4-003-accessible-icons")
