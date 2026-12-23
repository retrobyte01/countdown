import assert from "node:assert/strict"
import fs from "node:fs"
import vm from "node:vm"

const source = fs.readFileSync(new URL("../Model.js", import.meta.url), "utf8")
  .replace(/^\.pragma library\s*/, "")

const context = vm.createContext({ Date, Math, Number, String, Array, JSON, isNaN, isFinite })
vm.runInContext(source, context, { filename: "Model.js" })

const {
  MAX_ITEMS,
  pad2,
  sanitizeTitle,
  sanitizeForSharedText,
  isSafeId,
  parseDateParts,
  parseTimeParts,
  buildTargetIso,
  parseTargetIso,
  computeCountdown,
  computeProgress,
  formatCompactLabel,
  msUntilNextMinute,
  addDaysPreset,
  nextNewYearPreset,
  evaluateItems,
  pickFeaturedItem,
  parseStateJson,
  serializeState,
  upsertItem,
  removeItem
} = context

const plain = (value) => value === null || typeof value !== "object" ? value : JSON.parse(JSON.stringify(value))

assert.equal(pad2(0), "00")
assert.equal(pad2(7), "07")
assert.equal(pad2(42), "42")

// Markup & ID security
assert.equal(
  sanitizeForSharedText('<img src="https://example.invalid/x"> Launch & Ship\n\tNow'),
  "&lt;img src=\"https://example.invalid/x\"&gt; Launch &amp; Ship Now"
)
assert.equal(sanitizeTitle("  Hello\u0000World  "), "Hello World")
assert.equal(sanitizeTitle("a".repeat(120)).length, 60)
assert.equal(isSafeId("cd-123_abc"), true)
assert.equal(isSafeId("../etc/passwd"), false)
assert.equal(isSafeId("__proto__"), true) // safe string, never used as object key
assert.equal(isSafeId(""), false)
assert.equal(isSafeId("a".repeat(41)), false)

// Date/time validation including leap years and year cap
assert.deepEqual(plain(parseDateParts("2024-02-29")), { year: 2024, month: 2, day: 29 })
assert.equal(parseDateParts("2026-02-29"), null)
assert.equal(parseDateParts("2026-13-01"), null)
assert.equal(parseDateParts("2500-01-01"), null)
assert.equal(parseDateParts("not-a-date"), null)
assert.deepEqual(plain(parseTimeParts("")), { hour: 0, minute: 0 })
assert.deepEqual(plain(parseTimeParts("9:05")), { hour: 9, minute: 5 })
assert.equal(parseTimeParts("24:00"), null)
assert.equal(parseTimeParts("12:60"), null)

assert.deepEqual(plain(buildTargetIso("2027-01-01", "00:00")), { ok: true, error: "", iso: "2027-01-01T00:00" })
assert.deepEqual(plain(buildTargetIso("2027-01-01", "")), { ok: true, error: "", iso: "2027-01-01T00:00" })
assert.equal(buildTargetIso("2027-02-30", "10:00").error, "invalidDate")
assert.equal(buildTargetIso("2027-02-20", "99:00").error, "invalidTime")

// Countdown math & minute alignment
const base = new Date(2026, 11, 23, 21, 0, 0, 0).getTime()
const cDays = computeCountdown("2026-12-26T22:30", base)
assert.equal(cDays.days, 3)
assert.equal(cDays.hours, 1)
assert.equal(cDays.minutes, 30)
assert.equal(formatCompactLabel(cDays), "3d")

const cSubMin = computeCountdown("2026-12-23T21:00", base - 45000)
assert.equal(formatCompactLabel(cSubMin), "<1m")

const cNow = computeCountdown("2026-12-23T21:00", base)
assert.equal(cNow.isNow, true)
assert.equal(formatCompactLabel(cNow), "0m")

const cPast = computeCountdown("2026-12-21T21:00", base)
assert.equal(cPast.isPast, true)
assert.equal(cPast.nightsRemaining, -2)
assert.equal(formatCompactLabel(cPast), "-2d")

// Calendar nights remaining (Dec 23 21:00 -> Dec 30 09:00 = 7 nights, Dec 24 = 1 night, same day = 0)
const cSevenNights = computeCountdown("2026-12-30T09:00", base)
assert.equal(cSevenNights.days, 6)
assert.equal(cSevenNights.nightsRemaining, 7)
assert.equal(computeCountdown("2026-12-24T09:00", base).nightsRemaining, 1)
assert.equal(computeCountdown("2026-12-23T23:30", base).nightsRemaining, 0)

assert.equal(msUntilNextMinute(base + 15000), 45050)
assert.equal(msUntilNextMinute(base + 59500), 60000)

