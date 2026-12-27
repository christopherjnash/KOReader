-- Readeck reading-time badge for KOReader + SimpleUI, version 1.1.0.
-- SPDX-License-Identifier: MIT
--
-- INSTALL: Copy this file into koreader/patches/ and restart KOReader.
-- UNINSTALL: Remove this file and restart. No plugin files are modified.
--
-- Displays "11 min" from the keyword "Reading time: 11 min". This is the
-- total Readeck estimate, not time remaining. Reads metadata without writing it.
-- Source APIs checked against KOReader v2026.07.1, SimpleUI 3.0.1 and the
-- iceyear/readeck.koplugin v0.1.1 metadata format (2026-10-30).
--
-- Scope: Library/History/Collections mosaic covers, plus SimpleUI book-grid
-- modules (Recent Books, New Books, TBR, etc.). SimpleUI's circular progress
-- overlay mode bypasses all grid corner badges; choose Bar, Text, Badge or
-- None for those modules instead. Detailed lists, Currently Reading and
-- Cover Deck use other renderers and are not changed by this patch.
--
-- Optional appearance settings:
local BADGE_COLOR = "light" -- "gray", "dark", "light", "accent", "secondary"
local BADGE_SCALE = 1.0    -- multiplies SimpleUI's badge-size setting
local HOME_GRID_BADGES = true

local userpatch = require("userpatch")
local DocSettings = require("docsettings")
local logger = require("logger")
local BD = require("ui/bidi")
local Blitbuffer = require("ffi/blitbuffer")
local Geom = require("ui/geometry")
local OverlapGroup = require("ui/widget/overlapgroup")

local function minutesFromKeywords(keywords)
    if type(keywords) == "table" then
        for _, keyword in ipairs(keywords) do
            local minutes = minutesFromKeywords(keyword)
            if minutes then return minutes end
        end
    elseif type(keywords) == "string" then
        for keyword in keywords:gmatch("[^\r\n;,]+") do
            keyword = keyword:lower():gsub("^%s+", ""):gsub("%s+$", "")
            local number, unit = keyword:match("^reading%s+time%s*:%s*(%d+)%s+([%a]+)%.?$")
            if unit == "min" or unit == "mins" or unit == "minute" or unit == "minutes" then
                local minutes = tonumber(number)
                if minutes and minutes > 0 and minutes < math.huge then return minutes end
            end
        end
    end
end

local function keywordsFromSettings(settings)
    local custom = settings:readSetting("custom_props")
    -- An explicitly cleared/customized field wins over older cached metadata.
    if type(custom) == "table" and custom.keywords ~= nil then
        return custom.keywords
    end
    local props = settings:readSetting("doc_props")
    if type(props) == "table" then return props.keywords end
end

local function readMinutes(filepath)
    if type(filepath) ~= "string" or filepath == "" then return nil end
    -- Readeck saves custom_props.keywords in custom_metadata.lua, including
    -- for articles which have never been opened. Do not use DocSettings:open()
    -- as the primary source, or rely only on CoverBrowser's bookinfo database.
    local custom_file = DocSettings:findCustomMetadataFile(filepath)
    if custom_file then
        local keywords = keywordsFromSettings(DocSettings.openSettingsFile(custom_file))
        if keywords ~= nil then return minutesFromKeywords(keywords) end
    end
    local sidecar = DocSettings:findSidecarFile(filepath)
    if sidecar then
        local keywords = keywordsFromSettings(DocSettings.openSettingsFile(sidecar))
        if keywords ~= nil then return minutesFromKeywords(keywords) end
    end
    -- Covers already extracted from EPUB metadata may only be in this cache.
    local BIM = package.loaded["bookinfomanager"]
    if BIM and type(BIM.getBookInfo) == "function" then
        local info = BIM:getBookInfo(filepath, false)
        if type(info) == "table" then return minutesFromKeywords(info.keywords) end
    end
end

local metadata_warning_shown = false
local function getMinutes(filepath)
    local ok, minutes = pcall(readMinutes, filepath)
    if ok then return minutes end
    if not metadata_warning_shown then
        metadata_warning_shown = true
        logger.warn("Readeck time badge: unreadable metadata; skipping badge", minutes)
    end
