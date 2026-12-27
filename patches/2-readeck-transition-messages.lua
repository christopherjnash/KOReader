-- KOReader + SimpleUI v3.1: brief document transitions, v1.5.1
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
            local title = article(file) and "Opening article" or "Opening book"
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
    if plugin._readeck_notice_close or type(plugin.onCloseDocument) ~= "function" then return end
    local notify = require("infra/sui_core").Notify
    local settings = require("infra/sui_store")
    local closing = require("infra/sui_i18n").translate("Closing book…")
    local close = plugin.onCloseDocument
    function plugin:onCloseDocument(...)
        if self._suppress_closing_notice or self._simpleui_suspended then return close(self,...) end
        local history = package.loaded.readhistory
        local file = self.ui and self.ui.document and self.ui.document.file
            or history and history.hist and history.hist[1] and history.hist[1].file
            or G_reader_settings:readSetting("lastfile")
        local text = article(file) and "Closing article" or "Closing book"
        local sticky,read = notify.sticky,settings.readSetting
        local ownSticky,ownRead = rawget(notify,"sticky"),rawget(settings,"readSetting")
        notify.sticky = function(msg,...)
            return sticky(msg==closing and text or msg,...)
        end
        -- Request a notice even when SimpleUI normally shows only a cover.
        settings.readSetting = function(obj,key,...)
            if key=="simpleui_hs_closing_notice_mode" then return "always" end
            return read(obj,key,...)
        end
        local ok,result = pcall(close,self,...)
        notify.sticky,settings.readSetting = ownSticky,ownRead
        if not ok then error(result,0) end
        return result
    end
    plugin._readeck_notice_close = true
end
require("userpatch").registerPatchPluginFunc("simpleui",function(plugin)
    local ok,err=pcall(install,plugin)
    if not ok then logger.warn("Readeck transition messages:",err) end
end)
