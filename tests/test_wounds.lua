-- Run from the addon root: lua tests/test_wounds.lua
local db
local ns = {
  GetDB = function() return db end,
}
assert(loadfile("GrosOrteil_Wounds.lua"))("GrosOrteil", ns)
local Wounds = ns.Wounds
local function reset()
  db = { state = { hp = 42 } }
end

local function eq(actual, expected)
  assert(actual == expected, tostring(actual) .. " ~= " .. tostring(expected))
end
local function statusCheck(actual)
  eq(#actual, 2)
  eq(actual[1], "bleeding")
  eq(actual[2], "scarred")
end

reset()
eq(#Wounds.List(), 0)
eq(db.rpWounds, nil)
eq(Wounds.Add(11, "Note", "", "benign", {}), nil)
eq(Wounds.Add(1, " ", "", "benign", {}), nil)
eq(Wounds.Add(1, "Note", "", "other", {}), nil)
eq(Wounds.Add(1, "Note", string.rep("x", Wounds.MAX_TEXT_BYTES + 1), "benign", {}), nil)
eq(Wounds.Add(1, "Note", "", "benign", { [2] = "scarred" }), nil)
eq(Wounds.Add(1, "Note", "", "benign", { "invalid" }), nil)
eq(Wounds.Add(1, string.rep("x", Wounds.MAX_TITLE_BYTES + 1), "", "benign", {}), nil)
eq(Wounds.Add(1, "Deux\nlignes", "", "benign", {}), nil)
eq(db.rpWounds, nil)

local text = "  Blessure : côté gauche.\nCicatrice é|   "
local statuses = { "scarred", "bleeding", "bleeding" }
local one = Wounds.Add(3, "  Contusion  ", text, "moderate", statuses)
eq(one, 1)
eq(db.state.hp, 42)
statuses[1] = "burn"
local snapshot = Wounds.List()
eq(snapshot[1].region, 3)
eq(snapshot[1].title, "Contusion")
eq(snapshot[1].description, text)
statusCheck(snapshot[1].statuses)
snapshot[1].statuses[2] = "burn"
snapshot[1].description = "changed"
statusCheck(Wounds.List()[1].statuses)
eq(Wounds.List()[1].description, text)
assert(Wounds.Update(one, 2, "Updated", "", "critical", {}))
eq(Wounds.List()[1].id, one)
eq(Wounds.List()[1].region, 2)
eq(Wounds.List()[1].title, "Updated")
eq(Wounds.List()[1].description, "")
eq(Wounds.Update(one, 2, "Updated", "", "critical", { "bad" }), nil)
assert(Wounds.Remove(one))
eq(Wounds.Remove(one), nil)
eq(Wounds.Add(3, "Another note", nil, "unknown", {}), 2)
local saved = db
db = {}
eq(#Wounds.List(), 0)
eq(Wounds.Add(3, "Other character", "", "unknown", {}), 1)
db = saved
assert(loadfile("GrosOrteil_Wounds.lua"))("GrosOrteil", ns)
Wounds = ns.Wounds
eq(Wounds.List()[1].title, "Another note")
eq(Wounds.List()[1].description, "")
eq(Wounds.List()[1].id, 2)

-- Previous builds can keep their notes even when an old import ledger is present.
local before = Wounds.List()[1]
db.rpWounds.imported = { opaqueLegacyKey = 1 }
eq(Wounds.List()[1].description, before.description)
assert(Wounds.Add(1, "New local note", "", "unknown", {}))
eq(db.rpWounds.imported.opaqueLegacyKey, 1)
eq(Wounds.ImportActiveFleshWound, nil)

-- Legacy text remains byte-for-byte, even if its inferred title is truncated.
local legacyText = string.rep("x", 92) .. "é tail\nDeuxième ligne"
local legacy = { id = 1, region = 4, text = legacyText, severity = "severe", statuses = {} }
db.rpWounds = { version = 1, entries = {legacy}, nextId = 2 }
local loaded = Wounds.List()[1]
eq(loaded.title, string.rep("x", 92) .. "...")
eq(loaded.description, legacyText)
eq(db.rpWounds.entries[1], legacy)
eq(legacy.title, nil)
assert(Wounds.Update(1, 4, "Fracture", legacyText, "severe", {}))
eq(Wounds.List()[1].id, 1)
eq(Wounds.List()[1].description, legacyText)

local future = { version = 99, entries = { "untouched" } }
db.rpWounds = future
eq(Wounds.Add(1, "Note", "", "unknown", {}), nil)
eq(db.rpWounds, future)
eq(db.rpWounds.entries[1], "untouched")
print("Wound note CRUD and isolated SavedVariables passed.")
