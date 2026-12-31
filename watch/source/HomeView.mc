import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

class HomeView extends WatchUi.View {
    enum { ASK, QUICK, CHATS }

    //! What START opens. UP and DOWN change it.
    var focus as Number = ASK;

    function initialize() {
        View.initialize();
    }

    function onShow() as Void {
        focus = ASK;
    }

    function onUpdate(dc as Dc) as Void {
        Ui.clear(dc);
        Ui.startMarker(dc);
        Ui.icon(dc, 208, 80, Rez.Drawables.Logo);
        Ui.text(dc, 208, 145, Rez.Fonts.Serif48, Ui.TEXT, greeting(), Ui.CENTER);

        Ui.pill(dc, 34, 196, 348, 84, 42, Ui.SURFACE);
        Ui.text(dc, 64, 238, Rez.Fonts.Regular28, Ui.MUTED, "Ask anything", Ui.LEFT);
        Ui.icon(dc, 335, 238, Rez.Drawables.Keyboard);

        link(dc, 148, "Quick", focus == QUICK);
        link(dc, 268, "Chats", focus == CHATS);
    }

    private function link(dc as Dc, x as Number, label as String, focused as Boolean) as Void {
        if (focused) {
            Ui.pill(dc, x - 56, 300, 112, 56, 28, Ui.SURFACE);
        }
        Ui.text(dc, x, 328, Rez.Fonts.Regular25, focused ? Ui.TEXT : Ui.SECONDARY, label, Ui.CENTER);
    }

    private function greeting() as String {
        var hour = System.getClockTime().hour;
        if (hour >= 5 && hour < 12) {
            return "Good morning";
        }
        return hour >= 12 && hour < 17 ? "Good afternoon" : "Good evening";
    }

    function moveFocus(step as Number) as Void {
        focus = (focus + step + 3) % 3;
        WatchUi.requestUpdate();
    }

    function open(target as Number) as Void {
        if (target == QUICK) {
            Nav.quickAsks(WatchUi.SLIDE_LEFT);
        } else if (target == CHATS) {
            Nav.chats();
        } else {
            Nav.keyboard(null);
        }
    }
}

class HomeDelegate extends WatchUi.BehaviorDelegate {
    private var _view as HomeView;

    function initialize(view as HomeView) {
        BehaviorDelegate.initialize();
        _view = view;
    }

    function onNextPage() as Boolean {
        _view.moveFocus(1);
        return true;
    }

    function onPreviousPage() as Boolean {
        _view.moveFocus(-1);
        return true;
    }

    function onKey(event as KeyEvent) as Boolean {
        if (event.getKey() != WatchUi.KEY_ENTER) {
            return false;
        }
        _view.open(_view.focus);
        return true;
    }

    function onTap(event as ClickEvent) as Boolean {
        var at = event.getCoordinates();
        if (at[1] >= 188 && at[1] < 286) {
            _view.open(HomeView.ASK);
        } else if (at[1] >= 286) {
            _view.open(at[0] < 208 ? HomeView.QUICK : HomeView.CHATS);
        }
        return true;
    }
}
