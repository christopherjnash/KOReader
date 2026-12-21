-- Readeck publication-date update v1.1.0
-- Replace the existing file in koreader/patches/ and restart KOReader.
-- Uses the actual file location, including when opened from History/Collections.
local READECK_FOLDER = nil -- nil = iceyear Readeck plugin's configured directory
-- Or set an absolute path, e.g. "/mnt/us/Readeck".
local INCLUDE_SUBFOLDERS = false
local PUBLICATION_PREFIX = "Published on " -- wording inside Readeck's English EPUBs
-- Missing publication date: keep the book title. No network access is needed.

--[[
    This user patch adds a "header" into the reader display, similar to the footer at the bottom.
    
    It draws two items, one to the upper left, one to the upper right, and with a small padding
    between the text and the top edge. It is only drawn for "reflowable" documents like EPUB
    and not for "fixed layout" documents like PDF and CBZ.

    It is up to you to provide enough of a top margin so that your book contents are not
    obscured by the header. You'll know right away if you need to increase the top margin.

    Right now the header is configured manually, see the comments in the code below for details.
    The set of variable names I added below match their equivalents in ReaderFooter, for better
    or worse. I provided a set of "status bar items" that I thought made the most sense.
    
    If someone wanted to make a whole settings UI, I think that'd be great. Maybe even use the
    built-in ReaderFooter UI somehow? With the new "status bar presets", maybe saving one with a
    special name like "header_preset" and parsing it for what to display.
    
    But until someone does that, if what you want isn't already included here, then you can view
    the existing ReaderFooter code at the link below. Anything it can do, this can do too, but
    accessing values is a little different. The examples I've provided should give plenty of hints.

    https://github.com/koreader/koreader/blob/master/frontend/apps/reader/modules/readerfooter.lua
--]]

local Blitbuffer = require("ffi/blitbuffer")
local TextWidget = require("ui/widget/textwidget")
local CenterContainer = require("ui/widget/container/centercontainer")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local BD = require("ui/bidi")
local Size = require("ui/size")
local Geom = require("ui/geometry")
local Device = require("device")
local Font = require("ui/font")
local logger = require("logger")
local util = require("util")
local datetime = require("datetime")
local Screen = Device.screen
local _ = require("gettext")
local T = require("ffi/util").template
local ReaderView = require("apps/reader/modules/readerview")
local DataStorage = require("datastorage")
local LuaSettings = require("luasettings")

