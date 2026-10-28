import { chromium } from "playwright";
import fs from "fs";

async function main() {
  const browser = await chromium.launch({ headless: true });
  const context = await browser.newContext({
    userAgent: "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36",
    viewport: { width: 1440, height: 900 }
  });
  const page = await context.newPage();

  const productUrl = "https://yoboycup.com/product/RD-PP";
  console.log("Navigating to", productUrl);
  await page.goto(productUrl, { waitUntil: "networkidle", timeout: 45000 });

  // Get full text, title, images, specifications, buttons
  const detailData = await page.evaluate(() => {
    const title = document.querySelector("h1, h2, .product-title, .title")?.innerText || "";
    
    // Breadcrumb
    const breadcrumb = Array.from(document.querySelectorAll(".breadcrumb, [class*='breadcrumb'] a, [class*='breadcrumb'] span")).map(el => el.innerText.trim());

    // Images / Gallery
    const images = Array.from(document.querySelectorAll("img")).map(img => ({
      src: img.src,
      alt: img.alt
    })).filter(img => img.src && !img.src.includes("favicon") && !img.src.includes("icon"));

    // Options (variants, sizes, lid, quantity, colors)
    const options = Array.from(document.querySelectorAll("button, select, input[type='radio'], [class*='option'], [class*='variant'], [class*='pill'], [class*='badge']")).map(el => ({
      tag: el.tagName,
      className: el.className,
      text: el.innerText ? el.innerText.trim() : el.value || ""
    })).filter(o => o.text.length > 0 && o.text.length < 50);

    // Specification tables or description sections
    const specs = Array.from(document.querySelectorAll("table, dl, ul, .specifications, [class*='desc'], [class*='detail']")).map(el => el.innerText.trim()).filter(t => t.length > 20);

    // Buttons (CTA, WhatsApp, Order, Add to Cart)
    const buttons = Array.from(document.querySelectorAll("button, a[class*='btn'], a[class*='button']")).map(el => ({
      text: el.innerText.trim(),
      href: el.href || "",
      className: el.className
    })).filter(b => b.text.length > 0);

    // Entire body HTML snippet
    const mainContent = document.querySelector("main, #root, .container, .product-detail")?.innerText || document.body.innerText;

    return {
      title,
      breadcrumb,
      images,
      options,
      specs,
      buttons,
      mainContent
    };
  });

  fs.writeFileSync("scripts/yoboy_product_detail.json", JSON.stringify(detailData, null, 2));
  console.log("Product detail data saved to scripts/yoboy_product_detail.json");

  // Take screenshot of product detail
  await page.screenshot({ path: "scripts/yoboy_product_detail.png", fullPage: true });
  console.log("Screenshot saved to scripts/yoboy_product_detail.png");

  await browser.close();
}

main().catch(err => {
  console.error("Error scraping product detail:", err);
  process.exit(1);
});
