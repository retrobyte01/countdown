.pragma library

var MAX_STATE_BYTES = 16384
var MAX_ITEMS = 25
var MAX_TITLE_LENGTH = 60
var MAX_ID_LENGTH = 40
var MAX_TIMESTAMP_MS = 4102444800000 // 2100-01-01T00:00:00Z
var SAFE_ID_RE = /^[A-Za-z0-9_-]{1,40}$/

function pad2(n) {
  var value = Math.floor(Math.abs(Number(n) || 0))
  return value < 10 ? "0" + String(value) : String(value)
}

function stripControlChars(value) {
  return String(value === undefined || value === null ? "" : value)
    .replace(/[\u0000-\u001f\u007f]+/g, " ")
    .replace(/\s+/g, " ")
    .trim()
}

function sanitizeTitle(value) {
  var cleaned = stripControlChars(value)
  if (cleaned.length > MAX_TITLE_LENGTH) {
    cleaned = cleaned.slice(0, MAX_TITLE_LENGTH).trim()
  }
  return cleaned
}

// Neutralize markup-shaped text before forwarding dynamic strings to
// Omarchy-owned components (such as bar tooltips) whose Text format
// the plugin cannot set directly.
function sanitizeForSharedText(value) {
  return stripControlChars(value)
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
}

function isSafeId(value) {
  return typeof value === "string" && SAFE_ID_RE.test(value)
}

function generateId(existingItems, nowMs) {
  var base = "cd-" + String(Math.floor(typeof nowMs === "number" && isFinite(nowMs) ? nowMs : Date.now()))
  var suffix = 0
  while (suffix < 1000) {
    var candidate = suffix === 0 ? base : base + "-" + String(suffix)
    var taken = false
    if (Array.isArray(existingItems)) {
      for (var i = 0; i < existingItems.length; i++) {
        if (existingItems[i] && existingItems[i].id === candidate) {
          taken = true
          break
        }
      }
    }
    if (!taken && candidate.length <= MAX_ID_LENGTH) return candidate
    suffix++
  }
  return "cd-" + String(Math.floor(Math.random() * 1e9))
}

function isLeapYear(year) {
  return (year % 4 === 0 && year % 100 !== 0) || year % 400 === 0
}

function daysInMonth(year, month) {
  if (month === 2) return isLeapYear(year) ? 29 : 28
  if (month === 4 || month === 6 || month === 9 || month === 11) return 30
  return 31
}

function parseDateParts(dateStr) {
  var raw = String(dateStr || "").trim()
  var match = /^(\d{4})-(\d{2})-(\d{2})$/.exec(raw)
  if (!match) return null

  var year = Number(match[1])
  var month = Number(match[2])
  var day = Number(match[3])
  if (year < 1970 || year > 2099) return null
  if (month < 1 || month > 12) return null
  if (day < 1 || day > daysInMonth(year, month)) return null

  return { year: year, month: month, day: day }
}

function parseTimeParts(timeStr) {
  var raw = String(timeStr === undefined || timeStr === null ? "" : timeStr).trim()
  if (raw === "") return { hour: 0, minute: 0 }

  var match = /^(\d{1,2}):(\d{2})$/.exec(raw)
  if (!match) return null

  var hour = Number(match[1])
  var minute = Number(match[2])
  if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null

  return { hour: hour, minute: minute }
}

function buildTargetIso(dateStr, timeStr) {
  var dateParts = parseDateParts(dateStr)
  if (!dateParts) return { ok: false, error: "invalidDate", iso: "" }

  var timeParts = parseTimeParts(timeStr)
  if (!timeParts) return { ok: false, error: "invalidTime", iso: "" }

  var iso = String(dateParts.year) + "-" + pad2(dateParts.month) + "-" + pad2(dateParts.day)
    + "T" + pad2(timeParts.hour) + ":" + pad2(timeParts.minute)
  return { ok: true, error: "", iso: iso }
}