end

-- Shared by the list and sleep patches. Never write to stored metadata.
package.loaded["readeck.minutes"] = function(file, by, suffix)
    local n = getMinutes(file)
    if not n then return by end
    local label = string.format("%d min", n) .. (suffix or "")
    if not by or by == "" then return label end
    return by .. " · " .. label
end

local function makeBadge(CW, minutes, cell_min, scale)
    if not minutes then return nil end
    -- SimpleUI's builder already calls Font:getFace(SUIStyle.FACE_REGULAR,
    -- font_sz), using the "cfont" UI alias and the selected custom UI font.
    -- Keep that font and layout; change only this badge's background.
    local color = BADGE_COLOR == "gray" and "light" or BADGE_COLOR
    local badge = CW.buildRectBadgeWidget(string.format("%d min", minutes), false,
        cell_min, color, false, (scale or 1) * BADGE_SCALE)
    if badge and BADGE_COLOR == "gray" then
        badge.background = Blitbuffer.COLOR_LIGHT_GRAY
    end
    return badge
end

local function freeBadge(item)
    if item._readeck_time_widget then
        item._readeck_time_widget:free()
        item._readeck_time_widget = nil
    end
end

local function mosaicItem()
    local ok, MosaicMenu = pcall(require, "mosaicmenu")
    if not ok then return end
    local builder = MosaicMenu._simpleui_native_build or MosaicMenu._updateItemsBuildUI
    if type(builder) ~= "function" then return end
    return userpatch.getUpValue(builder, "MosaicMenuItem")
end

local function unwrapMosaic()
    local Item = mosaicItem()
    if not Item then return end
    if Item.init == Item._readeck_time_init then
        Item.init = Item._readeck_time_original_init
    end
    if Item.paintTo == Item._readeck_time_paint then
        Item.paintTo = Item._readeck_time_original_paint
    end
end

local function installMosaic(CW)
    local Item = mosaicItem()
    if not Item then return end

    -- Leave update() untouched: SimpleUI locates native cover-sizing and
    -- placeholder upvalues there. Metadata is read once per newly built item,
    -- not once per paint. Reopen the folder after changing article metadata.
    if Item.init ~= Item._readeck_time_init then
        local original_init = Item.init
        local function init(self, ...)
            freeBadge(self)
            original_init(self, ...)
            if self.is_directory or self.file_deleted then return end
            local minutes = getMinutes(self.filepath)
            self._readeck_time_widget = makeBadge(CW, minutes,
                math.min(self.width or 40, self.height or 40), self._fc_badge_scale)
        end
        Item._readeck_time_original_init = original_init
        Item.init, Item._readeck_time_init = init, init
    end

    if Item.paintTo ~= Item._readeck_time_paint then
        local original_paint = Item.paintTo
        local function paint(self, bb, x, y)
            original_paint(self, bb, x, y)
            local badge = self._readeck_time_widget
            if not badge or self.is_directory or self.file_deleted then return end
            local frame = self._cover_frame or (self[1] and self[1][1] and self[1][1][1])
            local d = frame and frame.dimen
            if not d or not d.x or not d.y or not d.w or not d.h then return end
            local size = badge:getSize()
            local gap = math.max(2, math.floor(math.min(d.w, d.h) * 0.025))
            local bottom = d.y + d.h - gap
            if self.show_progress_bar then
                bottom = bottom - math.floor(math.min(self.width, self.height) / 8) - gap
            end
            -- Stack above the existing page-count badge at its actual painted
            -- position. Keep all native progress/new/series badges intact.
            local pages = self._fc_pages_widget
            if self._fc_overlay_pages and self.status ~= "complete" and pages and pages.dimen then
                local py = pages.dimen.y
                if py and py >= d.y then bottom = math.min(bottom, py - gap) end
            end
            if size.w + 2 * gap > d.w or bottom - size.h < d.y + gap then return end
            local left = BD.mirroredUILayout() and d.x + d.w - size.w - gap or d.x + gap
            badge:paintTo(bb, math.floor(left), math.floor(bottom - size.h))
        end
        Item._readeck_time_original_paint = original_paint
        Item.paintTo, Item._readeck_time_paint = paint, paint
    end

    if not Item._readeck_time_free then
        local original_free = Item.free
        function Item:free(...)
            freeBadge(self)
            return original_free(self, ...)
        end
        Item._readeck_time_free = true
    end
