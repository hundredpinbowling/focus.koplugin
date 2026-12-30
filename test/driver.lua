--[[
Drives a real KOReader as a reader would, from inside its own event loop.

test/run installs this file as two KOReader user patches: "1-driver.lua" runs
before KOReader has read its settings, "2-driver.lua" just before it opens the
book. Touches are pushed into SDL's own queue, so they take the same path as
real ones. Only the clock is faked, and the light is KOReader's simulated one.
]]

local profile = os.getenv("FOCUS_TEST_PROFILE")
local specs_dir = os.getenv("FOCUS_TEST_SPECS")
local phase = tonumber(os.getenv("FOCUS_TEST_PHASE"))
local test = dofile(specs_dir .. "/" .. os.getenv("FOCUS_TEST_SPEC") .. ".lua")[tonumber(os.getenv("FOCUS_TEST_INDEX"))]

if not _G.focus_test_clock then
    ---------------------------------------------------------------- early stage
    local clock = { slept = 0, awake = 0 }
    _G.focus_test_clock = clock

    local real_time = os.time
    os.time = function(t) -- luacheck: ignore
        if t then return real_time(t) end
        return real_time() + clock.slept + clock.awake
    end
    -- KOReader's scheduler runs on a clock that stands still during sleep.
    local time = require("ui/time")
    local real_now = time.now
    time.now = function() return real_now() + time.s(clock.awake) end

    if phase == 1 then
        local settings = {
            color_rendering = true,
            quickstart_shown_version = 9999999999,
            virtual_keyboard_enabled = true, -- there is no keyboard on a Clara HD
            multiswipes_enabled = true,
            auto_suspend_timeout_seconds = -1, -- would notice the jumps in time
            kopt_page_scroll = 0, -- show whole pages of paged documents
            kopt_zoom_mode_genus = 4,
            kopt_zoom_mode_type = 2,
            screensaver_type = "disable",
            screensaver_delay = "disable",
        }
        for k, v in pairs(test.settings or {}) do settings[k] = v end
        local file = assert(io.open(profile .. "/home/settings.reader.lua", "w"))
        file:write("return ", require("dump")(settings), "\n")
        file:close()
    end
    arg[#arg + 1] = profile .. "/books/" .. (test.book or "book.html")
    return
end

-------------------------------------------------------------------- late stage
local clock = _G.focus_test_clock
local ffi = require("ffi")
local Device = require("device")
local Event = require("ui/event")
local ReaderUI = require("apps/reader/readerui")
local SDL = require("ffi/SDL3")
local UIManager = require("ui/uimanager")

ffi.cdef("bool SDL_PushEvent(union SDL_Event *event);")

-- Input timestamps must agree with the shifted clock.
Device.input:registerEventAdjustHook(function(_, ev)
    ev.time.sec = ev.time.sec + clock.awake
end)

local t = {}
local co

local function finish(result)
    local file = assert(io.open(profile .. "/result", "w"))
    file:write(result)
    file:close()
    io.stdout:flush()
    os.exit(0, false)
end

function t.wait(seconds)
    UIManager:scheduleIn(seconds or 0.05, function()
        local ok, err = coroutine.resume(co)
        if not ok then
            finish(debug.traceback(co, tostring(err)) .. "\n")
        elseif coroutine.status(co) == "dead" then
            finish("ok")
        end
    end)
    coroutine.yield()
end

-- Ends this process; the test's next function continues in a new one.
function t.restart()
    G_reader_settings:flush()
    finish("restart")
end

------------------------------------------------------------------------- touch

-- KOReader runs no scheduled tasks while a finger is down, so touches are
-- queued with a due time and handed to SDL while KOReader waits for input.
local touches, touch_time = {}, 0
local monotonic = require("ui/time").monotonic
local time = require("ui/time")
local input = Device.input.input
local waitForEvent = input.waitForEvent

function input.waitForEvent(sec, usec)
    local touch = touches[1]
    if not touch then return waitForEvent(sec, usec) end
    local due_in = math.max(0, touch.due - monotonic())
    if sec and time.s(sec) + time.us(usec) < due_in then return waitForEvent(sec, usec) end
    local ok, ev = waitForEvent(time.split_s_us(due_in))
    if ok or #touches == 0 then return ok, ev end
    if monotonic() >= touch.due then
        table.remove(touches, 1)
        assert(SDL.SDL.SDL_PushEvent(touch.event))
    end
    return waitForEvent(0, 0)
end

local function finger(kind, id, x, y)
    local ev = ffi.new("union SDL_Event")
    ev.type = SDL.SDL["SDL_EVENT_FINGER_" .. kind]
    ev.tfinger.fingerID = id
    ev.tfinger.x, ev.tfinger.y = x, y
    table.insert(touches, { event = ev, due = touch_time })
end

local function pause(seconds) touch_time = touch_time + time.s(seconds) end

-- Runs a function that queues touches, then waits until they have been handled.
local function touch(queue, settle)
    touch_time = monotonic()
    queue()
    while #touches > 0 do t.wait(0.03) end
    t.wait(settle or 0.3)
end

-- Moves one or two fingers along paths of screen ratios: { {x, y}, {x, y}, ... }
local function drag(paths)
    touch(function()
        for id, path in ipairs(paths) do finger("DOWN", id, path[1][1], path[1][2]) end
        pause(0.03)
        for i = 2, #paths[1] do
            for step = 1, 4 do
                for id, path in ipairs(paths) do
                    local a, b = path[i - 1], path[i]
                    finger("MOTION", id, a[1] + (b[1] - a[1]) * step / 4, a[2] + (b[2] - a[2]) * step / 4)
                end
                pause(0.02)
            end
        end
        for id, path in ipairs(paths) do finger("UP", id, path[#path][1], path[#path][2]) end
    end)
end

local function press(x, y, seconds)
    finger("DOWN", 1, x, y)
    pause(seconds)
    finger("UP", 1, x, y)
end

function t.tap(x, y)
    touch(function() press(x, y, 0.03) end, 0.12)
end

function t.doubleTap(x, y)
    touch(function()
        press(x, y, 0.03)
        pause(0.08)
        press(x, y, 0.03)
    end)
end

function t.hold(x, y)
    touch(function() press(x, y, 0.7) end)
end

-- A slow movement: long enough not to count as a swipe.
function t.drag(x1, y1, x2, y2)
    touch(function()
        finger("DOWN", 1, x1, y1)
        for step = 1, 12 do
            pause(0.1)
            finger("MOTION", 1, x1 + (x2 - x1) * step / 12, y1 + (y2 - y1) * step / 12)
        end
        finger("UP", 1, x2, y2)
    end)
end

function t.holdAndDrag(x1, y1, x2, y2)
    touch(function()
        finger("DOWN", 1, x1, y1)
        pause(0.7)
        for step = 1, 4 do
            finger("MOTION", 1, x1 + (x2 - x1) * step / 4, y1 + (y2 - y1) * step / 4)
            pause(0.05)
        end
        finger("UP", 1, x2, y2)
    end)
end

function t.swipe(x1, y1, x2, y2) drag({ { { x1, y1 }, { x2, y2 } } }) end
function t.multiswipe(...) drag({ { ... } }) end
function t.pinch() drag({ { { 0.2, 0.3 }, { 0.45, 0.48 } }, { { 0.8, 0.7 }, { 0.55, 0.52 } } }) end
function t.spread() drag({ { { 0.45, 0.48 }, { 0.2, 0.3 } }, { { 0.55, 0.52 }, { 0.8, 0.7 } } }) end
function t.twoFingerSwipe(x1, y1, x2, y2)
    drag({ { { x1, y1 }, { x2, y2 } }, { { x1, y1 + 0.2 }, { x2, y2 + 0.2 } } })
end
function t.twoFingerTap(x1, y1, x2, y2) drag({ { { x1, y1 } }, { { x2, y2 } } }) end

--------------------------------------------------------------- what is visible

function t.ui() return ReaderUI.instance end

function t.page()
    local ui = ReaderUI.instance
    return (ui.rolling or ui.paging).current_page
end

function t.goTo(page)
    ReaderUI.instance:handleEvent(Event:new("GotoPage", page))
    t.wait()
end

function t.isBookmarked()
    return ReaderUI.instance.view.dogear_visible and true or false
end

function t.brightness()
    local powerd = Device:getPowerDevice()
    return powerd:isFrontlightOn() and powerd:frontlightIntensity() or 0
end

function t.warmth() return Device:getPowerDevice():frontlightWarmth() end

-- Calls visit(text, tappable) for each text shown in a window.
local function walk(widget, visit, tappable, seen)
    if type(widget) ~= "table" or seen[widget] then return end
    seen[widget] = true
    if widget.ges_events and next(widget.ges_events) and widget.dimen then tappable = widget end
    if type(widget.text) == "string" and widget.text ~= "" then visit(widget.text, tappable) end
    if type(widget.icon) == "string" then visit("icon:" .. widget.icon, tappable) end
    for _, child in ipairs(widget) do walk(child, visit, tappable, seen) end
end

-- All windows above the book, bottom to top.
function t.windows()
    local windows = {}
    for _, window in ipairs(UIManager._window_stack) do
        if window.widget ~= ReaderUI.instance then table.insert(windows, window.widget) end
    end
    return windows
end

function t.texts()
    local texts = {}
    for _, window in ipairs(t.windows()) do
        walk(window, function(text) table.insert(texts, text) end, nil, {})
    end
    return texts
end

-- The first visible text matching a Lua pattern, or nil.
function t.see(pattern)
    for _, text in ipairs(t.texts()) do
        if text:find(pattern) then return text end
    end
end

-- The centre of whatever shows a text, in screen ratios.
local function locate(wanted)
    local target
    for _, window in ipairs(t.windows()) do
        walk(window, function(text, tappable)
            if text == wanted and tappable then target = tappable end
        end, nil, {})
    end
    t.check(target, "nothing to tap called '" .. wanted .. "'")
    local dimen, screen = target.dimen, Device.screen
    return (dimen.x + dimen.w / 2) / screen:getWidth(), (dimen.y + dimen.h / 2) / screen:getHeight()
end

function t.tapText(wanted) t.tap(locate(wanted)) end
function t.holdText(wanted) t.hold(locate(wanted)) end

function t.typeText(text)
    for char in text:gmatch(".") do
        t.tapText(char == " " and "_" or char)
    end
end

-- Puts away whatever is above the book.
function t.closeWindows()
    while #t.windows() > 0 do UIManager:close(t.windows()[#t.windows()]) end
    ReaderUI.instance.highlight:clear()
    t.wait(0.1)
end

-- Used by test/make-screenshots.
function t.screenshot(name)
    UIManager:forceRePaint()
    Device.screen:shot(os.getenv("FOCUS_SCREENSHOTS") .. "/" .. name .. ".png")
end

-- Does something and returns the screen refreshes it caused, one per line.
function t.refreshesDuring(action)
    local refreshes = {}
    local original = UIManager._refresh
    UIManager._refresh = function(this, mode, region, ...)
        if mode then table.insert(refreshes, mode .. " " .. tostring(region or "full screen")) end
        return original(this, mode, region, ...)
    end
    action()
    UIManager._refresh = original
    return table.concat(refreshes, "\n")
end

------------------------------------------------------------------------ checks

function t.check(ok, message)
    if not ok then
        error((message or "check failed") .. "\n  on screen: " .. table.concat(t.texts(), " | "), 2)
    end
end

function t.equal(actual, expected, what)
    if actual ~= expected then
        error(("%s: expected %s, got %s\n  on screen: %s"):format(what or "value", tostring(expected),
            tostring(actual), table.concat(t.texts(), " | ")), 2)
    end
end

----------------------------------------------------------- the world around it

-- Time passes while the device is awake.
function t.pass(minutes)
    clock.awake = clock.awake + minutes * 60
    t.wait(0.1)
end

function t.sleep(minutes)
    UIManager:handleInputEvent("Suspend")
    t.wait(0.1)
    clock.slept = clock.slept + minutes * 60
    UIManager:handleInputEvent("Resume")
    t.wait(0.3)
end

-- Time passes without KOReader being told, as in a light sleep.
function t.skipClock(minutes)
    clock.slept = clock.slept + minutes * 60
end

function t.switchBook(name)
    ReaderUI.instance:switchDocument(profile .. "/books/" .. name)
    t.wait(1)
    t.closeWindows()
end

-- As KOReader does by itself some time after a change of font or layout.
function t.reloadBook()
    ReaderUI.instance:reloadDocument(nil, true)
    t.wait(1)
end

function t.assign(gesture, actions)
    ReaderUI.instance.gestures.gestures[gesture] = actions
end

-- Something KOReader shows by itself, such as a low battery warning.
function t.popup(text)
    UIManager:show(require("ui/widget/confirmbox"):new{ text = text, ok_text = "Understood" })
    t.wait(0.1)
end

------------------------------------------------------------- focus session steps

local REMINDER = "^Focus session: %d+ min left$"

-- Opens KOReader's menu where the plugin adds its item.
function t.openToolsMenu()
    t.tap(0.5, 0.05)
    t.tapText("icon:appbar.tools")
    for _ = 1, 5 do
        if t.see("^Focus session$") then return end
        t.tapText("icon:chevron.right")
    end
    t.check(false, "no 'Focus session' in the menu")
end

function t.openPicker()
    t.assign("hold_bottom_left_corner", { start_focus_session = true })
    t.hold(0.05, 0.95)
    t.check(t.see("^Start$"), "the picker did not open")
end

function t.startSession()
    t.openPicker()
    t.tapText("Start")
    t.equal(#t.windows(), 0, "windows after starting")
end

function t.sessionIsActive()
    if t.see(REMINDER) then t.wait(2.2) end -- let any earlier reminder go
    t.check(not t.see(REMINDER), "the reminder did not go away")
    t.hold(0.5, 0.5)
    local active = t.see(REMINDER) ~= nil
    if not active then -- leave the dictionary or highlight window
        t.closeWindows()
    end
    t.wait(0.1)
    return active
end

-- Fills in the text field without tapping every key.
function t.setInput(text)
    local windows = t.windows()
    for i = #windows, 1, -1 do
        if windows[i].setInputText then return windows[i]:setInputText(text) end
    end
    t.check(false, "no text field")
end

-- The exit phrase, read from the window.
function t.phrase()
    local phrase = (t.see("type:\n") or ""):match("type:\n(.+)$")
    t.check(phrase, "no exit phrase on screen")
    return phrase
end

function t.openExit()
    t.openPanel()
    t.tapText("End early")
    return t.phrase()
end

-- Does something and checks that it had no effect except for the reminder.
function t.checkBlocked(what, attempt)
    local page, brightness, bookmarked = t.page(), t.brightness(), t.isBookmarked()
    local font_size = t.ui().document.configurable.font_size
    attempt()
    t.check(t.see(REMINDER), what .. ": no reminder")
    t.equal(#t.windows(), 1, what .. ": windows")
    t.equal(t.page(), page, what .. ": page")
    t.equal(t.brightness(), brightness, what .. ": brightness")
    t.equal(t.isBookmarked(), bookmarked, what .. ": bookmark")
    t.equal(t.ui().document.configurable.font_size, font_size, what .. ": font size")
end

function t.openPanel()
    t.tap(0.5, 0.05)
    t.check(t.see("^Close$"), "the focus panel did not open")
end

function t.checkMenuOpens()
    t.closeWindows()
    t.tap(0.5, 0.05)
    t.check(t.see("^icon:appbar.tools$"), "KOReader's menu does not open")
    t.closeWindows()
end

function t.checkNothingBlocked()
    t.checkMenuOpens()
    t.goTo(10)
    t.hold(0.5, 0.3)
    t.check(#t.windows() > 0 and not t.see("^Focus session"), "long-press does not work")
    t.closeWindows()
    local font_size = t.ui().document.configurable.font_size
    t.spread()
    t.check(t.ui().document.configurable.font_size > font_size, "spreading does not work")
end

co = coroutine.create(function()
    t.wait(0.5)
    while not ReaderUI.instance do t.wait(0.1) end
    t.wait(0.3)
    for _, window in ipairs(t.windows()) do UIManager:close(window) end -- first-run notices
    t.wait(0.1)
    test[phase + 1](t)
end)
UIManager:nextTick(function()
    local ok, err = coroutine.resume(co)
    if not ok then finish(tostring(err)) end
end)
