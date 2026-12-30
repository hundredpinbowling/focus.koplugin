-- The pictures in the README. The text is from Thoreau's Walden (1854).
local function shot(name, show)
    return { name, book = "walden.html", function(t)
        t.startSession()
        t.pass(12)
        show(t)
        t.screenshot(name)
    end }
end

return {
    shot("focus-panel", function(t) t.openPanel() end),
    shot("reminder", function(t) t.hold(0.5, 0.5) end),
    shot("early-exit", function(t) t.openExit() end),
}
