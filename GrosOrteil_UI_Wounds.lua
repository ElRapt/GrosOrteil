-- Local RP wound journal. This view never writes combat state or transmits notes.
local _, ns = ...

local REGIONS = {
  {"Tête", 130, 420, 50, 75}, {"Torse", 130, 275, 50, 120},
  {"Bras gauche", 75, 300, 50, 120}, {"Bras droit", 185, 300, 50, 120},
  {"Main gauche", 40, 180, 50, 100}, {"Main droite", 215, 180, 50, 100},
  {"Jambe gauche", 100, 50, 50, 130}, {"Jambe droite", 155, 50, 50, 130},
  {"Pied gauche", 110, 0, 40, 50}, {"Pied droit", 150, 0, 50, 50},
}
local SEVERITY = {
  none = {"Aucune", .68, .73, .78}, unknown = {"Inconnue", .74, .77, .81},
  benign = {"Bénigne", .50, .83, .58}, moderate = {"Modérée", .96, .80, .35},
  severe = {"Sévère", 1, .61, .32}, critical = {"Critique", .99, .39, .39},
  deadly = {"Mortelle", .82, .58, .98},
}
local STATUS = {
  bandaged = "Bandée", bleeding = "Saignement", broken_bone = "Fracture",
  burn = "Brûlure", scarred = "Cicatrice", poisoned = "Empoisonnée", infected = "Infectée",
}
-- Native icons from the original FleshWound palette; no font glyphs or assets to ship.
local STATUS_ICONS = {
  bandaged = "INV_Misc_Bandage_01", bleeding = "Spell_Druid_Bloodythrash",
  broken_bone = "INV_Misc_Bone_01", burn = "Spell_Fire_Immolation",
  scarred = "Spell_Misc_Petheal", poisoned = "Ability_Rogue_Deviouspoisons",
  infected = "Ability_Druid_Infectedwound",
}
local LEVEL_LABEL = { none = "0", unknown = "?", benign = "1", moderate = "2",
  severe = "3", critical = "4", deadly = "5" }
local function tintFor(severity)
  return { severity[2], severity[3], severity[4] }
end
local function setStatusIcon(texture, token)
  local icon = STATUS_ICONS[token]
  texture:SetTexture(icon and ("Interface\\Icons\\" .. icon) or nil)
  texture:SetShown(icon ~= nil)
end
local function statusTooltip(self, label, subtitle)
  GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:ClearLines()
  GameTooltip:AddLine(label)
  if subtitle then GameTooltip:AddLine(subtitle, 1, 1, 1, true) end
  GameTooltip:Show()
end
local function visualRow(row, width)
  row._fs:ClearAllPoints()
  row._fs:SetPoint("LEFT", row, "LEFT", 12, 0)
  row._fs:SetJustifyH("LEFT")
  row._fs:SetWidth(width - 91); row._fs:SetMaxLines(1)
  row.severityBar = row:CreateTexture(nil, "ARTWORK")
  row.severityBar:SetPoint("TOPLEFT", row, "TOPLEFT", 2, -3)
  row.severityBar:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 2, 3)
  row.severityBar:SetWidth(3)
  row.statusIcons = {}
  for i = 1, 3 do
    local icon = row:CreateTexture(nil, "OVERLAY")
    icon:SetSize(15, 15); icon:SetTexCoord(.07, .93, .07, .93)
    icon:SetPoint("LEFT", row, "RIGHT", -78 + (i - 1) * 18, 0)
    icon:Hide()
    row.statusIcons[i] = icon
  end
  row.extraStatuses = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  row.extraStatuses:SetPoint("RIGHT", row, "RIGHT", -5, 0)
end
local function paintVisualRow(row, entry, width)
  local severity = SEVERITY[entry.severity] or SEVERITY.unknown
  row.severityBar:SetColorTexture(severity[2], severity[3], severity[4], 1)
  local n = 0
  for _, token in ipairs(entry.statuses) do
    if STATUS_ICONS[token] then
      n = n + 1
      if n <= #row.statusIcons then setStatusIcon(row.statusIcons[n], token) end
    end
  end
  for i = n + 1, #row.statusIcons do row.statusIcons[i]:Hide() end
  row.extraStatuses:SetText(n > 3 and ("+" .. (n - 3)) or "")
  -- Keep the note out of the badge strip; use the full row when there are no badges.
  row._fs:SetWidth(n > 0 and width - 94 or width - 18)
end
local TGA = "Interface\\AddOns\\GrosOrteil\\Textures\\FleshWoundBody.tga"
local ROWS = 4

