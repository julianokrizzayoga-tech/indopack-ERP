import { chromium } from "playwright";

async function findFailedUrls() {
  const browser = await chromium.launch({ headless: true });
  const page = await browser.newPage();

  page.on("requestfailed", (req) => {
    console.log(`[REQUEST FAILED] ${req.method()} ${req.url()} - ${req.failure()?.errorText}`);
  });

  console.log("Navigating to /admin...");
  await page.goto("https://indopack-cup-store.vercel.app/admin", { waitUntil: "domcontentloaded" });
  await page.waitForTimeout(2000);

  console.log("Navigating to /katalog...");
  await page.goto("https://indopack-cup-store.vercel.app/katalog", { waitUntil: "domcontentloaded" });
  await page.waitForTimeout(2000);

  console.log("Navigating to /...");
  await page.goto("https://indopack-cup-store.vercel.app/", { waitUntil: "domcontentloaded" });
  await page.waitForTimeout(2000);

  await browser.close();
}

findFailedUrls().catch(console.error);
