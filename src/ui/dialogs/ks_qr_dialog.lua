--[[--
A dialog widget that shows a QR code, an optional text below it, and a set of
caller-configurable buttons.

Example:
    local QRDialog = require("ui/dialogs/ks_qr_dialog")
    local dialog
    dialog = QRDialog:new{
        title = _("Login"),
        qr_text = "https://example.com/pair",
        text = _("Pairing code: ABCD1234"),
        buttons = {
            {
                {
                    text = _("Cancel"),
                    callback = function() UIManager:close(dialog) end,
                },
                {
                    text = _("Check authorization"),
                    callback = function() end,
                },
            },
        },
    }
    UIManager:show(dialog)
--]]

local Blitbuffer = require("ffi/blitbuffer")
local ButtonTable = require("ui/widget/buttontable")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device = require("device")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local MovableContainer = require("ui/widget/container/movablecontainer")
local QRWidget = require("ui/widget/qrwidget")
local Size = require("ui/size")
local TextBoxWidget = require("ui/widget/textboxwidget")
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local _ = require("gettext")
local Screen = Device.screen

local QRDialog = InputContainer:extend{
    modal = true,
    title = nil,
    qr_text = nil, -- Text encoded in the QR code.
    text = nil, -- Optional text shown below the QR code.
    buttons = nil, -- ButtonTable rows, see ui/widget/buttontable.lua.
    dismissable = true, -- Allow closing by tapping outside or pressing Back.
    on_close = nil, -- Called whenever the dialog is closed.
    width_factor = 0.7, -- Dialog width as a factor of the smallest screen side.
    qr_size = nil, -- Optional QR code size in pixels.
    qr_size_factor = 0.4, -- QR code size as a factor of the smallest screen side.
    padding = Size.padding.default,
    margin = Size.margin.default,
}

function QRDialog:init()
    if self.dismissable then
        if Device:isTouchDevice() then
            self.ges_events.TapClose = {
                GestureRange:new{
                    ges = "tap",
                    range = Geom:new{
                        x = 0, y = 0,
                        w = Screen:getWidth(),
                        h = Screen:getHeight(),
                    }
                }
            }
        end
        if Device:hasKeys() then
            self.key_events.Close = { { Device.input.group.Back } }
        end
    end

    local smallest_side = math.min(Screen:getWidth(), Screen:getHeight())
    local dialog_width = math.floor(smallest_side * self.width_factor)
    local content_width = dialog_width - 2 * self.padding - 2 * Size.border.window
    local qr_size = self.qr_size or math.min(content_width, math.floor(smallest_side * self.qr_size_factor))

    local content = VerticalGroup:new{ align = "center" }

    if self.title and self.title ~= "" then
        table.insert(content, TextBoxWidget:new{
            text = self.title,
            width = content_width,
            face = Font:getFace("tfont"),
            alignment = "center",
        })
        table.insert(content, VerticalSpan:new{ width = Size.padding.default })
    end

    table.insert(content, self:_makeQR(qr_size, content_width))

    if self.text and self.text ~= "" then
        table.insert(content, VerticalSpan:new{ width = Size.padding.default })
        table.insert(content, TextBoxWidget:new{
            text = self.text,
            width = content_width,
            face = Font:getFace("infofont"),
            alignment = "center",
        })
    end

    table.insert(content, VerticalSpan:new{ width = self.margin + self.padding })

    local button_table = ButtonTable:new{
        width = content_width,
        buttons = self.buttons or {},
        zero_sep = true,
        show_parent = self,
    }
    table.insert(content, button_table)

    local frame = FrameContainer:new{
        background = Blitbuffer.COLOR_WHITE,
        radius = Size.radius.window,
        padding = self.padding,
        padding_bottom = 0, -- no padding below the button table
        content,
    }
    self.movable = MovableContainer:new{
        frame,
    }
    self[1] = CenterContainer:new{
        dimen = Screen:getSize(),
        self.movable,
    }
end

function QRDialog:_makeQR(qr_size, content_width)
    local qr = QRWidget:new{
        text = self.qr_text or "",
        width = qr_size,
        height = qr_size,
    }
    if qr.image then
        return qr
    end
    -- QRWidget has logged the reason. An ImageWidget with no image throws in
    -- getSize(), so show an error in its place.
    return CenterContainer:new{
        dimen = Geom:new{ w = qr_size, h = qr_size },
        TextBoxWidget:new{
            text = _("Could not generate a QR code"),
            width = content_width,
            face = Font:getFace("infofont"),
            alignment = "center",
        },
    }
end

function QRDialog:onShow()
    UIManager:setDirty(self, function()
        return "ui", self.movable.dimen
    end)
end

function QRDialog:onCloseWidget()
    UIManager:setDirty(nil, function()
        return "ui", self.movable.dimen
    end)
    if self.on_close then
        self.on_close()
        self.on_close = nil
    end
end

function QRDialog:onClose()
    UIManager:close(self)
    return true
end

function QRDialog:onTapClose(arg, ges) -- luacheck: ignore 212
    if ges.pos:notIntersectWith(self.movable.dimen) then
        self:onClose()
    end
    -- Don't let it propagate to underlying widgets.
    return true
end

return QRDialog
