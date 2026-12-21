-- Readable Readeck generated covers v1.0.0 | KOReader user patch
-- Install in koreader/patches/, then restart KOReader. Requires SimpleUI.
-- Replaces generated text covers only: real/custom image covers stay intact.

-- SETTINGS -----------------------------------------------------------------
local READECK_FOLDER = nil -- nil = Readeck's configured download directory
-- Or use an absolute path, e.g. "/mnt/us/documents/Readeck".
local INCLUDE_SUBFOLDERS = false
local TITLE_MIN_SIZE = 14
local AUTHOR_MIN_SIZE = 12
local TITLE_MAX_SIZE = 20 -- automatically raised if MIN is greater
local AUTHOR_MAX_SIZE = 14
-- Sizes use KOReader Font:getFace(), including the app's font/DPI scaling.
-- END SETTINGS -------------------------------------------------------------

local userpatch = require("userpatch")
local DataStorage = require("datastorage")
local LuaSettings = require("luasettings")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local unpack = unpack or table.unpack
local function pack(...) return { n = select("#", ...), ... } end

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

local settings_stamp, cached_root
local function folder()
    if READECK_FOLDER ~= nil then return normalize(READECK_FOLDER) end
    local settings_path = DataStorage:getSettingsDir() .. "/readeck.lua"
    local attr = lfs.attributes(settings_path)
    local stamp = attr and tostring(attr.modification) .. ":" .. tostring(attr.size) or "missing"
    if stamp ~= settings_stamp then
        settings_stamp, cached_root = stamp, nil
        local ok, data = pcall(function()
            return LuaSettings:open(settings_path):readSetting("readeck", {})
        end)
        if ok and type(data) == "table" then cached_root = normalize(data.directory) end
    end
    return cached_root
end

