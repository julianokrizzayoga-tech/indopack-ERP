import { test, expect } from '@playwright/test';
import path from 'path';

test.describe('UI Symmetry & Anti-Slop Audit - Desain Sablon & Spesifikasi Operator', () => {
  test.beforeEach(async ({ page }) => {
    const filePath = path.resolve(__dirname, '../audit-fixture.html');
    await page.goto(`file://${filePath}`);
  });

  test('Card 1: Desain Sablon header has perfect vertical symmetry and no overflow', async ({ page }) => {
    const row = page.locator('#row-sablon');
    const leftContainer = page.locator('#row-sablon .left-container');
    const badge = page.locator('#badge-operator');

    await expect(row).toBeVisible();
    await expect(badge).toBeVisible();

    const rowBox = await row.boundingBox();
    const leftBox = await leftContainer.boundingBox();
    const badgeBox = await badge.boundingBox();

    expect(rowBox).not.toBeNull();
    expect(leftBox).not.toBeNull();
    expect(badgeBox).not.toBeNull();

    // 1. Verify Horizontal Containment (Zero Overflows)
    expect(leftBox!.x).toBeGreaterThanOrEqual(rowBox!.x);
    expect(badgeBox!.x + badgeBox!.width).toBeLessThanOrEqual(rowBox!.x + rowBox!.width + 1);

    // 2. Verify Vertical Alignment Symmetry (Center alignment within 2px tolerance)
    const rowCenterY = rowBox!.y + rowBox!.height / 2;
    const badgeCenterY = badgeBox!.y + badgeBox!.height / 2;
    expect(Math.abs(rowCenterY - badgeCenterY)).toBeLessThanOrEqual(2);

    // 3. Verify Badge Internal Padding Symmetry (Computed Styles)
    const padding = await badge.evaluate((el) => {
      const style = window.getComputedStyle(el);
      return {
        top: parseFloat(style.paddingTop),
        bottom: parseFloat(style.paddingBottom),
        left: parseFloat(style.paddingLeft),
        right: parseFloat(style.paddingRight),
      };
    });

    expect(padding.top).toBe(padding.bottom);
    expect(padding.left).toBe(padding.right);
    expect(padding.left).toBe(padding.top * 2); // Strict 2:1 symmetric horizontal:vertical ratio
  });

  test('Card 2: Bukti Hasil Produksi header has matching symmetry and token radius', async ({ page }) => {
    const row = page.locator('#row-produksi');
    const badge = page.locator('#badge-verified');

    await expect(row).toBeVisible();
    await expect(badge).toBeVisible();

    const rowBox = await row.boundingBox();
    const badgeBox = await badge.boundingBox();

    const rowCenterY = rowBox!.y + rowBox!.height / 2;
    const badgeCenterY = badgeBox!.y + badgeBox!.height / 2;
    expect(Math.abs(rowCenterY - badgeCenterY)).toBeLessThanOrEqual(2);

    const radius = await badge.evaluate((el) => parseFloat(window.getComputedStyle(el).borderRadius));
    expect(radius).toBe(6); // StitchRadius.chipLg = 6px
  });

  test('Card Corner Radius adheres strictly to Cockpit Density Level 7 (12px)', async ({ page }) => {
    const cards = page.locator('.card');
    const count = await cards.count();
    expect(count).toBe(3);

    for (let i = 0; i < count; i++) {
      const card = cards.nth(i);
      const borderRadius = await card.evaluate((el) => parseFloat(window.getComputedStyle(el).borderRadius));
      expect(borderRadius).toBe(12); // StitchRadius.card = 12px
    }
  });

  test('Text readability and contrast of SPESIFIKASI OPERATOR badge', async ({ page }) => {
    const badge = page.locator('#badge-operator');
    await expect(badge).toHaveText('SPESIFIKASI OPERATOR');

    const styles = await badge.evaluate((el) => {
      const s = window.getComputedStyle(el);
      return {
        fontWeight: s.fontWeight,
        fontSize: s.fontSize,
        letterSpacing: s.letterSpacing,
      };
    });

    expect(parseInt(styles.fontWeight)).toBeGreaterThanOrEqual(700);
    expect(styles.fontSize).toBe('9px');
    expect(styles.letterSpacing).toBe('0.5px');
  });
});
