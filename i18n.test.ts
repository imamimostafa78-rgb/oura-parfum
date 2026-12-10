import { test } from "node:test";
import assert from "node:assert/strict";
import { ar, fr } from "../src/lib/i18n/dictionaries.ts";
import { parseLang, dirOf, otherLang } from "../src/lib/i18n/index.ts";

test("mêmes clés en arabe et français, aucune valeur vide", () => {
  assert.deepEqual(Object.keys(ar).sort(), Object.keys(fr).sort());
  for (const d of [ar, fr]) for (const v of Object.values(d)) assert.ok(String(v).trim().length > 0);
});
test("langue choisie par le client, arabe par défaut", () => {
  assert.equal(parseLang(undefined), "ar");
  assert.equal(parseLang("fr"), "fr");
  assert.equal(parseLang("xx"), "ar");
  assert.equal(dirOf("ar"), "rtl");
  assert.equal(dirOf("fr"), "ltr");
  assert.equal(otherLang("ar"), "fr");
});
