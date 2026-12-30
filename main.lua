--[[--
Focus: blocks everything except a few allowed actions for a chosen time.

During a focus session this plugin takes over the `handleEvent` method of the
one ReaderUI instance showing the book, and decides what each gesture may do.
Other windows are left alone, so popups can be dismissed as usual, and blocking
is back as soon as they close. Nothing about a session is ever saved.

SPDX-License-Identifier: AGPL-3.0-only

@module koplugin.Focus
--]]--

local ButtonDialog = require("ui/widget/buttondialog")
local Device = require("device")
local Dispatcher = require("dispatcher")
local Event = require("ui/event")
local InfoMessage = require("ui/widget/infomessage")
local InputDialog = require("ui/widget/inputdialog")
local Notification = require("ui/widget/notification")
local SpinWidget = require("ui/widget/spinwidget")
local UIManager = require("ui/uimanager")
local Version = require("version")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local exitphrase = require("exitphrase")
local logger = require("logger")
local T = require("ffi/util").template
local _ = require("gettext")
local C_ = _.pgettext

local MINUTES_SETTING = "focus_session_minutes"
local DEFAULT_MINUTES = 30
local MIN_MINUTES = 1
local MAX_MINUTES = 180

local MIN_KOREADER = "v2026.07.1"
local ISSUES_URL = "https://github.com/hundredpinbowling/focus.koplugin/issues"

-- Dispatcher actions a gesture may trigger during a session.
local ALLOWED_ACTIONS = {
    toggle_bookmark = true,
    show_frontlight_dialog = true,
    toggle_frontlight = true,
    set_frontlight = true,
    increase_frontlight = true,
    decrease_frontlight = true,
    set_frontlight_warmth = true,
    increase_frontlight_warmth = true,
    decrease_frontlight_warmth = true,
    full_refresh = true,
    suspend = true,
    poweroff = true,
}

-- KOReader's own touch zones that turn (or scroll) pages.
local PAGE_TURN_ZONES = {
    tap_forward = true,
    tap_backward = true,
    paging_swipe = true,
    paging_pan = true,
    paging_pan_release = true,
    rolling_swipe = true,
    rolling_pan = true,
    rolling_pan_release = true,
    inertial_scrolling_touch = true,
    inertial_scrolling_tap = true,
}

-- Zones that open the top menu, and those that open the bottom panel.
local TOP_MENU_ZONES = {
    readermenu_tap = true,
    readermenu_ext_tap = true,
    readermenu_swipe = true,
    readermenu_ext_swipe = true,
    readermenu_pan = true,
    readermenu_ext_pan = true,
}
local BOTTOM_PANEL_ZONES = {
    readerconfigmenu_tap = true,
    readerconfigmenu_ext_tap = true,
    readerconfigmenu_swipe = true,
    readerconfigmenu_ext_swipe = true,
    readerconfigmenu_pan = true,
    readerconfigmenu_ext_pan = true,
}

-- Without these a reader could not turn pages or reach the early exit.
local REQUIRED_ZONES = { "tap_forward", "tap_backward", "readermenu_tap", "readermenu_swipe" }

-- Steps on the way to a complete gesture; these never call for a reminder.
local PARTIAL_GESTURES = {
    touch = true,
    pan = true,
    pan_release = true,
    two_finger_pan = true,
    two_finger_pan_release = true,
    inward_pan = true,
    outward_pan = true,
    hold_pan = true,
    hold_release = true,
    two_finger_hold_pan = true,
    two_finger_hold_release = true,
}

local Focus = WidgetContainer:extend{
    name = "focus",
    is_doc_only = true,
    end_time = nil, -- clock time at which the session ends; nil without a session
    menu_drag = nil, -- "top" or "bottom" while a finger drags from that menu's area
}

function Focus:init()
    self:onDispatcherRegisterActions()
    self.ui.menu:registerToMainMenu(self)
    self.on_time_up = function()
        self:abortOnError(function() self:checkTime() end)
    end
    -- Called for any input to any window, before it is handled.
    UIManager.event_hook:registerWidget("InputEvent", self)
end

function Focus:onDispatcherRegisterActions()
    Dispatcher:registerAction("start_focus_session",
        { category = "none", event = "StartFocusSession", title = _("Start focus session"), reader = true })
end

function Focus:addToMainMenu(menu_items)
    menu_items.focus = {
        text = _("Focus session"),
        sorting_hint = "tools",
        callback = function() self:onStartFocusSession() end,
        help_text = self:aboutText(),
    }
end

-- What a bug report needs.
function Focus:aboutText()
    return T(_("Focus %1, KOReader %2\nReport problems at:\n%3"),
        self.version, Version:getShortVersion(), ISSUES_URL)
