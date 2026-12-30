local function lightDialog(t) return t.see("^Frontlight$") and t.see("^Warmth") end

return {
    { "taps and swipes turn pages", function(t)
        t.goTo(10)
        t.startSession()
        t.tap(0.8, 0.5)
        t.equal(t.page(), 11, "tap forward")
        t.tap(0.1, 0.5)
        t.equal(t.page(), 10, "tap back")
        t.swipe(0.8, 0.5, 0.2, 0.5)
        t.equal(t.page(), 11, "swipe forward")
        t.swipe(0.2, 0.5, 0.8, 0.5)
        t.equal(t.page(), 10, "swipe back")
        t.equal(#t.windows(), 0, "windows")
    end },
    { "taps and swipes turn pages in paged documents", book = "book.pdf", function(t)
        t.goTo(10)
        t.startSession()
        t.tap(0.8, 0.5)
        t.equal(t.page(), 11, "tap forward")
        t.swipe(0.2, 0.5, 0.8, 0.5)
        t.equal(t.page(), 10, "swipe back")
    end },
    { "page turning follows the reader's own settings",
        settings = { page_turns_disable_tap = true, inverse_reading_order = true }, function(t)
        t.goTo(10)
        t.startSession()
        t.tap(0.8, 0.5)
        t.equal(t.page(), 10, "tapping is turned off")
        t.swipe(0.8, 0.5, 0.2, 0.5)
        t.equal(t.page(), 9, "swiping is reversed")
    end },
    { "scroll mode scrolls", settings = { copt_view_mode = 1 }, function(t)
        t.goTo(10)
        t.startSession()
        local before = t.ui().rolling.current_pos
        t.tap(0.8, 0.5)
        local after = t.ui().rolling.current_pos
        t.check(after > before, "tap did not scroll")
        t.drag(0.5, 0.7, 0.5, 0.3)
        t.check(t.ui().rolling.current_pos > after, "drag did not scroll")
        t.equal(#t.windows(), 0, "windows")
    end },
    { "a tap on a link turns the page", function(t)
        t.goTo(5)
        t.startSession()
        t.tap(0.5, 0.4)
        t.equal(t.page(), 6, "page")
    end },
    { "a tap on a highlight turns the page", function(t)
        t.goTo(10)
        t.holdAndDrag(0.2, 0.4, 0.8, 0.5)
        t.tapText("Highlight")
        t.equal(#t.ui().annotation.annotations, 1, "highlights")
        t.tap(0.5, 0.405)
        t.check(#t.windows() > 0, "nothing opened before the session")
        t.closeWindows()
        t.startSession()
        t.tap(0.5, 0.405)
        t.equal(t.page(), 11, "page")
        t.equal(#t.windows(), 0, "windows")
    end },
    { "a bookmark gesture works, also in the menu area", function(t)
        t.startSession()
        t.tap(0.95, 0.05) -- the default corner for bookmarks
        t.check(t.isBookmarked(), "not bookmarked")
        t.equal(#t.windows(), 0, "windows")
        t.tap(0.95, 0.05)
        t.check(not t.isBookmarked(), "still bookmarked")
    end },
    { "light gestures work", function(t)
        t.startSession()
        local brightness, warmth = t.brightness(), t.warmth()
        t.swipe(0.05, 0.7, 0.05, 0.3)
        t.check(t.brightness() > brightness, "not brighter")
        t.swipe(0.95, 0.7, 0.95, 0.3)
        t.check(t.warmth() > warmth, "not warmer")
        brightness, warmth = t.brightness(), t.warmth()
        t.swipe(0.05, 0.3, 0.05, 0.7)
        t.check(t.brightness() < brightness, "not dimmer")
        t.swipe(0.95, 0.3, 0.95, 0.7)
        t.check(t.warmth() < warmth, "not cooler")
        t.tap(0.05, 0.95)
        t.equal(t.brightness(), 0, "light")
        t.assign("two_finger_swipe_east", { set_frontlight = 20, set_frontlight_warmth = 10 })
        t.twoFingerSwipe(0.2, 0.4, 0.8, 0.4)
        t.equal(t.brightness(), 20, "brightness")
        t.equal(t.warmth(), 10, "warmth")
    end },
    { "the plugin adds no brightness gestures", function(t)
        t.assign("one_finger_swipe_left_edge_up", nil)
        t.startSession()
        local brightness = t.brightness()
        t.swipe(0.05, 0.7, 0.05, 0.3)
        t.equal(t.brightness(), brightness, "brightness")
    end },
    { "a gesture for the brightness dialog works", function(t)
        t.startSession()
        t.multiswipe({ 0.7, 0.3 }, { 0.7, 0.6 }, { 0.2, 0.6 })
        t.check(lightDialog(t), "no brightness dialog")
    end },
    { "a screen refresh gesture works", function(t)
        t.startSession()
        local screen, refreshes = require("device").screen, 0
        local refresh = screen.refreshFullImp
        screen.refreshFullImp = function(...) refreshes = refreshes + 1; return refresh(...) end
        t.swipe(0.5, 0.5, 0.62, 0.58)
        t.check(refreshes > 0, "no full refresh")
        t.equal(#t.windows(), 0, "windows")
    end },
    { "sleep and power off gestures work", function(t)
        local done = {}
        local handlers = require("ui/uimanager").event_handlers
        handlers.Suspend = function() table.insert(done, "sleep") end
        handlers.PowerOff = function() table.insert(done, "power off") end
        t.assign("two_finger_swipe_east", { suspend = true })
        t.assign("two_finger_swipe_west", { poweroff = true })
        t.startSession()
        t.twoFingerSwipe(0.2, 0.4, 0.8, 0.4)
        t.equal(done[1], "sleep")
        t.twoFingerSwipe(0.8, 0.4, 0.2, 0.4)
        t.equal(done[2], "power off")
    end },
}
