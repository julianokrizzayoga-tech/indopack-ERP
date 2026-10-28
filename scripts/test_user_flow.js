import { chromium } from "playwright";

async function testUserFlow() {
  const browser = await chromium.launch({ headless: true });
  const context = await browser.newContext();
  const page = await context.newPage();

  console.log("Navigating to /katalog...");
  await page.goto("https://indopack-cup-store.vercel.app/katalog", { waitUntil: "domcontentloaded" });
  await page.waitForTimeout(2000);
  await page.screenshot({ path: "scripts/test_catalog_initial.png" });

  const catalogTitle = await page.textContent("body");
  console.log("Is 'Katalog Produk Sedang Disiapkan' present?", catalogTitle.includes("Katalog Produk Sedang Disiapkan"));
  console.log("Is 'Menampilkan' present?", catalogTitle.includes("Menampilkan"));

  // Check what products are shown
  const productsCountText = await page.locator("text=/Menampilkan \\d+ produk/").textContent().catch(() => "Not found");
  console.log("Products count text:", productsCountText);

  await browser.close();
}

testUserFlow().catch(console.error);
