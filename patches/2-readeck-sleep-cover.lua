-- Readeck sleep cover v1.5.1 | KOReader
-- Select current book cover in KOReader's sleep screen settings.
-- Supports the reader and the last article in the file manager. No network or EPUB writes.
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

-- Readeck web/media/logo.svg, original paths adapted to e-ink.
local mark = [=[<path fill="#ababab" d="M 191.011719 69.769531 L 91.191406 116.308594 L 91.191406 187.800781 L 218.394531 128.492188 Z M 191.011719 69.769531 "/><path fill="#626262" d="M 91.191406 117.808594 L 91.191406 189.304688 L 197.078125 238.671875 L 190.730469 199.960938 L 224.460938 179.949219 Z M 91.191406 117.808594 "/><path fill="#212121" d="M 26.386719 38.96875 L 91.191406 38.96875 L 91.191406 230.949219 L 26.386719 230.949219 Z M 26.386719 38.96875 "/><path fill="#404040" d="M 26.382812 38.96875 L 26.382812 43.105469 L 213.953125 130.5625 L 218.398438 128.488281 Z M 26.382812 38.96875 "/><path fill="#888888" d="M 91.191406 3.222656 L 26.386719 38.96875 L 218.394531 128.492188 L 218.394531 57 Z M 91.191406 3.222656 "/><path fill="#ffffff" d="M 91.191406 69.1875 L 91.191406 116.308594 L 141.726562 92.75 Z M 91.191406 69.1875 "/>]=]
-- Lettering from Readeck web/media/logo-text.svg
local word = [=[m 60.621105,90.167542 v -13.82892 h 4.958656 q 1.738493,0 2.983096,0.553156 1.244602,0.553157 1.916293,1.600204 0.67169,1.027291 0.67169,2.508961 0,1.442159 -0.67169,2.489206 -0.671691,1.027291 -1.916293,1.600203 -1.244603,0.553157 -2.983096,0.553157 h -4.405499 l 0.454379,-0.474134 v 4.998167 z m 9.601222,0 -3.595519,-5.017923 h 1.145825 l 3.595519,5.017923 z m -8.593686,-4.9389 -0.454379,-0.474135 h 4.405499 q 2.232383,0 3.378208,-0.98778 1.16558,-0.98778 1.16558,-2.765784 0,-1.797759 -1.16558,-2.765784 -1.145825,-0.98778 -3.378208,-0.98778 h -4.405499 l 0.454379,-0.49389 z m 14.105485,-2.528717 h 7.487372 v 0.889002 h -7.487372 z m 0.118533,6.558859 h 8.534419 v 0.908758 h -9.541954 v -13.82892 h 9.24562 v 0.908757 h -8.238085 z m 9.897568,0.908758 6.361303,-13.82892 h 1.007536 l 6.361303,13.82892 H 98.393811 L 92.388109,76.970801 h 0.434623 l -5.985947,13.196741 z m 2.331161,-3.891854 0.335845,-0.84949 h 8.277597 l 0.335845,0.84949 z m 13.907942,3.891854 v -13.82892 h 5.4723 q 2.19287,0 3.85234,0.889002 1.65947,0.889002 2.56823,2.449694 0.92851,1.560692 0.92851,3.575764 0,2.015071 -0.92851,3.575763 -0.90876,1.560693 -2.56823,2.449695 -1.65947,0.889002 -3.85234,0.889002 z m 1.00754,-0.908758 h 4.38574 q 1.9558,0 3.39796,-0.770468 1.44216,-0.770469 2.23239,-2.11385 0.79022,-1.363136 0.79022,-3.121384 0,-1.758249 -0.79022,-3.10163 -0.79023,-1.363136 -2.23239,-2.133604 -1.44216,-0.770469 -3.39796,-0.770469 h -4.38574 z m 16.19959,-6.558859 h 7.48738 v 0.889002 h -7.48738 z m 0.11854,6.558859 h 8.53442 v 0.908758 h -9.54196 v -13.82892 h 9.24562 v 0.908757 H 119.315 Z m 17.99735,1.007536 q -1.54093,0 -2.86456,-0.513646 -1.30387,-0.533401 -2.27189,-1.48167 -0.96803,-0.948269 -1.50143,-2.212627 -0.5334,-1.284114 -0.5334,-2.805295 0,-1.521182 0.5334,-2.78554 0.5334,-1.284114 1.50143,-2.232383 0.98778,-0.948269 2.29165,-1.461914 1.30387,-0.533401 2.8448,-0.533401 1.46192,0 2.72628,0.474134 1.28411,0.474134 2.19287,1.442159 l -0.63218,0.651935 q -0.889,-0.869247 -1.97556,-1.244603 -1.0668,-0.395112 -2.2719,-0.395112 -1.32362,0 -2.46945,0.454379 -1.12607,0.454378 -1.97556,1.284114 -0.82973,0.829735 -1.30387,1.936048 -0.45437,1.106314 -0.45437,2.410184 0,1.303869 0.45437,2.410183 0.47414,1.106313 1.30387,1.936049 0.84949,0.829735 1.97556,1.284114 1.14583,0.454378 2.46945,0.454378 1.2051,0 2.2719,-0.375356 1.08656,-0.395112 1.97556,-1.284114 l 0.63218,0.651935 q -0.90876,0.968024 -2.19287,1.461914 -1.26436,0.474135 -2.72628,0.474135 z m 9.1666,-3.59552 -0.0395,-1.264358 8.811,-9.06782 h 1.22485 l -6.16375,6.381058 -0.57291,0.612424 z m -0.86925,3.496742 v -13.82892 h 1.00754 v 13.82892 z m 10.0556,0 -6.22301,-7.112016 0.69144,-0.730958 6.75642,7.842974 z]=]
local function render(ui,file)
    local screen = require("device").screen
    local x,y = screen:getWidth(),screen:getHeight()
    local w,h = math.min(x,y),math.max(x,y)
    local floor = math.floor
    local props = ui.doc_props or {}
    if not ui.document and ui.bookinfo.getDocProps then
        local ok, saved = pcall(ui.bookinfo.getDocProps,ui.bookinfo,file,nil,true)
        if ok and type(saved)=="table" then props=saved end
    end
    local function cleanText(s)
        return type(s)=="string" and s:gsub("%s+"," "):match("^%s*(.-)%s*$") or ""
    end
    local title = cleanText(props.title)
    if title=="" then title=file:match("([^/]+)%.[^.]+$") or "Readeck" end
    local source = cleanText(props.publisher)
    if source=="" or source:lower()=="readeck" then source=cleanText(props.authors) end
    local estimate=package.loaded["readeck.minutes"]
    if type(estimate)=="function" then source=estimate(file,source) end
    local progress=package.loaded["readeck.progress"]
    local label=type(progress)=="function" and progress(file,nil,ui) or ""
    local pct=label=="Finished" and 100 or tonumber(label:match("^(%d+)%%")) or 0
    if label:find("%%") then label=label.." read" end
    local svg=string.format([=[<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 1000 %d">
<rect width="1000" height="%d" fill="#fff"/>
<g transform="translate(78 68) scale(.46)">%s</g>
<path transform="translate(30 -118) scale(2.9)" d="%s"/>
<path d="M83 219H917" stroke="#333" stroke-width="2"/>
<g transform="translate(0 %d)">
<path fill="#dedede" d="M0 86 Q172 -32 360 48 T715 64 Q855 22 1000 0V420H0Z"/>
<path fill="#b7b7b7" d="M0 94 Q200 184 454 101 T810 105 Q930 152 1000 90V420H0Z"/>
<path fill="#858585" d="M0 216 Q180 112 384 177 T730 182 Q890 108 1000 131V420H0Z"/>
<path fill="#515151" d="M0 228 Q211 313 500 230 T1000 246V420H0Z"/>
<path fill="#202020" d="M0 358 Q215 227 460 319 T1000 256V420H0Z"/>
</g></svg>]=],w,h,floor(h*1000/w+.5),floor(h*1000/w+.5),mark,word,floor(h*1000/w+.5)-418)
    local BB=require("ffi/blitbuffer")
    local Text=require("ui/widget/textboxwidget")
    local Font=require("ui/font")
    local canvas=BB.new(w,h,BB.TYPE_BB8)
    local bg
    local ok,err=pcall(function()
        bg=assert(require("ui/renderimage"):renderSVGImageDataWithCRengine(svg,#svg,w,h))
        canvas:blitFrom(bg,0,0,0,0,w,h)
        local left=floor(w*.083)
        local width=w-2*left
        local function block(value,top,bottom,face,size,minimum,align)
            if value=="" then return end
            local cap=floor(bottom-top)
            local box
            for n=size,minimum,-1 do
                box=Text:new{text=value,face=Font:getFace(face,n),width=width,
                    alignment=align or "left",alpha=true,fgcolor=BB.COLOR_BLACK,
                    height=n==minimum and cap or nil,height_adjust=n==minimum,
                    height_overflow_show_ellipsis=n==minimum}
                if box:getSize().h<=cap or n==minimum then break end
                box:free(true)
            end
            box:paintTo(canvas,left,floor(top+math.max(0,(cap-box:getSize().h)/2)))
            box:free(true)
        end
        local base=h-.535*w
        local meta=base-.14*w
        block(title,.246*w,meta,"tfont",40,16)
        block(source,meta,base-.066*w,"cfont",20,12)
        if label~="" then
            local thick=math.max(3,floor(w*.008))
            canvas:paintRect(left,floor(base),width,thick,BB.Color8(202))
            canvas:paintRect(left,floor(base),math.max(1,floor(width*pct/100)),thick,BB.COLOR_BLACK)
            block(label,base+.014*w,base+.083*w,"cfont",17,11)
        end
    end)
    if bg then bg:free() end
    if not ok then canvas:free() error(err,0) end
    return canvas
end

local setup = Saver.setup
function Saver:setup(event, ...)
    if event and event ~= "suspend" then return setup(self, event, ...) end
    local reader = package.loaded["apps/reader/readerui"]
    local ui = reader and reader.instance
    if not ui then
        local manager = package.loaded["apps/filemanager/filemanager"]
        ui = manager and manager.instance
    end
    local file = G_reader_settings:readSetting("lastfile")
    local info = ui and ui.bookinfo
    if type(file) ~= "string" or not file:lower():match("%.epub$")
        or not info or type(info.getCoverImage) ~= "function"
        or G_reader_settings:readSetting("screensaver_type") ~= "cover"
        or (ui.document and ui.document.file ~= file)
        or not isReadeck(file:match("^(.*)/[^/]+$")) then
        return setup(self, event, ...)
    end
    -- Keep KOReader's exclusion checks, rotation, lock and wake lifecycle.
    -- Intercept just the cover request during this setup call, restoring the
    -- instance even if setup fails. Never replace the book's stored cover.
    local own, get = rawget(info, "getCoverImage"), info.getCoverImage
    info.getCoverImage = function(obj, doc, path, ...)
        if path == file and (not doc or not doc.file or doc.file == file) then
            local success, result = pcall(render,ui,file)
            if success then return result end
            logger.warn("Readeck logo unavailable", result)
        end
        return get(obj, doc, path, ...)
    end
    local success, result = pcall(setup, self, event, ...)
    info.getCoverImage = own
    if not success then error(result, 0) end
    return result
end
Saver._readeck_sleep_v1 = true
