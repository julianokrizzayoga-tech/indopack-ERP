import { chromium } from "playwright";

async function testDetailInteraction() {
  const browser = await chromium.launch({ headless: true });
  const page = await browser.newPage();

  console.log("Navigating to /katalog...");
  await page.goto("https://indopack-cup-store.vercel.app/katalog", { waitUntil: "domcontentloaded" });
  await page.waitForTimeout(2000);

  // Click on the first product card detail button
  const detailBtn = await page.$("button:has-text('Detail')");
  if (detailBtn) {
    console.log("Clicking Detail button on first product...");
    await detailBtn.click();
    await page.waitForTimeout(1500);

    const bodyText = await page.textContent("body");
    const hasBackBtn = bodyText.includes("Kembali ke Katalog Kemasan");
    const hasAddons = bodyText.includes("Add ons:");
    const hasStraws = bodyText.includes("Straws");
    const hasUploadDesign = bodyText.includes("Upload your design:");
    
    console.log("Detail view loaded successfully:", { hasBackBtn, hasAddons, hasStraws, hasUploadDesign });

    // Test clicking lid variant "TUTUP DOME LID PP"
    const domeLidBtn = await page.$("button:has-text('TUTUP DOME LID PP')");
    if (domeLidBtn) {
      console.log("Clicking TUTUP DOME LID PP...");
      await domeLidBtn.click();
      await page.waitForTimeout(500);
    }

    await page.screenshot({ path: "scripts/test_detail_verified.png" });
  }

  await browser.close();
}

testDetailInteraction().catch(console.error);
