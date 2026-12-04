local _, ns = ...

-- Local RP notes are deliberately separate from Core.state, combat undo and comms.
local Wounds = {}
ns.Wounds = Wounds

local VERSION = 1
local MAX_ID = 9007199254740991
local MAX_TEXT = 4096
local SEVERITIES = { "none", "unknown", "benign", "moderate", "severe", "critical", "deadly" }
local STATUSES = { "none", "bandaged", "bleeding", "broken_bone", "burn", "scarred", "poisoned", "infected" }
local function copyArray(source)
  local result = {}
  for i = 1, #source do result[i] = source[i] end
  return result
end
Wounds.SEVERITIES = copyArray(SEVERITIES)
Wounds.STATUSES = copyArray(STATUSES)
Wounds.MAX_TEXT_BYTES = MAX_TEXT

local severityRank, statusRank = {}, {}
for i, token in ipairs(SEVERITIES) do severityRank[token] = i end
for i, token in ipairs(STATUSES) do statusRank[token] = i end

local function whole(value, max)
  return type(value) == "number" and value >= 1 and value <= max and value == math.floor(value)
end

local function denseLength(value)
  if type(value) ~= "table" then return nil end
  local length, seen = #value, 0
  for key in pairs(value) do
    if not whole(key, length) then return nil end
    seen = seen + 1
  end
  return seen == length and length or nil
end

local function normalize(region, text, severity, statuses)
  if not whole(region, 10) or type(text) ~= "string" or #text > MAX_TEXT
      or not text:find("%S") or type(severity) ~= "string" or not severityRank[severity] then
    return nil
  end
  local selected, length = {}, denseLength(statuses)
  if not length then return nil end
  for i = 1, length do
    local token = statuses[i]
    if type(token) ~= "string" or not statusRank[token] then return nil end
    selected[token] = true
  end
  local normalized = {}
  for _, token in ipairs(STATUSES) do
    if selected[token] then normalized[#normalized + 1] = token end
  end
  return { region = region, text = text, severity = severity, statuses = normalized }
end

-- Read without installing defaults. An unsupported or damaged store is never overwritten.
local function getStore()
  local db = type(ns.GetDB) == "function" and ns.GetDB()
  if type(db) ~= "table" then return nil, nil end
  local store = db.rpWounds
  if store ~= nil and (type(store) ~= "table" or store.version ~= VERSION
      or type(store.entries) ~= "table" or type(store.imported) ~= "table"
      or not whole(store.nextId, MAX_ID)) then
    return nil, nil
  end
  return store, db
end

local function newStore(db)
  local store = { version = VERSION, entries = {}, nextId = 1, imported = {} }
  db.rpWounds = store
  return store
end

function Wounds.List()
  local store = getStore()
  local result = {}
  if not store then return result end
  for _, entry in ipairs(store.entries) do
    if type(entry) == "table" and whole(entry.id, MAX_ID) then
      local copy = normalize(entry.region, entry.text, entry.severity, entry.statuses)
      if copy then
        copy.id = entry.id
        result[#result + 1] = copy
      end
    end
  end
  return result
end

local function append(store, entry)
  entry.id = store.nextId
  store.nextId = entry.id + 1
  store.entries[#store.entries + 1] = entry
  return entry.id
end

function Wounds.Add(region, text, severity, statuses)
  local entry = normalize(region, text, severity, statuses)
  if not entry then return nil end
  local store, db = getStore()
  if not db or (store and store.nextId == MAX_ID) then return nil end
  return append(store or newStore(db), entry)
end

local function find(id)
  if not whole(id, MAX_ID) then return nil end
  local store = getStore()
  if not store then return nil end
  for i, entry in ipairs(store.entries) do
    if type(entry) == "table" and entry.id == id then return store, i end
  end
end

function Wounds.Update(id, region, text, severity, statuses)
  local replacement = normalize(region, text, severity, statuses)
  local store, i = find(id)
  if not replacement or not store then return nil end
  replacement.id = id
  store.entries[i] = replacement
  return true
end

function Wounds.Remove(id)
  local store, i = find(id)
  if not store then return nil end
  table.remove(store.entries, i)
  return true
end

local function legacyActiveNotes()
  local isLoaded = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
  local saved = rawget(_G, "FleshWoundData")
  if type(isLoaded) ~= "function" or not isLoaded("FleshWound") or type(saved) ~= "table" then
    return nil, "legacy_unavailable"
  end
  local name, realm = UnitName("player"), GetRealmName()
  if type(name) ~= "string" or name == "" or type(realm) ~= "string" or realm == ""
      or type(saved.charProfiles) ~= "table" or type(saved.profiles) ~= "table" then
    return nil, "legacy_no_profile"
  end
  local assignment = saved.charProfiles[name .. "-" .. realm]
  local profile = type(assignment) == "string" and saved.profiles[assignment]
  if type(profile) ~= "table" then return nil, "legacy_no_profile" end
  if type(profile.woundData) ~= "table" then return nil, "legacy_invalid" end
  return profile.woundData
end

local function readLegacyNote(region, note)
  if type(note) ~= "table" then return nil end
  local id = note.severityID
  if id == nil then id = 1 end -- legacy renderer treats missing severity as None
  if not whole(id, #SEVERITIES) then return nil end
  local statuses = {}
  if note.statusIDs ~= nil then
    local length = denseLength(note.statusIDs)
    if not length then return nil end
    for i = 1, length do
      local statusID = note.statusIDs[i]
      if not whole(statusID, #STATUSES) then return nil end
      statuses[i] = STATUSES[statusID]
    end
  end
  return normalize(region, note.text, SEVERITIES[id], statuses)
end

local function contentKey(entry)
  -- Text comes last; the separators before it belong only to fixed tokens.
  return entry.region .. ":" .. entry.severity .. ":" .. table.concat(entry.statuses, ",") .. ":" .. entry.text
end

--- Explicit one-way copy. Track occurrences (not row indices or profile name),
--- so deliberately duplicated legacy notes are preserved and renames/reordering
--- don't duplicate imports. The ledger also avoids resurrecting deleted GO notes.
function Wounds.ImportActiveFleshWound()
  local notesByRegion, err = legacyActiveNotes()
  if not notesByRegion then return nil, err end
  local store, db = getStore()
  if not db then return nil, "storage_unavailable" end
  local pending, occurrences = {}, {}
  for region in pairs(notesByRegion) do
    if not whole(region, 10) then return nil, "legacy_invalid" end
  end
  for region = 1, 10 do
    local notes = notesByRegion[region]
    if notes ~= nil then
      local length = denseLength(notes)
      if not length then return nil, "legacy_invalid" end
      for i = 1, length do
        local entry = readLegacyNote(region, notes[i])
        if not entry then return nil, "legacy_invalid" end
        local key = contentKey(entry)
        local ordinal = (occurrences[key] or 0) + 1
        occurrences[key] = ordinal
        local previous = store and store.imported[key]
        if not whole(previous, MAX_ID) or ordinal > previous then
          pending[#pending + 1] = entry
        end
      end
    end
  end
  if #pending == 0 then return 0 end
  local firstID = store and store.nextId or 1
  if #pending > MAX_ID - firstID then return nil, "storage_unavailable" end
  store = store or newStore(db)
  for _, entry in ipairs(pending) do
    append(store, entry)
    local key = contentKey(entry)
    store.imported[key] = occurrences[key]
  end
  return #pending
end