// Progress math
assert.equal(computeProgress(0, base + 1000, base), null)
assert.equal(computeProgress(base - 1000, base + 1000, base), 0.5)
assert.equal(computeProgress(base, base + 1000, base - 500), 0)
assert.equal(computeProgress(base - 1000, base, base + 500), 1)

// Presets
assert.deepEqual(plain(addDaysPreset(base, 1)), { key: "d1", dateText: "2026-12-24", timeText: "21:00" })
assert.deepEqual(plain(addDaysPreset(base, 7)), { key: "d7", dateText: "2026-12-30", timeText: "21:00" })
assert.deepEqual(plain(nextNewYearPreset(base)), { key: "newYear", dateText: "2027-01-01", timeText: "00:00" })

// v1 -> v2 backward-compatible migration
const migrated = parseStateJson(JSON.stringify({ version: 1, title: "1", targetIso: "2026-12-30T09:00" }))
assert.equal(migrated.ok, true)
assert.equal(migrated.items.length, 1)
assert.equal(migrated.items[0].title, "1")
assert.equal(migrated.items[0].targetIso, "2026-12-30T09:00")
assert.equal(migrated.pinnedId, migrated.items[0].id)

// Multi-item upsert / edit / remove / sort / featured selection
let list = []
const r1 = upsertItem(list, { title: "New Year", targetIso: "2027-01-01T00:00" }, base)
assert.equal(r1.ok, true)
list = r1.items

const r2 = upsertItem(list, { title: "Past Event", targetIso: "2026-12-20T09:00" }, base)
list = r2.items

const r3 = upsertItem(list, { title: "Soon Trip", targetIso: "2026-12-25T10:00" }, base)
list = r3.items

const evaluated = evaluateItems(list, base)
assert.equal(evaluated.length, 3)
assert.equal(evaluated[0].title, "Soon Trip")
assert.equal(evaluated[1].title, "New Year")
assert.equal(evaluated[2].title, "Past Event")

assert.equal(pickFeaturedItem(evaluated, r1.id).title, "New Year")
assert.equal(pickFeaturedItem(evaluated, "missing-id").title, "Soon Trip")

// Editing only the title preserves createdMs
const editedTitle = upsertItem(list, { id: r3.id, title: "Tokyo Trip", targetIso: "2026-12-25T10:00" }, base + 5000)
assert.equal(editedTitle.ok, true)
assert.equal(editedTitle.items.find((x) => x.id === r3.id).createdMs, base)

// Editing target resets createdMs
const editedTarget = upsertItem(editedTitle.items, { id: r3.id, title: "Tokyo Trip", targetIso: "2026-12-28T10:00" }, base + 9000)
assert.equal(editedTarget.items.find((x) => x.id === r3.id).createdMs, base + 9000)

// Remove item
const afterRemove = removeItem(editedTarget.items, r1.id)
assert.equal(afterRemove.length, 2)

// v2 serialization round-trip
const saved = serializeState(editedTarget.items, r1.id)
const reloaded = parseStateJson(saved)
assert.equal(reloaded.ok, true)
assert.equal(reloaded.items.length, 3)
assert.equal(reloaded.pinnedId, r1.id)

// Security bounds: oversized, malformed, too many items, invalid id
assert.equal(parseStateJson("x".repeat(20000)).ok, false)
assert.equal(parseStateJson("{").ok, false)
assert.equal(parseStateJson("[]").ok, false)
const tooMany = Array.from({ length: MAX_ITEMS + 1 }, (_, idx) => ({ id: "c" + idx, title: "T", targetIso: "2027-01-01T00:00" }))
assert.equal(parseStateJson(JSON.stringify({ version: 2, items: tooMany })).ok, false)

let full = []
for (let i = 0; i < MAX_ITEMS; i++) {
  const res = upsertItem(full, { title: "Item " + i, targetIso: "2027-01-01T00:00" }, base + i)
  assert.equal(res.ok, true)
  full = res.items
}
assert.equal(upsertItem(full, { title: "Overflow", targetIso: "2027-01-01T00:00" }, base + 100).error, "limitReached")

// Duplicate / unsafe IDs normalized safely on load
const dupes = parseStateJson(JSON.stringify({
  version: 2,
  pinnedId: "bad/id",
  items: [
    { id: "same", title: "A", targetIso: "2027-01-01T00:00" },
    { id: "same", title: "B", targetIso: "2027-01-02T00:00" },
    { id: "../x", title: "C", targetIso: "2027-01-03T00:00" }
  ]
}))
assert.equal(dupes.ok, true)
assert.equal(new Set(dupes.items.map((x) => x.id)).size, 3)
assert.equal(parseTargetIso("2027-01-01T00:00").iso, "2027-01-01T00:00")

console.log("All Model.js tests passed.")
