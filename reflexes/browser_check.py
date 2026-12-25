"""Catches flies like a person would, on a computer and on a phone.

python reflexes/browser_check.py docs/reflexes.html
FILM=docs/media/reflexes.webp python reflexes/browser_check.py docs/reflexes.html
"""

import io
import os
import sys
from pathlib import Path

from playwright.sync_api import sync_playwright

url = Path(sys.argv[1]).resolve().as_uri()


def look(page, width):
    wrong = []
    page.on("pageerror", lambda e: wrong.append(str(e)))
    page.goto(url)
    page.click("#pond")
    page.wait_for_timeout(200)
    page.click("#pond")  # far too early
    assert "Too soon" in page.inner_text("#say")
    for i in range(5):
        page.wait_for_function("state === 'landed'", timeout=8000)
        page.wait_for_timeout(120)
        page.keyboard.press("Space") if i % 2 else page.click("#pond")
        assert "thousandths" in page.inner_text("#say"), page.inner_text("#say")
    page.wait_for_function("state === 'done'", timeout=4000)
    assert page.inner_text("#head").startswith("You took") and page.locator(".reed.me").count() == 1
    assert page.evaluate("document.documentElement.scrollWidth") <= width
    assert not wrong, wrong


def film(browser, path):
    from PIL import Image

    frames, page = [], browser.new_page(viewport={"width": 1240, "height": 860})

    def shoot(n, wait=40):
        for _ in range(n):
            frames.append(Image.open(io.BytesIO(page.screenshot(type="jpeg", quality=92))).convert("RGB").resize((900, 624)))
            page.wait_for_timeout(wait)

    page.goto(url)
    page.wait_for_timeout(300)
    shoot(4)
    page.click("#pond")
    for i in range(3):
        page.evaluate("due = performance.now() + 900")
        while page.evaluate("state") == "waiting":
            shoot(1)
        shoot(2)
        page.click("#pond")
        shoot(5, 5)
        if i < 2:
            page.wait_for_function("state === 'waiting'")
    page.evaluate("clearTimeout(timer); times = [231, 262, 304, 247, 290]; finish()")
    page.wait_for_timeout(700)
    shoot(8)
    top = page.evaluate("document.querySelectorAll('section')[1].getBoundingClientRect().top + scrollY - 10")
    start = page.evaluate("scrollY")
    for k in range(1, 9):
        page.evaluate(f"scrollTo({{top: {start + (top - start) * k / 8}, behavior: 'instant'}})")
        shoot(1, 5)
    frames[0].save(path, save_all=True, append_images=frames[1:], duration=[120] * (len(frames) - 1) + [2600], loop=0, quality=66, method=5)
    print(path, os.path.getsize(path) // 1024, "KB", len(frames), "frames")


with sync_playwright() as p:
    browser = p.chromium.launch()
    for width, height in ((1280, 900), (390, 844)):
        look(browser.new_page(viewport={"width": width, "height": height}), width)
        print(f"{width} wide: fine")
    if os.environ.get("FILM"):
        film(browser, os.environ["FILM"])
    browser.close()
