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
    assert "00:00 – 00:02" in page.inner_text("#streak")
    page.evaluate("""() => {
        const t=+new Date(2025,0,6)/1000
        patch([{time:t,counts:{scroll:8}}],true)
    }""")
    page.select_option("#device", "keys")
    assert page.locator("strong").all_text_contents() == ["2分钟","1分钟","8次","0次"]
    page.select_option("#device", "pointer")
    assert page.locator("strong").all_text_contents() == ["3分钟","2分钟","6次","8次"]
    page.select_option("#period", "1")
    assert page.locator("strong").first.text_content() == "0分钟"
    page.select_option("#period", "all")
    page.select_option("#device", "all")
    page.click("[data-view=trend]")
    assert page.locator("#calendar button").count() == 28
    assert "最长连续 2 天" in page.inner_text("#facts")
    assert "累计 4 分钟" in page.inner_text("#facts")
    page.locator("#calendar button").nth(26).click()
    assert page.is_visible("#daily")
    assert page.input_value("#date") == "2025-01-05"
    page.click("[data-view=timer]")
    page.click("[data-min='15']")
    page.click("#run")
    page.evaluate("deadline=Date.now()+60000; tick()")
    page.click("#run")
    assert page.inner_text("#remaining") == "01:00"
    page.click("#run")
    page.evaluate("deadline=Date.now()-1; tick(); tick()")
    assert "1 轮" in page.inner_text("#rounds")
    page.click("#run")
    assert page.inner_text("#phase") == "休息计时"
    page.click("#reset")
    assert page.inner_text("#remaining") == "05:00"
    page.click("[data-view=daily]")
    assert page.locator("strong").first.text_content() == "1分钟"
    light = page.evaluate("getComputedStyle(document.body).backgroundColor")
    for scheme in ("light", "dark"):
        page.emulate_media(color_scheme=scheme)
        if scheme == "dark":
            assert page.evaluate("getComputedStyle(document.body).backgroundColor") != light
        for width in (390, 760, 1140):
            page.set_viewport_size({"width": width, "height": 790})
            for name in ("trend", "timer", "daily"):
                page.click(f"[data-view={name}]")
                assert page.evaluate("document.body.scrollWidth<=innerWidth"), (width, name)
    assert not errors, errors
    browser.close()
    print("Dashboard checks passed")
