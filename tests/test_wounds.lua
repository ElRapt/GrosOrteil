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
eq(Wounds.Add(11, "Note", "benign", {}), nil)
eq(Wounds.Add(1, " ", "benign", {}), nil)
eq(Wounds.Add(1, "Note", "other", {}), nil)
eq(Wounds.Add(1, string.rep("x", Wounds.MAX_TEXT_BYTES + 1), "benign", {}), nil)
eq(Wounds.Add(1, "Note", "benign", { [2] = "scarred" }), nil)
eq(Wounds.Add(1, "Note", "benign", { "invalid" }), nil)
eq(db.rpWounds, nil)

local text = "  Blessure : côté gauche.\nCicatrice é|   "
local statuses = { "scarred", "bleeding", "bleeding" }
local one = Wounds.Add(3, text, "moderate", statuses)
eq(one, 1)
eq(db.state.hp, 42)
statuses[1] = "burn"
local snapshot = Wounds.List()
eq(snapshot[1].region, 3)
eq(snapshot[1].text, text)
statusCheck(snapshot[1].statuses)
snapshot[1].statuses[2] = "burn"
snapshot[1].text = "changed"
statusCheck(Wounds.List()[1].statuses)
eq(Wounds.List()[1].text, text)
assert(Wounds.Update(one, 2, "Updated", "critical", {}))
eq(Wounds.List()[1].id, one)
eq(Wounds.List()[1].region, 2)
eq(Wounds.List()[1].text, "Updated")
eq(Wounds.Update(one, 2, "Updated", "critical", { "bad" }), nil)
assert(Wounds.Remove(one))
eq(Wounds.Remove(one), nil)
eq(Wounds.Add(3, "Another note", "unknown", {}), 2)
local saved = db
db = {}
eq(#Wounds.List(), 0)
eq(Wounds.Add(3, "Other character", "unknown", {}), 1)
db = saved
assert(loadfile("GrosOrteil_Wounds.lua"))("GrosOrteil", ns)
Wounds = ns.Wounds
eq(Wounds.List()[1].text, "Another note")
eq(Wounds.List()[1].id, 2)

-- Previous builds can keep their notes even when an old import ledger is present.
local before = Wounds.List()[1]
db.rpWounds.imported = { opaqueLegacyKey = 1 }
eq(Wounds.List()[1].text, before.text)
assert(Wounds.Add(1, "New local note", "unknown", {}))
eq(db.rpWounds.imported.opaqueLegacyKey, 1)
eq(Wounds.ImportActiveFleshWound, nil)

local future = { version = 99, entries = { "untouched" } }
db.rpWounds = future
eq(Wounds.Add(1, "Note", "unknown", {}), nil)
eq(db.rpWounds, future)
eq(db.rpWounds.entries[1], "untouched")
print("Wound note CRUD and isolated SavedVariables passed.")
