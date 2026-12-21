-- Readeck Favorite corner v1.1.0 | KOReader user patch (LuaJIT / Lua 5.1)
-- Replace 2-five-star-corner.lua in koreader/patches/ and restart.
-- Only documents stored in the configured Readeck folder are affected.
-- Favorite = KOReader rating 5; tapping a favorite removes its local rating.

-- SETTINGS -----------------------------------------------------------------
local CORNER = "right" -- "left" or "right", physical screen corner (upper)
local ZONE_WIDTH = 0.125 -- default gesture size
local ZONE_HEIGHT = 0.125 -- default gesture size
local SHOW_CONFIRMATION = true
local READECK_FOLDER = nil -- nil = the Readeck plugin's configured folder
-- Optional explicit path, for example: "/mnt/us/Readeck"
local INCLUDE_SUBFOLDERS = false
-- END SETTINGS -------------------------------------------------------------

local ReaderUI = require("apps/reader/readerui")
local BookList = require("ui/widget/booklist")
local Device = require("device")
local UIManager = require("ui/uimanager")
local Notification = require("ui/widget/notification")
local logger = require("logger")
local DataStorage = require("datastorage")
local LuaSettings = require("luasettings")
local unpack = unpack or table.unpack
local function pack(...) return { n = select("#", ...), ... } end

if ReaderUI._five_star_corner_v1 then return end
ReaderUI._five_star_corner_v1 = true

local function notify(text, timeout)
    UIManager:show(Notification:new{ text = text, timeout = timeout or 1.2 })
end

local function normalize(path)
    if type(path) ~= "string" or path:sub(1, 1) ~= "/" then return nil end
    local parts = {}
    for part in path:gmatch("[^/]+") do
        if part == ".." then table.remove(parts)
        elseif part ~= "." then parts[#parts + 1] = part end
    end
    local result = "/" .. table.concat(parts, "/")
    return result ~= "/" and result or nil
end

local function readeckFolder(ui)
    if READECK_FOLDER ~= nil then return normalize(READECK_FOLDER) end
    -- Prefer the running plugin so a changed folder takes effect immediately.
    if ui.readeck and ui.readeck.directory ~= nil then
        return normalize(ui.readeck.directory)
    end
    local ok, settings = pcall(function()
        return LuaSettings:open(DataStorage:getSettingsDir() .. "/readeck.lua")
            :readSetting("readeck", {})
    end)
    return ok and type(settings) == "table" and normalize(settings.directory) or nil
end

local function isReadeckDocument(ui)
    local path = normalize(ui.document and ui.document.file)
    if not path then return false end
    local root = readeckFolder(ui)
    if not root then return false end
    local parent = path:match("^(.*)/[^/]+$")
    return parent == root or INCLUDE_SUBFOLDERS and path:sub(1, #root + 1) == root .. "/"
end

function ReaderUI:onCornerToggleFavorite()
    if not self.doc_settings or not isReadeckDocument(self) then return false end
    local settings = self.doc_settings
    local previous = settings:readSetting("summary")
    local summary = type(previous) == "table" and previous or {}
    local previous_rating = summary.rating
    local was_favorite = tonumber(previous_rating) == 5
    if was_favorite then summary.rating = nil else summary.rating = 5 end
    settings:saveSetting("summary", summary)

    -- Use the live document settings, exactly like KOReader's rating screen.
    -- Opening a second sidecar object here could overwrite current reading data.
    local ok, saved = pcall(settings.flush, settings)
    if not ok or not saved then
        summary.rating = previous_rating
        if previous == nil then
            settings:delSetting("summary")
        else
            settings:saveSetting("summary", previous)
        end
        logger.warn("Readeck Favorite corner: could not save favorite")
        notify("Could not save the Favorite change. Please try again.", 3)
        return true -- consume the tap even on failure; do not turn the page
    end

    BookList.setBookInfoCacheProperty(self.document.file, "rating", was_favorite and 0 or 5)
    if SHOW_CONFIRMATION then notify(was_favorite and "Favorite removed" or "Favorite added") end
    return true
end

local original_init = ReaderUI.init
function ReaderUI:init(...)
    local result = pack(original_init(self, ...))
    if Device:isTouchDevice() and isReadeckDocument(self) then
        local width = math.max(0.01, math.min(0.25, tonumber(ZONE_WIDTH) or 0.12))
        local height = math.max(0.01, math.min(0.25, tonumber(ZONE_HEIGHT) or 0.08))
        local id = "five_star_corner_tap"
        -- Register after native modules and plugins. Existing tap handlers can
        -- still run outside this small rectangle. Hold/swipe gestures are unchanged.
        local overrides = {
            "tap_top_left_corner", "tap_top_right_corner",
            "readermenu_tap", "readermenu_ext_tap",
            "readerconfigmenu_tap", "readerconfigmenu_ext_tap",
            "readerfooter_tap", "tap_forward", "tap_backward",
        }
        local seen = {}
        for _, name in ipairs(overrides) do seen[name] = true end
        for name, zone in pairs(self._zones or {}) do
            if name ~= id and not seen[name] and zone.def and zone.def.ges == "tap" then
                overrides[#overrides + 1] = name
                seen[name] = true
            end
        end
        self:registerTouchZones({{
            id = id,
            ges = "tap",
            screen_zone = {
                ratio_x = CORNER == "right" and 1 - width or 0,
                ratio_y = 0, ratio_w = width, ratio_h = height,
            },
            overrides = overrides,
            handler = function() return self:onCornerToggleFavorite() end,
        }})
    end
    return unpack(result, 1, result.n)
end

-- End of complete patch.