end

-- Failing safely ----------------------------------------------------------

-- The plugin relies on KOReader internals that an update may change. Returns
-- why a session would not work properly, or nil if all is well.
function Focus:findProblem()
    if not Device:isTouchDevice() then return _("Focus needs a touchscreen.") end
    local version = Version:getNormalizedCurrentVersion()
    -- Builds of unknown version (nil or 0) are judged by the checks below alone.
    if version and version > 0 and version < Version:getNormalizedVersion(MIN_KOREADER) then
        return T(_("Focus needs KOReader %1 or newer."), MIN_KOREADER)
    end

    local function missing(what)
        return T(_("This version of Focus does not work with this version of KOReader (missing: %1)."), what)
    end
    local ui = self.ui
    local needed = {
        { UIManager, "UIManager", "isWidgetShown", "function" },
        { ui, "ui", "handleEvent", "function" },
        { ui, "ui", "onGesture", "function" },
        { ui, "ui", "active_widgets", "table" },
        { ui, "ui", "_ordered_touch_zones", "table" },
        { ui.bookmark, "bookmark", "isPageBookmarked", "function" },
        { ui.bookmark, "bookmark", "onToggleBookmark", "function" },
    }
    if ui.gestures then -- readers may have turned this plugin off
        table.insert(needed, { ui.gestures, "gestures", "gestures", "table" })
        table.insert(needed, { ui.gestures, "gestures", "gestureAction", "function" })
    end
    for _i, need in ipairs(needed) do
        local owner, owner_name, field, kind = unpack(need, 1, 4)
        if type(owner) ~= "table" or type(owner[field]) ~= kind then
            return missing(owner_name .. "." .. field)
        end
    end

    local zones = {}
    for _i, zone in ipairs(ui._ordered_touch_zones) do
        if not (zone.def and zone.def.id and zone.gs_range and zone.gs_range.match and zone.handler) then
            return missing("touch zones")
        end
        zones[zone.def.id] = true
    end
    for _i, id in ipairs(REQUIRED_ZONES) do
        if not zones[id] then return missing(id) end
    end
end

-- If something goes wrong during a session: rather unblock everything than
-- leave the reader stuck, or let the error take KOReader down.
function Focus:abortOnError(action)
    local ok, err = xpcall(action, debug.traceback)
    if ok then return end
    logger.err("Focus: session ended by an error:", err)
    self:endSession()
    UIManager:show(InfoMessage:new{
        text = T(_("Something went wrong, so the focus session has ended.\n\n%1\n\n%2"),
            tostring(err):match("^[^\n]*"), self:aboutText()),
    })
end

-- Starting ----------------------------------------------------------------

local function clampMinutes(minutes)
    minutes = math.floor(tonumber(minutes) or DEFAULT_MINUTES)
    return math.max(MIN_MINUTES, math.min(MAX_MINUTES, minutes))
end

function Focus:onStartFocusSession()
    if self.end_time then return true end
    local problem = self:findProblem()
    if problem then
        logger.warn("Focus: no session started:", problem)
        UIManager:show(InfoMessage:new{
            text = T(_("%1\n\nTo be safe, no session was started.\n\n%2"), problem, self:aboutText()),
        })
        return true
    end
    UIManager:show(SpinWidget:new{
        title_text = _("Focus session"),
        info_text = self:explanation(),
        value = clampMinutes(G_reader_settings:readSetting(MINUTES_SETTING)),
        value_min = MIN_MINUTES,
        value_max = MAX_MINUTES,
        value_hold_step = 10,
        wrap = false,
        unit = C_("Time", "min"),
        cancel_text = _("Cancel"),
        ok_text = _("Start"),
        ok_always_enabled = true,
        callback = function(spin)
            local minutes = clampMinutes(spin.value)
            G_reader_settings:saveSetting(MINUTES_SETTING, minutes)
            self:startSession(minutes)
        end,
    })
    return true
end

function Focus:explanation()
    local way_out = self.ui.menu.activation_menu == "swipe"
        and _("Swipe down from the top of the screen for the time left, or to end early.")
        or _("Tap the top of the screen for the time left, or to end early.")
    return _("Until the time is up, only turning pages, bookmarking, adjusting the light and sleep work.")
        .. "\n\n" .. way_out
end

function Focus:startSession(minutes)
    if self.end_time then return end
    -- These modes of paged documents turn page-turn gestures into skimming.
    local paging = self.ui.paging
    if paging and paging.bookmark_flipping_mode then paging:onToggleBookmarkFlipping() end
    if paging and paging.page_flipping_mode then paging:onTogglePageFlipping() end

    self:activate(os.time() + minutes * 60)
end

