-- Each kind of blocked action has no effect except for the reminder.

local function blocks(name, attempt, options)
    local test = { name .. " is blocked", function(t)
        t.goTo(10)
        t.startSession()
        t.checkBlocked(name, function() attempt(t) end)
    end }
    for k, v in pairs(options or {}) do test[k] = v end
    return test
end

-- A gesture with this action assigned, as in KOReader's gesture manager.
local function blocksAction(name, action, value)
    return blocks(name, function(t)
        t.assign("two_finger_swipe_east", { [action] = value == nil and true or value })
        t.twoFingerSwipe(0.2, 0.4, 0.8, 0.4)
    end)
end

return {
    blocks("long-pressing a word", function(t) t.hold(0.5, 0.5) end),
    blocks("long-pressing the status bar", function(t) t.hold(0.5, 0.99) end),
    { "selecting text is blocked", function(t)
        t.startSession()
        t.checkBlocked("selecting", function() t.holdAndDrag(0.2, 0.4, 0.8, 0.5) end)
        t.equal(#t.ui().annotation.annotations, 0, "highlights")
    end },
    blocks("pinching", function(t) t.pinch() end),
    blocks("spreading", function(t) t.spread() end),
    blocks("tapping the bottom panel area", function(t) t.tap(0.5, 0.9) end),
    blocks("swiping up from the bottom", function(t) t.swipe(0.5, 0.95, 0.5, 0.5) end),
    blocks("dragging slowly up from the bottom", function(t) t.drag(0.5, 0.95, 0.5, 0.5) end),
    blocks("tapping the status bar", function(t) t.tap(0.5, 0.99) end),
    blocks("the 10-page jump", function(t) t.doubleTap(0.8, 0.5) end, { settings = { disable_double_tap = false } }),
    blocks("a screenshot", function(t) t.twoFingerTap(0.05, 0.05, 0.95, 0.95) end),
    blocks("a default multiswipe", function(t) t.multiswipe({ 0.3, 0.6 }, { 0.3, 0.3 }, { 0.8, 0.3 }) end),
    blocks("the offer to turn on multiswipes", function(t)
        t.ui().gestures.multiswipes_enabled = nil
        t.multiswipe({ 0.3, 0.6 }, { 0.3, 0.3 }, { 0.8, 0.3 })
    end),
    blocksAction("the table of contents", "toc"),
    blocksAction("the bookmarks list", "bookmarks"),
    blocksAction("search", "fulltext_search"),
    blocksAction("skimming", "skim"),
    blocksAction("the next chapter", "next_chapter"),
    blocksAction("page jump", "page_jmp", 1),
    blocksAction("night mode", "night_mode"),
    blocksAction("history", "history"),
    blocksAction("favourites", "favorites"),
    blocksAction("the file browser", "filemanager"),
    blocksAction("opening the previous book", "open_previous_document"),
    blocksAction("KOReader's menu", "show_menu"),
    blocksAction("the bottom panel", "show_config_menu"),
    blocksAction("restarting from a gesture", "restart"),
    blocksAction("an action that doesn't exist", "made_up_action"),
    { "a gesture mixing allowed and blocked actions does nothing at all", function(t)
        t.assign("two_finger_swipe_east", { toggle_bookmark = true, toc = true })
        t.assign("two_finger_swipe_west", { toggle_bookmark = true, toggle_frontlight = true,
            settings = { order = { "toggle_bookmark", "toggle_frontlight", "night_mode" } } })
        t.startSession()
        t.checkBlocked("mixed", function() t.twoFingerSwipe(0.2, 0.4, 0.8, 0.4) end)
        t.checkBlocked("mixed, by order", function() t.twoFingerSwipe(0.8, 0.4, 0.2, 0.4) end)
    end },
    { "other plugins' gestures are blocked by default", function(t)
        local used = 0
        local function use() used = used + 1; return true end
        local everywhere = { ratio_x = 0, ratio_y = 0, ratio_w = 1, ratio_h = 1 }
        t.ui():registerTouchZones({
            { id = "other_hold", ges = "hold", screen_zone = everywhere, handler = use, overrides = { "readerhighlight_hold" } },
            { id = "other_tap", ges = "tap", screen_zone = everywhere, handler = use, overrides = { "tap_forward", "tap_link" } },
        })
        t.hold(0.5, 0.5)
        t.equal(used, 1, "uses before the session")
        t.startSession()
        t.checkBlocked("other plugin", function() t.hold(0.5, 0.5) end)
        local page = t.page()
        t.tap(0.5, 0.5)
        t.equal(used, 1, "uses during the session")
        t.equal(t.page(), page + 1, "page")
    end },
    { "the reminder shows the time left and goes away by itself", function(t)
        t.startSession()
        t.pass(12)
        t.hold(0.5, 0.5)
        t.check(t.see("^Focus session: 18 min left$"))
        t.wait(2.2)
        t.equal(#t.windows(), 0, "windows")
    end },
    { "repeated blocked actions show one reminder", function(t)
        t.startSession()
        for _ = 1, 4 do t.hold(0.5, 0.5) end
        t.pinch()
        t.equal(#t.windows(), 1, "windows")
    end },
    { "blocking works in paged documents", book = "book.pdf", function(t)
        t.goTo(10)
        t.startSession()
        t.checkBlocked("long-press", function() t.hold(0.5, 0.5) end)
        t.checkBlocked("bottom panel", function() t.tap(0.5, 0.9) end)
        t.checkBlocked("spread", function() t.spread() end)
    end },
    { "skimming by page flipping ends when a session starts", book = "book.pdf", function(t)
        t.goTo(10)
        t.tap(0.05, 0.05) -- the default corner for page flipping
        t.check(t.ui().paging.page_flipping_mode, "not flipping")
        t.startSession()
        t.swipe(0.8, 0.5, 0.2, 0.5)
        t.equal(t.page(), 11, "page")
    end },
}
