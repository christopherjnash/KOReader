-- Readeck sleep cover v1.1.0 | KOReader
-- Select current book cover in KOReader's sleep screen settings.
-- Only the open Readeck article is eligible. No network or EPUB writes.
local logger = require("logger")
local ok, Saver = pcall(require, "ui/screensaver")
if not ok or type(Saver.setup) ~= "function" then
    logger.warn("Readeck sleep cover: missing screensaver API")
    return
end
if Saver._readeck_sleep_v1 then return end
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

local function line(s)
    if type(s) ~= "string" then return "" end
    return (s:gsub("[\r\n]+", ", "):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", ""))
end

local function render(ui, file, image)
    local BB = require("ffi/blitbuffer")
    local Screen = require("device").screen
    local Font = require("ui/font")
    local Text = require("ui/widget/textboxwidget")
    local Image = require("ui/widget/imagewidget")
    local floor, min, max = math.floor, math.min, math.max
    local w = min(Screen:getWidth(), Screen:getHeight())
    local h = max(Screen:getWidth(), Screen:getHeight())
    local margin = floor(w * .075)
    local width = w - 2 * margin
    local props = ui.doc_props or {}
    local original = ui.document.getProps and ui.document:getProps() or {}
    local function field(key)
        local s = line(props[key])
        if s == "" then s = line(original[key]) end
        return s
    end
    local title, by, source = field("title"), field("authors"), field("publisher")
    if title == "" then title = file:match("([^/]+)%.[^.]+$") or "Readeck" end
    if by == source then by = "" end
    local estimate = package.loaded["readeck.minutes"]
    if type(estimate) == "function" then by = estimate(file, by, " read") end
    if source == "" then source = "Readeck" end
    local canvas = BB.new(w, h, BB.TYPE_BB8)
    local function compose()
        canvas:fill(BB.COLOR_WHITE)
        local function rule(x, y, length, weight)
            canvas:paintRect(x, floor(y), length, max(1, floor(weight)), BB.COLOR_BLACK)
        end
        -- Font sizes are in KOReader units. Measure actual glyphs at device DPI.
        local function block(value, center, cap, face, size, smallest)
            if value == "" then return end
            local box
            for n = size, smallest, -2 do
                local limit = n - 2 < smallest
                box = Text:new{
                    text = value, face = Font:getFace(face, n),
                    width = width, alignment = "center", alpha = true,
                    fgcolor = BB.COLOR_BLACK,
                    height = limit and floor(cap) or nil,
                    height_adjust = limit, height_overflow_show_ellipsis = limit,
                }
                if box:getSize().h <= cap or limit then break end
                box:free(true)
            end
            box:paintTo(canvas, margin, floor(center - box:getSize().h / 2))
            box:free(true)
        end
        rule(margin, h*.052, width, w*.004)
        block(source, h*.108, h*.086, "cfont", 25, 15)
        rule(margin, h*.163, width, w*.0015)
        if image then
            local iw, ih = image:getWidth(), image:getHeight()
            local scale = min(width/iw, h*.34/ih)
            local dw, dh = max(1,floor(iw*scale)), max(1,floor(ih*scale))
            local art = Image:new{image=image, image_disposable=false, width=dw, height=dh}
            art:paintTo(canvas, floor((w-dw)/2), floor(h*.365-dh/2))
            art:free()
        end
        local top = image and .565 or .215
        local bottom = by ~= "" and .795 or .88
        block(title, h*(top+bottom)/2, h*(bottom-top), "tfont", image and 36 or 44, 18)
        block(by, h*.855, h*.094, "cfont", 21, 13)
        rule(margin, h*.929, width, w*.002)
        rule(floor(w*.46), h*.929, floor(w*.08), w*.008)
    end
    local success, err = pcall(compose)
    if not success then canvas:free() error(err, 0) end
    return canvas
end

local setup = Saver.setup
function Saver:setup(event, ...)
    if event and event ~= "suspend" then return setup(self, event, ...) end
    local reader = package.loaded["apps/reader/readerui"]
    local ui = reader and reader.instance
    local file = ui and ui.document and ui.document.file
    local info = ui and ui.bookinfo
    if type(file) ~= "string" or not file:lower():match("%.epub$")
        or not info or type(info.getCoverImage) ~= "function"
        or G_reader_settings:readSetting("screensaver_type") ~= "cover"
        or G_reader_settings:readSetting("lastfile") ~= file
        or not isReadeck(file:match("^(.*)/[^/]+$")) then
        return setup(self, event, ...)
    end
    -- Keep KOReader's exclusion checks, rotation, lock and wake lifecycle.
    -- Intercept just the cover request during this setup call, restoring the
    -- instance even if setup fails. Never replace the book's stored cover.
    local own, get = rawget(info, "getCoverImage"), info.getCoverImage
    info.getCoverImage = function(obj, doc, path, ...)
        local image, custom = get(obj, doc, path, ...)
        if doc ~= ui.document or path ~= file then return image, custom end
        local success, result = pcall(render, ui, file, image)
        if not success then
            logger.warn("Readeck sleep cover: using native cover", result)
            return image, custom
        end
        if image then image:free() end
        return result
    end
    local success, result = pcall(setup, self, event, ...)
    info.getCoverImage = own
    if not success then error(result, 0) end
    return result
end
Saver._readeck_sleep_v1 = true
