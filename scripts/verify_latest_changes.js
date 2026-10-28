import { chromium } from "playwright";

async function verifyLatest() {
  const browser = await chromium.launch({ headless: true });
  const context = await browser.newContext();
  const page = await context.newPage();

  const baseUrl = "https://indopack-cup-store.vercel.app";
  console.log(`\n=== VERIFYING INDOPACK SYSTEM AT ${baseUrl} ===\n`);

  // 1. Check Admin Dashboard
  console.log("1. Navigating to Admin Dashboard...");
  await page.goto(`${baseUrl}/admin`, { waitUntil: "domcontentloaded" });
  await page.waitForTimeout(2000);

  // Check login
  const emailInput = await page.$("input[type='text'], input[type='email']");
  const passwordInput = await page.$("input[type='password']");
  if (emailInput && passwordInput) {
    console.log("Logging into Admin Dashboard...");
    await emailInput.fill("admin@indopack.com");
    await passwordInput.fill("admin123");
    const submitBtn = await page.$("button[type='submit']");
    if (submitBtn) await submitBtn.click();
    await page.waitForTimeout(2500);
  }

  const adminH3s = await page.$$eval("h3", els => els.map(e => e.textContent.trim()));
  console.log("Admin Headings:", adminH3s);
  await page.screenshot({ path: "scripts/audit_admin_current.png" });

  // 2. Check /katalog
  console.log("\n2. Checking /katalog...");
  await page.goto(`${baseUrl}/katalog`, { waitUntil: "domcontentloaded" });
  await page.waitForTimeout(2500);

  const catalogProducts = await page.$$eval(".group h3", els => els.map(e => e.textContent.trim()));
  console.log("Catalog Products found:", catalogProducts);

  // Check if any price is displayed
  const priceElements = await page.$$eval("span, p, div", els => 
    els.filter(e => /Rp\s*\d+/i.test(e.textContent.trim())).map(e => e.textContent.trim())
  );
  console.log("Any price occurrences found on /katalog?:", priceElements.length > 0 ? priceElements.slice(0, 5) : "None (Clean!)");

  await page.screenshot({ path: "scripts/audit_catalog_current.png" });

  // 3. Check Detail Page
  console.log("\n3. Testing Product Detail Page...");
  const detailBtn = await page.$("button:has-text('Detail')");
  if (detailBtn) {
    await detailBtn.click();
    await page.waitForTimeout(2000);

    // Verify container
    const aspectContainer = await page.$(".aspect-\\[4\\/3\\]");
    console.log("Has aspect-[4/3] image container?:", !!aspectContainer);

    const fullBleedImg = await page.$(".aspect-\\[4\\/3\\] img.object-cover");
    console.log("Image has object-cover (full bleed auto-fit)?:", !!fullBleedImg);

    // Verify lid & straw cards under cup image
    const lidCard = await page.$("text=Tutup Cup");
    const strawCard = await page.$("text=Sedotan");
    console.log("Has visual Tutup Card under cup image?:", !!lidCard);
    console.log("Has visual Sedotan Card under cup image?:", !!strawCard);

    // Verify black box is GONE
    const blackBox = await page.$(".bg-slate-900");
    console.log("Is dark/black container (.bg-slate-900) present?:", !!blackBox);

    // Verify prices are GONE in detail page
    const detailPriceEls = await page.$$eval("span, p, h1, div", els => 
      els.filter(e => /Rp\s*\d+/i.test(e.textContent.trim())).map(e => e.textContent.trim())
    );
    console.log("Any price occurrences found on detail page?:", detailPriceEls.length > 0 ? detailPriceEls : "None (Clean!)");

    await page.screenshot({ path: "scripts/audit_detail_current.png" });
  }

  // 4. Check Homepage #katalog
  console.log("\n4. Checking Homepage #katalog...");
  await page.goto(`${baseUrl}/#katalog`, { waitUntil: "domcontentloaded" });
  await page.waitForTimeout(2000);

  const homeCards = await page.$$eval("#katalog .group h3", els => els.map(e => e.textContent.trim()));
  console.log("Homepage #katalog products count:", homeCards.length, homeCards);

  const homePriceEls = await page.$$eval("#katalog span, #katalog p", els => 
    els.filter(e => /Rp\s*\d+/i.test(e.textContent.trim())).map(e => e.textContent.trim())
  );
  console.log("Any price occurrences found on homepage #katalog?:", homePriceEls.length > 0 ? homePriceEls : "None (Clean!)");

  await page.screenshot({ path: "scripts/audit_homepage_current.png" });

  await browser.close();
  console.log("\n=== AUDIT COMPLETED SUCCESSFULLY ===");
}

verifyLatest().catch(console.error);
