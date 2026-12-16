"""Turns docs/privacy.md and docs/support.md into simple static pages in docs/site/, ready to host.
Also copies the privacy policy into the app bundle, so the app can show it without a network.
Run: python3 tools/build-site.py"""
import html, re, shutil
from pathlib import Path
ROOT = Path(__file__).resolve().parent.parent
CSS = "body{font:17px/1.55 -apple-system,system-ui,sans-serif;max-width:680px;margin:48px auto;padding:0 20px;color:#1a1a1a;background:#f7f1e8}h1{font-size:32px}h2{margin-top:32px}a{color:#a84a2c}@media(prefers-color-scheme:dark){body{background:#100d0c;color:#f3e9dc}a{color:#f09372}}"
def inline(s):
    s = html.escape(s)
    return re.sub(r"\*\*(.+?)\*\*", r"<b>\1</b>", s)
def page(md):
    out, lst = [], False
    for line in md.splitlines():
        if line.startswith("- "):
            if not lst: out.append("<ul>"); lst = True
            out.append(f"<li>{inline(line[2:])}</li>"); continue
        if lst: out.append("</ul>"); lst = False
        if line.startswith("# "): out.append(f"<h1>{inline(line[2:])}</h1>")
        elif line.startswith("## "): out.append(f"<h2>{inline(line[3:])}</h2>")
        elif line.strip(): out.append(f"<p>{inline(line)}</p>")
    if lst: out.append("</ul>")
    title = md.splitlines()[0][2:]
    return f'<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>{html.escape(title)}</title><style>{CSS}</style><body>{"".join(out)}</body></html>\n'
for name in ["privacy", "support"]:
    (ROOT / f"docs/site/{name}.html").write_text(page((ROOT / f"docs/{name}.md").read_text()))
shutil.copy(ROOT / "docs/privacy.md", ROOT / "Mochi/Resources/privacy.md")
print("built docs/site/privacy.html, docs/site/support.html")
