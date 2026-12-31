import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.WatchUi;

//! Items slide through a fixed highlight and stop with one inside it. The title sits above the first item.
class ListView extends WatchUi.View {
    //! Finger travel for one item.
    private const PITCH = 80;
    //! Where rows sit, from two above the highlight to three below. The outermost are faded out.
    private const SLOTS = [30, 107, 196, 279, 344, 392] as Array<Number>;
    private const COLORS = [0x000000, Ui.SECONDARY, Ui.TEXT, Ui.SECONDARY, Ui.FAINT, 0x000000] as Array<Number>;

    var scroller as Scroller = new Scroller(PITCH);

    private var _title as String;
    private var _items as Array<String>;
    private var _note as String?;

    function initialize(title as String, items as Array<String>) {
        View.initialize();
        _title = title;
        _items = items;
        setLimit();
    }

    function onHide() as Void {
        scroller.stop();
        scroller.position = (selected() * PITCH).toFloat();
    }

    private function setLimit() as Void {
        scroller.limit = _items.size() > 1 ? ((_items.size() - 1) * PITCH).toFloat() : 0.0;
    }

    function setItems(items as Array<String>) as Void {
        _items = items;
        _note = null;
        setLimit();
        WatchUi.requestUpdate();
    }

    //! Text shown in place of items.
    function setNote(note as String) as Void {
        _note = note;
        WatchUi.requestUpdate();
    }

    function size() as Number {
        return _items.size();
    }

    //! The item in the highlight.
    function selected() as Number {
        var i = Math.round(scroller.position / PITCH).toNumber();
        return i < 0 ? 0 : (i >= _items.size() ? _items.size() - 1 : i);
    }

    function move(step as Number) as Void {
        scroller.glideTo(((selected() + step) * PITCH).toFloat());
    }

    function onUpdate(dc as Dc) as Void {
        Ui.clear(dc);
        if (_note != null) {
            Ui.text(dc, 208, 208, Rez.Fonts.Regular28, Ui.MUTED, _note as String, Ui.CENTER);
        }
        if (_items.size() > 0) {
            Ui.startMarker(dc);
            Ui.pill(dc, 36, 154, 344, 84, 42, Ui.SURFACE);
        }
        var first = scroller.position / PITCH;
        row(dc, -1 - first, _title, true);
        for (var i = 0; i < _items.size(); i++) {
            row(dc, i - first, _items[i], false);
        }
        if (_items.size() > 3) {
            Ui.scrollBar(dc, selected(), 3, _items.size() + 2);
        }
    }

    //! Draw a row at a distance from the highlight, counted in rows.
    private function row(dc as Dc, distance as Float, label as String, title as Boolean) as Void {
        var at = distance + 2;
        if (at <= 0 || at >= SLOTS.size() - 1) {
            return;
        }
        var slot = Math.floor(at).toNumber();
        var part = at - slot;
        var y = SLOTS[slot] + (SLOTS[slot + 1] - SLOTS[slot]) * part;
        // The title is as bright as the selected item, wherever it is.
        var from = title && slot == 1 ? Ui.TEXT : COLORS[slot];
        var color = Ui.blend(from, COLORS[slot + 1], part);
        var font = Rez.Fonts.Regular28;
        var width = 320;
        if (title) {
            font = Rez.Fonts.Serif35;
        } else if (distance.abs() < 0.5) {
            font = Rez.Fonts.Medium30;
            width = 296;
        } else if (distance > 1.5 || distance < -1) {
            font = Rez.Fonts.Regular25;
            width = 240;
        } else if (distance < 0) {
            width = 260;
        }
        Ui.text(dc, 208, y, font, color, title ? label : Ui.fit(dc, label, font, width), Ui.CENTER);
    }
}

//! Shared input handling. Subclasses say what picking an item does.
class ListDelegate extends ScrollDelegate {
    protected var _view as ListView;

    function initialize(view as ListView) {
        ScrollDelegate.initialize();
        _view = view;
    }

    protected function scroller() as Scroller? {
        return _view.scroller;
    }

    function pick(i as Number) as Void {
    }

    private function pickIfAny(i as Number) as Void {
        if (i >= 0 && i < _view.size()) {
            pick(i);
        }
    }

    function onKey(event as KeyEvent) as Boolean {
        switch (event.getKey()) {
            case WatchUi.KEY_ENTER:
                pickIfAny(_view.selected());
                return true;
            case WatchUi.KEY_UP:
                _view.move(-1);
                return true;
            case WatchUi.KEY_DOWN:
                _view.move(1);
                return true;
        }
        return false;
    }

    function onTap(event as ClickEvent) as Boolean {
        var y = event.getCoordinates()[1];
        pickIfAny(_view.selected() + (y < 146 ? -1 : (y < 242 ? 0 : (y < 313 ? 1 : 2))));
        return true;
    }

    function onBack() as Boolean {
        Nav.back();
        return true;
    }
}

class QuickAsksDelegate extends ListDelegate {
    function initialize(view as ListView) {
        ListDelegate.initialize(view);
    }

    function pick(i as Number) as Void {
        Nav.keyboard(["explain", "define"][i]);
    }
}

class FollowUpDelegate extends ListDelegate {
    function initialize(view as ListView) {
        ListDelegate.initialize(view);
    }

    function pick(i as Number) as Void {
        if (i == 0) {
            Nav.keyboard(null);
        } else {
            Nav.ask("", ["more", "shorter"][i - 1]);
        }
    }
}

class ChatsDelegate extends ListDelegate {
    private var _request as HaloRequest = new HaloRequest("/v1/chats", null);
    private var _ids as Array<String> = [] as Array<String>;

    function initialize(view as ListView) {
        ListDelegate.initialize(view);
        view.setNote("Loading");
        _request.start(method(:onChats), method(:onFail));
    }

    function onChats(data as Dictionary) as Void {
        var chats = data["chats"] as Array<Dictionary>;
        var titles = [] as Array<String>;
        for (var i = 0; i < chats.size(); i++) {
            _ids.add(chats[i]["id"] as String);
            titles.add(chats[i]["title"] as String);
        }
        _view.setItems(titles);
        if (titles.size() == 0) {
            _view.setNote("No chats yet");
        }
    }

    function onFail(code as Number, message as String?) as Void {
        Nav.error(code, message, method(:retry));
    }

    function retry() as Void {
        Nav.chats();
    }

    function pick(i as Number) as Void {
        Nav.wait(new HaloRequest("/v1/chats/" + _ids[i], null), "Opening");
    }

    function onBack() as Boolean {
        _request.cancel();
        return ListDelegate.onBack();
    }
}
