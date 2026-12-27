#!/usr/bin/env python3
"""Frame raw phone screenshots into App Store screenshots, Sammy Word style.

    pip install playwright pillow && python3 -m playwright install chromium
    python3 ios/AppStore/screenshots/frame.py        # -> ios/AppStore/screenshots/out/1.png ...

Edit shots.json (headlines, order, which raw screen) and rerun. Output is
1290 x 2796, the 6.7"/6.9" iPhone size App Store Connect accepts. The look is
samarei.com's: white page, lowercase serif headline with the green -> teal ->
lavender gradient on the starred words, gray sans subline, a plain dark phone.
"""
import asyncio, base64, json, re, sys
from PIL import Image
from pathlib import Path

HERE = Path(__file__).resolve().parent
GRAD = 'linear-gradient(100deg,#6fb98a,#36a3a0 45%,#9b8cf2)'


def html(frame, w, h):
    img = base64.b64encode((HERE / 'raw' / frame['screen']).read_bytes()).decode()
    title = re.sub(r'\*(.+?)\*', rf'<span style="background:{GRAD};-webkit-background-clip:text;background-clip:text;color:transparent">\1</span>', frame['title'])
    return f'''<html><body style="margin:0;width:{w}px;height:{h}px;background:#fff;overflow:hidden;font-family:'New York',ui-serif,Georgia,serif">
<div style="padding:150px 110px 0;text-align:center">
  <div style="font-size:112px;line-height:1.08;letter-spacing:-1.5px;color:#000">{title}</div>
  <div style="margin-top:44px;font:400 48px/1.4 -apple-system,ui-sans-serif,system-ui,sans-serif;color:#6b7280">{frame['sub']}</div>
</div>
<div style="position:absolute;left:135px;top:720px;width:1020px;height:2210px;border-radius:120px;background:#0a0818;padding:26px;box-sizing:border-box;box-shadow:0 30px 90px rgba(20,16,46,.18)">
  <div style="width:100%;height:100%;border-radius:96px;overflow:hidden;background:#fff;padding-top:150px;box-sizing:border-box;position:relative">
    <div style="position:absolute;top:52px;left:92px;font:600 46px -apple-system,ui-sans-serif,system-ui,sans-serif;color:#000">9:41</div>
    <img src="data:image/png;base64,{img}" style="width:100%;display:block">
  </div>
  <div style="position:absolute;left:50%;top:58px;transform:translateX(-50%);width:250px;height:72px;border-radius:40px;background:#0a0818"></div>
</div></body></html>'''


async def main():
    from playwright.async_api import async_playwright
    spec = json.loads((HERE / 'shots.json').read_text())
    w, h = spec['size']
    out = HERE / 'out'
    out.mkdir(exist_ok=True)
    async with async_playwright() as p:
        browser = await p.chromium.launch(executable_path=sys.argv[1] if len(sys.argv) > 1 else None)
        page = await browser.new_page(viewport={'width': w, 'height': h})
        for i, frame in enumerate(spec['frames'], 1):
            await page.set_content(html(frame, w, h))
            await page.wait_for_timeout(150)
            await page.screenshot(path=str(out / f'{i}.png'))
            print('wrote', out / f'{i}.png')
            # App Store Connect's "iPhone with Dynamic Island (medium display)"
            # slot wants 6.1"/6.3" sizes: scale to its width, pad the last pixels.
            for tw, th in spec.get('also', []):
                img = Image.open(out / f'{i}.png').convert('RGB')
                sh = round(img.height * tw / img.width)
                canvas = Image.new('RGB', (tw, th), 'white')
                canvas.paste(img.resize((tw, sh), Image.LANCZOS), (0, 0))
                canvas.save(out / f'{i}_{tw}x{th}.png')
                print('wrote', out / f'{i}_{tw}x{th}.png')
        await browser.close()

asyncio.run(main())
