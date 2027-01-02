import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

class ErrorView extends WatchUi.View {
    private var _title as String;
    private var _message as String;
    private var _noPhone as Boolean;

    function initialize(code as Number, message as String?) {
        View.initialize();
        // -1 to -5 are Bluetooth errors; -104 means no phone connection.
        _noPhone = code == -104 || (code < 0 && code >= -5);
        if (_noPhone) {
            _title = "No phone nearby";
            _message = "Move closer and open Garmin Connect";
        } else if (message != null) {
            _title = "Hit a snag";
            _message = message;
        } else {
            _title = "Can't connect";
            _message = "Halo server not reached (" + code + ")";
        }
    }

    function onUpdate(dc as Dc) as Void {
        Ui.clear(dc);
        Ui.startMarker(dc);
        if (_noPhone) {
            Ui.icon(dc, 208, 86, Rez.Drawables.NoPhone);
        } else {
            Ui.icon(dc, 208, 83, Rez.Drawables.Logo);
        }
        Ui.text(dc, 208, 147, Rez.Fonts.Serif44, Ui.TEXT, _title, Ui.CENTER);
        var lines = Ui.wrap(dc, _message, Rez.Fonts.Regular25, 300);
        var count = lines.size() > 2 ? 2 : lines.size();
        for (var i = 0; i < count; i++) {
            Ui.text(dc, 208, 216 - 18 * (count - 1) + 36 * i, Rez.Fonts.Regular25, Ui.MUTED, lines[i], Ui.CENTER);
        }
        Ui.pill(dc, 103, 284, 210, 76, 38, Ui.TEXT);
        Ui.text(dc, 208, 322, Rez.Fonts.Medium30, Ui.ON_LIGHT, "Try again", Ui.CENTER);
    }
}

class ErrorDelegate extends WatchUi.BehaviorDelegate {
    private var _retry as Method() as Void;
    private var _back as Method() as Void;

    function initialize(retry as Method() as Void, back as Method() as Void) {
        BehaviorDelegate.initialize();
        _retry = retry;
        _back = back;
    }

    function onKey(event as KeyEvent) as Boolean {
        if (event.getKey() != WatchUi.KEY_ENTER) {
            return false;
        }
        _retry.invoke();
        return true;
    }

    function onTap(event as ClickEvent) as Boolean {
        if (event.getCoordinates()[1] >= 276) {
            _retry.invoke();
        }
        return true;
    }

    function onBack() as Boolean {
        _back.invoke();
        return true;
    }
}
