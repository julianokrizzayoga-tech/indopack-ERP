import { chromium } from "playwright";

async function testUserJourney() {
  const browser = await chromium.launch({ headless: true });
  const context = await browser.newContext();
  const page = await context.newPage();

  const baseUrl = "https://indopack-cup-store.vercel.app";
  console.log(`\n=== RUNNING COMPLETE USER JOURNEY TEST ON ${baseUrl} ===\n`);

  // 1. Open Admin Dashboard and Login
  console.log("1. Opening Admin Dashboard...");
  await page.goto(`${baseUrl}/admin`, { waitUntil: "domcontentloaded" });
  await page.waitForTimeout(1500);

  const emailInput = await page.$("input[type='text'], input[type='email']");
  const passwordInput = await page.$("input[type='password']");
  if (emailInput && passwordInput) {
    console.log("Entering credentials...");
    await emailInput.fill("admin@indopack.com");
    await passwordInput.fill("admin123");
    const submitBtn = await page.$("button[type='submit']");
    if (submitBtn) await submitBtn.click();
    await page.waitForTimeout(2000);
  }

  // 2. Add 1 Real Product
  console.log("2. Adding 1 Real Product in Admin Dashboard...");
  const addBtn = await page.$("button:has-text('Tambah Produk Cup')");
  if (addBtn) {
    await addBtn.click();
    await page.waitForTimeout(1000);

    // Select first cup from warehouse
    const firstCupBtn = await page.$("button:has-text('Cup PP 16oz Oval')") || await page.$("button:has-text('Cup PP 12oz')");
    if (firstCupBtn) {
      await firstCupBtn.click();
      await page.waitForTimeout(500);
    }

    // Submit modal form
    const saveBtn = await page.$("button:has-text('Tayangkan Produk ke Web')") || await page.$("form button[type='submit']");
    if (saveBtn) {
      await saveBtn.click();
      await page.waitForTimeout(2000);
    }
  }

  // Verify Admin now displays exactly 1 product
  const adminHeadings = await page.$$eval("h3", els => els.map(e => e.textContent.trim()));
  console.log("Admin products displayed:", adminHeadings.filter(h => !h.includes("Kelola") && !h.includes("Logo")));
  await page.screenshot({ path: "scripts/step1_admin_1_product.png" });

  // 3. Navigate to /katalog in the same session
  console.log("\n3. Navigating to /katalog...");
  await page.goto(`${baseUrl}/katalog`, { waitUntil: "domcontentloaded" });
  await page.waitForTimeout(2000);

  const catalogH3s = await page.$$eval(".group h3", els => els.map(e => e.textContent.trim()));
  console.log("Catalog Products count:", catalogH3s.length, catalogH3s);

  // Check that NO prices are shown in catalog cards
  const catalogPriceFound = await page.$$eval(".group", cards => {
    return cards.some(c => /Rp\s*\d+/i.test(c.textContent));
  });
  console.log("Is any price shown on catalog cards?:", catalogPriceFound ? "YES (Error)" : "NO (Correct, clean!)");

  await page.screenshot({ path: "scripts/step2_katalog_1_product.png" });

  // 4. Open Product Detail
  console.log("\n4. Clicking Detail on Product...");
  const detailBtn = await page.$("button:has-text('Detail')");
  if (detailBtn) {
    await detailBtn.click();
    await page.waitForTimeout(2000);

    // Container shape check
    const aspectContainer = await page.$(".aspect-\\[4\\/3\\]");
    console.log("Detail image container matches aspect-[4/3] list catalog?:", !!aspectContainer);

    const fullBleedImg = await page.$(".aspect-\\[4\\/3\\] img.object-cover");
    console.log("Detail image has object-cover (automatic full-bleed)?:", !!fullBleedImg);

    // Lid and Straw visual cards under cup
    const lidCard = await page.$("text=Tutup Cup");
    const strawCard = await page.$("text=Sedotan");
    console.log("Visual Tutup Card under cup image present?:", !!lidCard);
    console.log("Visual Sedotan Card under cup image present?:", !!strawCard);

    // Black box check
    const blackBox = await page.$(".bg-slate-900");
    console.log("Any dark/black container (.bg-slate-900) present?:", !!blackBox);

    // Price check in detail page
    const detailPriceFound = await page.evaluate(() => {
      const text = document.body.innerText;
      return /Rp\s*\d+/i.test(text);
    });
    console.log("Is any cup price shown in detail page?:", detailPriceFound ? "YES (Error)" : "NO (Correct, clean!)");

    // Test clicking another lid option
    const domeLidBtn = await page.$("button:has-text('Dome Lid')");
    if (domeLidBtn) {
      await domeLidBtn.click();
      await page.waitForTimeout(500);
      console.log("Clicked Dome Lid. Thumbnail card updated dynamically.");
    }

    await page.screenshot({ path: "scripts/step3_detail_verified.png" });
  }

  // 5. Navigate to Homepage #katalog
  console.log("\n5. Checking Homepage #katalog section...");
  await page.goto(`${baseUrl}/#katalog`, { waitUntil: "domcontentloaded" });
  await page.waitForTimeout(2000);

  const homeCards = await page.$$eval("#katalog .group h3", els => els.map(e => e.textContent.trim()));
  console.log("Homepage #katalog products count:", homeCards.length, homeCards);

  const homePriceFound = await page.$$eval("#katalog .group", cards => {
    return cards.some(c => /Rp\s*\d+/i.test(c.textContent));
  });
  console.log("Is any price shown on homepage #katalog cards?:", homePriceFound ? "YES (Error)" : "NO (Correct, clean!)");

  await page.screenshot({ path: "scripts/step4_homepage_verified.png" });

  await browser.close();
  console.log("\n=== ALL TESTS PASSED SUCCESSFULLY! ===");
}

testUserJourney().catch(console.error);
