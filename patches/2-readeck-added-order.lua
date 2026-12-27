-- Readeck folder ordering v1.1.0 | KOReader user patch (LuaJIT / Lua 5.1)
-- Install in koreader/patches/, then restart KOReader.
-- iceyear/readeck.koplugin writes article.created (then article.published,
-- then article.updated) to the EPUB's modification timestamp on every sync.
-- This patch reads that timestamp; it never changes the EPUB or global sort.

-- Partially read articles come first, most recently read first.
-- Missing or tied history dates fall back to the existing added-date order.
-- SETTINGS -----------------------------------------------------------------
local READECK_FOLDER = nil -- nil = Readeck's configured download directory
-- Or use an absolute path, e.g. "/mnt/us/documents/Readeck" (no trailing slash needed).
local INCLUDE_SUBFOLDERS = false
local NEWEST_FIRST = true -- false = oldest added first
local FINISHED_LAST = true -- completed status OR 100% progress; not merely opened
-- END SETTINGS -------------------------------------------------------------

local DataStorage = require("datastorage")
local LuaSettings = require("luasettings")
local FileChooser = require("ui/widget/filechooser")
local BookList = require("ui/widget/booklist")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")

local function normalize(path)
    if type(path) ~= "string" or path:sub(1, 1) ~= "/" then return nil end
    local parts = {}
    for part in path:gmatch("[^/]+") do
        if part == ".." then table.remove(parts)
        elseif part ~= "." then parts[#parts + 1] = part end
    end
    local result = "/" .. table.concat(parts, "/")
    -- Never accidentally apply to the whole device.
    return result ~= "/" and result or nil
end

local function folder()
    if READECK_FOLDER ~= nil then return normalize(READECK_FOLDER) end
    local ok, settings = pcall(function()
        return LuaSettings:open(DataStorage:getSettingsDir() .. "/readeck.lua"):readSetting("readeck", {})
    end)
    return ok and type(settings) == "table" and normalize(settings.directory) or nil
end

local function inFolder(path, root)
    path = normalize(path)
    return path and root and (path == root
        or INCLUDE_SUBFOLDERS and path:sub(1, #root + 1) == root .. "/")
end

if FileChooser._readeck_added_order_v1 then return end
FileChooser._readeck_added_order_v1 = true
local original = FileChooser.genItemTable

function FileChooser:genItemTable(dirs, files, path, ...)
    local items = original(self, dirs, files, path, ...)
    -- Don't reorder History, Collections, search results or directory pickers.
    local root = folder()
    if not (self.is_fm or self.name == "filemanager") or not inFolder(path, root) then
        return items
    end
    -- Build one lookup per folder refresh, without reading individual sidecars again.
    local recent = {}
    local loaded, history = pcall(require, "readhistory")
    if loaded and type(history) == "table" and type(history.hist) == "table" then
        for _, entry in ipairs(history.hist) do
            local file, time = entry.file, tonumber(entry.time)
            if type(file) == "string" and time and time > (recent[file] or 0) then
                recent[file] = time
            end
        end
    end
    local slots, rows = {}, {}
    for index, item in ipairs(items) do
        local fp = item.path
        if type(fp) == "string" and fp:lower():match("%.epub$")
                and inFolder((normalize(fp) or ""):match("^(.*)/[^/]+$"), root)
                and not item.is_go_up and not item.is_directory
                and (item.is_file or item.attr and item.attr.mode == "file") then
            local attr = item.attr or lfs.attributes(fp) or {}
            local ok, info = pcall(BookList.getBookInfo, fp)
            if not ok then
                logger.warn("Readeck order: could not read article status")
                info = {}
            end
            info = info or {}
            local progress = tonumber(info.percent_finished) or 0
            local finished = info.status == "complete" or progress >= 1
            local partial = not finished and progress > 0
            rows[#rows + 1] = {
                item = item,
                timestamp = tonumber(attr.modification),
                tier = partial and 1 or (FINISHED_LAST and finished and 3 or 2),
                last_read = partial and (recent[fp] or recent[normalize(fp)]) or 0,
                key = fp,
                index = index,
            }
            slots[#slots + 1] = index
        end
    end
    table.sort(rows, function(a, b)
        if a.tier ~= b.tier then return a.tier < b.tier end
        if a.last_read ~= b.last_read then return a.last_read > b.last_read end
        if a.timestamp ~= b.timestamp then
            -- Unknown dates go last within their completion group, either direction.
            if not a.timestamp then return false end
            if not b.timestamp then return true end
            if NEWEST_FIRST then return a.timestamp > b.timestamp end
            return a.timestamp < b.timestamp
        end
        if a.key ~= b.key then return a.key < b.key end
        return a.index < b.index
    end)
    for i, row in ipairs(rows) do items[slots[i]] = row.item end
    return items
end

-- End of complete patch.

