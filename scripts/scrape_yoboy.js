import { chromium } from "playwright";
import fs from "fs";

async function main() {
  const browser = await chromium.launch({ headless: true });
  const context = await browser.newContext({
    userAgent: "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36",
    viewport: { width: 1440, height: 900 }
  });
  const page = await context.newPage();

  console.log("Navigating to https://yoboycup.com ...");
  try {
    await page.goto("https://yoboycup.com", { waitUntil: "networkidle", timeout: 45000 });
  } catch (e) {
    console.log("Networkidle timed out, proceeding with domcontentloaded...");
  }

  const title = await page.title();
  console.log("Page title:", title);

  const links = await page.$$eval("a", els => els.map(a => ({ text: a.innerText.trim(), href: a.href })));
  console.log("Found links:", links.length);

  // Look for catalog links
  const catalogLinks = links.filter(l => 
    /katalog|produk|product|cup|gelas|shop/i.test(l.text) || 
    /katalog|produk|product|cup|gelas|shop/i.test(l.href)
  );
  console.log("Catalog links:", JSON.stringify(catalogLinks, null, 2));

  // Find all buttons or cards with product info
  const pageStructure = await page.evaluate(() => {
    return Array.from(document.querySelectorAll("h1, h2, h3, h4, h5, button, p, a")).map(el => ({
      tag: el.tagName,
      className: el.className,
      text: el.innerText ? el.innerText.trim() : ""
    })).filter(h => h.text.length > 3 && h.text.length < 150);
  });

  fs.writeFileSync("scripts/yoboy_structure.json", JSON.stringify({
    title,
    links,
    catalogLinks,
    pageStructure: pageStructure.slice(0, 100)
  }, null, 2));

  console.log("Saved structure to scripts/yoboy_structure.json");
  await browser.close();
}

main().catch(err => {
  console.error("Error scraping yoboy:", err);
  process.exit(1);
});
