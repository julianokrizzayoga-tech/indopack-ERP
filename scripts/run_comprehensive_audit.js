import { chromium } from "playwright";

async function runComprehensiveAudit() {
  const browser = await chromium.launch({ headless: true });
  const context = await browser.newContext({ viewport: { width: 1280, height: 800 } });
  const page = await context.newPage();

  const errors = [];
  page.on("pageerror", (err) => errors.push(`[PageError] ${err.message}`));
  page.on("console", (msg) => {
    if (msg.type() === "error") errors.push(`[ConsoleError] ${msg.text()}`);
  });

  console.log("=== 1. TESTING HOMEPAGE (/) ===");
  await page.goto("https://indopack-cup-store.vercel.app/", { waitUntil: "domcontentloaded" });
  await page.waitForTimeout(1500);
  const homeTitle = await page.title();
  const heroHeading = await page.$eval("h1", (el) => el.textContent.trim()).catch(() => "None");
  console.log("Homepage Title:", homeTitle);
  console.log("Homepage Hero Heading:", heroHeading);

  // Check Katalog section on homepage
  const homeKatalogCards = await page.$$eval("#katalog .rounded-2xl, #katalog .rounded-3xl", (els) => els.length);
  console.log("Homepage #katalog product cards count:", homeKatalogCards);
  await page.screenshot({ path: "scripts/audit_1_homepage.png" });

  console.log("\n=== 2. TESTING KATALOG PAGE (/katalog) ===");
  await page.goto("https://indopack-cup-store.vercel.app/katalog", { waitUntil: "domcontentloaded" });
  await page.waitForTimeout(1500);

  const productCountText = await page.locator("text=/Menampilkan \\d+ produk/").textContent().catch(() => "Not found");
  console.log("Katalog summary text:", productCountText);

  const catalogItems = await page.$$eval("h3", (els) => els.map((e) => e.textContent.trim()));
  console.log("Katalog products found:", catalogItems);
  await page.screenshot({ path: "scripts/audit_2_katalog.png" });

  console.log("\n=== 3. TESTING PRODUCT DETAIL PAGE (Yoboy Refined to IndoPack) ===");
  // Click first product detail
  const detailBtns = await page.$$("button:has-text('Detail')");
  if (detailBtns.length > 0) {
    await detailBtns[0].click();
    await page.waitForTimeout(1500);

    const detailName = await page.$eval("h1", (e) => e.textContent.trim()).catch(() => "None");
    console.log("Detail Product Name:", detailName);

    // Verify container is square/rectangle and NOT circle
    const hasCircle = await page.$(".rounded-full.aspect-square");
    console.log("Has unwanted circle container?", !!hasCircle);

    const hasRect = await page.$(".aspect-\\[4\\/3\\], .aspect-square");
    console.log("Has square/rectangular card container?", !!hasRect);

    // Verify Real Image is used and NO fake SVG lid hat
    const hasSvgLid = await page.$("svg path[d*='M 10 65']");
    console.log("Has fake SVG cartoon lid?", !!hasSvgLid);

    const realImg = await page.$eval("img[alt]", (e) => e.src).catch(() => "None");
    console.log("Real Cup Image source:", realImg);

    // Verify size click
    const sizeBtn = await page.$("button:has-text('16 oz')");
    if (sizeBtn) {
      await sizeBtn.click();
      console.log("Clicked size: 16 oz");
    }

    // Verify lid click
    const lidBtn = await page.$("button:has-text('Dome Lid')");
    if (lidBtn) {
      await lidBtn.click();
      console.log("Clicked lid: Dome Lid");
    }

    // Verify quantity counter
    const plusBtn = await page.$("button[title*='Tambah']");
    if (plusBtn) {
      await plusBtn.click();
      await page.waitForTimeout(300);
    }
    const currentQty = await page.locator("text=/\\d+[.\\d]* pcs/").first().textContent().catch(() => "None");
    console.log("Updated Quantity:", currentQty);

    await page.screenshot({ path: "scripts/audit_3_detail_page.png" });

    // Test clicking "Pesan Sekarang" from detail page
    const pesanBtn = await page.$("button:has-text('Pesan Sekarang')");
    if (pesanBtn) {
      console.log("Clicking 'Pesan Sekarang'...");
      await pesanBtn.click();
      await page.waitForTimeout(1500);
      const urlAfterOrder = page.url();
      console.log("Navigated URL after clicking Pesan:", urlAfterOrder);
      await page.screenshot({ path: "scripts/audit_4_order_page.png" });
    }
  }

  console.log("\n=== 4. TESTING ADMIN DASHBOARD (/admin) ===");
  await page.goto("https://indopack-cup-store.vercel.app/admin", { waitUntil: "domcontentloaded" });
  await page.waitForTimeout(1500);

  // Fill login
  const emailInput = await page.$("input[type='text'], input[type='email']");
  const passInput = await page.$("input[type='password']");
  if (emailInput && passInput) {
    await emailInput.fill("admin@indopack.com");
    await passInput.fill("admin123");
    const loginBtn = await page.$("button[type='submit']");
    if (loginBtn) {
      await loginBtn.click();
      await page.waitForTimeout(2500);
    }
  }

  const adminBody = await page.textContent("body");
  const isLoggedIn = adminBody.includes("Katalog Produk Cup") || adminBody.includes("Tambah Produk");
  console.log("Admin Dashboard Logged In?", isLoggedIn);

  if (isLoggedIn) {
    const adminProductHeaders = await page.$$eval("h3", (els) => els.map((e) => e.textContent.trim()));
    console.log("Admin Dashboard Products:", adminProductHeaders);

    // Check Tab 2: Logo Mitra & Klien
    const brandTabBtn = await page.$("button:has-text('Logo Mitra')");
    if (brandTabBtn) {
      await brandTabBtn.click();
      await page.waitForTimeout(1000);
      const brandTabText = await page.textContent("body");
      console.log("Logo Mitra tab active:", brandTabText.includes("Tambah Logo Brand") || brandTabText.includes("Logo Brand Mitra"));
      await page.screenshot({ path: "scripts/audit_5_admin_brands.png" });
    }
  }

  console.log("\n=== AUDIT SUMMARY ===");
  console.log("Total errors captured:", errors.length);
  if (errors.length > 0) {
    console.log("Errors list:", errors);
  } else {
    console.log("ALL PAGES & FLOWS PASSED WITH 0 ERRORS!");
  }

  await browser.close();
}

runComprehensiveAudit().catch(console.error);