function Focus:activate(end_time)
    self.end_time = end_time
    self:takeOverEvents()
    self:checkTime()
end

-- KOReader reloads the open book by itself some time after a change of font or
-- layout, which replaces this instance. The session then moves to the new one,
-- through the class (in memory only).
function Focus:onPreserveCurrentSession()
    if self.end_time then
        Focus.moving_session = { file = self.ui.document.file, end_time = self.end_time }
    end
end

function Focus:onReaderReady()
    local moving = Focus.moving_session
    Focus.moving_session = nil
    if moving and moving.file == self.ui.document.file then
        self:activate(moving.end_time)
    end
end

-- Time and endings --------------------------------------------------------

function Focus:minutesLeft()
    return math.max(1, math.ceil((self.end_time - os.time()) / 60))
end

function Focus:timeLeftText()
    return T(_("%1 min left"), self:minutesLeft())
end

-- Ends the session if its time is up. Scheduled tasks stand still while the
-- device sleeps, so this is also called on wake; onInputEvent covers any input.
function Focus:checkTime()
    if not self.end_time then return end
    UIManager:unschedule(self.on_time_up)
    local seconds_left = self.end_time - os.time()
    if seconds_left <= 0 then
        self:endSession()
    else
        UIManager:scheduleIn(seconds_left, self.on_time_up)
    end
end

function Focus:onInputEvent()
    if self.end_time and os.time() >= self.end_time then
        self:endSession()
    end
end

function Focus:onResume()
    self:checkTime()
end
Focus.onLeaveStandby = Focus.onResume

-- The only way a session ends. Safe to call at any time.
function Focus:endSession()
    if not self.end_time then return end
    self.end_time = nil
    UIManager:unschedule(self.on_time_up)
    self:giveBackEvents()
    self.menu_drag = nil
    self:closeWindow("panel")
    self:closeWindow("exit_dialog")
    self:closeWindow("reminder")
end

-- The window may be gone already, by a tap outside it or a timeout. Closing it
-- again would refresh the screen where it was.
function Focus:closeWindow(name)
    if UIManager:isWidgetShown(self[name]) then
        UIManager:close(self[name])
    end
    self[name] = nil
end

function Focus:onCloseDocument()
    self:endSession()
end

function Focus:onCloseWidget()
    self:endSession()
end

-- Blocking ----------------------------------------------------------------

function Focus:takeOverEvents()
    self.taken_over = {}
    local function takeOver(widget, filter)
        local previous = rawget(widget, "handleEvent")
        local original = widget.handleEvent
        local function handleEvent(this, event)
            if self.end_time and filter(event) then return true end
            return original(this, event)
        end
        widget.handleEvent = handleEvent
        table.insert(self.taken_over, { widget = widget, ours = handleEvent, previous = previous })
    end

    takeOver(self.ui, function(event)
        if event.handler == "onGesture" then
            self:abortOnError(function() self:handleGesture(event.args[1]) end)
            return true
        elseif event.handler == "onEndOfBook" then
            -- KOReader's own end of book action then runs without a session.
            self:endSession()
        end
    end)
    -- These get gestures that the topmost window ignores, even below a popup.
    for _i, widget in ipairs(self.ui.active_widgets) do
        takeOver(widget, function(event) return event.handler == "onGesture" end)
    end
end

function Focus:giveBackEvents()
    for _i, entry in ipairs(self.taken_over) do
        -- If something else has wrapped our function since, leave it in place:
        -- without a session it only passes events on.
        if rawget(entry.widget, "handleEvent") == entry.ours then
            entry.widget.handleEvent = entry.previous
        end
    end
    self.taken_over = nil
end

-- Goes through the touch zones in KOReader's own order of priority. Zones not
-- mentioned here (links, highlights, status bar, other plugins) are treated as
-- if they weren't there.
function Focus:handleGesture(ges)
    -- A slow drag has no swipe at its end, so it is answered on release.
    local drag = self.menu_drag
    if drag and ges.ges == "pan" then return end
    self.menu_drag = nil
    if drag and ges.ges == "pan_release" then
        if drag == "top" then self:showPanel() else self:showReminder() end
        return
    end

    local blocked = false -- if so, only the top menu area can still answer it
    for _i, zone in ipairs(self.ui._ordered_touch_zones) do
        local id = zone.def.id
        if TOP_MENU_ZONES[id] then
            if zone.gs_range:match(ges) and self:opensMenu(ges, "south") then
                if ges.ges == "pan" then
                    self.menu_drag = "top"
                else
                    self:cancelPan()
                    self:showPanel()
                end
                return
            end
        elseif not blocked then
            if BOTTOM_PANEL_ZONES[id] then
                blocked = zone.gs_range:match(ges) and self:opensMenu(ges, "north")
                if blocked and ges.ges == "pan" then self.menu_drag = "bottom" end
            elseif PAGE_TURN_ZONES[id] then
                if zone.gs_range:match(ges) and zone.handler(ges) then return end
            elseif self:isAssignableGesture(id) and zone.gs_range:match(ges) then
                local handled
                handled, blocked = self:runAssignedActions(zone, ges)
                if handled and not blocked then return end
            end
        end
    end
    if not PARTIAL_GESTURES[ges.ges] then
        self:cancelPan()
        self:showReminder()
    end
