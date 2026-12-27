-- KOReader + SimpleUI v3.1: brief document transitions, v1.6.2
local logger = require("logger")
local function article(file)
    if type(file) ~= "string" or not file:lower():match("%.epub$") then return false end
    local ok, dir = pcall(function()
        local cfg = require("datastorage"):getSettingsDir() .. "/readeck.lua"
        return require("luasettings"):open(cfg):readSetting("readeck", {}).directory
    end)
    if not ok or type(dir) ~= "string" or dir:sub(1,1) ~= "/" then return false end
    dir = dir:gsub("/+$","")
    return dir ~= "" and file:sub(1,#dir+1) == dir .. "/"
end

-- Keep the original timing, widget lifecycle and repaint. Changes are scoped
-- to the synchronous notice construction and restored even on an error.
local function install(plugin)
    local Reader = require("apps/reader/readerui")
    local Message = require("ui/widget/infomessage")
    local mgr = require("ui/uimanager")
    local patches = require("infra/sui_patches")
    local transition = patches.CoverTransition or package.loaded["features/sui_cover_transition"]
    if transition then
        transition.isOpenEnabled = function() return false end
        transition.isCloseEnabled = function() return false end
    end
    if not Reader._readeck_notice and type(Reader.showReaderCoroutine) == "function" then
        local open = Reader.showReaderCoroutine
        function Reader:showReaderCoroutine(file,provider,seamless,...)
            if seamless or mgr._simpleui_reload_in_progress then
                return open(self,file,provider,seamless,...)
            end
            local title = article(file) and "Opening article..." or "Opening book..."
            local own,new = rawget(Message,"new"),Message.new
            local used = false
            Message.new = function(cls,opts,...)
                if cls == Message and not used and opts and opts.timeout == 0
                    and not opts.invisible and type(opts.text)=="string" then
                    opts.text,used = title,true
                end
                return new(cls,opts,...)
            end
            local ok,result = pcall(open,self,file,provider,seamless,...)
            Message.new = own
            if not ok then error(result,0) end
            return result
        end
        Reader._readeck_notice = true
    end
    if Reader._readeck_close_v162 or type(Reader.onClose) ~= "function" then return end
    local settings = require("infra/sui_store")
    local close = Reader.onClose
    local function showNotice(file)
        local text = article(file) and "Closing article..." or "Closing book..."
        local notice = Message:new{text=text, timeout=0.7, honor_silent_mode=false}
        mgr:show(notice)
        mgr:forceRePaint()
    end
    function Reader:onClose(...)
        local file = self.document and self.document.file
        if not file or self.tearing_down or mgr._simpleui_reload_in_progress then
            return close(self,...)
        end
        -- Paint before document serialization. Keep this widget independent
        -- of SimpleUI's zero-timeout notice and its home-screen cleanup.
        local shown, err = pcall(showNotice,file)
        if not shown then
            logger.warn("Readeck close notice unavailable",err)
            return close(self,...)
        end
        -- Suppress only the duplicate SimpleUI notice during this close.
        local own,read = rawget(settings,"readSetting"),settings.readSetting
        settings.readSetting = function(obj,key,...)
            if key=="simpleui_hs_closing_notice_mode" then return "never" end
            return read(obj,key,...)
        end
        local ok,result = pcall(close,self,...)
        settings.readSetting = own
        if not ok then error(result,0) end
        return result
    end
    Reader._readeck_close_v162 = true
end
require("userpatch").registerPatchPluginFunc("simpleui",function(plugin)
    local ok,err=pcall(install,plugin)
    if not ok then logger.warn("Readeck transition messages:",err) end
end)
