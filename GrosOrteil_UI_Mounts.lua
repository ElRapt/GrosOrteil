local _, ns = ...

function ns.UI_BuildMountsTab(ctx)
  local UI, Mounts, Core = ns.UI, ns.Mounts, ns.Core
  local page = ctx.page
  local scroll = CreateFrame("ScrollFrame", nil, page, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", page, "TOPLEFT", 0, 0)
  scroll:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -20, 0)
  local pane = CreateFrame("Frame", nil, scroll)
  pane:SetSize(400, 450)
  scroll:SetScrollChild(pane)
  scroll:SetScript("OnSizeChanged", function() pane:SetWidth(math.max(380, scroll:GetWidth() - 20)) end)
  local function row(y) return ctx.mkRowAnchor(pane, 380, y) end
  local inputs = {}
  local selectedTint = { r = 0.95, g = 0.62, b = 0.18 }
  local nav = row(-10)
  UI.mountPrevious = ctx.mkButton(nav, "Précédente", 120, 22, 0, 0, function() Mounts.SelectNext(-1) end)
  UI.mountCurrent = ctx.mkButton(nav, "Actuelle", 120, 22, 130, 0, function()
    Mounts.Sync()
    Mounts.SelectRiding()
  end)
  UI.mountNext = ctx.mkButton(nav, "Suivante", 120, 22, 260, 0, function() Mounts.SelectNext(1) end)
  local status = pane:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  status:SetPoint("TOP", pane, "TOP", 0, -44)
  status:SetWidth(380)
  status:SetJustifyH("CENTER")
  ns.Theme.BindColor(status, "SetTextColor", ctx.C.TEXT_DIM, 1)
  UI.mountStatus = status

  local rp = row(-76)
  UI.mountRoleplayToggle = ctx.mkButton(rp, "Activer en RP", 380, 24, 0, 0, Mounts.ToggleRoleplay)
  local sheetRows = {}
  local function sheetRow(y)
    local anchor = row(y - 36)
    sheetRows[#sheetRows + 1] = anchor
    return anchor
  end
  local link = sheetRow(-84)
  UI.mountPetToggle = ctx.mkButton(link, "Utiliser mon familier", 380, 24, 0, 0, function()
    local _, config = Mounts.GetSelected()
    if config then
      for _, key in ipairs({ "name", "hp", "maxHp", "armor", "dodge" }) do inputs[key]:ClearFocus() end
      Mounts.SetPetLink(not config.isPet)
    end
  end)
  local nameRow = sheetRow(-124)
  local nameLabel = ctx.mkLabel(nameRow, "Nom", 0, -2)
  UI.mountNameLabel = nameLabel
  inputs.name = ctx.mkEdit(nameRow, 190, 20, 190, 0, function() Mounts.SetField("name", inputs.name:GetText(), inputs.name._mountID) end)
  inputs.name:SetNumeric(false)
  local hpRow = sheetRow(-156)
  ctx.mkLabel(hpRow, "PV", 0, -2)
  inputs.hp = ctx.mkEdit(hpRow, 110, 20, 80, 0, function() Mounts.SetField("hp", ctx.getNumber(inputs.hp), inputs.hp._mountID) end)
  ctx.mkLabel(hpRow, "/", 204, -2)
  inputs.maxHp = ctx.mkEdit(hpRow, 110, 20, 230, 0, function() Mounts.SetField("maxHp", ctx.getNumber(inputs.maxHp), inputs.maxHp._mountID) end)
  local defense = sheetRow(-188)
  ctx.mkLabel(defense, "Armure", 0, -2)
  inputs.armor = ctx.mkEdit(defense, 110, 20, 80, 0, function() Mounts.SetField("armor", ctx.getNumber(inputs.armor), inputs.armor._mountID) end)
  ctx.mkLabel(defense, "Esquive", 200, -2)
  inputs.dodge = ctx.mkEdit(defense, 110, 20, 270, 0, function() Mounts.SetField("dodge", ctx.getNumber(inputs.dodge), inputs.dodge._mountID) end)
  local value = sheetRow(-232)
  ctx.mkLabel(value, "Valeur", 0, -2)
  inputs.value = ctx.mkEdit(value, 110, 20, 80, 0)
  local buttons = {}
  for i, def in ipairs({
    { "Dégâts (armure)", "DAMAGE_ARMOR" }, { "Dégâts (bruts)", "DAMAGE_TRUE" },
    { "Dégâts directs", "DAMAGE_DIRECT" }, { "Soins", "HEAL" },
  }) do
    local anchor = sheetRow(-266 - math.floor((i - 1) / 2) * 32)
    buttons[i] = ctx.mkButton(anchor, def[1], 180, 24, ((i - 1) % 2) * 200, 0, function()
      Core.MountAction(def[2], ctx.getNumber(inputs.value) or 0)
    end)
  end
  UI.mountActionButtons = buttons
  local hint = pane:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  hint:SetPoint("TOP", pane, "TOP", 0, -382)
  hint:SetWidth(380)
  hint:SetJustifyH("CENTER")
  hint:SetText("Sortez une monture, puis cliquez sur « Activer en RP » pour créer ou réutiliser sa fiche.\n"
    .. "Seule une monture RP effectivement sortie annule l’esquive du cavalier.\n"
    .. "Avec « Utiliser mon familier », les PV et statistiques sont partagés.")
  ns.Theme.BindColor(hint, "SetTextColor", ctx.C.TEXT_DIM, 1)
  UI.mountInputs = inputs
  local lastID
  for _, key in ipairs({ "name", "hp", "maxHp", "armor", "dodge" }) do
    inputs[key]:HookScript("OnEditFocusGained", function(self) self._mountID = Mounts.GetSelectedID() end)
  end
  UI.refreshMounts = function(s)
    local id = Mounts.GetSelectedID()
    if id ~= lastID then
      lastID = id
      -- A mount change commits a focused draft to the sheet where it began.
      for _, key in ipairs({ "name", "hp", "maxHp", "armor", "dodge" }) do inputs[key]:ClearFocus() end
    end
    local m, config = Mounts.GetSelected()
    local riding, ridingID, ridingName = Mounts.GetRiding()
    local targetID, enrolled = Mounts.GetRoleplayTarget()
    local hasSheets = Mounts.HasSheets()
    ctx.setButtonEnabled(UI.mountPrevious, hasSheets)
    ctx.setButtonEnabled(UI.mountNext, hasSheets)
    ctx.setButtonEnabled(UI.mountCurrent, ridingID ~= nil)
    ctx.setButtonEnabled(UI.mountRoleplayToggle, targetID ~= nil)
    UI.mountRoleplayToggle:SetText(enrolled and "Désactiver en RP" or "Activer en RP")
    ns.Theme.SetButtonSelected(UI.mountRoleplayToggle, enrolled and selectedTint or false)
    for _, anchor in ipairs(sheetRows) do anchor:SetShown(m ~= nil) end
    hint:ClearAllPoints()
    hint:SetPoint("TOP", pane, "TOP", 0, m and -382 or -116)
    if m then
      nameLabel:SetText(config.isPet and "Nom du familier partagé" or "Nom")
      if not inputs.name:HasFocus() then inputs.name:SetText(m.name) end
      for _, key in ipairs({ "hp", "maxHp", "armor", "dodge" }) do ctx.setNumber(inputs[key], m[key]) end
      UI.mountPetToggle:SetText(config.isPet and "Familier partagé : oui" or "Utiliser mon familier")
      ns.Theme.SetButtonSelected(UI.mountPetToggle, config.isPet and selectedTint or false)
    end
    local active = s.mounted and s.activeMountID == id
    if active then
      status:SetText("Monture RP sortie : esquive du cavalier à 0")
    elseif s.mounted then
      status:SetText("Autre fiche sélectionnée : cavalier en selle en RP")
    elseif riding and not ridingID then
      status:SetText("Monture non identifiée : pas de profil RP actif")
    elseif riding then
      status:SetText((ridingName or "Monture") .. " (HRP) : esquive du cavalier inchangée")
    elseif id == 0 then
      status:SetText("Fiche générique archivée : aucune monture WoW associée")
    elseif enrolled then
      status:SetText("Fiche RP activée : vous êtes à pied")
    else
      status:SetText("Aucune monture RP sortie")
    end
  end
end
