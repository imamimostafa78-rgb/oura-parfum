import { test } from "node:test";
import assert from "node:assert/strict";
import { computePrice, DEFAULT_PRICING } from "../src/lib/pricing.ts";

test("table de prix officielle", () => {
  const expected: Record<number, number> = { 4: 199, 5: 249, 6: 299, 7: 349, 8: 399 };
  for (const [n, p] of Object.entries(expected)) {
    assert.equal(computePrice(Number(n)).total, p);
  }
});
test("sans plafond", () => assert.equal(computePrice(20).total, 199 + 16 * 50));
test("refuse moins de 4", () => {
  for (const n of [0, 1, 2, 3, -1, 4.5]) assert.throws(() => computePrice(n));
});
test("prix modifiables", () => {
  const s = { ...DEFAULT_PRICING, basePrice: 220, extraPrice: 40 };
  assert.equal(computePrice(6, s).total, 300);
});