end

local function installHomeGrids(CW)
    if not HOME_GRID_BADGES then return end
    local ok, Grid = pcall(require, "engines/sui_book_grid")
    if not ok or Grid._readeck_time_patched then return end
    if type(Grid.resolveBadgeConfig) ~= "function" or type(Grid.applyBadges) ~= "function" then return end
    Grid._readeck_time_patched = true
    local original_resolve = Grid.resolveBadgeConfig
    local original_apply = Grid.applyBadges

    function Grid.resolveBadgeConfig(badges, pfx, id, show_progress)
        local cfg = original_resolve(badges, pfx, id, show_progress)
        if cfg then return cfg end
        if not badges then return nil end
        -- Let the grid call applyBadges even when all its stock badges are off.
        -- Non-articles still get back the original cover widget unchanged.
        local scale = Grid.getBadgeScale(pfx, id)
        local Style = require("features/sui_style")
        return {
            CW = CW, badge_scale = scale, corner_badge_scale = scale * 1.2,
            inset = Style.coverShadowOffset(Style.SHADOW_MODULES),
            show_pages = false, show_series = false, show_progress = false,
            new_mode = "none", badge_color = {},
        }
    end

    function Grid.applyBadges(cover, bd, filepath, cw, ch, cfg)
        local result = original_apply(cover, bd, filepath, cw, ch, cfg)
        local minutes = getMinutes(filepath)
        if not minutes then return result end
        local w, h = cw - (cfg.inset or 0), ch - (cfg.inset or 0)
        local cell_min = math.min(w, h)
        local badge = makeBadge(CW, minutes, cell_min, cfg.corner_badge_scale)
        if not badge then return result end
        local size = badge:getSize()
        local gap = math.max(1, math.floor(cell_min * 0.04))
        local edge = math.max(1, math.floor(cell_min * 0.08))
        local bottom = h - gap
        if cfg.show_pages and bd.status ~= "complete" and bd.pages then
            -- The stock pages badge is the first overlay added by applyBadges.
            local pages = result ~= cover and result[2]
            if pages and pages.overlap_offset then
                bottom = math.min(bottom, pages.overlap_offset[2] - gap)
            end
        end
        if size.w + 2 * edge > w or bottom - size.h < gap then
            badge:free()
            return result
        end
        -- Set an explicit physical offset. Disabling mirroring on this outer
        -- group prevents older KOReader versions toggling the offset on repaint.
        local left = BD.mirroredUILayout() and cw - size.w - edge or edge
        badge.overlap_offset = { left, math.floor(bottom - size.h) }
        return OverlapGroup:new{
            dimen = Geom:new{ w = cw, h = ch }, allow_mirroring = false, result, badge,
        }
    end
end

userpatch.registerPatchPluginFunc("simpleui", function()
    local ok_cw, CW = pcall(require, "features/library/sui_cover_widgets")
    local ok_fc, FC = pcall(require, "features/library/sui_foldercovers")
    if not ok_cw or not ok_fc or type(CW.buildRectBadgeWidget) ~= "function"
            or type(FC.install) ~= "function" then
        logger.warn("Readeck time badge: this SimpleUI version has no supported cover renderer")
        return
    end
    if not FC._readeck_time_patched then
        FC._readeck_time_patched = true
        local original_install = FC.install
        function FC.install(...)
            -- Let SimpleUI capture its native paintTo upvalues, including the
            -- collection marker, when Folder Covers is toggled on at runtime.
            unwrapMosaic()
            original_install(...)
            installMosaic(CW)
        end
        if type(FC.uninstall) == "function" then
            local original_uninstall = FC.uninstall
            function FC.uninstall(...)
                unwrapMosaic()
                original_uninstall(...)
                installMosaic(CW)
            end
        end
    end
    installMosaic(CW) -- also handles a renderer installed before this callback
    installHomeGrids(CW)
end)
