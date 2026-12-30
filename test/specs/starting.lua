local function openMenu(t)
    t.tap(0.5, 0.05)
    t.tapText("icon:appbar.tools")
    for _ = 1, 5 do
        if t.see("^Focus session$") then return end
        t.tapText("icon:chevron.right")
    end
    t.check(false, "no 'Focus session' in the menu")
end

return {
    { "without a session KOReader works as usual", function(t)
        t.goTo(3)
        t.tap(0.8, 0.5)
        t.equal(t.page(), 4)
        t.swipe(0.2, 0.5, 0.8, 0.5)
        t.equal(t.page(), 3)
        t.goTo(5)
        t.tap(0.5, 0.5)
        t.check(t.page() > 5, "the link was not followed")
        t.hold(0.5, 0.5)
        t.check(#t.windows() > 0, "no dictionary window")
    end },
    { "a session is started from the menu", function(t)
        openMenu(t)
        t.tapText("Focus session")
        t.check(t.see("^30"), "the picker does not start at 30")
        t.tapText("Start")
        t.equal(#t.windows(), 0, "windows")
        t.check(t.sessionIsActive())
    end },
    { "a session is started by an assigned gesture", function(t)
        t.startSession()
        t.check(t.sessionIsActive())
    end },
    { "cancelling the picker does not start a session", function(t)
        t.openPicker()
        t.tapText("Cancel")
        t.equal(#t.windows(), 0, "windows")
        t.check(not t.sessionIsActive())
    end },
    { "the picker remembers the last choice, also after a restart", function(t)
        t.openPicker()
        t.tapText("▲")
        t.tapText("▲")
        t.tapText("Start")
        t.hold(0.5, 0.5)
        t.check(t.see("^Focus session: 32 min left$"))
        t.pass(33)
        t.openPicker()
        t.check(t.see("^32"), "not remembered")
        t.restart()
    end, function(t)
        t.openPicker()
        t.check(t.see("^32"), "not remembered after a restart")
    end },
    { "the length cannot exceed 180 minutes", settings = { focus_session_minutes = 180 }, function(t)
        t.openPicker()
        t.check(t.see("^180"))
        t.tapText("▲")
        t.check(t.see("^180"), "went past 180")
    end },
    { "the length cannot be less than 1 minute", settings = { focus_session_minutes = 1 }, function(t)
        t.openPicker()
        t.check(t.see("^1%D"))
        t.tapText("▼")
        t.check(t.see("^1%D"), "went below 1")
    end },
    { "a nonsensical saved length is brought within limits", settings = { focus_session_minutes = 9000 }, function(t)
        t.openPicker()
        t.check(t.see("^180"))
    end },
    { "starting is blocked during a session", function(t)
        t.startSession()
        t.checkBlocked("starting again", function() t.hold(0.05, 0.95) end)
    end },
}
