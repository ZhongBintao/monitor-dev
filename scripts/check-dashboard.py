"""Run after swift build with Playwright and Chromium installed."""
import json
import subprocess
import tempfile
from pathlib import Path
from shutil import which
from playwright.sync_api import sync_playwright

with tempfile.TemporaryDirectory() as tmp, sync_playwright() as engine:
    demo = Path(tmp) / "demo.html"
    demo.write_bytes(subprocess.check_output([".build/debug/Inputscape", "--demo"]))
    browser = engine.chromium.launch(executable_path=which("chromium"))
    page = browser.new_page(timezone_id="Asia/Shanghai")
    errors = []
    page.on("pageerror", lambda e: errors.append(str(e)))
    page.set_content(demo.read_text())
    assert page.locator("#chart i").count() == 96
    initial = page.input_value("#date")
    page.click("#prev")
    assert page.input_value("#date") < initial
    page.click("#next")
    assert page.input_value("#date") == initial
    before = page.inner_text("#metrics")
    page.click("#toggle")
    assert before != page.inner_text("#metrics")
    with page.expect_download() as download:
        page.click("#export")
    assert len(json.loads(download.value.path().read_text())) > 100
    page.click("#today")
    assert page.is_disabled("#next")
    page.evaluate("""() => {
      const t = +new Date(2025, 0, 5, 23, 59)/1000
      update([0,1,2,4].map(i=>({time:t+i*60,counts:{click:3,left:4}})),false)
      select(new Date(t*1000+60000))
    }""")
    assert page.locator("strong").all_text_contents() == ["3分钟","2分钟","12次","9次"]
    assert page.inner_text("#compare") == "较上周同期 +2 分钟"
    page.click("#prev")
    assert page.locator("strong").first.text_content() == "1分钟"
    for width in (390, 760, 1140):
        page.set_viewport_size({"width":width,"height":790})
        assert page.evaluate("document.body.scrollWidth<=innerWidth")
    assert not errors, errors
    browser.close()
    print("Dashboard checks passed")