local function normalizePath(path)
    if type(path) ~= "string" or path:sub(1, 1) ~= "/" then return nil end
    local parts = {}
    for part in path:gmatch("[^/]+") do
        if part == ".." then table.remove(parts)
        elseif part ~= "." then parts[#parts + 1] = part end
    end
    local result = "/" .. table.concat(parts, "/")
    return result ~= "/" and result or nil
end

local function targetFolder(view)
    if READECK_FOLDER ~= nil then return normalizePath(READECK_FOLDER) end
    local plugin = view.ui.readeck
    if plugin and plugin.directory ~= nil then return normalizePath(plugin.directory) end
    -- Read settings once per open document, never on every page repaint.
    if view._header_folder_document ~= view.ui.document then
        view._header_folder_document = view.ui.document
        local ok, settings = pcall(function()
            return LuaSettings:open(DataStorage:getSettingsDir() .. "/readeck.lua")
                :readSetting("readeck", {})
        end)
        view._header_readeck_folder = ok and type(settings) == "table"
            and normalizePath(settings.directory) or nil
    end
    return view._header_readeck_folder
end

local function xmlAttributes(text)
    local attributes = {}
    for name, quote, value in text:gmatch("([%w_:%-]+)%s*=%s*([\"'])(.-)%2") do
        attributes[name] = util.htmlEntitiesToUtf8(value)
    end
    return attributes
end

-- Read only the generated EPUB's structural tags and metadata, not article dates
-- mentioned in its body. This is deliberately not a general XML parser.
local function tags(xml, wanted)
    local iterator = xml:gmatch("<([%w_:%-]+)([^<>]*)>()")
    return function()
        while true do
            local name, attributes, after = iterator()
            if not name then return end
            if name:match("([^:]+)$") == wanted then
                return xmlAttributes(attributes), after, name
            end
        end
    end
end

local function elementContent(xml, after, name)
    local pattern = "</" .. name:gsub("(%W)", "%%%1") .. "%s*>"
    local first = xml:find(pattern, after)
    return first and xml:sub(after, first - 1) or ""
end

local function readInternal(document, path)
    if type(document.getDocumentFileContent) ~= "function" then return nil end
    local ok, text = pcall(document.getDocumentFileContent, document, path)
    if ok and type(text) == "string" then
        return text:gsub("<!%-%-.-%-%->", "")
    end
end

local function readPublicationDate(document)
    local container = readInternal(document, "META-INF/container.xml")
    if not container then return nil end
    local package_path
    for attributes in tags(container, "rootfile") do
        if attributes["media-type"] == "application/oebps-package+xml" then
            package_path = attributes["full-path"]
            break
        end
    end
    if not package_path then return nil end
    local opf = readInternal(document, package_path)
    if not opf then return nil end

    -- Standard EPUB publication metadata, when supplied by the exporter.
    for _, after, name in tags(opf, "metadata") do
        local metadata = elementContent(opf, after, name)
        local unspecified
        for attributes, date_after, date_name in tags(metadata, "date") do
            local value = util.htmlToPlainText(elementContent(metadata, date_after, date_name))
            local event = attributes["opf:event"] or attributes.event
            if value ~= "" then
                if event == "publication" then return value end
                if not event then unspecified = unspecified or value end
            end
        end
        if unspecified then return unspecified end
    end

    -- Readeck currently puts the date in <ul class="info"> in its article XHTML.
    -- Only single-article EPUBs get an article date; a collection has no single date.
    local entries = {}
    for attributes in tags(opf, "item") do
        if attributes.id then entries[attributes.id] = attributes end
    end
    local article, count = nil, 0
    for attributes in tags(opf, "itemref") do
        if attributes.linear ~= "no" then
            count = count + 1
            article = entries[attributes.idref]
        end
    end
    if count ~= 1 or not article or not article.href then return nil end
    local base = package_path:match("^(.*)/") or ""
    local internal_path = normalizePath("/" .. base .. "/" .. article.href)
    if not internal_path then return nil end
    local html = readInternal(document, internal_path:sub(2))
    if not html then return nil end
    for attributes, after, name in tags(html, "ul") do
        if (" " .. (attributes.class or "") .. " "):find("%sinfo%s") then
            local info = elementContent(html, after, name)
            for _, item_after, item_name in tags(info, "li") do
                local text = util.htmlToPlainText(elementContent(info, item_after, item_name))
                    :gsub("\194\160", " "):gsub("%s+", " ")
                if PUBLICATION_PREFIX ~= "" and text:sub(1, #PUBLICATION_PREFIX) == PUBLICATION_PREFIX then
                    local date = text:sub(#PUBLICATION_PREFIX + 1):match("^%s*(.-)%s*$")
                    if date ~= "" then return date end
                end
            end
            return nil -- only the first article information block is authoritative
        end
    end
end

local function publicationHeader(view, fallback)
    local document = view.ui.document
    local path = normalizePath(document and document.file)
    if not path or not path:lower():match("%.epub$") then return fallback end
    local folder = targetFolder(view)
    if not folder then return fallback end
    local parent = path:match("^(.*)/[^/]+$")
    if parent ~= folder and not (INCLUDE_SUBFOLDERS and path:sub(1, #folder + 1) == folder .. "/") then
        return fallback
    end
    if view._header_date_document ~= document or view._header_date_path ~= path then
        view._header_date_document, view._header_date_path = document, path
        local ok, date = pcall(readPublicationDate, document)
        view._header_publication_date = ok and date or nil
    end
    return view._header_publication_date
    and ("Published: " .. view._header_publication_date)
    or fallback
end

local _ReaderView_paintTo_orig = ReaderView.paintTo
local header_settings = G_reader_settings:readSetting("footer") or {}

ReaderView.paintTo = function(self, bb, x, y)
    _ReaderView_paintTo_orig(self, bb, x, y)
    if self.render_mode ~= nil then return end -- Show only for epub-likes and never on pdf-likes
    local screen_width = Screen:getWidth()
    -- don't change anything above this line



    -- ===========================!!!!!!!!!!!!!!!=========================== -
    -- Configure formatting options for header here, if desired
    local header_font_face = header_settings.text_font_face or "ffont"
    -- local header_font_face = "ffont" -- this is the same font the footer uses
    -- header_font_face = "source/SourceSerif4-Regular.ttf" -- this is the serif font from Project: Title
    local header_font_size = header_settings.text_font_size or 14 -- Will use your footer setting if available
    local header_font_bold = header_settings.text_font_bold or false -- Will use your footer setting if available
    local header_font_color = Blitbuffer.COLOR_BLACK -- black is the default, but there's 15 other shades to try
    local header_top_padding = Size.padding.default -- replace small with default or large for more space at the top
    local header_use_book_margins = false -- Use same margins as book for header
    local header_margin = Size.padding.large -- Use this instead, if book margins is set to false
    local left_max_width_pct = 40 -- this % is how much space the left corner can use before "truncating..."
    local right_max_width_pct = 40 -- this % is how much space the right corner can use before "truncating..."
    local separator = {
        bar     = "|",
        bullet  = "•",
        dot     = "·",
        em_dash = "—",
        en_dash = "-",
    }
    -- ===========================!!!!!!!!!!!!!!!=========================== -



    -- You probably don't need to change anything in the section below this line
    -- Title and Author(s):
    local book_title = ""
    local book_author = ""
    if self.ui.doc_props then
        book_title = self.ui.doc_props.display_title or ""
        book_author = self.ui.doc_props.authors or ""
        if book_author:find("\n") then -- Show first author if multiple authors
            book_author =  T(_("%1 et al."), util.splitToArray(book_author, "\n")[1] .. ",")
        end
    end
    -- Page count and percentage
    local pageno = self.state.page or 1 -- Current page
    local pages = self.ui.doc_settings.data.doc_pages or 1
    local page_progress = ("%d / %d"):format(pageno, pages)
    local pages_left_book  = pages - pageno
    local percentage = (pageno / pages) * 100 -- Format like %.1f in header_string below
    -- Chapter Info
    local book_chapter = ""
    local pages_chapter = 0
    local pages_left = 0
    local pages_done = 0
    if self.ui.toc then
        book_chapter = self.ui.toc:getTocTitleByPage(pageno) or "" -- Chapter name
        pages_chapter = self.ui.toc:getChapterPageCount(pageno) or pages
        pages_left = self.ui.toc:getChapterPagesLeft(pageno) or self.ui.document:getTotalPagesLeft(pageno)
        pages_done = self.ui.toc:getChapterPagesDone(pageno) or 0
    end
    pages_done = pages_done + 1 -- This +1 is to include the page you're looking at
    local chapter_progress = pages_done .. " ⁄⁄ " .. pages_chapter
    -- Clock:
    local time = datetime.secondsToHour(os.time(), G_reader_settings:isTrue("twelve_hour_clock")) or ""
    -- Battery:
    local battery = ""
    if Device:hasBattery() then
        local power_dev = Device:getPowerDevice()
        local batt_lvl = power_dev:getCapacity() or 0
        local is_charging = power_dev:isCharging() or false
        local batt_prefix = power_dev:getBatterySymbol(power_dev:isCharged(), is_charging, batt_lvl) or ""
        battery = batt_prefix .. batt_lvl .. "%"
    end
    -- You probably don't need to change anything in the section above this line


    -- ===========================!!!!!!!!!!!!!!!=========================== -
    -- What you put here will show in the header:
    local left_corner_header = string.format("%s", book_author)
    local right_corner_header = publicationHeader(self, book_title)
    -- Look up "string.format" in Lua if you need help.
    -- ===========================!!!!!!!!!!!!!!!=========================== -



    -- don't change anything below this line
    local margins = 0
    local left_margin = header_margin
    local right_margin = header_margin
    if header_use_book_margins then -- Set width % based on R + L margins
        left_margin = self.document:getPageMargins().left or header_margin
        right_margin = self.document:getPageMargins().right or header_margin
    end
    margins = left_margin + right_margin
    local avail_width = screen_width - margins -- deduct margins from width
    local function getFittedText(text, max_width_pct)
        if text == nil or text == "" then
            return ""
        end
        local text_widget = TextWidget:new{
            text = text:gsub(" ", "\u{00A0}"), -- no-break-space
            max_width = avail_width * max_width_pct * (1/100),
            face = Font:getFace(header_font_face, header_font_size),
            bold = header_font_bold,
            padding = 0,
        }
        local fitted_text, add_ellipsis = text_widget:getFittedText()
        text_widget:free()
        if add_ellipsis then
            fitted_text = fitted_text .. "…"
        end
        return BD.auto(fitted_text)
    end
    left_corner_header = getFittedText(left_corner_header, left_max_width_pct)
    right_corner_header = getFittedText(right_corner_header, right_max_width_pct)
    local left_header_text = TextWidget:new {
        text = left_corner_header,
        face = Font:getFace(header_font_face, header_font_size),
        bold = header_font_bold,
        fgcolor = header_font_color,
        padding = 0,
    }
    local right_header_text = TextWidget:new {
        text = right_corner_header,
        face = Font:getFace(header_font_face, header_font_size),
        bold = header_font_bold,
        fgcolor = header_font_color,
        padding = 0,
    }
    local dynamic_space = avail_width - left_header_text:getSize().w - right_header_text:getSize().w
    local header = CenterContainer:new {
        dimen = Geom:new{ w = screen_width, h = math.max(left_header_text:getSize().h, right_header_text:getSize().h) + header_top_padding },
        VerticalGroup:new {
            VerticalSpan:new { width = header_top_padding },
            HorizontalGroup:new {
                left_header_text,
                HorizontalSpan:new { width = dynamic_space },
                right_header_text,
            }
        },
    }
    header:paintTo(bb, x, y)
    header:free()
end
