import { chromium } from "playwright";

async function verifyFixes() {
  const browser = await chromium.launch({ headless: true });
  const context = await browser.newContext();
  const page = await context.newPage();

  console.log("1. Checking Admin Dashboard products list...");
  await page.goto("https://indopack-cup-store.vercel.app/admin", { waitUntil: "domcontentloaded" });
  await page.waitForTimeout(2000);

  // Login
  const emailInput = await page.$("input[type='text'], input[type='email']");
  const passwordInput = await page.$("input[type='password']");
  if (emailInput && passwordInput) {
    await emailInput.fill("admin@indopack.com");
    await passwordInput.fill("admin123");
    const submitBtn = await page.$("button[type='submit']");
    if (submitBtn) {
      await submitBtn.click();
      await page.waitForTimeout(2500);
    }
  }

  // Count products in Admin
  const adminCards = await page.$$eval("h3", (els) => els.map(e => e.textContent.trim()));
  console.log("Admin headings found:", adminCards);
  await page.screenshot({ path: "scripts/verify_admin_products.png" });

  console.log("2. Checking /katalog product detail page...");
  await page.goto("https://indopack-cup-store.vercel.app/katalog", { waitUntil: "domcontentloaded" });
  await page.waitForTimeout(2000);

  const detailBtn = await page.$("button:has-text('Detail')");
  if (detailBtn) {
    await detailBtn.click();
    await page.waitForTimeout(1500);
    
    // Check if circle is gone and rounded-3xl container is present
    const isRoundedFullContainer = await page.$(".rounded-full.aspect-square");
    console.log("Is old circle container present?", !!isRoundedFullContainer);

    const hasSquareContainer = await page.$(".aspect-\\[4\\/3\\], .aspect-square");
    console.log("Is rectangular/square container present?", !!hasSquareContainer);

    const bodyText = await page.textContent("body");
    console.log("Has 'Kembali ke Katalog Produk':", bodyText.includes("Kembali ke Katalog Produk"));
    console.log("Has 'Area Sablon Logo':", bodyText.includes("Area Sablon Logo"));
    
    await page.screenshot({ path: "scripts/verify_detail_square.png" });
  }

  await browser.close();
}

verifyFixes().catch(console.error);
