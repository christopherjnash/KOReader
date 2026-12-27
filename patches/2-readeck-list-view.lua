-- Readeck article list v1.2.3 | SimpleUI 3.1.0 + CoverBrowser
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

-- SimpleUI replaces the native CoverBrowser row after it has been built.
-- Work on the final row's private options, never the shared metadata cache.
local function progress(file, fallback, ui)
    local ok, saved = pcall(function() return require("ui/widget/booklist").getBookInfo(file) end)
    local state = ok and saved or {}
    fallback = fallback or {}
    local fraction = tonumber(state.percent_finished) or tonumber(fallback.percent_finished) or 0
    if ui and ui.document then
        local reader = ui.rolling or ui.paging
        if reader and reader.getLastPercent then
            local valid, live = pcall(reader.getLastPercent, reader)
            if valid then fraction = tonumber(live) or fraction end
        end
    end
    if (state.status or fallback.status) == "complete" or fraction >= 1 then return "Finished" end
    if fraction > 0 then
        return math.min(99, math.max(1, math.floor(fraction*100+.5))) .. "%"
    end
end
package.loaded["readeck.progress"] = progress

local function installRows()
    local rows = require("features/library/sui_book_rows")
    if rows._readeck_rows_v12 then return end
    local build = assert(rows.build)
    local native = assert(rows.progressText)
    function rows.progressText(book, pages, settings, ...)
        if settings and settings._readeck_label then return settings._readeck_label end
        return native(book, pages, settings, ...)
    end
    local function copy(src)
        local out = {}
        for k,v in pairs(src) do out[k] = v end
        return out
    end
    function rows.build(item, dimen, opts, ...)
        local file = item and item.filepath
        if type(file) == "string" and file:lower():match("%.epub$")
                and opts and type(opts.bookinfo) == "table"
                and isReadeck(file:match("^(.*)/[^/]+$")) then
            opts = copy(opts)
            local info = copy(opts.bookinfo)
            opts.bookinfo = info
            opts.settings = copy(opts.settings or {})
            opts.settings._readeck_label = progress(file, opts.book_info)
            opts.settings.hide_page_info = not opts.settings._readeck_label
            opts.settings.progress_bar = nil
            -- No bitmap means SimpleUI would synthesize a miniature title page.
            if not info.cover_bb then opts.cover_slot = nil end
            local estimate = package.loaded["readeck.minutes"]
            if type(estimate) == "function" then
                info.authors = estimate(file, info.authors)
            end
        end
        return build(item, dimen, opts, ...)
    end
    rows._readeck_rows_v12 = true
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
    local installed, reason = pcall(installRows)
    if not installed then logger.warn("Readeck SimpleUI rows unavailable", reason) end
    local ok, err = pcall(installMinutes)
    if not ok then logger.warn("Readeck list minutes unavailable", err) end
end

require("userpatch").registerPatchPluginFunc("simpleui", function()
    local ok, err = pcall(install)
    if not ok then logger.warn("Readeck list view unavailable", err) end
end)
