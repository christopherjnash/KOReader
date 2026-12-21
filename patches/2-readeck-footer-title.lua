-- Readeck footer title v1.0.1 | KOReader user patch (LuaJIT)
-- Compatible with KOReader v2026.07.2 and the newer footer API.
-- Put this file in koreader/patches/ and restart KOReader.
-- Companion to the reader-header patch; leave that patch installed.
-- For EPUBs in the configured Readeck directory, replace the left group of
-- your split status bar with the book title. Everything after the first
-- flexible space ("dynamic filler") and the progress bar stay native.
-- Requires "Show all selected items at once" and a dynamic filler, as in
-- your current layout. Other layouts and books retain their normal footer.

local READECK_FOLDER = nil -- nil = iceyear Readeck plugin's configured folder
-- Optional explicit absolute path, e.g. "/mnt/us/Readeck".
local INCLUDE_SUBFOLDERS = false
local TITLE_MAX_WIDTH_PCT = 45 -- maximum percentage of the screen width

local ReaderFooter = require("apps/reader/modules/readerfooter")
local DataStorage = require("datastorage")
local LuaSettings = require("luasettings")
local Device = require("device")
local BD = require("ui/bidi")
local TextWidget = require("ui/widget/textwidget")
local logger = require("logger")
local Screen = Device.screen

if ReaderFooter._readeck_footer_title_v1 then return end
if type(ReaderFooter.getFittedText) ~= "function"
        or type(ReaderFooter.genAllFooterText) ~= "function" then
    logger.warn("Readeck footer title: this KOReader version lacks the split-footer API")
    return
end
ReaderFooter._readeck_footer_title_v1 = true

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

local function readeckFolder(footer)
    if READECK_FOLDER ~= nil then return normalize(READECK_FOLDER) end
    local ui = footer.ui
    if ui.readeck and ui.readeck.directory ~= nil then
        return normalize(ui.readeck.directory)
    end
    -- Fallback is read once per open document, not on every page turn.
    if footer._readeck_folder_document ~= ui.document then
        footer._readeck_folder_document = ui.document
        local ok, settings = pcall(function()
            return LuaSettings:open(DataStorage:getSettingsDir() .. "/readeck.lua")
                :readSetting("readeck", {})
        end)
        footer._readeck_title_folder = ok and type(settings) == "table"
            and normalize(settings.directory) or nil
    end
    return footer._readeck_title_folder
end

local function articleTitle(footer)
    local ui = footer.ui
    local path = normalize(ui and ui.document and ui.document.file)
    if not path or not path:lower():match("%.epub$") then return nil end
    local folder = readeckFolder(footer)
    if not folder then return nil end
    local parent = path:match("^(.*)/[^/]+$")
    if parent ~= folder and not (INCLUDE_SUBFOLDERS and path:sub(1, #folder + 1) == folder .. "/") then
        return nil
    end
    local props = ui.doc_props or {}
    for _, key in ipairs({"display_title", "title"}) do
        local title = props[key]
        if type(title) == "string" and title:find("%S") then
            return title:gsub("%s+", " "):match("^%s*(.-)%s*$")
        end
    end
    return path:match("([^/]+)%.[^%.]+$")
end

local function textWidth(footer, text)
    if footer.getTextWidth then return footer:getTextWidth(text) end
    local widget = TextWidget:new{
        text = text, face = footer.footer_text_face, bold = footer.settings.text_font_bold,
    }
    local width = widget:getSize().w
    widget:free()
    return width
end

local function fitTitle(footer, title, right_text, margin)
    local screen_width = footer._saved_screen_width or Screen:getWidth()
    local available = math.floor(screen_width - 2 * margin)
    local width_pct = math.max(0, math.min(45, tonumber(TITLE_MAX_WIDTH_PCT) or 45))
    local title_width = math.min(screen_width * width_pct / 100,
        available - textWidth(footer, right_text) - 3 * textWidth(footer, " "))
    if screen_width > 0 and title_width >= textWidth(footer, "…") then
        return footer:getFittedText(title, title_width / screen_width * 100)
    end
    return ""
end

-- KOReader v2026.07.2 has no insertDynamicFillers or getTextWidth method.
-- Its filler is a text generator which recursively calls genAllFooterText.
-- Substitute the left generators only for this render, and let the release's
-- own filler compute alignment. Keep its recursive measurement pass intact.
if type(ReaderFooter.insertDynamicFillers) ~= "function" then
    local generator_map = ReaderFooter.textGeneratorMap or {}
    local filler = generator_map.dynamic_filler
    if type(filler) ~= "function" then
        logger.warn("Readeck footer title: this KOReader version lacks a dynamic filler")
        return
    end
    local original_generate = ReaderFooter.genAllFooterText
    local unpack = unpack or table.unpack
    local function pack(...) return {n = select("#", ...), ...} end
    function ReaderFooter:genAllFooterText(gen_to_skip)
        if self._readeck_footer_rendering then
            return original_generate(self, gen_to_skip)
        end
        local title = self.settings.all_at_once and articleTitle(self)
        if not title or (not self.settings.disable_progress_bar
                and self.settings.progress_bar_position == "alongside") then
            return original_generate(self, gen_to_skip)
        end
        local saved = self.footerTextGenerators
        local first_filler
        for i, generator in ipairs(saved or {}) do
            if generator == filler then first_filler = i; break end
        end
        if not first_filler then return original_generate(self, gen_to_skip) end

        self._readeck_footer_rendering = true
        local results = pack(pcall(function()
            local right_generators = {}
            for i = first_filler + 1, #saved do
                right_generators[#right_generators + 1] = saved[i]
            end
            self.footerTextGenerators = right_generators
            local right_text = original_generate(self, filler)
            local margin = self.horizontal_margin
            if not self.settings.disable_progress_bar and self.settings.align == "center" then
                margin = Screen:scaleBySize(self.settings.progress_margin_width)
            end
            local fitted = fitTitle(self, title, right_text, margin)
            local generators = {function() return fitted end, filler}
            for _, generator in ipairs(right_generators) do
                generators[#generators + 1] = generator
            end
            self.footerTextGenerators = generators
            return original_generate(self, gen_to_skip)
        end))
        self.footerTextGenerators = saved
        self._readeck_footer_rendering = nil
        if not results[1] then error(results[2], 0) end
        return unpack(results, 2, results.n)
    end
    return
end

local original_insert = ReaderFooter.insertDynamicFillers
function ReaderFooter:insertDynamicFillers(info, filler1_idx, filler2_idx)
    local title = self.settings.all_at_once and articleTitle(self)
    local screen_width = self._saved_screen_width or Screen:getWidth()
    if not title or screen_width <= 0 then
        return original_insert(self, info, filler1_idx, filler2_idx)
    end

    -- Native generation has already removed the separators bordering fillers.
    -- Keep the center/right strings exactly as generated, including their icons.
    local right = {}
    for i = filler1_idx, #info do right[#right + 1] = info[i] end
    local margin = self.settings.disable_progress_bar and self.horizontal_margin
        or Screen:scaleBySize(self.settings.progress_margin_width)
    local fitted = fitTitle(self, title, table.concat(right), margin)

    -- This table is local to the native rendering pass. No settings or saved
    -- presets are edited, so opening an ordinary book restores its usual items.
    for i = #info, 1, -1 do info[i] = nil end
    info[1] = BD.wrap(fitted)
    for _, text in ipairs(right) do info[#info + 1] = text end
    local new_second = filler2_idx and filler2_idx - filler1_idx + 2 or nil
    return original_insert(self, info, 2, new_second)
end
