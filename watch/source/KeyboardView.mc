import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Timer;
import Toybox.WatchUi;

//! Full keyboard or three letters per key, switched with the keyboard icon.
//! Without touch: UP and DOWN choose a row, START enters it, then UP and DOWN choose a key and
//! START presses it. BACK leaves the row.
class KeyboardView extends WatchUi.View {
    private const MULTI_TAP_MS = 900;
    private const BUBBLE_MS = 400;
    private const MAX_LENGTH = 200;

    var text as String = "";
    private var _full as Boolean;
    private var _digits as Boolean = false;
    private var _rows as KeyRows;
    //! Row and key highlighted by the buttons. -1 for none.
    private var _row as Number = -1;
    private var _column as Number = -1;
    //! The key just typed, until its timer runs out.
    private var _active as Key?;
    private var _cycle as Number = 0;
    private var _timer as Timer.Timer = new Timer.Timer();

    function initialize() {
        View.initialize();
        _full = (Application.Storage.getValue("multiTap") as Boolean?) != true;
        _rows = _full ? Keys.qwerty() : Keys.multiTap();
    }

    function onHide() as Void {
        settle();
    }

    //! End the last key press, so the next tap adds a new letter.
    function settle() as Void {
        _timer.stop();
        _active = null;
        WatchUi.requestUpdate();
    }

    private function showLayout() as Void {
        _rows = _digits ? Keys.digits() : (_full ? Keys.qwerty() : Keys.multiTap());
        if (_row >= 0) {
            _row = _rows.size() - 1;
            _column = -1;
        }
        settle();
    }

    function toggleDigits() as Void {
        _digits = !_digits;
        showLayout();
    }

    //! The nearest key to a tap, since full keyboard keys are smaller than a fingertip.
    function keyAt(x as Number, y as Number) as Key? {
        var row = _rows[0];
        if (y < row[0].y - 16) {
            return null;
        }
        for (var i = 1; i < _rows.size(); i++) {
            if ((y - _rows[i][0].centerY()).abs() < (y - row[0].centerY()).abs()) {
                row = _rows[i];
            }
        }
        var best = null;
        var bestGap = 24;
        for (var i = 0; i < row.size(); i++) {
            var gap = (x - row[i].centerX()).abs() - row[i].w / 2;
            if (gap < bestGap) {
                best = row[i];
                bestGap = gap;
            }
        }
        return best;
    }

    //! Handles every key except SEND.
    function press(key as Key) as Void {
        if (key.action == Key.DELETE) {
            text = text.substring(0, text.length() > 0 ? text.length() - 1 : 0) as String;
            settle();
        } else if (key.action == Key.DIGITS) {
            toggleDigits();
        } else if (key.action == Key.SWAP) {
            _full = !_full;
            Application.Storage.setValue("multiTap", !_full);
            showLayout();
        } else if (key.action == Key.TYPE) {
            type(key);
        }
    }

    private function type(key as Key) as Void {
        var cycles = key.chars.length() > 1;
        if (cycles && key == _active) {
            _cycle = (_cycle + 1) % key.chars.length();
            text = text.substring(0, text.length() - 1) as String;
        } else {
            _cycle = 0;
        }
        settle();
        if (text.length() < MAX_LENGTH) {
            text += key.chars.substring(_cycle, _cycle + 1);
            _active = key;
            _timer.start(method(:settle), cycles ? MULTI_TAP_MS : BUBBLE_MS, false);
        }
    }

    function hasText() as Boolean {
        var chars = text.toCharArray();
        for (var i = 0; i < chars.size(); i++) {
            if (chars[i] != ' ') {
                return true;
            }
        }
        return false;
    }

    // Buttons

    function move(step as Number) as Void {
        if (_column >= 0) {
            _column = (_column + step + _rows[_row].size()) % _rows[_row].size();
        } else if (_row < 0) {
            _row = step > 0 ? 0 : _rows.size() - 1;
        } else {
            _row = (_row + step + _rows.size()) % _rows.size();
        }
        settle();
    }

    function highlighting() as Boolean {
        return _row >= 0;
    }

    //! The key START should press, or null if START only entered a row.
    function enter() as Key? {
        var row = _rows[_row];
        if (_column < 0 && row.size() > 1) {
            _column = row.size() / 2;
            WatchUi.requestUpdate();
            return null;
        }
        return row[_column < 0 ? 0 : _column];
    }

    //! Step back from a key to its row, then to no highlight. False if there was none.
    function leave() as Boolean {
        if (_row < 0) {
            return false;
        }
        if (_column >= 0) {
            _column = -1;
        } else {
            _row = -1;
        }
        WatchUi.requestUpdate();
        return true;
    }

    function clearHighlight() as Void {
        _row = -1;
        _column = -1;
    }

    // Drawing

    function onUpdate(dc as Dc) as Void {
        Ui.clear(dc);
        for (var r = 0; r < _rows.size(); r++) {
            for (var c = 0; c < _rows[r].size(); c++) {
                drawKey(dc, _rows[r][c], r == _row && (_column < 0 || c == _column));
            }
        }
        drawText(dc, _full && !_digits ? 82 : 75);
        if (_active != null && _full && !_digits && (_active as Key).chars.length() == 1) {
            drawBubble(dc, _active as Key);
        }
    }