function parseTargetIso(isoStr) {
  var raw = String(isoStr || "").trim()
  if (raw === "") return null

  var match = /^(\d{4}-\d{2}-\d{2})(?:[T ](\d{1,2}:\d{2}))?(?::\d{2})?$/.exec(raw)
  if (!match) return null

  var dateParts = parseDateParts(match[1])
  var timeParts = parseTimeParts(match[2] || "00:00")
  if (!dateParts || !timeParts) return null

  var dt = new Date(dateParts.year, dateParts.month - 1, dateParts.day, timeParts.hour, timeParts.minute, 0, 0)
  if (isNaN(dt.getTime())) return null

  return {
    date: dt,
    ms: dt.getTime(),
    dateText: String(dateParts.year) + "-" + pad2(dateParts.month) + "-" + pad2(dateParts.day),
    timeText: pad2(timeParts.hour) + ":" + pad2(timeParts.minute),
    iso: String(dateParts.year) + "-" + pad2(dateParts.month) + "-" + pad2(dateParts.day)
      + "T" + pad2(timeParts.hour) + ":" + pad2(timeParts.minute)
  }
}

// Calendar-night difference between local `nowMs` and `targetDate`.
// Uses local midnight and Math.round so DST transitions (23h/25h days) never skew the count.
function computeNightsRemaining(targetDate, nowMs) {
  if (!targetDate || isNaN(targetDate.getTime())) return 0
  var current = new Date(typeof nowMs === "number" && isFinite(nowMs) ? nowMs : Date.now())
  var todayMidnight = new Date(current.getFullYear(), current.getMonth(), current.getDate()).getTime()
  var targetMidnight = new Date(targetDate.getFullYear(), targetDate.getMonth(), targetDate.getDate()).getTime()
  return Math.round((targetMidnight - todayMidnight) / 86400000)
}

function computeCountdown(isoStr, nowMs) {
  var parsed = parseTargetIso(isoStr)
  if (!parsed) {
    return {
      hasTarget: false,
      isPast: false,
      isNow: false,
      totalSeconds: 0,
      days: 0,
      hours: 0,
      minutes: 0,
      seconds: 0,
      nightsRemaining: 0,
      targetDate: null,
      targetMs: 0,
      dateText: "",
      timeText: "",
      iso: ""
    }
  }

  var current = typeof nowMs === "number" && isFinite(nowMs) ? nowMs : Date.now()
  var diffMs = parsed.ms - current
  var isPast = diffMs <= -60000
  var isNow = diffMs > -60000 && diffMs < 1000
  var absSeconds = isNow ? 0 : Math.floor(Math.abs(diffMs) / 1000)

  var days = Math.floor(absSeconds / 86400)
  var remAfterDays = absSeconds % 86400
  var hours = Math.floor(remAfterDays / 3600)
  var remAfterHours = remAfterDays % 3600
  var minutes = Math.floor(remAfterHours / 60)
  var seconds = remAfterHours % 60
  var nightsRemaining = computeNightsRemaining(parsed.date, current)

  return {
    hasTarget: true,
    isPast: isPast,
    isNow: isNow,
    totalSeconds: absSeconds,
    days: days,
    hours: hours,
    minutes: minutes,
    seconds: seconds,
    nightsRemaining: nightsRemaining,
    targetDate: parsed.date,
    targetMs: parsed.ms,
    dateText: parsed.dateText,
    timeText: parsed.timeText,
    iso: parsed.iso
  }
}

function computeProgress(createdMs, targetMs, nowMs) {
  var start = Number(createdMs)
  var end = Number(targetMs)
  var current = typeof nowMs === "number" && isFinite(nowMs) ? nowMs : Date.now()
  if (!isFinite(start) || !isFinite(end) || start <= 0 || end <= start) return null
  if (current <= start) return 0
  if (current >= end) return 1
  return (current - start) / (end - start)
}

function formatCompactLabel(countdown) {
  if (!countdown || !countdown.hasTarget) return ""
  if (countdown.isNow) return "0m"

  var prefix = countdown.isPast ? "-" : ""
  if (countdown.days > 0) return prefix + String(countdown.days) + "d"
  if (countdown.hours > 0) return prefix + String(countdown.hours) + "h"
  if (countdown.minutes > 0) return prefix + String(countdown.minutes) + "m"
  return countdown.isPast ? "-<1m" : "<1m"
}

function msUntilNextMinute(nowMs) {
  var current = typeof nowMs === "number" && isFinite(nowMs) ? nowMs : Date.now()
  var rem = 60000 - (Math.floor(current) % 60000)
  return rem < 1000 ? 60000 : rem + 50
}

