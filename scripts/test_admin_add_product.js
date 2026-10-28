import { chromium } from "playwright";

async function testAdminAdd() {
  const browser = await chromium.launch({ headless: true });
  const context = await browser.newContext();
  const page = await context.newPage();

  console.log("Navigating to /admin...");
  await page.goto("https://indopack-cup-store.vercel.app/admin", { waitUntil: "domcontentloaded" });
  await page.waitForTimeout(2000);

  // Fill email and password
  const emailInput = await page.$("input[type='text'], input[type='email']");
  const passwordInput = await page.$("input[type='password']");

  if (emailInput && passwordInput) {
    console.log("Filling admin credentials...");
    await emailInput.fill("admin@indopack.com");
    await passwordInput.fill("admin123");
    
    // Look for submit button
    const submitBtn = await page.$("button[type='submit']");
    if (submitBtn) {
      console.log("Clicking login submit...");
      await submitBtn.click();
      await page.waitForTimeout(2500);
    }
  }

  // Check if we are in admin dashboard
  let bodyText = await page.textContent("body");
  let inDashboard = bodyText.includes("Admin IndoPack") || bodyText.includes("Tambah Produk");
  console.log("In Dashboard after login?", inDashboard);

  if (inDashboard) {
    // Click "Tambah Produk" button
    const addBtn = await page.$("button:has-text('Tambah Produk')");
    if (addBtn) {
      console.log("Clicking 'Tambah Produk' button...");
      await addBtn.click();
      await page.waitForTimeout(1000);

      // Select first cup if needed, then click "Simpan & Tayangkan di Toko"
      const saveBtn = await page.$("button:has-text('Simpan & Tayangkan di Toko')");
      if (saveBtn) {
        console.log("Clicking 'Simpan & Tayangkan di Toko'...");
        await saveBtn.click();
        await page.waitForTimeout(1500);
      }
    }

    // Check localStorage
    const stored = await page.evaluate(() => localStorage.getItem("indopack_custom_products"));
    console.log("Stored products count in localStorage:", stored ? JSON.parse(stored).length : 0);

    // Now go to /katalog in the SAME browser context
    console.log("Navigating to /katalog in same context...");
    await page.goto("https://indopack-cup-store.vercel.app/katalog", { waitUntil: "domcontentloaded" });
    await page.waitForTimeout(2000);
    const countText = await page.locator("text=/Menampilkan \\d+ produk/").textContent().catch(() => "Not found");
    console.log("Katalog count in same context:", countText);
    
    const cardHeadings = await page.$$eval("h3", (els) => els.map((e) => e.textContent.trim()));
    console.log("Card headings on /katalog:", cardHeadings);
    await page.screenshot({ path: "scripts/test_catalog_after_add.png" });
  } else {
    console.log("Login failed or error displayed:");
    const errEl = await page.$(".text-red-700, .bg-red-50");
    if (errEl) console.log(await errEl.textContent());
    await page.screenshot({ path: "scripts/test_login_failed.png" });
  }

  await browser.close();
}

testAdminAdd().catch(console.error);
