import { chromium } from "playwright";

async function main() {
  const browser = await chromium.launch();
  const page = await browser.newPage();
  await page.goto("https://yoboycup.com/product/RD-PP", { waitUntil: "networkidle" });

  const itemHtml = await page.evaluate(() => {
    const item = document.querySelector(".product-attr-item");
    return item ? item.outerHTML : "none";
  });
  console.log("product-attr-item HTML:\n", itemHtml);

  // Click on the item
  await page.click(".product-attr-item");
  await page.waitForTimeout(1500);

  const afterClick = await page.evaluate(() => {
    const detailEl = document.querySelector(".product-detail");
    return {
      url: window.location.href,
      detailText: detailEl ? detailEl.innerText : null,
      buttons: Array.from(document.querySelectorAll("button, a")).map(b => ({
        text: b.innerText.trim(),
        href: b.href || null,
        className: b.className
      }))
    };
  });

  console.log("After Click State:\n", JSON.stringify(afterClick, null, 2));
  await browser.close();
}

main().catch(console.error);
