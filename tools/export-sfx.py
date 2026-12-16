#!/usr/bin/env python3
"""Render Mochi's sounds from the web app's own synth (../OA-Tutor/src/lib/sfx.ts) into WAV files.

The web app synthesizes every sound with Web Audio. This bundles that exact file, renders each
recipe offline in headless Chromium, and writes 16-bit mono WAVs to Mochi/Resources/Sounds, so
the iPhone app plays the same sounds without shipping a synth.

Needs: Playwright for Python (with Chromium) and OA-Tutor's node_modules (for esbuild).
"""
import base64, json, pathlib, subprocess, sys, tempfile, wave
from playwright.sync_api import sync_playwright

ROOT = pathlib.Path(__file__).resolve().parent.parent
WEB = ROOT.parent / "OA-Tutor"
OUT = ROOT / "Mochi" / "Resources" / "Sounds"

src = (WEB / "src/lib/sfx.ts").read_text()
with tempfile.TemporaryDirectory() as d:
    entry = pathlib.Path(d) / "sfx.ts"
    entry.write_text(src + "\n;(window as any).__sfx = { RECIPES, render };\n")
    esbuild = sorted((WEB / "node_modules/.pnpm").glob("esbuild@*/node_modules/esbuild/bin/esbuild"))[-1]
    js = subprocess.run([str(esbuild), str(entry), "--bundle", "--format=iife"],
                        check=True, capture_output=True, text=True).stdout

OUT.mkdir(parents=True, exist_ok=True)
with sync_playwright() as p:
    b = p.chromium.launch()
    page = b.new_page()
    page.set_content("<html></html>")
    page.add_script_tag(content=js)
    data = page.evaluate("""async () => {
        const out = {};
        for (const name of Object.keys(window.__sfx.RECIPES)) {
            const buf = await window.__sfx.render(name);
            const f = buf.getChannelData(0), i16 = new Int16Array(f.length);
            for (let i = 0; i < f.length; i++) i16[i] = Math.max(-1, Math.min(1, f[i])) * 32767;
            let s = ''; const u8 = new Uint8Array(i16.buffer);
            for (let i = 0; i < u8.length; i += 8192) s += String.fromCharCode(...u8.subarray(i, i + 8192));
            out[name] = btoa(s);
        }
        return out;
    }""")
    b.close()

for name, b64 in sorted(data.items()):
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(44100)
        w.writeframes(base64.b64decode(b64))
print(f"{len(data)} sounds → {OUT.relative_to(ROOT)}")
