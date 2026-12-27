-- Readeck article list v1.1.0 | SimpleUI 3.1.0 + CoverBrowser
-- Install in koreader/patches/ alongside 2-readeck-added-order.lua.
local MODE = "list_image_meta" -- "list_only_meta" for a text-only list
local logger = require("logger")
local function clean(path)
    if type(path) ~= "string" or path:sub(1,1) ~= "/" then return end
    local parts = {}
    for p in path:gmatch("[^/]+") do
        if p == ".." then
            if #parts == 0 then return end
            table.remove(parts)
        elseif p ~= "." then parts[#parts+1] = p end
    end
    if #parts > 0 then return "/" .. table.concat(parts, "/") end
end

local function isReadeck(path)
    local dir = clean(path)
    if not dir then return false end
    local ok, cfg = pcall(function()
        local file = require("datastorage"):getSettingsDir() .. "/readeck.lua"
        return require("luasettings"):open(file):readSetting("readeck", {})
    end)
    return ok and type(cfg) == "table" and clean(cfg.directory) == dir
end

local function installMinutes()
    local list = require("listmenu")
    local builder = list._simpleui_native_build or list._updateItemsBuildUI
    local item = require("userpatch").getUpValue(builder, "ListMenuItem")
    assert(item and type(item.update) == "function", "ListMenuItem missing")
    if item._readeck_minutes then return end
    local update = item.update
    function item:update(...)
        local file = self.filepath
        local info = self.menu and self.menu.ui and self.menu.ui.bookinfo
        local estimate = package.loaded["readeck.minutes"]
        if type(file) ~= "string" or not file:lower():match("%.epub$")
            or type(estimate) ~= "function" or not info
            or type(info.prettifyAuthors) ~= "function"
            or not isReadeck(file:match("^(.*)/[^/]+$")) then
            return update(self, ...)
        end
        -- Decorate only the rendered byline during this synchronous row build.
        local pretty, own = info.prettifyAuthors, rawget(info, "prettifyAuthors")
        info.prettifyAuthors = function(...)
            local authors, reduce = pretty(...)
            return estimate(file, authors), reduce
        end
        local ok, result = pcall(update, self, ...)
        info.prettifyAuthors = own
        if not ok then error(result, 0) end
        return result
    end
    item._readeck_minutes = true
end

local function install()
    local views = require("features/library/sui_tab_views")
    if views._readeck_list_v1 then return end
    assert(type(views.effectiveMode) == "function" and type(views.install) == "function")
    local previous = views.effectiveMode
    -- Use SimpleUI's temporary display mode. Its refresh hook restores the
    -- saved library view (or tab-specific view) on the next navigation.
    views.install()
    views.effectiveMode = function(path, ...)
        if isReadeck(path) then return MODE end
        return previous(path, ...)
    end
    views._readeck_list_v1 = true
    local ok, err = pcall(installMinutes)
    if not ok then logger.warn("Readeck list minutes unavailable", err) end
end

require("userpatch").registerPatchPluginFunc("simpleui", function()
    local ok, err = pcall(install)
    if not ok then logger.warn("Readeck list view unavailable", err) end
end)
