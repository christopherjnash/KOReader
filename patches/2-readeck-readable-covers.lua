-- Readeck landscape covers v1.7.1 | KOReader user patch
-- Install in koreader/patches/, then restart KOReader. Requires SimpleUI.
-- Replaces generated text covers only: real/custom image covers stay intact.

-- SETTINGS -----------------------------------------------------------------
local READECK_FOLDER = nil -- nil = Readeck's configured download directory
-- Or use an absolute path, e.g. "/mnt/us/documents/Readeck".
local INCLUDE_SUBFOLDERS = false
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

-- Readeck web/media/logo.svg, original paths adapted to e-ink.
local mark = [=[<path fill="#ababab" d="M 191.011719 69.769531 L 91.191406 116.308594 L 91.191406 187.800781 L 218.394531 128.492188 Z M 191.011719 69.769531 "/><path fill="#626262" d="M 91.191406 117.808594 L 91.191406 189.304688 L 197.078125 238.671875 L 190.730469 199.960938 L 224.460938 179.949219 Z M 91.191406 117.808594 "/><path fill="#212121" d="M 26.386719 38.96875 L 91.191406 38.96875 L 91.191406 230.949219 L 26.386719 230.949219 Z M 26.386719 38.96875 "/><path fill="#404040" d="M 26.382812 38.96875 L 26.382812 43.105469 L 213.953125 130.5625 L 218.398438 128.488281 Z M 26.382812 38.96875 "/><path fill="#888888" d="M 91.191406 3.222656 L 26.386719 38.96875 L 218.394531 128.492188 L 218.394531 57 Z M 91.191406 3.222656 "/><path fill="#ffffff" d="M 91.191406 69.1875 L 91.191406 116.308594 L 141.726562 92.75 Z M 91.191406 69.1875 "/>]=]
local function install()
    local Placeholder = require("engines/sui_cover_placeholder")
    if Placeholder._readeck_readable_v1 then return end
    local FrameContainer = require("ui/widget/container/framecontainer")
    local Image = require("ui/widget/imagewidget")
    local Style = require("features/sui_style")
    local found, Shared = pcall(require, "modules/module_books_shared")
    if not found then Shared = require("modules/sui_module_books_shared") end
    local floor, max = math.floor, math.max

    -- SimpleUI builds the row first, then may refresh its cover slots later.
    -- Scope headline rendering to these calls, never to a book or cover size.
    local recent = false
    local function scoped(enabled, fn, ...)
        local previous = recent
        recent = enabled
        local result = pack(pcall(fn,...))
        recent = previous
        if not result[1] then error(result[2],0) end
        return unpack(result,2,result.n)
    end
    local available, Grid = pcall(require,"engines/sui_book_grid")
    if available and type(Grid.build)=="function" then
        local build,refresh = Grid.build,Grid.updateCovers
        Grid.build = function(w,ctx,opts,...)
            local enabled = opts and opts.id=="recent"
            local widget = scoped(enabled,build,w,ctx,opts,...)
            if widget then widget._readeck_recent = enabled end
            return widget
        end
        if refresh then
            Grid.updateCovers = function(widget,...)
                return scoped(widget and widget._readeck_recent,refresh,widget,...)
            end
        end
    end

    local function headline(text,iw,ih)
        local Text = require("ui/widget/textboxwidget")
        local Font = require("ui/font")
        local Screen = require("device").screen
        local width,cap = floor(iw*.91),floor(ih*.665)
        local unit = Screen:scaleBySize(100)/100
        local hi = math.min(26,max(10,floor(iw*.107/unit+.5)))
        local lo = math.min(hi,max(10,floor(hi*.80)))
        for size=hi,lo,-1 do
            local box=Text:new{
                text=text,face=Font:getFace("cfont",size),bold=true,
                width=width,alignment="center",alpha=true,
                fgcolor=Style.COLOR.text_primary,height=size==lo and cap or nil,
                height_adjust=size==lo,height_overflow_show_ellipsis=size==lo,
            }
            local h=box:getSize().h
            if h<=cap or size==lo then
                box.overlap_offset={floor((iw-width)/2),floor(ih*.382-h/2)}
                return box
            end
            box:free(true)
        end
    end

    local function landscape(w,h,title)
        local border = Style.BADGE_BORDER_SZ or 1
        local iw,ih = max(1,floor(w-2*border)),max(1,floor(h-2*border))
        local H = floor(1000*ih/iw+.5)
        -- Keep the ribbon square. Scale only the hills to fit the bottom 36%.
        local scale = math.min(1.85,H/790)
        local center = .336
        local hill = title and .755 or .64
        local svg = string.format([=[<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 1000 %d">
<rect width="1000" height="%d" fill="white"/>
<g transform="translate(%d %d) scale(%.5f)">%s</g>
<g transform="translate(0 %d) scale(1 %.5f)">
<path fill="#dedede" d="M0 86 Q172 -32 360 48 T715 64 Q855 22 1000 0V420H0Z"/>
<path fill="#b7b7b7" d="M0 94 Q200 184 454 101 T810 105 Q930 152 1000 90V420H0Z"/>
<path fill="#858585" d="M0 216 Q180 112 384 177 T730 182 Q890 108 1000 131V420H0Z"/>
<path fill="#515151" d="M0 228 Q211 313 500 230 T1000 246V420H0Z"/>
<path fill="#202020" d="M0 358 Q215 227 460 319 T1000 256V420H0Z"/>
</g></svg>]=],iw,ih,H,H,floor(500-125*scale),floor(H*center-121*scale),scale,title and "" or mark,floor(H*hill),(H*(1-hill)+2)/420)
        local image = assert(require("ui/renderimage"):renderSVGImageDataWithCRengine(svg,#svg,iw,ih))
        local content = Image:new{
            image=image, image_disposable=true, width=iw, height=ih,
            original_in_nightmode=false,
        }
        if title then
            local Overlay = require("ui/widget/overlapgroup")
            local Geom = require("ui/geometry")
            content.overlap_offset={0,0}
            content=Overlay:new{
                dimen=Geom:new{w=iw,h=ih},allow_mirroring=false,
                content,headline(title,iw,ih),
            }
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
        local file = sourceFile()
        if isArticle(file) then
            local label
            if recent then
                label = type(title)=="string" and title:gsub("%s+"," "):match("^%s*(.-)%s*$") or ""
                if label=="" then label=file:match("([^/]+)%.[^.]+$") end
            end
            local ok, cover = pcall(landscape,w,h,label)
            if ok then return cover end
            logger.warn("Readeck landscape unavailable",cover)
        end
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

