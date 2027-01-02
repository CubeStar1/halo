import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.WatchUi;

//! Colours, fonts and drawing shared by all screens. Positions come from docs/design.md.
module Ui {
    const TEXT = 0xF5F3EE;
    const BUBBLE_TEXT = 0xD8D3C9;
    const SECONDARY = 0xC4BEB4;
    const MUTED = 0xA39D93;
    const FAINT = 0x8F897F;
    // The screen has 16-bit colour. The design's #22211F would round to olive, so blue is raised a little.
    const SURFACE = 0x222121;
    const PRESSED = 0x3D3A39;
    const ACCENT = 0xD97757;
    const MARKER = 0x7A746A;
    const ON_LIGHT = 0x171614;

    const SPIN_MS = 50; // the shortest the system allows

    const CENTER = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
    const LEFT = Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER;

    var _loaded as Dictionary<ResourceId, Object> = {} as Dictionary<ResourceId, Object>;

    function resource(id as ResourceId) as Object {
        var found = _loaded[id];
        if (found == null) {
            found = WatchUi.loadResource(id) as Object;
            _loaded[id] = found;
        }
        return found;
    }

    function font(id as ResourceId) as FontResource {
        return resource(id) as FontResource;
    }

    function clear(dc as Dc) as Void {
        dc.setAntiAlias(true);
        dc.setColor(TEXT, Graphics.COLOR_BLACK);
        dc.clear();
    }

    function text(dc as Dc, x as Numeric, y as Numeric, id as ResourceId, color as Number, s as String,
            justify as Number) as Void {
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, font(id), s, justify as TextJustification);
    }

    function icon(dc as Dc, centerX as Number, centerY as Number, id as ResourceId) as Void {
        var bitmap = resource(id) as BitmapResource;
        dc.drawBitmap(centerX - bitmap.getWidth() / 2, centerY - bitmap.getHeight() / 2, bitmap);
    }

    //! The logo turning slowly, for waiting. Redraw every SPIN_MS while it shows.
    function spinner(dc as Dc, centerX as Number, centerY as Number, size as Number) as Void {
        var logo = resource(Rez.Drawables.Logo) as BitmapType;
        var half = logo.getWidth() / 2.0;
        var turn = new Graphics.AffineTransform();
        turn.translate(centerX.toFloat(), centerY.toFloat());
        // From the clock, so a slow frame does not slow the turn.
        turn.rotate(2 * Math.PI * (System.getTimer() % 2400) / 2400);
        turn.scale(size / (2 * half), size / (2 * half));
        turn.translate(-half, -half);
        dc.drawBitmap2(0, 0, logo, { :transform => turn, :filterMode => Graphics.FILTER_MODE_BILINEAR });
    }

    function pill(dc as Dc, x as Number, y as Number, w as Number, h as Number, radius as Number,
            color as Number) as Void {
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(x, y, w, h, radius);
    }

    //! Arc with round ends, counter-clockwise from one angle to the other.
    function arc(dc as Dc, cx as Numeric, cy as Numeric, r as Numeric, width as Numeric, from as Numeric,
            to as Numeric) as Void {
        // An odd width lets the round ends match the line exactly.
        var pen = Math.floor(width / 2.0).toNumber() * 2 + 1;
        dc.setPenWidth(pen);
        dc.drawArc(cx, cy, r, Graphics.ARC_COUNTER_CLOCKWISE, from, to);
        var ends = [from, to];
        for (var i = 0; i < 2; i++) {
            var a = Math.toRadians(ends[i]);
            dc.fillCircle(Math.round(cx + r * Math.cos(a)), Math.round(cy - r * Math.sin(a)), pen / 2);
        }
        dc.setPenWidth(1);
    }

    //! Short arc beside the START button.
    function startMarker(dc as Dc) as Void {
        dc.setColor(MARKER, Graphics.COLOR_TRANSPARENT);
        arc(dc, 208, 208, 199, 5, 25, 34);
    }

    //! Scroll position beside the UP and DOWN buttons. Shown only when there is more to see.
    function scrollBar(dc as Dc, first as Number, visible as Number, total as Number) as Void {
        if (total <= visible) {
            return;
        }
        var start = 160.0;
        var span = 40.0;
        dc.setColor(SURFACE, Graphics.COLOR_TRANSPARENT);
        arc(dc, 208, 208, 199, 5, start, start + span);
        dc.setColor(MARKER, Graphics.COLOR_TRANSPARENT);
        arc(dc, 208, 208, 199, 5, start + span * first / total, start + span * (first + visible) / total);
    }

    //! A colour part of the way from one to another.
    function blend(from as Number, to as Number, part as Float) as Number {
        var result = 0;
        for (var shift = 16; shift >= 0; shift -= 8) {
            var a = (from >> shift) & 0xff;
            var b = (to >> shift) & 0xff;
            result |= (a + (b - a) * part).toNumber() << shift;
        }
        return result;
    }

    //! A colour at part of its brightness.
    function dim(color as Number, light as Float) as Number {
        return light >= 1 ? color : blend(0, color, light);
    }

    //! Cut a string to a width, ending in an ellipsis if it did not fit.
    function fit(dc as Dc, s as String, id as ResourceId, width as Number) as String {
        var f = font(id);
        if (dc.getTextWidthInPixels(s, f) <= width) {
            return s;
        }
        var n = s.length() - 1;
        while (n > 0 && dc.getTextWidthInPixels(s.substring(0, n) + "\u2026", f) > width) {
            n--;
        }
        return s.substring(0, n) + "\u2026";
    }

    //! Break text into lines that fit a width.
    function wrap(dc as Dc, s as String, id as ResourceId, width as Number) as Array<String> {
        var f = font(id);
        var space = dc.getTextWidthInPixels(" ", f);
        var lines = [] as Array<String>;
        var line = "";
        var used = 0;
        var rest = s;
        while (rest.length() > 0) {
            // Take the next word and note whether a line break follows it.
            var end = rest.length();
            var breakAfter = false;
            var atSpace = rest.find(" ");
            var atBreak = rest.find("\n");
            if (atSpace != null) {
                end = atSpace;
            }
            if (atBreak != null && atBreak < end) {
                end = atBreak;
                breakAfter = true;
            }
            var word = rest.substring(0, end) as String;
            rest = end < rest.length() ? rest.substring(end + 1, rest.length()) as String : "";

            var w = dc.getTextWidthInPixels(word, f);
            if (used > 0 && used + space + w > width) {
                lines.add(line);
                line = "";
                used = 0;
            }
            // A single word wider than the line is split where it must be.
            while (w > width) {
                var n = word.length() - 1;
                while (n > 1 && dc.getTextWidthInPixels(word.substring(0, n) as String, f) > width) {
                    n--;
                }
                lines.add(word.substring(0, n) as String);
                word = word.substring(n, word.length()) as String;
                w = dc.getTextWidthInPixels(word, f);
            }
            line = used > 0 ? line + " " + word : word;
            used = used > 0 ? used + space + w : w;
            if (breakAfter) {
                lines.add(line);
                line = "";
                used = 0;
            }
        }
        if (used > 0) {
            lines.add(line);
        }
        return lines;
    }
}
