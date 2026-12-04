return function(ns, frames, mocks, T)
  local UI, W = ns.UI, ns.Wounds
  local function click(button) button:RunScript("OnClick") end
  local function reset()
    local db = ns.GetDB()
    db.rpWounds = nil
    ns.UI_Show(true)
    UI.setSidebarSection(1)
    UI.setTab(UI.TAB_IDS.PLAYER_MAIN)
    UI.setTab(UI.TAB_IDS.PLAYER_WOUNDS)
    if UI.wounds.all:IsEnabled() then click(UI.wounds.all) end
    return UI.wounds
  end
  T.describe("Local wounds UI", function()
    T.it("creates and edits a note without touching combat state, preserving its draft between tabs", function()
      local ui = reset()
      local hp, rev = ns.Core.state.hp, ns.Core.state.rev
      T.assertEq(#ui.regions, 10)
      click(ui.regions[4])
      T.assertEq(ui.listTitle:GetText(), "Bras droit")
      click(ui.add); click(ui.save)
      T.assertTrue(ui.editor:IsShown())
      T.assertEq(#W.List(), 0)
      ui.note:SetText("Contusion du bras")
      click(ui.statuses.bandaged)
      UI.setTab(UI.TAB_IDS.PLAYER_MAIN)
      UI.setTab(UI.TAB_IDS.PLAYER_WOUNDS)
      T.assertEq(ui.note:GetText(), "Contusion du bras")
      click(ui.save)
      T.assertEq(#W.List(), 1)
      T.assertEq(W.List()[1].region, 4)
      T.assertEq(W.List()[1].statuses[1], "bandaged")
      click(ui.rows[1]); click(ui.regions[2])
      ui.note:SetText("Contusion du torse")
      click(ui.save)
      T.assertEq(W.List()[1].text, "Contusion du torse")
      T.assertEq(W.List()[1].region, 2)
      T.assertEq(ns.Core.state.hp, hp)
      T.assertEq(ns.Core.state.rev, rev)
    end)
    T.it("requires explicit confirmation to delete, keeps cancelled edits, and paginates notes", function()
      local ui = reset()
      for i = 1, 5 do W.Add(1, "Note " .. i, "none", {}) end
      UI.setTab(UI.TAB_IDS.PLAYER_MAIN); UI.setTab(UI.TAB_IDS.PLAYER_WOUNDS)
      T.assertTrue(ui.next:IsEnabled())
      click(ui.next); T.assertEq(ui.rows[1].entry.text, "Note 5")
      click(ui.rows[1]); ui.note:SetText("Brouillon")
      click(ui.delete)
      T.assertEq(#W.List(), 5)
      click(ui.deleteCancel)
      T.assertEq(ui.note:GetText(), "Brouillon")
      click(ui.delete); click(ui.deleteConfirm)
      T.assertEq(#W.List(), 4)
      T.assertFalse(ui.next:IsEnabled())
      T.assertFalse(ui.editor:IsShown())
    end)
    T.it("imports only after the explicit copy confirmation", function()
      local ui = reset()
      local original = W.ImportActiveFleshWound
      local calls = 0
      W.ImportActiveFleshWound = function() calls = calls + 1; return 0 end
      local ok, err = pcall(function()
        click(ui.import); click(ui.importCancel)
        T.assertEq(calls, 0)
        click(ui.import); click(ui.importConfirm)
        T.assertEq(calls, 1)
        T.assertEq(ui.feedback:GetText(), "Aucune nouvelle note à importer.")
      end)
      W.ImportActiveFleshWound = original
      if not ok then error(err, 0) end
    end)
  end)
end
