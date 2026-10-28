import { chromium } from "playwright";

async function main() {
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 1440, height: 1200 } });
  await page.goto("https://yoboycup.com/product/RD-PP", { waitUntil: "networkidle" });
  await page.click(".product-attr-item");
  await page.waitForTimeout(1000);
  await page.screenshot({ path: "scripts/yoboy_variant_selected.png", fullPage: true });
  console.log("Screenshot saved to scripts/yoboy_variant_selected.png");
  await browser.close();
}

main().catch(console.error);
