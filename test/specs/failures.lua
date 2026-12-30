-- When KOReader is not as the plugin expects, nothing may be left half blocked.

-- KOReader without one of its touch zones, as if an update had renamed it.
local function removeZone(t, id)
    local zones = t.ui()._ordered_touch_zones
    for i = #zones, 1, -1 do
        if zones[i].def.id == id then table.remove(zones, i) end
    end
end

local function tryToStart(t)
    t.assign("hold_bottom_left_corner", { start_focus_session = true })
    t.hold(0.05, 0.95)
    t.check(not t.see("^Start$"), "the picker opened")
end

return {
    { "no session starts if the focus panel could not be opened", function(t)
        removeZone(t, "readermenu_tap")
        tryToStart(t)
        t.check(t.see("readermenu_tap.*no session was started.*Focus %d.*/issues"), "no explanation")
        t.closeWindows()
        t.check(not t.sessionIsActive())
    end },
    { "no session starts if pages could not be turned", function(t)
        removeZone(t, "tap_forward")
        tryToStart(t)
        t.check(t.see("tap_forward.*no session was started"), "no explanation")
    end },
    { "no session starts if a function it needs is gone", function(t)
        t.ui().bookmark.isPageBookmarked = false
        tryToStart(t)
        t.check(t.see("isPageBookmarked.*no session was started"), "no explanation")
    end },
    { "no session starts in a KOReader that is too old", function(t)
        local Version = require("version")
        Version.version, Version.commit = Version:getNormalizedVersion("v2026.03-12-g0123456")
        tryToStart(t)
        t.check(t.see("needs KOReader v2026.07.1 or newer"), "no explanation")
    end },
    { "an error in the focus panel ends the session", function(t)
        t.startSession()
        t.ui().bookmark.isPageBookmarked = function() error("simulated") end
        t.tap(0.5, 0.05)
        t.ui().bookmark.isPageBookmarked = nil -- back to KOReader's own
        t.check(t.see("session has ended.*simulated.*Focus %d.*/issues"), "no explanation")
        t.checkNothingBlocked()
    end },
    { "an error when the time is up still ends the session", function(t)
        local UIManager = require("ui/uimanager")
        t.startSession()
        local isWidgetShown = UIManager.isWidgetShown
        UIManager.isWidgetShown = function() error("simulated") end
        t.pass(31)
        UIManager.isWidgetShown = isWidgetShown
        t.check(t.see("session has ended.*simulated"), "no explanation")
        t.checkNothingBlocked()
    end },
    { "an error in an allowed action leaves no gesture blocked", function(t)
        local Dispatcher = require("dispatcher")
        t.assign("two_finger_swipe_east", { full_refresh = true })
        t.assign("two_finger_swipe_west", { toc = true })
        t.startSession()
        local execute = Dispatcher.execute
        Dispatcher.execute = function() error("simulated") end
        t.twoFingerSwipe(0.2, 0.4, 0.8, 0.4)
        Dispatcher.execute = execute
        t.check(t.see("session has ended"), "no explanation")
        t.closeWindows()
        t.twoFingerSwipe(0.8, 0.4, 0.2, 0.4)
        t.check(t.see("Table of contents"), "a gesture is still blocked")
        t.checkNothingBlocked()
    end },
}
