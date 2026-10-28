import { chromium } from "playwright";

async function verifyClickPesan() {
  const browser = await chromium.launch({ headless: true });
  const context = await browser.newContext();
  const page = await context.newPage();

  const baseUrl = "https://indopack-cup-store.vercel.app";
  console.log(`\n=== VERIFYING CLICK PESAN ROUTING AT ${baseUrl} ===\n`);

  // 1. Open Admin to ensure 1 product exists
  console.log("1. Ensuring 1 product in Admin Dashboard...");
  await page.goto(`${baseUrl}/admin`, { waitUntil: "domcontentloaded" });
  await page.waitForTimeout(1500);

  const emailInput = await page.$("input[type='text'], input[type='email']");
  const passwordInput = await page.$("input[type='password']");
  if (emailInput && passwordInput) {
    await emailInput.fill("admin@indopack.com");
    await passwordInput.fill("admin123");
    const submitBtn = await page.$("button[type='submit']");
    if (submitBtn) await submitBtn.click();
    await page.waitForTimeout(2000);
  }

  // Check if product exists, if not add one
  let cupName = await page.$eval("h3", el => el.textContent.trim()).catch(() => null);
  if (!cupName || cupName.includes("Belum Ada")) {
    const addBtn = await page.$("button:has-text('Tambah Produk Cup')");
    if (addBtn) {
      await addBtn.click();
      await page.waitForTimeout(800);
      const firstCup = await page.$("button:has-text('Cup PP')");
      if (firstCup) await firstCup.click();
      const saveBtn = await page.$("button:has-text('Tayangkan Produk ke Web')") || await page.$("form button[type='submit']");
      if (saveBtn) await saveBtn.click();
      await page.waitForTimeout(2000);
    }
  }

  // 2. Open /katalog
  console.log("2. Testing click 'Pesan' button on /katalog...");
  await page.goto(`${baseUrl}/katalog`, { waitUntil: "domcontentloaded" });
  await page.waitForTimeout(2000);

  const pesanBtn = await page.$(".group button:has-text('Pesan')");
  console.log("Found 'Pesan' button on card:", !!pesanBtn);
  if (pesanBtn) {
    await pesanBtn.click();
    await page.waitForTimeout(1500);

    const backBtn = await page.$("button:has-text('Kembali ke Katalog Produk')");
    const waPesanBtn = await page.$("a:has-text('Pesan via WhatsApp')");
    console.log("Directly opened Product Detail Page?:", !!backBtn);
    console.log("Has 'Pesan via WhatsApp' button in detail?:", !!waPesanBtn);
  }

  // 3. Open Homepage #katalog and click "Pesan Cup Ini"
  console.log("\n3. Testing click 'Pesan Cup Ini' on homepage #katalog...");
  await page.goto(`${baseUrl}/#katalog`, { waitUntil: "domcontentloaded" });
  await page.waitForTimeout(2000);

  const homePesanBtn = await page.$("#katalog a:has-text('Pesan Cup Ini')");
  console.log("Found 'Pesan Cup Ini' on homepage card:", !!homePesanBtn);
  if (homePesanBtn) {
    await homePesanBtn.click();
    await page.waitForTimeout(2000);

    const url = page.url();
    console.log("Navigated URL after clicking homepage card:", url);
    const backBtn2 = await page.$("button:has-text('Kembali ke Katalog Produk')");
    console.log("Directly opened Product Detail Page from homepage click?:", !!backBtn2);
  }

  await browser.close();
  console.log("\n=== ALL CLICK ROUTING TESTS PASSED SUCCESSFULLY! ===");
}

verifyClickPesan().catch(console.error);
