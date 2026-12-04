local _, ns = ...

-- Local RP notes are deliberately separate from Core.state, combat undo and comms.
local Wounds = {}
ns.Wounds = Wounds

local VERSION = 1
local MAX_ID = 9007199254740991
local MAX_TITLE = 96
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
Wounds.MAX_TITLE_BYTES = MAX_TITLE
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

local function normalize(region, title, description, severity, statuses)
  if type(title) ~= "string" or title:find("[\r\n%c]") then return nil end
  title = title:match("^%s*(.-)%s*$")
  if description == nil then description = "" end
  if not whole(region, 10) or title == "" or #title > MAX_TITLE
      or type(description) ~= "string" or #description > MAX_TEXT
      or type(severity) ~= "string" or not severityRank[severity] then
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
  return { region = region, title = title, description = description, severity = severity, statuses = normalized }
end

-- Read without installing defaults. An unsupported or damaged store is never overwritten.
local function getStore()
  local db = type(ns.GetDB) == "function" and ns.GetDB()
  if type(db) ~= "table" then return nil, nil end
  local store = db.rpWounds
  if store ~= nil and (type(store) ~= "table" or store.version ~= VERSION
      or type(store.entries) ~= "table"
      or not whole(store.nextId, MAX_ID)) then
    return nil, nil
  end
  return store, db
end

local function newStore(db)
  local store = { version = VERSION, entries = {}, nextId = 1 }
  db.rpWounds = store
  return store
end

-- Older entries have one text field. Project a title without rewriting the note.
local function legacyTitle(text)
  local first = text:match("[^\r\n%c]+")
  first = first and first:match("^%s*(.-)%s*$") or ""
  if first == "" then return "Blessure RP" end
  if #first <= MAX_TITLE then return first end
  local index = MAX_TITLE - 2
  while index > 1 and first:byte(index) >= 128 and first:byte(index) < 192 do
    index = index - 1
  end
  return first:sub(1, index - 1):gsub("%s+$", "") .. "..."
end

function Wounds.List()
  local store = getStore()
  local result = {}
  if not store then return result end
  for _, entry in ipairs(store.entries) do
    if type(entry) == "table" and whole(entry.id, MAX_ID) then
      local title, description = entry.title, entry.description
      if title == nil and type(entry.text) == "string" and entry.text:find("%S") then
        title, description = legacyTitle(entry.text), entry.text
      end
      local copy = normalize(entry.region, title, description, entry.severity, entry.statuses)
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

function Wounds.Add(region, title, description, severity, statuses)
  local entry = normalize(region, title, description, severity, statuses)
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

function Wounds.Update(id, region, title, description, severity, statuses)
  local replacement = normalize(region, title, description, severity, statuses)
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