    private function drawKey(dc as Dc, key as Key, highlighted as Boolean) as Void {
        var x = key.centerX();
        var y = key.centerY();
        var small = key.w < 50;
        var radius = small ? 11 : (key.h < 60 ? key.h / 2 : 24);
        if (key.action == Key.SEND) {
            dc.setColor(Ui.ACCENT, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(x, y, key.w / 2);
            Ui.icon(dc, x, y, Rez.Drawables.Send);
        } else {
            if (key.action == Key.TYPE && !key.label.equals("0")) {
                Ui.pill(dc, key.x, key.y, key.w, key.h, radius, key == _active ? Ui.PRESSED : Ui.SURFACE);
            }
            if (key.action == Key.DELETE) {
                Ui.icon(dc, x, y, Rez.Drawables.Delete);
            } else if (key.action == Key.SWAP) {
                Ui.icon(dc, x, y, Rez.Drawables.Keyboard);
            } else if (key.action == Key.DIGITS || key.label.equals("space")) {
                Ui.text(dc, x, y, Rez.Fonts.Regular25, Ui.MUTED, key.label, Ui.CENTER);
            } else {
                Ui.text(dc, x, y, Rez.Fonts.Regular28, Ui.TEXT, key.label, Ui.CENTER);
            }
        }
        if (highlighted) {
            dc.setColor(Ui.TEXT, Graphics.COLOR_TRANSPARENT);
            dc.setPenWidth(3);
            dc.drawRoundedRectangle(key.x, key.y, key.w, key.h, radius);
            dc.setPenWidth(1);
        }
    }

    //! The letter just typed, shown above the finger and kept inside the round screen.
    private function drawBubble(dc as Dc, key as Key) as Void {
        var top = key.y - 70;
        var up = 208 - (top + 10);
        var reach = Math.sqrt(208 * 208 - up * up).toNumber() - 28;
        var x = key.centerX();
        x = x < 208 - reach ? 208 - reach : (x > 208 + reach ? 208 + reach : x);
        Ui.pill(dc, x - 32, top, 64, 66, 20, Ui.TEXT);
        Ui.text(dc, x, top + 32, Rez.Fonts.Medium44, Ui.ON_LIGHT, key.label, Ui.CENTER);
    }

    //! The typed text and cursor. Long text shows its end.
    private function drawText(dc as Dc, y as Number) as Void {
        var font = Ui.font(Rez.Fonts.Regular28);
        var shown = text;
        var from = text.length() > 40 ? text.length() - 40 : 0;
        if (from > 0) {
            shown = "\u2026" + text.substring(from, text.length());
        }
        while (dc.getTextWidthInPixels(shown, font) > 262) {
            from++;
            shown = "\u2026" + text.substring(from, text.length());
        }
        var width = dc.getTextWidthInPixels(shown, font);
        var left = 208 - (width + 7) / 2;
        Ui.text(dc, left, y, Rez.Fonts.Regular28, Ui.TEXT, shown, Ui.LEFT);
        dc.setColor(Ui.ACCENT, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(left + width + 4, y - 18, 3, 36);
    }
}

class KeyboardDelegate extends WatchUi.BehaviorDelegate {
    private var _view as KeyboardView;
    private var _mode as String?;

    function initialize(view as KeyboardView, mode as String?) {
        BehaviorDelegate.initialize();
        _view = view;
        _mode = mode;
    }

    private function press(key as Key) as Void {
        if (key.action == Key.SEND) {
            send();
        } else {
            _view.press(key);
        }
    }

    private function send() as Void {
        if (_view.hasText()) {
            Nav.ask(_view.text, _mode);
        }
    }

    function onKey(event as KeyEvent) as Boolean {
        switch (event.getKey()) {
            case WatchUi.KEY_ENTER:
                if (_view.highlighting()) {
                    var key = _view.enter();
                    if (key != null) {
                        press(key);
                    }
                } else {
                    send();
                }
                return true;
            case WatchUi.KEY_DOWN:
                _view.move(1);
                return true;
            case WatchUi.KEY_UP:
                _view.move(-1);
                return true;
        }
        return false;
    }

    function onMenu() as Boolean {
        _view.toggleDigits();
        return true;
    }

    function onTap(event as ClickEvent) as Boolean {
        var at = event.getCoordinates();
        var key = _view.keyAt(at[0], at[1]);
        _view.clearHighlight();
        if (key != null) {
            press(key);
        }
        return true;
    }

    function onHold(event as ClickEvent) as Boolean {
        _view.toggleDigits();
        return true;
    }

    function onBack() as Boolean {
        if (_view.leave()) {
            return true;
        }
        if (_mode != null) {
            Nav.quickAsks(WatchUi.SLIDE_RIGHT);
        } else {
            Nav.back();
        }
        return true;
    }
}