function ns.UI_BuildWoundsTab(ctx)
  local W, Theme, C = ns.Wounds, ns.Theme, ctx.C
  local page, button = ctx.page, ctx.mkButton
  local ui = { regions = {}, rows = {}, statuses = {}, severities = {} }
  ns.UI.wounds = ui
  local severityRank = {}
  for i, key in ipairs(W.SEVERITIES) do severityRank[key] = i end

  -- A fixed, centered sheet with a vertical scroll at minimum window height.
  local scroll = CreateFrame("ScrollFrame", nil, page, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", page, "TOPLEFT", 0, 0)
  scroll:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -24, 0)
  local child = CreateFrame("Frame", nil, scroll)
  child:SetSize(438, 403); scroll:SetScrollChild(child)
  local root = CreateFrame("Frame", nil, child)
  root:SetSize(420, 399); root:SetPoint("TOP", child, "TOP", 0, -3)
  local function sizeChild()
    local width = scroll:GetWidth()
    if width and width >= 432 then child:SetWidth(width) end
  end
  scroll:HookScript("OnSizeChanged", sizeChild)

  local function label(parent, text, x, y, width, color)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    fs:SetWidth(width); fs:SetJustifyH("LEFT"); fs:SetText(text)
    Theme.BindColor(fs, "SetTextColor", color or C.TEXT_LABEL, 1)
    return fs
  end
  local function panel(parent, x, y, w, h)
    local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    f:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y); f:SetSize(w, h)
    f:SetBackdrop({ bgFile = ctx.TEX.FLAT, edgeFile = ctx.TEX.FLAT, edgeSize = 1 })
    Theme.ApplyNoteSkin(f, .90)
    return f
  end
  local function compact(b, width)
    b._fs:SetWidth(width - 8); b._fs:SetMaxLines(1)
    return b
  end
  local function quietText(text)
    return (text:gsub("[\r\n]+", " "):gsub("|", "||"))
  end
  Theme.SectionHeader(root, "Blessures RP", -3, 420)
  label(root, "Notes privées et sans effet sur les PV, les seuils ou les soins.", 0, -29, 420, C.TEXT_DIM)
  local left = panel(root, 0, -49, 157, 265)
  local right = panel(root, 165, -49, 255, 297)
  local filter, offset, draft, pendingDelete = nil, 1, nil, false
  local refresh

  local scale = .42
  local body = left:CreateTexture(nil, "ARTWORK")
  body:SetSize(300 * scale, 500 * scale); body:SetTexture(TGA)
  body:SetPoint("TOP", left, "TOP", 0, -19)
  for id, region in ipairs(REGIONS) do
    local regionId = id
    local hot = CreateFrame("Button", nil, left)
    hot:SetSize(region[4] * scale, region[5] * scale)
    hot:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", region[2] * scale, region[3] * scale)
    local tint = hot:CreateTexture(nil, "ARTWORK"); tint:SetAllPoints(hot)
    local number = hot:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    number:SetPoint("CENTER"); number:SetText(id)
    local highlight = hot:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints(hot); highlight:SetColorTexture(1, .85, .60, .30)
    hot.tint, hot.number = tint, number
    hot:SetScript("OnClick", function()
      if draft then
        draft.region = regionId; pendingDelete = false
      else
        filter = regionId; offset = 1
      end
      refresh()
    end)
    hot:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:ClearLines()
      GameTooltip:AddLine(region[1])
      GameTooltip:AddLine(self.summary or "Aucune note pour cette zone", 1, 1, 1, true)
      GameTooltip:Show()
    end)
    hot:SetScript("OnLeave", function() GameTooltip:Hide() end)
    ui.regions[id] = hot
  end
  ui.all = button(left, "Toutes les zones", 137, 24, 10, -234)
  ui.all:SetScript("OnClick", function()
    if draft then return end
    filter, offset = nil, 1; refresh()
  end)

  local list = CreateFrame("Frame", nil, right); list:SetAllPoints(right)
  local editor = CreateFrame("Frame", nil, right); editor:SetAllPoints(right); editor:Hide()
  ui.editor = editor
  ui.listTitle = label(list, "", 10, -12, 233, C.TEXT_TITLE)
  ui.empty = label(list, "", 10, -97, 233, C.TEXT_DIM)
  ui.add = button(list, "+ Ajouter une note", 235, 27, 10, -34)
  for i = 1, ROWS do
    local row = button(list, "", 235, 28, 10, -70 - (i - 1) * 32)
    visualRow(row, 235)
    ui.rows[i] = row
  end
  ui.previous = button(list, "<", 44, 24, 10, -203)
  ui.next = button(list, ">", 44, 24, 201, -203)
  ui.range = label(list, "", 59, -210, 135, C.TEXT_DIM); ui.range:SetJustifyH("CENTER")
  ui.previous:SetScript("OnClick", function() offset = math.max(1, offset - ROWS); refresh() end)
  ui.next:SetScript("OnClick", function() offset = offset + ROWS; refresh() end)
  ui.feedback = label(root, "", 0, -354, 420, C.TEXT_DIM)
  ui.feedback:SetHeight(34)
  local function feedback(text, failure)
    ui.feedback:SetText(text or "")
    Theme.BindColor(ui.feedback, "SetTextColor", failure and C.DANGER or C.TEXT_DIM, 1)
  end

  ui.editTitle = label(editor, "", 10, -10, 235, C.TEXT_TITLE)
  label(editor, "Titre", 10, -29, 235, C.TEXT_DIM)
  local titleWrap = panel(editor, 10, -44, 235, 23)
  local title = CreateFrame("EditBox", nil, titleWrap)
  title:SetPoint("TOPLEFT", titleWrap, "TOPLEFT", 5, -2)
  title:SetPoint("BOTTOMRIGHT", titleWrap, "BOTTOMRIGHT", -5, 2)
  title:SetAutoFocus(false); title:SetFontObject("GameFontHighlightSmall")
  if title.SetMaxBytes then title:SetMaxBytes(W.MAX_TITLE_BYTES) end
  title:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  Theme.BindColor(title, "SetTextColor", C.TEXT_BRIGHT, 1)
  ui.noteTitle = title
  ui.severityTitle = label(editor, "", 10, -74, 235, C.TEXT_DIM)
  for i, key in ipairs(W.SEVERITIES) do
    local token, descriptor = key, SEVERITY[key]
    local b = button(editor, LEVEL_LABEL[token], 29, 27, 10 + (i - 1) * 34, -90)
    b.swatch = b:CreateTexture(nil, "ARTWORK")
    b.swatch:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 2, 2)
    b.swatch:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -2, 2)
    b.swatch:SetHeight(3)
    b.swatch:SetColorTexture(descriptor[2], descriptor[3], descriptor[4], 1)
    b.tint = { r = descriptor[2], g = descriptor[3], b = descriptor[4] }
    b:SetScript("OnClick", function()
      if draft and not pendingDelete then draft.severity = token; refresh() end
    end)
    b:HookScript("OnEnter", function(self)
      statusTooltip(self, descriptor[1], "Choisir cette gravité")
    end)
    b:HookScript("OnLeave", function() GameTooltip:Hide() end)
    ui.severities[token] = b
  end
  ui.statusTitle = label(editor, "États", 10, -123, 235, C.TEXT_DIM)
  local statusIndex = 0
  local selectedIconTint = {r = .46, g = .70, b = .87}
  for _, key in ipairs(W.STATUSES) do
    if key ~= "none" then
      local token = key
      local b = button(editor, "", 29, 29, 10 + statusIndex * 34, -138)
      b.icon = b:CreateTexture(nil, "ARTWORK")
      b.icon:SetPoint("TOPLEFT", b, "TOPLEFT", 3, -3)
      b.icon:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -3, 3)
      b.icon:SetTexCoord(.07, .93, .07, .93)
      setStatusIcon(b.icon, token)
      b.indicator = b:CreateTexture(nil, "OVERLAY")
      b.indicator:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 3, 3)
      b.indicator:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -3, 3)
      b.indicator:SetHeight(3); b.indicator:SetColorTexture(.55, .82, 1, 1)
      b:HookScript("OnEnter", function(self)
        statusTooltip(self, STATUS[token], self.selected and "Cliquer pour retirer" or "Cliquer pour ajouter")
      end)
      b:HookScript("OnLeave", function() GameTooltip:Hide() end)
      b:SetScript("OnClick", function()
        if not draft or pendingDelete then return end
        draft.statuses[token] = not draft.statuses[token]; refresh()
      end)
      ui.statuses[token] = b
      statusIndex = statusIndex + 1
    end
  end
  label(editor, "Description supplémentaire (facultative)", 10, -173, 235, C.TEXT_DIM)
  local noteWrap = panel(editor, 10, -190, 235, 66)
  local noteScroll = CreateFrame("ScrollFrame", nil, noteWrap, "UIPanelScrollFrameTemplate")
  noteScroll:SetPoint("TOPLEFT", noteWrap, "TOPLEFT", 5, -4)
  noteScroll:SetPoint("BOTTOMRIGHT", noteWrap, "BOTTOMRIGHT", -23, 4)
  local note = CreateFrame("EditBox", nil, noteScroll)
  note:SetMultiLine(true); note:SetAutoFocus(false); note:SetFontObject("GameFontHighlightSmall")
  note:SetWidth(200)
  if note.SetMaxBytes then note:SetMaxBytes(W.MAX_TEXT_BYTES or 4096) end
  Theme.BindColor(note, "SetTextColor", C.TEXT_BRIGHT, 1)
  noteScroll:SetScrollChild(note); ui.note = note
  noteScroll:EnableMouse(true)
  noteScroll:SetScript("OnMouseDown", function(_, mouseButton)
    if mouseButton == "LeftButton" and draft and not pendingDelete then note:SetFocus() end
  end)
  local function syncNoteRect()
    local y = noteScroll:GetVerticalScroll()
    note:SetHitRectInsets(0, 0, y, math.max(0, note:GetHeight() - y - noteScroll:GetHeight()))
  end
  noteScroll:HookScript("OnVerticalScroll", syncNoteRect)
  note:HookScript("OnSizeChanged", syncNoteRect)
  note:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  note:SetScript("OnCursorChanged", function(_, _, y, _, h)
    local top, view = -y, noteScroll:GetVerticalScroll()
    local bottom = top + h
    if top < view then noteScroll:SetVerticalScroll(math.max(0, top))
    elseif bottom > view + noteScroll:GetHeight() then
      noteScroll:SetVerticalScroll(math.max(0, bottom - noteScroll:GetHeight()))
    end
  end)
  ui.save = button(editor, "Enregistrer", 93, 25, 10, -264)
  ui.cancel = button(editor, "Annuler", 65, 25, 106, -264)
  ui.delete = compact(button(editor, "Effacer...", 71, 25, 174, -264), 71)
  ui.deleteConfirm = button(editor, "Confirmer la suppression", 155, 25, 10, -264)
  ui.deleteCancel = button(editor, "Annuler", 74, 25, 171, -264)
  Theme.StyleButton(ui.save, "primary")
  Theme.StyleButton(ui.delete, "danger")
  Theme.StyleButton(ui.deleteConfirm, "danger")

  local function openDraft(row)
    draft = { id = row and row.id, region = row and row.region or filter or 1,
      severity = row and row.severity or "unknown", statuses = {} }
    for _, token in ipairs(row and row.statuses or {}) do draft.statuses[token] = true end
    pendingDelete = false
    title:SetText(row and row.title or ""); title:SetCursorPosition(0)
    note:SetText(row and row.description or "")
    note:SetCursorPosition(0); noteScroll:SetVerticalScroll(0); syncNoteRect()
    feedback("Donne un titre à la note. Tu peux ajouter une description.")
    refresh()
  end
  ui.add:SetScript("OnClick", function() openDraft() end)
  for _, row in ipairs(ui.rows) do
    row:SetScript("OnClick", function(self) if self.entry then openDraft(self.entry) end end)
    row:SetScript("OnEnter", function(self)
      local entry = self.entry
      if not entry then return end
      local severity = SEVERITY[entry.severity] or SEVERITY.unknown
      GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:ClearLines()
      GameTooltip:AddLine(REGIONS[entry.region][1] .. " - " .. severity[1], severity[2], severity[3], severity[4])
      GameTooltip:AddLine(quietText(entry.title), 1, 1, 1, true)
      if entry.description ~= "" then GameTooltip:AddLine(quietText(entry.description), 1, 1, 1, true) end
      local statuses = {}
      for _, token in ipairs(entry.statuses) do if STATUS[token] then statuses[#statuses + 1] = STATUS[token] end end
      if #statuses > 0 then GameTooltip:AddLine(table.concat(statuses, ", "), 1, 1, 1, true) end
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end

  local function closeDraft(text)
    draft, pendingDelete = nil, false
    title:ClearFocus(); title:SetText("")
    note:ClearFocus(); note:SetText("")
    feedback(text); refresh()
  end
  ui.cancel:SetScript("OnClick", function() closeDraft() end)
  ui.save:SetScript("OnClick", function()
    if not draft or pendingDelete then return end
    local statuses = {}
    for _, token in ipairs(W.STATUSES) do
      if token ~= "none" and draft.statuses[token] then statuses[#statuses + 1] = token end
    end
    local text = note:GetText()
    local heading = title:GetText()
    if not heading:find("%S") then feedback("Indique un titre avant d'enregistrer.", true); title:SetFocus(); return end
    if #heading > W.MAX_TITLE_BYTES or heading:find("[%c]") then
      feedback("Le titre est trop long ou contient un saut de ligne.", true); return
    end
    if #text > (W.MAX_TEXT_BYTES or 4096) then feedback("La description est trop longue.", true); return end
    local saved
    if draft.id then saved = W.Update(draft.id, draft.region, heading, text, draft.severity, statuses)
    else saved = W.Add(draft.region, heading, text, draft.severity, statuses) end
    if not saved then feedback("Impossible d'enregistrer cette note.", true); return end
    filter, offset = draft.region, 1
    closeDraft("Note enregistrée.")
    if ns.WoundsPopup then ns.WoundsPopup.Refresh() end
  end)
  ui.delete:SetScript("OnClick", function()
    if not (draft and draft.id) then return end
    pendingDelete = true
    feedback("Cette note sera supprimée si tu confirmes.")
    refresh()
  end)
  ui.deleteCancel:SetScript("OnClick", function()
    pendingDelete = false; feedback("Suppression annulée."); refresh()
  end)
  ui.deleteConfirm:SetScript("OnClick", function()
    if not (draft and draft.id and pendingDelete) then return end
    if not W.Remove(draft.id) then feedback("Impossible de supprimer cette note.", true); return end
    closeDraft("Note supprimée.")
    if ns.WoundsPopup then ns.WoundsPopup.Refresh() end
  end)
  refresh = function()
    local all, visible, counts, maxSeverity = W.List() or {}, {}, {}, {}
    for _, entry in ipairs(all) do
      local region, rank = entry.region, severityRank[entry.severity] or 0
      counts[region] = (counts[region] or 0) + 1
      maxSeverity[region] = math.max(maxSeverity[region] or 0, rank)
      if not filter or filter == region then visible[#visible + 1] = entry end
    end
    local selected = draft and draft.region or filter
    for id, hot in ipairs(ui.regions) do
      local severity, count = SEVERITY[W.SEVERITIES[maxSeverity[id]]], counts[id]
      if id == selected then
        Theme.BindColor(hot.tint, "SetColorTexture", C.GOLD_BRIGHT, .52)
      elseif severity and maxSeverity[id] > 1 then
        Theme.BindColor(hot.tint, "SetColorTexture", {severity[2], severity[3], severity[4]}, .55)
      else
        Theme.BindColor(hot.tint, "SetColorTexture", C.BROWN_DARK, .55)
      end
      hot.summary = count and (count .. (count == 1 and " note - " or " notes - ") .. (severity and severity[1] or "")) or nil
    end
    if draft then
      list:Hide(); editor:Show()
      ui.editTitle:SetText(REGIONS[draft.region][1] .. (draft.id and " - Modifier la note" or " - Nouvelle note"))
      local severity = SEVERITY[draft.severity] or SEVERITY.unknown
      ui.severityTitle:SetText("Gravité : " .. severity[1])
      Theme.BindColor(ui.severityTitle, "SetTextColor", tintFor(severity), 1)
      for token, choice in pairs(ui.severities) do
        Theme.SetButtonSelected(choice, token == draft.severity and choice.tint or false)
        ctx.setButtonEnabled(choice, not pendingDelete)
      end
      local count = 0
      for token, status in pairs(ui.statuses) do
        local active = draft.statuses[token] == true
        status.selected = active
        status.icon:SetDesaturated(not active)
        status.icon:SetAlpha(active and 1 or .63)
        status.indicator:SetShown(active)
        Theme.SetButtonSelected(status, active and selectedIconTint or false)
        ctx.setButtonEnabled(status, not pendingDelete)
        if active then count = count + 1 end
      end
      ui.statusTitle:SetText(count > 0 and ("États : " .. count) or "États")
      ui.save:SetShown(not pendingDelete); ui.cancel:SetShown(not pendingDelete)
      ui.delete:SetShown(not pendingDelete and draft.id ~= nil)
      ui.deleteConfirm:SetShown(pendingDelete); ui.deleteCancel:SetShown(pendingDelete)
    else
      editor:Hide(); list:Show()
      ui.listTitle:SetText(filter and REGIONS[filter][1] or "Toutes les zones")
      local last = math.max(1, math.floor(math.max(0, #visible - 1) / ROWS) * ROWS + 1)
      offset = math.min(offset, last)
      for i, row in ipairs(ui.rows) do
        local entry = visible[offset + i - 1]
        row.entry = entry
        if entry then
          local zone = filter and "" or (REGIONS[entry.region][1] .. " - ")
          row:SetText(zone .. quietText(entry.title))
          paintVisualRow(row, entry, 235)
          row:Show()
        else row:Hide() end
      end
      ui.empty:SetText(#visible == 0 and "Aucune note dans cette sélection." or "")
      ui.range:SetText(#visible > 0 and (offset .. "-" .. math.min(offset + ROWS - 1, #visible) .. " / " .. #visible) or "")
      ctx.setButtonEnabled(ui.previous, offset > 1)
      ctx.setButtonEnabled(ui.next, offset < last)
    end
    ctx.setButtonEnabled(ui.all, not draft and filter ~= nil)
  end
  page:HookScript("OnShow", function()
    sizeChild(); refresh()
  end)
  page:HookScript("OnHide", function()
    title:ClearFocus(); note:ClearFocus()
    if pendingDelete then
      pendingDelete = false
      feedback(draft and "Donne un titre à la note. Tu peux ajouter une description." or nil)
    end
  end)
  refresh()
  return refresh
end

-- An independent read-only window; does not open the editor or broadcast notes.
local Popup = {}
ns.WoundsPopup = Popup
local view, targetContext
local POPUP_ROWS = 5
local function plain(text)
  -- Treat pipes as text, not WoW color/texture/link markup.
  return (text:gsub("|", "||"))
end

local function buildPopup(ctx)
  local Theme, C, W = ns.Theme, ctx.C, ns.Wounds
  local mkButton = ctx.mkButton
  local width, height, margin = 432, 336, 16
  local leftWidth, gap = 130, 12
  local rightX = margin + leftWidth + gap
  local rightWidth = width - rightX - margin
  local footerY = -297

  local win = CreateFrame("Frame", "GrosOrteilFleshWoundPopup", UIParent, "BackdropTemplate")
  win:SetSize(width, height)
  win:SetClampedToScreen(true); win:SetFrameStrata("DIALOG")
  win:SetMovable(true); win:EnableMouse(true); win:Hide()
  Theme.ApplyBoardSkin(win)
  Theme.ApplyBoardRails(win)
  local ui = { frame = win, regions = {}, rows = {} }
  ui.fadeIn = Theme.MakeFadeIn(win, .18)
  ui.fadeOut = Theme.MakeFadeOut(win, .15)
  local filter, offset, selected = nil, 1, nil

  local function settings()
    local db = ns.GetDB()
    db.settings = db.settings or {}
    return db.settings
  end
  local anchors = { TOPLEFT = true, TOP = true, TOPRIGHT = true, LEFT = true, CENTER = true,
    RIGHT = true, BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true }
  local function finite(v) return type(v) == "number" and v > -math.huge and v < math.huge end
  local function savePosition()
    local point, parent, relativePoint, x, y = win:GetPoint(1)
    if parent == UIParent and anchors[point] and anchors[relativePoint] and finite(x) and finite(y) then
      settings().woundsPopupPosition = { point = point, relativePoint = relativePoint, x = x, y = y }
    end
  end
  local moving = false
  local function stopMoving()
    if not moving then return end
    moving = false
    win:StopMovingOrSizing()
    savePosition()
  end
  win:HookScript("OnHide", stopMoving)

  function ui.dismiss()
    if win:IsShown() and not ui.fadeOut:IsPlaying() then ui.fadeOut:Play() end
  end

  local function label(parent, text, x, y, width, color)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y); fs:SetWidth(width)
    fs:SetJustifyH("LEFT"); fs:SetText(text)
    Theme.BindColor(fs, "SetTextColor", color or C.TEXT_LABEL, 1)
    return fs
  end
  local header = Theme.MakePlaque(win, 36)
  header:ClearAllPoints()
  header:SetPoint("TOPLEFT", win, "TOPLEFT", margin, -12)
  header:SetPoint("TOPRIGHT", win, "TOPRIGHT", -margin, -12)
  header:EnableMouse(true); header:RegisterForDrag("LeftButton")
  header:SetScript("OnDragStart", function()
    if ui.fadeOut:IsPlaying() then return end
    moving = true; win:StartMoving()
  end)
  header:SetScript("OnDragStop", stopMoving)
  ui.header = header

  local brand = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  brand:SetPoint("LEFT", header, "LEFT", 9, 0)
  brand:SetText("FleshWound"); Theme.BindColor(brand, "SetTextColor", C.TEXT_TITLE, 1)
  ui.close = mkButton(header, "Fermer", 66, 22, 0, 0, ui.dismiss)
  ui.close:ClearAllPoints()
  ui.close:SetPoint("RIGHT", header, "RIGHT", -4, 0)
  ui.owner = label(win, "Mon profil - Lecture seule", margin + 5, -57, width - 2 * margin - 10, C.TEXT_DIM)

  if ctx.Shared.AttachScaleGrip then
    ui.grip = ctx.Shared.AttachScaleGrip(win, {
      load = function() return settings().woundsPopupScale end,
      save = function(scale)
        local cfg = settings()
        cfg.woundsPopupScale = scale
        if cfg.woundsPopupPosition then savePosition() end
      end,
      canResize = function() return not ui.fadeOut:IsPlaying() and not moving end,
    })
  end

  local body = win:CreateTexture(nil, "ARTWORK")
  local scale = .40
  body:SetSize(300 * scale, 500 * scale); body:SetTexture(TGA)
  body:SetPoint("TOPLEFT", win, "TOPLEFT", margin + (leftWidth - 300 * scale) / 2, -83)
  ui.body = body
  local severityRank = {}
  for i, key in ipairs(W.SEVERITIES) do severityRank[key] = i end

  for id, region in ipairs(REGIONS) do
    local regionId = id
    local hot = CreateFrame("Button", nil, win)
    hot:SetSize(region[4] * scale, region[5] * scale)
    hot:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", region[2] * scale, region[3] * scale)
    hot.tint = hot:CreateTexture(nil, "ARTWORK"); hot.tint:SetAllPoints(hot)
    local highlight = hot:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints(hot); highlight:SetColorTexture(1, .85, .60, .30)
    hot:SetScript("OnClick", function()
      filter, offset, selected = regionId, 1, nil
      ui.refresh()
    end)
    hot:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:ClearLines()
      GameTooltip:AddLine(region[1])
      GameTooltip:AddLine(self.countText or "Aucune note", 1, 1, 1)
      GameTooltip:Show()
    end)
    hot:SetScript("OnLeave", function() GameTooltip:Hide() end)
    ui.regions[id] = hot
  end
  ui.all = mkButton(win, "Toutes les zones", leftWidth, 23, margin, footerY, function()
    filter, offset, selected = nil, 1, nil
    ui.refresh()
  end)

  ui.title = label(win, "", rightX, -83, rightWidth, C.TEXT_TITLE)
  local list = CreateFrame("Frame", nil, win); list:SetAllPoints(win)
  ui.empty = label(list, "", rightX, -110, rightWidth, C.TEXT_DIM)
  for i = 1, POPUP_ROWS do
    local row = mkButton(list, "", rightWidth, 29, rightX, -104 - (i - 1) * 34)
    row:SetScript("OnClick", function(self)
      if not self.entry then return end
      selected = self.entry.id
      ui.detailScroll:SetVerticalScroll(0)
      ui.refresh()
    end)
    row:HookScript("OnEnter", function(self)
      if self.entry then statusTooltip(self, plain(self.entry.title)) end
    end)
    row:HookScript("OnLeave", function() GameTooltip:Hide() end)
    visualRow(row, rightWidth)
    ui.rows[i] = row
  end
  ui.previous = mkButton(list, "<", 44, 23, rightX, footerY, function()
    offset = math.max(1, offset - POPUP_ROWS); ui.refresh()
  end)
  ui.next = mkButton(list, ">", 44, 23, rightX + rightWidth - 44, footerY, function()
    offset = offset + POPUP_ROWS; ui.refresh()
  end)
  ui.range = label(list, "", rightX + 49, footerY - 5, rightWidth - 98, C.TEXT_DIM); ui.range:SetJustifyH("CENTER")

  local detail = CreateFrame("Frame", nil, win); detail:SetAllPoints(win); detail:Hide()
  ui.detailTitle = label(detail, "", rightX, -105, rightWidth, C.TEXT_BRIGHT)
  ui.detailTitle:SetMaxLines(1)
  ui.detailStatuses = {}
  for i = 1, 7 do
    local badge = CreateFrame("Frame", nil, detail)
    badge:SetSize(23, 23)
    badge:SetPoint("TOPLEFT", detail, "TOPLEFT", rightX + (i - 1) * 29, -125)
    badge:EnableMouse(true)
    badge.icon = badge:CreateTexture(nil, "ARTWORK")
    badge.icon:SetAllPoints(badge); badge.icon:SetTexCoord(.07, .93, .07, .93)
    badge:SetScript("OnEnter", function(self)
      if self.token then statusTooltip(self, STATUS[self.token]) end
    end)
    badge:SetScript("OnLeave", function() GameTooltip:Hide() end)
    ui.detailStatuses[i] = badge
  end
  local scroll = CreateFrame("ScrollFrame", nil, detail, "UIPanelScrollFrameTemplate")
  scroll:SetSize(rightWidth - 25, 129)
  local child = CreateFrame("Frame", nil, scroll)
  child:SetSize(rightWidth - 25, 129); scroll:SetScrollChild(child)
  ui.detailScroll = scroll
  ui.detailText = label(child, "", 0, 0, rightWidth - 30, C.TEXT_BRIGHT)
  ui.detailText:SetWordWrap(true)
  ui.back = mkButton(detail, "Retour aux notes", 143, 23, rightX, footerY, function()
    selected = nil; ui.refresh()
  end)

  function ui.refresh()
    local notes, counts, ranks, active, visible = W.List(), {}, {}, nil, {}
    for _, entry in ipairs(notes) do
      local region = entry.region
      counts[region] = (counts[region] or 0) + 1
      ranks[region] = math.max(ranks[region] or 0, severityRank[entry.severity] or 0)
      if not filter or region == filter then visible[#visible + 1] = entry end
      if entry.id == selected then active = entry end
    end
    local player = UnitName and UnitName("player")
    local name = not ctx.Shared.IsSecret(player) and type(player) == "string" and plain(player) or "Mon profil"
    ui.owner:SetText(name .. " - Lecture seule")
    for id, hot in ipairs(ui.regions) do
      local severity, count = SEVERITY[W.SEVERITIES[ranks[id]]], counts[id]
      local color = id == filter and C.GOLD_BRIGHT
        or severity and {severity[2], severity[3], severity[4]} or C.BROWN_DARK
      Theme.BindColor(hot.tint, "SetColorTexture", color, count and .62 or .43)
      hot.countText = count and (count .. (count == 1 and " note" or " notes")) or nil
    end
    ctx.setButtonEnabled(ui.all, filter ~= nil or selected ~= nil)
    if active then
      list:Hide(); detail:Show()
      local severity = SEVERITY[active.severity] or SEVERITY.unknown
      ui.title:SetText(REGIONS[active.region][1] .. " - " .. severity[1])
      Theme.BindColor(ui.title, "SetTextColor", tintFor(severity), 1)
      local statuses = {}
      for _, token in ipairs(active.statuses) do
        if STATUS_ICONS[token] then statuses[#statuses + 1] = token end
      end
      for i, badge in ipairs(ui.detailStatuses) do
        badge.token = statuses[i]
        setStatusIcon(badge.icon, badge.token)
        badge:SetShown(badge.token ~= nil)
      end
      scroll:ClearAllPoints()
      scroll:SetPoint("TOPLEFT", detail, "TOPLEFT", rightX, #statuses > 0 and -154 or -127)
      ui.detailTitle:SetText(plain(active.title))
      ui.detailText:SetText(active.description == "" and "Aucune description supplémentaire." or plain(active.description))
      local textHeight = ui.detailText.GetStringHeight and ui.detailText:GetStringHeight() or 0
      child:SetHeight(math.max(129, textHeight + 4))
      return
    end
    selected = nil
    detail:Hide(); list:Show()
    ui.title:SetText(filter and REGIONS[filter][1] or "Toutes les zones")
    Theme.BindColor(ui.title, "SetTextColor", C.TEXT_TITLE, 1)
    local last = math.floor(math.max(0, #visible - 1) / POPUP_ROWS) * POPUP_ROWS + 1
    offset = math.min(offset, last)
    for i, row in ipairs(ui.rows) do
      local entry = visible[offset + i - 1]
      row.entry = entry
      if entry then
        local region = filter and "" or (REGIONS[entry.region][1] .. " - ")
        row:SetText(region .. plain(entry.title))
        paintVisualRow(row, entry, rightWidth)
      end
      row:SetShown(entry ~= nil)
    end
    ui.empty:SetText(#visible == 0 and "Aucune blessure dans cette sélection." or "")
    ui.range:SetText(#visible > 0 and (offset .. "-" .. math.min(offset + POPUP_ROWS - 1, #visible) .. " / " .. #visible) or "")
    ctx.setButtonEnabled(ui.previous, offset > 1)
    ctx.setButtonEnabled(ui.next, offset < last)
  end

  function ui.open(anchor)
    win:ClearAllPoints()
    local position = settings().woundsPopupPosition
    if type(position) == "table" and anchors[position.point] and anchors[position.relativePoint]
      and finite(position.x) and finite(position.y) then
      win:SetPoint(position.point, UIParent, position.relativePoint, position.x, position.y)
    else
      win:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMLEFT", -10, 0)
    end
    filter, offset, selected = nil, 1, nil
    ui.refresh()
    win:Show()
    ui.fadeIn:Play()
  end
  Popup.ui = ui
  return ui
end

function Popup.BindTargetPreview(ctx)
  targetContext = ctx
end

function Popup.ToggleForTarget(anchor)
  if not targetContext or not anchor:IsShown() then return end
  view = view or buildPopup(targetContext)
  if view.frame:IsShown() and not view.fadeOut:IsPlaying() then view.dismiss() else view.open(anchor) end
end

function Popup.Close()
  if view then view.dismiss() end
end

function Popup.Refresh()
  if view and view.frame:IsShown() then view.refresh() end
end