local function isArticle(path)
    path = normalize(path)
    local root = folder()
    if not path or not root or not path:lower():match("%.epub$") then return false end
    local parent = path:match("^(.*)/[^/]+$")
    return parent == root or INCLUDE_SUBFOLDERS and path:sub(1, #root + 1) == root .. "/"
end

local active_file
local function withFile(path, fn, ...)
    local previous = active_file
    active_file = path -- clear inherited context even for unrelated/nested renders
    local result = pack(pcall(fn, ...))
    active_file = previous
    if not result[1] then error(result[2], 0) end
    return unpack(result, 2, result.n)
end

local function install()
    local Placeholder = require("engines/sui_cover_placeholder")
    if Placeholder._readeck_readable_v1 then return end
    local Font = require("ui/font")
    local TextBoxWidget = require("ui/widget/textboxwidget")
    local FrameContainer = require("ui/widget/container/framecontainer")
    local OverlapGroup = require("ui/widget/overlapgroup")
    local LineWidget = require("ui/widget/linewidget")
    local Geom = require("ui/geometry")
    local RenderText = require("ui/rendertext")
    local BD = require("ui/bidi")
    local Style = require("features/sui_style")
    local Shared = require("modules/module_books_shared")
    local floor, max = math.floor, math.max

    local function textBox(text, size, width, height)
        return TextBoxWidget:new{
            text = BD.auto(text),
            face = Font:getFace(Style.FACE_REGULAR, size),
            width = width,
            height = height,
            height_adjust = height ~= nil,
            height_overflow_show_ellipsis = height ~= nil,
            alignment = "center",
            fgcolor = Style.COLOR.text_primary,
            bgcolor = nil,
            alpha = true,
        }
    end

    local function oneLine(size, width)
        local box = textBox("Ag", size, width)
        local h = box:getSize().h
        box:free(true)
        return h
    end

    local function fit(text, width, height, minimum, maximum)
        if height < oneLine(minimum, width) then return nil end
        local face = Font:getFace(Style.FACE_REGULAR, minimum)
        if width <= RenderText:getEllipsisWidth(face) then return nil end
        for size = max(minimum, maximum), minimum, -1 do
            local box = textBox(text, size, width)
            if box:getSize().h <= height then return box end
            box:free(true)
        end
        return textBox(text, minimum, width, height)
    end

    local function readableCover(w, h, title, authors)
        local border = Style.BADGE_BORDER_SZ or 1
        local iw, ih = max(1, w - border * 2), max(1, h - border * 2)
        local margin = max(border * 2, floor(iw * 0.08))
        local top = max(border * 2, floor(ih * 0.08))
        local width = max(1, iw - 2 * margin)
        -- Keep the lowest part clear for progress/reading-time badges.
        local height = max(0, ih - top - floor(ih * 0.13))
        local content = OverlapGroup:new{ dimen = Geom:new{ w = iw, h = ih } }
        title = type(title) == "string" and title ~= "" and title or "Untitled"
        authors = type(authors) == "string" and authors:gsub("[\r\n]+", ", ") or ""
        local title_min = max(1, floor(tonumber(TITLE_MIN_SIZE) or 20))
        local author_min = max(1, floor(tonumber(AUTHOR_MIN_SIZE) or 14))
        local gap = max(4, floor(ih * 0.04))
        local author_height = 0
        if authors ~= "" then
            author_height = max(oneLine(author_min, width), floor(height * 0.24))
            if height - author_height - gap < oneLine(title_min, width) then
                -- A tiny thumbnail cannot hold both minimum-sized lines.
                author_height = 0
            end
        end
        local title_height = height - (author_height > 0 and author_height + gap or 0)
        local function place(box, y, area)
            if not box then return end
            local size = box:getSize()
            box.overlap_offset = { margin, y + max(0, floor((area - size.h) / 2)) }
            content[#content + 1] = box
        end
        place(fit(title, width, title_height, title_min,
            floor(tonumber(TITLE_MAX_SIZE) or title_min)), top, title_height)
        if author_height > 0 then
            local divider = LineWidget:new{
                dimen = Geom:new{ w = max(1, floor(width * 0.35)), h = max(1, border) },
                background = Style.COLOR.text_primary,
            }
            divider.overlap_offset = { floor((iw - divider.dimen.w) / 2),
                top + title_height + floor(gap / 2) }
            content[#content + 1] = divider
            place(fit(authors, width, author_height, author_min,
                floor(tonumber(AUTHOR_MAX_SIZE) or author_min)),
                top + title_height + gap, author_height)
        end
        return FrameContainer:new{
            width = w, height = h, margin = 0, padding = 0,
            bordersize = border, color = Style.COLOR.text_primary,
            background = Style.COLOR.surface, content,
        }
    end

    local function getItem(module_name, item_name)
        local ok, menu = pcall(require, module_name)
        if not ok then return nil end
        return userpatch.getUpValue(menu._simpleui_native_build or menu._updateItemsBuildUI, item_name)
    end

    local function sourceFile()
        if active_file ~= nil then return active_file end
        -- SimpleUI's placeholder has no path argument. Identify ONLY its known
        -- item-rendering frames, and read that frame's actual `self.filepath`.
        -- Do not infer identity from title/author or the currently open folder.
        -- Keeping update() untouched preserves the native upvalues SimpleUI
        -- uses when folder covers are enabled/disabled, and other badge patches.
        local mosaic = getItem("mosaicmenu", "MosaicMenuItem")
        local list = getItem("listmenu", "ListMenuItem")
        local mosaic_update = mosaic and (mosaic._simpleui_fc_orig_update or mosaic.update)
        local list_update = list and (list._simpleui_lm_orig_update or list.update)
        local list_row = list and list._setListBookRow
        for level = 3, 24 do
            local frame = debug.getinfo(level, "f")
            if not frame then break end
            if frame.func == mosaic_update or frame.func == list_update or frame.func == list_row then
                local name, item = debug.getlocal(level, 1)
                if name == "self" and type(item) == "table" then
                    if item.is_directory then return nil end
                    local entry = item.entry or {}
                    return item.filepath or entry.file or entry.path
                end
            end
        end
    end

    local original_build = Placeholder.build
    Placeholder.build = function(w, h, title, authors)
        if isArticle(sourceFile()) then return readableCover(w, h, title, authors) end
        return original_build(w, h, title, authors)
    end
    Placeholder._readeck_readable_v1 = true

    -- Home grids / Currently Reading / flat Cover Deck slots have a path-aware
    -- entry point. Only provide a generated cover when the image lookup misses.
    for _, name in ipairs({ "getBookCover", "getCroppedBookCover" }) do
        local fn = Shared[name]
        if type(fn) == "function" then
            local cropped = name == "getCroppedBookCover"
            Shared[name] = function(path, w, h, arg4, arg5)
                local cover = fn(path, w, h, arg4, arg5)
                if cover or not isArticle(path) then return cover end
                local bd = Shared.getBookData(path) or {}
                local layered, align = arg4, nil
                if cropped then layered, align = arg5, arg4 end
                return withFile(path, Shared.coverPlaceholder, bd.title, bd.authors, w, h, layered, align)
            end
        end
    end
end

userpatch.registerPatchPluginFunc("simpleui", function()
    local ok, err = pcall(install)
    if not ok then logger.warn("Readeck readable covers: incompatible SimpleUI API", err) end
end)

-- End of complete patch.
