-- Run from the addon root: lua tests/test_wounds.lua
local db, loaded, player, realm
local ns = {
  GetDB = function() return db end,
}
C_AddOns = {
  IsAddOnLoaded = function(name) return name == "FleshWound" and loaded end,
}
UnitName = function(unit) if unit == "player" then return player end end
GetRealmName = function() return realm end
assert(loadfile("GrosOrteil_Wounds.lua"))("GrosOrteil", ns)
local Wounds = ns.Wounds
local function reset()
  db, loaded, player, realm = { state = { hp = 42 } }, true, "Lena", "Royaume A"
  FleshWoundData = nil
end

local function eq(actual, expected)
  assert(actual == expected, tostring(actual) .. " ~= " .. tostring(expected))
end
local function legacy(active)
  return {
    positions = { main = { point = "CENTER" } },
    currentProfile = "Wrong",
    charProfiles = { ["Lena-Royaume A"] = "Active", ["Lena-Royaume B"] = "Wrong" },
    profiles = {
      Active = { woundData = active },
      Wrong = { woundData = { [2] = { { text = "Wrong character", severityID = 7 } } } },
    },
  }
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

reset()
local first = { text = text, severityID = 4, statusIDs = { 6, 3 } }
local duplicate = { text = text, severityID = 4, statusIDs = { 3, 6 } }
local last = { text = "Missing severity/status uses renderer defaults" }
FleshWoundData = legacy({ [3] = { first, duplicate }, [10] = { last } })
assert(Wounds.Add(1, "Existing GO note", "unknown", {}))
eq(Wounds.ImportActiveFleshWound(), 3)
local entries = Wounds.List()
eq(#entries, 4)
eq(entries[1].text, "Existing GO note")
eq(entries[2].region, 3)
eq(entries[2].text, text)
eq(entries[2].severity, "moderate")
statusCheck(entries[2].statuses)
eq(entries[3].text, text)
eq(entries[4].region, 10)
eq(entries[4].severity, "none")
eq(#entries[4].statuses, 0)
eq(first.text, text)
eq(first.statusIDs[1], 6)
eq(duplicate.statusIDs[1], 3)
eq(FleshWoundData.currentProfile, "Wrong")
eq(FleshWoundData.charProfiles["Lena-Royaume B"], "Wrong")
eq(Wounds.ImportActiveFleshWound(), 0)
assert(Wounds.Remove(entries[2].id))
FleshWoundData.profiles.Renamed = FleshWoundData.profiles.Active
FleshWoundData.profiles.Active = nil
FleshWoundData.charProfiles["Lena-Royaume A"] = "Renamed"
local notes = FleshWoundData.profiles.Renamed.woundData[3]
notes[1], notes[2] = notes[2], notes[1]
eq(Wounds.ImportActiveFleshWound(), 0)
eq(#Wounds.List(), 3)
notes[3] = { text = text, severityID = 4, statusIDs = { 6, 3 } }
eq(Wounds.ImportActiveFleshWound(), 1)
eq(#Wounds.List(), 4)
eq(Wounds.ImportActiveFleshWound(), 0)

reset()
local function importError(expected)
  local result, err = Wounds.ImportActiveFleshWound()
  eq(result, nil)
  eq(err, expected)
end
importError("legacy_unavailable")
FleshWoundData = legacy({ [2] = { first }, [10] = { { text = "Bad legacy", severityID = 100 } } })
loaded = false
importError("legacy_unavailable")
eq(db.rpWounds, nil)
loaded = true
realm = "Same player name, different realm"
importError("legacy_no_profile")
realm = "Royaume A"
importError("legacy_invalid")
eq(db.rpWounds, nil)
FleshWoundData.profiles.Active.woundData[10] = nil
eq(Wounds.ImportActiveFleshWound(), 1)
eq(Wounds.List()[1].region, 2)

reset()
FleshWoundData = legacy({})
eq(Wounds.ImportActiveFleshWound(), 0)
eq(db.rpWounds, nil)
local future = { version = 99, entries = { "untouched" } }
db.rpWounds = future
eq(Wounds.Add(1, "Note", "unknown", {}), nil)
importError("storage_unavailable")
eq(db.rpWounds, future)
eq(db.rpWounds.entries[1], "untouched")

print("Wound note CRUD, isolated SavedVariables and native FleshWound migration passed.")