end

-- Whether KOReader would open a menu for this gesture in that menu's area,
-- given the reader's choice between tapping and swiping.
function Focus:opensMenu(ges, direction)
    local activation = self.ui.menu.activation_menu
    if ges.ges == "tap" then
        return activation ~= "swipe"
    end
    return activation ~= "tap" and ges.direction == direction
end

-- In scroll mode the page follows the finger before the swipe is recognised.
function Focus:cancelPan()
    self.ui:handleEvent(Event:new("HandledAsSwipe"))
end

function Focus:isAssignableGesture(zone_id)
    local gestures = self.ui.gestures
    if not gestures then return false end
    if zone_id == "multiswipe" then
        return gestures.multiswipes_enabled -- otherwise it offers to turn them on
    end
    return gestures.gestures[zone_id] ~= nil
end

local function areAllAllowed(actions)
    for name in pairs(actions) do
        if name ~= "settings" and not ALLOWED_ACTIONS[name] then return false end
    end
    for _i, name in ipairs(actions.settings and actions.settings.order or {}) do
        if not ALLOWED_ACTIONS[name] then return false end
    end
    return true
end

-- Lets the Gestures plugin handle a gesture, since only it knows which one it
-- is (by direction, length...), but steps in before it runs a blocked action.
function Focus:runAssignedActions(zone, ges)
    local gestures = self.ui.gestures
    local previous = rawget(gestures, "gestureAction")
    local original = gestures.gestureAction
    local blocked = false
    gestures.gestureAction = function(this, name, ...)
        local actions = this.gestures[name]
        local ignored = ges.ges == "hold" and this.ignore_hold_corners
        if actions and not ignored and not areAllAllowed(actions) then
            blocked = true
            return true
        end
        return original(this, name, ...)
    end
    local ok, handled = pcall(zone.handler, ges)
    gestures.gestureAction = previous -- also after an error, or it would go on blocking
    if not ok then error(handled, 0) end
    return handled, blocked
end

function Focus:showReminder()
    self:closeWindow("reminder")
    self.reminder = Notification:new{
        text = T(_("Focus session: %1"), self:timeLeftText()),
        -- Any gesture closes a notification, including the release that ends
        -- the very long-press it answers. Wait for the next complete one.
        onGesture = function(this, ges)
            return not PARTIAL_GESTURES[ges.ges] and Notification.onGesture(this, ges)
        end,
    }
    UIManager:show(self.reminder)
end

-- Focus panel -------------------------------------------------------------

function Focus:showPanel()
    local function button(text, callback, enabled)
        return {{
            text = text,
            enabled = enabled,
            callback = function()
                self:closeWindow("panel")
                if callback then callback() end
            end,
        }}
    end
    self:closeWindow("panel")
    self.panel = ButtonDialog:new{
        title = self:timeLeftText(),
        title_align = "center",
        width_factor = 0.7,
        buttons = {
            button(self.ui.bookmark:isPageBookmarked() and _("Remove bookmark") or _("Add bookmark"), function()
                self.ui.bookmark:onToggleBookmark()
            end),
            button(_("Brightness"), function()
                self.ui:handleEvent(Event:new("ShowFlDialog"))
            end, Device:hasFrontlight()),
            button(_("End early"), function() self:showExitDialog() end),
            button(_("Close")),
        },
    }
    UIManager:show(self.panel)
end

-- Early exit --------------------------------------------------------------

function Focus:showExitDialog()
    local phrase = exitphrase.generate()
    self.exit_dialog = InputDialog:new{
        title = _("End focus session early"),
        description = T(_("To end the session, type:\n%1"), phrase),
        buttons = {{
            {
                text = _("Cancel"),
                id = "close",
                callback = function() self:closeWindow("exit_dialog") end,
            },
            {
                text = _("End session"),
                is_enter_default = true,
                callback = function()
                    if exitphrase.matches(self.exit_dialog:getInputText(), phrase) then
                        self:endSession()
                    else
                        UIManager:show(Notification:new{ text = _("That is not the phrase") })
                    end
                end,
            },
        }},
    }
    UIManager:show(self.exit_dialog)
    self.exit_dialog:onShowKeyboard()
end

return Focus
