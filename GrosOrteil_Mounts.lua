local _, ns = ...
local Mounts = {}
ns.Mounts = Mounts
local Core, Shared = ns.Core, ns.Shared
local selectedID
local riding, ridingID, ridingName
local eventFrame

local function number(value, minimum, fallback)
  if Shared.IsSecret(value) or type(value) ~= "number" or value ~= value
      or math.abs(value) == math.huge then return fallback end
  return math.max(minimum, math.min(1e9, value))
end

local function ensureMount(s, id, name)
  s.mounts = type(s.mounts) == "table" and s.mounts or {}
  local m = type(s.mounts[id]) == "table" and s.mounts[id] or {}
  s.mounts[id] = m
  m.name = type(m.name) == "string" and m.name ~= "" and m.name or name or "Monture"
  m.maxHp = number(m.maxHp, 1, 20)
  m.hp = math.min(m.maxHp, number(m.hp, 0, m.maxHp))
  m.armor = number(m.armor, 0, 0)
  m.dodge = number(m.dodge, 0, 0)
  m.isPet = m.isPet == true
  m.wounds = type(m.wounds) == "table" and m.wounds or {}
  return m
end

function Mounts.EnsureState(s)
  s.mounts = type(s.mounts) == "table" and s.mounts or {}
  -- Opt-in is a per-character preference, not a combat undo mutation. Older
  -- saves retain their sheets but never enroll them automatically.
  s.rpMounts = type(s.rpMounts) == "table" and s.rpMounts or {}
  s.mounted, s.activeMountID = false, nil
  selectedID, riding, ridingID, ridingName = nil, false, nil, nil
end

function Mounts.GetSelectedID() return selectedID end
function Mounts.GetRiding() return riding, ridingID, ridingName end

local function hasSheet(s, id)
  return id ~= nil and type(s.mounts[id]) == "table"
end

function Mounts.GetSelected()
  local s = Core.state
  if not s or not hasSheet(s, selectedID) then return nil end
  local config = ensureMount(s, selectedID)
  return config.isPet and Core.GetPet() or config, config
end

function Mounts.GetActive(s)
  s = s or Core.state
  if not s or not s.mounted then return nil end
  local config = s.activeMountID and type(s.mounts) == "table" and s.mounts[s.activeMountID]
  if type(config) ~= "table" then return nil end
  return config.isPet and s.pet or config, config
end

function Mounts.Select(id)
  local valid = number(id, 0)
  if valid == nil or valid ~= id or id ~= math.floor(id) or not Core.state or not hasSheet(Core.state, id) then
    return false
  end
  selectedID = id
  Core.RefreshMountState()
  return true
end

function Mounts.SelectRiding()
  if not Core.state or not ridingID then return end
  selectedID = hasSheet(Core.state, ridingID) and ridingID or nil
  Core.RefreshMountState()
end