function addDaysPreset(nowMs, offsetDays) {
  var base = new Date(typeof nowMs === "number" && isFinite(nowMs) ? nowMs : Date.now())
  base.setSeconds(0, 0)
  base.setDate(base.getDate() + Math.floor(Number(offsetDays) || 0))
  return {
    key: "d" + String(Math.floor(Number(offsetDays) || 0)),
    dateText: String(base.getFullYear()) + "-" + pad2(base.getMonth() + 1) + "-" + pad2(base.getDate()),
    timeText: pad2(base.getHours()) + ":" + pad2(base.getMinutes())
  }
}

function nextNewYearPreset(nowMs) {
  var base = new Date(typeof nowMs === "number" && isFinite(nowMs) ? nowMs : Date.now())
  return {
    key: "newYear",
    dateText: String(base.getFullYear() + 1) + "-01-01",
    timeText: "00:00"
  }
}

function normalizeCreatedMs(value) {
  var num = Number(value)
  if (!isFinite(num) || num <= 0 || num > MAX_TIMESTAMP_MS) return 0
  return Math.floor(num)
}

// Single-pass evaluation and sorting:
// upcoming soonest first -> due now -> most recently elapsed.
function evaluateItems(items, nowMs) {
  if (!Array.isArray(items) || items.length === 0) return []
  var out = []
  for (var i = 0; i < items.length && out.length < MAX_ITEMS; i++) {
    var entry = items[i]
    if (!entry || typeof entry !== "object") continue
    var c = computeCountdown(entry.targetIso, nowMs)
    if (!c.hasTarget) continue
    var created = normalizeCreatedMs(entry.createdMs)
    out.push({
      id: entry.id,
      title: sanitizeTitle(entry.title),
      targetIso: c.iso,
      createdMs: created,
      countdown: c,
      compactLabel: formatCompactLabel(c),
      progress: computeProgress(created, c.targetMs, nowMs)
    })
  }
  out.sort(function(a, b) {
    var aUpcoming = !a.countdown.isPast && !a.countdown.isNow
    var bUpcoming = !b.countdown.isPast && !b.countdown.isNow
    if (aUpcoming !== bUpcoming) return aUpcoming ? -1 : 1
    if (aUpcoming) return a.countdown.targetMs - b.countdown.targetMs
    if (a.countdown.isNow !== b.countdown.isNow) return a.countdown.isNow ? -1 : 1
    return b.countdown.targetMs - a.countdown.targetMs
  })
  return out
}

function pickFeaturedItem(evaluated, pinnedId) {
  if (!Array.isArray(evaluated) || evaluated.length === 0) return null
  if (isSafeId(pinnedId)) {
    for (var i = 0; i < evaluated.length; i++) {
      if (evaluated[i].id === pinnedId) return evaluated[i]
    }
  }
  return evaluated[0]
}

function hasId(list, id) {
  for (var i = 0; i < list.length; i++) {
    if (list[i].id === id) return true
  }
  return false
}

function normalizeItem(raw, existingList, fallbackIndex) {
  if (!raw || typeof raw !== "object" || Array.isArray(raw)) return null
  if (typeof raw.targetIso !== "string") return null
  var parsedIso = parseTargetIso(raw.targetIso)
  if (!parsedIso) return null

  var id = isSafeId(raw.id) && !hasId(existingList, raw.id)
    ? raw.id
    : "cd-" + String(fallbackIndex)
  var suffix = 1
  while (hasId(existingList, id) && suffix < 1000) {
    id = "cd-" + String(fallbackIndex) + "-" + String(suffix)
    suffix++
  }

  return {
    id: id,
    title: typeof raw.title === "string" ? sanitizeTitle(raw.title) : "",
    targetIso: parsedIso.iso,
    createdMs: normalizeCreatedMs(raw.createdMs)
  }
}

