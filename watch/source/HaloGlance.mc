import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

//! The strip in the watch's glance list. The system draws the app icon beside it.
(:glance)
class HaloGlance extends WatchUi.GlanceView {
    function initialize() {
        GlanceView.initialize();
    }

    function onUpdate(dc as Dc) as Void {
        var serif = WatchUi.loadResource(Rez.Fonts.GlanceSerif) as FontResource;
        var sans = WatchUi.loadResource(Rez.Fonts.Regular23) as FontResource;
        var left = Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER;
        var middle = dc.getHeight() / 2;
        var lastChat = Application.Storage.getValue("lastChat");

        dc.setColor(0xF5F3EE, Graphics.COLOR_TRANSPARENT);
        if (!(lastChat instanceof String)) {
            dc.drawText(0, middle, serif, "Ask anything", left);
            return;
        }
        dc.drawText(0, middle - 17, serif, "Ask anything", left);
        var line = Graphics.fitTextToArea(lastChat, sans, dc.getWidth(), dc.getFontHeight(sans), true);
        dc.setColor(0xA39D93, Graphics.COLOR_TRANSPARENT);
        dc.drawText(0, middle + 20, sans, line == null ? "" : line, left);
    }
}