function Mounts.SelectNext(direction)
  local s = Core.state
  if not s then return end
  local ids = {}
  for id, sheet in pairs(s.mounts) do
    if number(id, 0) == id and id == math.floor(id) and type(sheet) == "table" then ids[#ids + 1] = id end
  end
  table.sort(ids)
  if #ids == 0 then return end
  local index = direction > 0 and 0 or 1
  for i, id in ipairs(ids) do if id == selectedID then index = i; break end end
  Mounts.Select(ids[(index - 1 + direction) % #ids + 1])
end

function Mounts.HasSheets()
  local s = Core.state
  if not s then return false end
  for id, sheet in pairs(s.mounts) do
    if number(id, 0) == id and id == math.floor(id) and type(sheet) == "table" then return true end
  end
  return false
end

function Mounts.GetRoleplayTarget()
  local s = Core.state
  local id = selectedID or ridingID
  if not s or not id or id <= 0 then return nil end
  return id, s.rpMounts[id] == true
end

local function updateRoleplayState(s)
  local activeID = ridingID and s.rpMounts[ridingID] == true and hasSheet(s, ridingID) and ridingID or nil
  if s.activeMountID == activeID and s.mounted == (activeID ~= nil) then return false end
  s.activeMountID, s.mounted = activeID, activeID ~= nil
  return true
end

function Mounts.ToggleRoleplay()
  local s = Core.state
  -- Refresh identity immediately before enrolling a live mount. Never reuse
  -- the prior mount ID if WoW cannot positively identify the current one.
  local expectedID = Mounts.GetRoleplayTarget()
  Mounts.Sync()
  local id, enabled = Mounts.GetRoleplayTarget()
  if not s or not id or id ~= expectedID then return false end
  if enabled then
    s.rpMounts[id] = nil
  else
    ensureMount(s, id, id == ridingID and ridingName or nil)
    s.rpMounts[id] = true
    selectedID = id
  end
  updateRoleplayState(s)
  Core.RefreshMountState()
  return true
end

function Mounts.SetPetLink(enabled)
  local _, config = Mounts.GetSelected()
  if not config or config.isPet == not not enabled then return end
  config.isPet = not not enabled
  Core.CommitMountMutation()
end

function Mounts.SetField(field, value, id)
  local m
  if id ~= nil and Core.state then
    local config = Core.state.mounts[id]
    if not config then return false end
    m = config.isPet and Core.GetPet() or config
  else m = Mounts.GetSelected() end
  if not m then return false end
  if field == "name" then
    if type(value) ~= "string" then return false end
    value = value:gsub("^%s+", ""):gsub("%s+$", "")
    if value == "" then return false end
    value = value:sub(1, 120)
  elseif field == "hp" or field == "maxHp" or field == "armor" or field == "dodge" then
    value = number(value, field == "maxHp" and 1 or 0)
    if value == nil then return false end
  else return false end
  if m[field] == value then return true end
  m[field] = value
  m.hp = math.min(m.hp, m.maxHp)
  if field == "hp" or field == "maxHp" then
    m.wounds = { hit25 = m.hp / m.maxHp <= 0.25, hit10 = m.hp / m.maxHp <= 0.10 }
  end
  Core.CommitMountMutation()
  return true
end

-- Physical riding and RP riding are distinct. Missing journal identity
-- (including temporary/quest mounts) never maps onto a generic RP mount.
function Mounts.Sync()
  local s = Core.state
  if not s then return end
  local ok, mounted = pcall(function() return IsMounted and IsMounted() end)
  mounted = ok and not Shared.IsSecret(mounted) and mounted == true
  local id, name
  local journal = C_MountJournal
  if mounted and journal and journal.GetMountIDs and journal.GetMountInfoByID then
    local function active(mountID)
      if mountID == nil or number(mountID, 1) ~= mountID or mountID ~= math.floor(mountID) then return false end
      local success, mountName, _, _, isActive = pcall(journal.GetMountInfoByID, mountID)
      if success and not Shared.IsSecret(isActive) and isActive == true then
        if not Shared.IsSecret(mountName) and type(mountName) == "string" then name = mountName end
        id = mountID
        return true
      end
    end
    if not ridingID or not active(ridingID) then
      local success, ids = pcall(journal.GetMountIDs)
      if success and not Shared.IsSecret(ids) and type(ids) == "table" then
        for _, mountID in ipairs(ids) do
          if active(mountID) then break end
        end
      end
    end
  end
  local changed = riding ~= mounted or ridingID ~= id or ridingName ~= name
  if mounted and (not riding or ridingID ~= id) then
    selectedID = id and s.rpMounts[id] == true and hasSheet(s, id) and id or nil
  end
  riding, ridingID, ridingName = mounted, id, name
  if updateRoleplayState(s) or changed then Core.RefreshMountState() end
end

function Mounts.Initialize()
  if eventFrame then return end
  eventFrame = CreateFrame("Frame")
  for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_MOUNT_DISPLAY_CHANGED", "UNIT_AURA", "NEW_MOUNT_ADDED" }) do
    eventFrame:RegisterEvent(event)
  end
  local pending = false
  eventFrame:SetScript("OnEvent", function(_, event, unit)
    if event == "UNIT_AURA" and unit ~= "player" then return end
    Mounts.Sync()
    -- Journal activity can settle a frame after the mount-display event.
    if not pending and C_Timer and C_Timer.After then
      pending = true
      C_Timer.After(0, function() pending = false; Mounts.Sync() end)
    end
  end)
  Mounts.Sync()
end
