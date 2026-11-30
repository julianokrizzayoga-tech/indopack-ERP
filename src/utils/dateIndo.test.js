import test from "node:test";
import assert from "node:assert/strict";
import { fmtDateDmy, fmtDateIndo, normalizeToIsoDate, parseDmyToIso } from "./dateIndo.js";

test("fmtDateDmy & fmtDateIndo format ISO YYYY-MM-DD ke urutan Indonesia DD-MM-YYYY dan 27 Nov 2026", () => {
  assert.equal(fmtDateDmy("2026-11-27"), "27-11-2026");
  assert.equal(fmtDateDmy("2026-11-23T13:05:00Z"), "23-11-2026");
  assert.equal(fmtDateIndo("2026-11-27"), "27 Nov 2026");
  assert.equal(fmtDateIndo("2026-08-05", true), "05 Agustus 2026");
  assert.equal(fmtDateIndo(""), "-");
});

test("parseDmyToIso & normalizeToIsoDate mengonversi DD-MM-YYYY/DD/MM/YYYY ke ISO dan menolak tanggal invalid", () => {
  assert.equal(parseDmyToIso("27-11-2026"), "2026-11-27");
  assert.equal(parseDmyToIso("23/11/2026"), "2026-11-23");
  assert.equal(parseDmyToIso("27112026"), "2026-11-27");
  assert.equal(parseDmyToIso("31-02-2026"), "");
  assert.equal(normalizeToIsoDate("27-11-2026"), "2026-11-27");
  assert.equal(normalizeToIsoDate("2026-11-27"), "2026-11-27");
});