function parseStateJson(rawText) {
  var text = String(rawText === undefined || rawText === null ? "" : rawText)
  if (text.length > MAX_STATE_BYTES) {
    return { ok: false, error: "oversized", pinnedId: "", items: [] }
  }
  if (text.trim() === "") {
    return { ok: true, error: "", pinnedId: "", items: [] }
  }

  var parsed
  try {
    parsed = JSON.parse(text)
  } catch (err) {
    return { ok: false, error: "invalidJson", pinnedId: "", items: [] }
  }

  if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
    return { ok: false, error: "invalidShape", pinnedId: "", items: [] }
  }

  // v2 multi-countdown schema
  if (Array.isArray(parsed.items)) {
    if (parsed.items.length > MAX_ITEMS) {
      return { ok: false, error: "tooManyItems", pinnedId: "", items: [] }
    }
    var items = []
    for (var i = 0; i < parsed.items.length; i++) {
      var normalized = normalizeItem(parsed.items[i], items, i + 1)
      if (!normalized) {
        return { ok: false, error: "invalidItem", pinnedId: "", items: [] }
      }
      items.push(normalized)
    }
    var pinnedId = isSafeId(parsed.pinnedId) && hasId(items, parsed.pinnedId)
      ? parsed.pinnedId
      : (items.length > 0 ? items[0].id : "")
    return { ok: true, error: "", pinnedId: pinnedId, items: items }
  }

  // v1 single-countdown backward-compatible migration
  var rawIso = typeof parsed.targetIso === "string" ? parsed.targetIso : ""
  if (rawIso === "") {
    return { ok: true, error: "", pinnedId: "", items: [] }
  }
  var parsedIso = parseTargetIso(rawIso)
  if (!parsedIso) {
    return { ok: false, error: "invalidTarget", pinnedId: "", items: [] }
  }
  var migrated = {
    id: "cd-1",
    title: typeof parsed.title === "string" ? sanitizeTitle(parsed.title) : "",
    targetIso: parsedIso.iso,
    createdMs: normalizeCreatedMs(parsed.createdMs)
  }
  return { ok: true, error: "", pinnedId: migrated.id, items: [migrated] }
}

function serializeState(items, pinnedId) {
  var safeItems = []
  if (Array.isArray(items)) {
    for (var i = 0; i < items.length && safeItems.length < MAX_ITEMS; i++) {
      var normalized = normalizeItem(items[i], safeItems, i + 1)
      if (!normalized) continue
      var entry = {
        id: normalized.id,
        title: normalized.title,
        targetIso: normalized.targetIso
      }
      if (normalized.createdMs > 0) entry.createdMs = normalized.createdMs
      safeItems.push(entry)
    }
  }
  var safePinned = isSafeId(pinnedId) && hasId(safeItems, pinnedId)
    ? pinnedId
    : (safeItems.length > 0 ? safeItems[0].id : "")

  return JSON.stringify({
    version: 2,
    pinnedId: safePinned,
    items: safeItems
  }, null, 2) + "\n"
}

function upsertItem(items, item, nowMs) {
  var list = Array.isArray(items) ? items.slice() : []
  var parsed = parseTargetIso(item && item.targetIso)
  if (!parsed) return { ok: false, error: "invalidTarget", items: list, id: "" }

  var title = sanitizeTitle(item && item.title)
  var stamp = normalizeCreatedMs(nowMs) || Date.now()

  if (item && isSafeId(item.id)) {
    for (var i = 0; i < list.length; i++) {
      if (list[i].id === item.id) {
        var unchangedTarget = list[i].targetIso === parsed.iso
        var nextCreated = unchangedTarget ? normalizeCreatedMs(list[i].createdMs) : stamp
        list[i] = {
          id: item.id,
          title: title,
          targetIso: parsed.iso,
          createdMs: nextCreated
        }
        return { ok: true, error: "", items: list, id: item.id }
      }
    }
  }

  if (list.length >= MAX_ITEMS) {
    return { ok: false, error: "limitReached", items: list, id: "" }
  }

  var newId = generateId(list, stamp)
  list.push({
    id: newId,
    title: title,
    targetIso: parsed.iso,
    createdMs: stamp
  })
  return { ok: true, error: "", items: list, id: newId }
}

function removeItem(items, targetId) {
  var list = []
  if (Array.isArray(items)) {
    for (var i = 0; i < items.length; i++) {
      if (items[i] && items[i].id !== targetId) list.push(items[i])
    }
  }
  return list
}
