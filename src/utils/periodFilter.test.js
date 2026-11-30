import test from "node:test";
import assert from "node:assert/strict";
import { getTodayIso, isTodayDate, matchPeriodDate, toIsoDateStr } from "./periodFilter.js";

test("periodFilter parses ISO, dd/mm/yyyy and epoch timestamps", () => {
  assert.equal(toIsoDateStr("2026-11-26T08:15:00Z"), "2026-11-26");
  assert.equal(toIsoDateStr("26/11/2026"), "2026-11-26");
  const epoch = new Date(2026, 10, 26, 14, 0, 0).getTime();
  assert.equal(toIsoDateStr(epoch), "2026-11-26");
});

test("periodFilter matches today, yesterday, 7days, month and custom ranges accurately", () => {
  const refNow = new Date(2026, 10, 26, 12, 0, 0); // 2026-11-26
  assert.equal(getTodayIso(refNow), "2026-11-26");
  assert.equal(isTodayDate("2026-11-26", refNow), true);
  assert.equal(isTodayDate("2026-11-25", refNow), false);

  assert.equal(matchPeriodDate("2026-11-26", "today", "", "", refNow), true);
  assert.equal(matchPeriodDate("2026-11-25", "today", "", "", refNow), false);

  assert.equal(matchPeriodDate("2026-11-25", "yesterday", "", "", refNow), true);
  assert.equal(matchPeriodDate("2026-11-26", "yesterday", "", "", refNow), false);

  assert.equal(matchPeriodDate("2026-11-20", "7days", "", "", refNow), true);
  assert.equal(matchPeriodDate("2026-11-19", "7days", "", "", refNow), false);

  assert.equal(matchPeriodDate("2026-11-01", "month", "", "", refNow), true);
  assert.equal(matchPeriodDate("2026-10-31", "month", "", "", refNow), false);

  assert.equal(matchPeriodDate("2026-11-10", "custom", "2026-11-05", "2026-11-12", refNow), true);
  assert.equal(matchPeriodDate("2026-11-15", "custom", "2026-11-05", "2026-11-12", refNow), false);
});
