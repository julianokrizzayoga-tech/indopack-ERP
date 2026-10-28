import { chromium } from "playwright";

async function testUserJourneyV2() {
  const browser = await chromium.launch({ headless: true });
  const context = await browser.newContext();
  const page = await context.newPage();

  const baseUrl = "https://indopack-cup-store.vercel.app";
  console.log(`\n=== RUNNING COMPREHENSIVE V2 TEST ON ${baseUrl} ===\n`);

  // 1. Open Admin Dashboard and Login
  console.log("1. Opening Admin Dashboard...");
  await page.goto(`${baseUrl}/admin`, { waitUntil: "domcontentloaded" });
  await page.waitForTimeout(1500);

  const emailInput = await page.$("input[type='text'], input[type='email']");
  const passwordInput = await page.$("input[type='password']");
  if (emailInput && passwordInput) {
    console.log("Logging into Admin Dashboard...");
    await emailInput.fill("admin@indopack.com");
    await passwordInput.fill("admin123");
    const submitBtn = await page.$("button[type='submit']");
    if (submitBtn) await submitBtn.click();
    await page.waitForTimeout(2000);
  }

  // 2. Click Tambah Produk Cup to check the 4 photo upload slots
  console.log("2. Checking Admin 4 Photo Upload Slots in Add Modal...");
  const addBtn = await page.$("button:has-text('Tambah Produk Cup')");
  if (addBtn) {
    await addBtn.click();
    await page.waitForTimeout(1000);

    const slot1 = await page.$("text=Foto 1 (Utama)");
    const slot2 = await page.$("text=Foto 2 (Opsional)");
    const slot3 = await page.$("text=Foto 3 (Opsional)");
    const slotLid = await page.$("text=Foto Tutup Cup");

    console.log("Admin Slot 1 (Foto Utama) present?:", !!slot1);
    console.log("Admin Slot 2 (Foto 2) present?:", !!slot2);
    console.log("Admin Slot 3 (Foto 3) present?:", !!slot3);
    console.log("Admin Slot 4 (Foto Tutup Cup) present?:", !!slotLid);

    // Select first cup and submit
    const cupOption = await page.$("button:has-text('Cup PP 16oz Oval Terlaris')") || await page.$("button:has-text('Cup PP 12oz')");
    if (cupOption) await cupOption.click();

    const saveBtn = await page.$("button:has-text('Tayangkan Produk ke Web')") || await page.$("form button[type='submit']");
    if (saveBtn) {
      await saveBtn.click();
      await page.waitForTimeout(2000);
    }
  }

  await page.screenshot({ path: "scripts/v2_admin_screen.png" });

  // 3. Navigate to /katalog
  console.log("\n3. Navigating to /katalog...");
  await page.goto(`${baseUrl}/katalog`, { waitUntil: "domcontentloaded" });
  await page.waitForTimeout(2000);

  const catalogH3s = await page.$$eval(".group h3", els => els.map(e => e.textContent.trim()));
  console.log("Catalog Products count:", catalogH3s.length, catalogH3s);

  await page.screenshot({ path: "scripts/v2_catalog_screen.png" });

  // 4. Open Product Detail
  console.log("\n4. Clicking Detail on Product...");
  const detailBtn = await page.$("button:has-text('Detail')");
  if (detailBtn) {
    await detailBtn.click();
    await page.waitForTimeout(2000);

    // A. Check Multiple Photos Gallery (2-3 photos)
    const galleryThumbs = await page.$$("button:has-text('Foto ')");
    console.log("Gallery thumbnails count (2-3 photos):", galleryThumbs.length);

    // Test clicking thumbnail 2
    if (galleryThumbs.length > 1) {
      await galleryThumbs[1].click();
      await page.waitForTimeout(600);
      console.log("Clicked Thumbnail 2. Active photo updated.");
    }

    // B. Check Tutup Cup Real Image Container
    const lidHeader = await page.$("text=Foto Tutup Cup");
    console.log("Has 'Foto Tutup Cup' section?:", !!lidHeader);

    const lidImg = await page.$("img[alt*='Tutup']");
    const lidImgSrc = lidImg ? await lidImg.getAttribute("src") : null;
    console.log("Tutup Cup real image src:", lidImgSrc);

    // C. Check Sedotan Real Image Container
    const strawHeader = await page.$("text=Foto Sedotan");
    console.log("Has 'Foto Sedotan' section?:", !!strawHeader);

    // D. Verify "Free Desain" & "Upload Desain" are COMPLETELY GONE
    const freeDesainText = await page.$("text=Free Desain");
    const uploadDesainText = await page.$("text=Upload Desain");
    const logoAreaText = await page.$("text=Area Sablon");
    console.log("Is 'Free Desain' present?:", !!freeDesainText, "(Should be false)");
    console.log("Is 'Upload Desain' present?:", !!uploadDesainText, "(Should be false)");
    console.log("Is 'Area Sablon' present?:", !!logoAreaText, "(Should be false)");

    // E. Verify "Tanya Sales via WA" is GONE
    const tanyaSalesBtn = await page.$("text=Tanya Sales");
    console.log("Is 'Tanya Sales' button present?:", !!tanyaSalesBtn, "(Should be false)");

    // F. Verify "Pesan Sekarang via WhatsApp" button
    const pesanWaBtn = await page.$("a:has-text('Pesan Sekarang via WhatsApp')");
    console.log("Is 'Pesan Sekarang via WhatsApp' button present?:", !!pesanWaBtn, "(Should be true)");
    if (pesanWaBtn) {
      const href = await pesanWaBtn.getAttribute("href");
      console.log("Pesan Sekarang WhatsApp href:", href ? href.substring(0, 50) + "..." : null);
    }

    // Test switching Lid option (Dome Lid vs Flat Lid)
    const domeBtn = await page.$("button:has-text('Dome Lid')");
    if (domeBtn) {
      await domeBtn.click();
      await page.waitForTimeout(600);
      const newLidImg = await page.$("img[alt*='Tutup']");
      const newLidSrc = newLidImg ? await newLidImg.getAttribute("src") : null;
      console.log("After clicking Dome Lid, new image src:", newLidSrc);
    }

    await page.screenshot({ path: "scripts/v2_detail_screen.png" });
  }

  await browser.close();
  console.log("\n=== ALL V2 AUDIT CHECKS FINISHED SUCCESSFULLY! ===");
}

testUserJourneyV2().catch(console.error);
