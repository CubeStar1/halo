import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

//! Items move through three fixed slots. Once scrolled, the previous item takes the title's place.
class ListView extends WatchUi.View {
    var selected as Number = 0;
    private var _title as String;
    private var _items as Array<String>;
    private var _note as String?;

    function initialize(title as String, items as Array<String>) {
        View.initialize();
        _title = title;
        _items = items;
    }

    function setItems(items as Array<String>) as Void {
        _items = items;
        _note = null;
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

    function move(step as Number) as Void {
        var to = selected + step;
        if (to >= 0 && to < _items.size()) {
            selected = to;
            WatchUi.requestUpdate();
        }
    }

    function onUpdate(dc as Dc) as Void {
        Ui.clear(dc);
        if (selected == 0) {
            Ui.text(dc, 208, 107, Rez.Fonts.Serif35, Ui.TEXT, _title, Ui.CENTER);
        } else {
            row(dc, 107, Rez.Fonts.Regular28, Ui.SECONDARY, selected - 1, 260);
        }
        if (_note != null) {
            Ui.text(dc, 208, 208, Rez.Fonts.Regular28, Ui.MUTED, _note as String, Ui.CENTER);
        }
        if (_items.size() == 0) {
            return;
        }
        Ui.startMarker(dc);
        Ui.pill(dc, 36, 154, 344, 84, 42, Ui.SURFACE);
        row(dc, 196, Rez.Fonts.Medium30, Ui.TEXT, selected, 296);
        row(dc, 279, Rez.Fonts.Regular28, Ui.SECONDARY, selected + 1, 320);
        row(dc, 344, Rez.Fonts.Regular25, Ui.FAINT, selected + 2, 240);
        if (_items.size() > 3) {
            Ui.scrollBar(dc, selected, 3, _items.size() + 2);
        }
    }

    private function row(dc as Dc, y as Number, font as ResourceId, color as Number, i as Number,
            width as Number) as Void {
        if (i < _items.size()) {
            Ui.text(dc, 208, y, font, color, Ui.fit(dc, _items[i], font, width), Ui.CENTER);
        }
    }
}

//! Shared input handling. Subclasses say what picking an item does.
class ListDelegate extends WatchUi.BehaviorDelegate {
    protected var _view as ListView;

    function initialize(view as ListView) {
        BehaviorDelegate.initialize();
        _view = view;
    }

    function pick(i as Number) as Void {
    }

    private function pickIfAny(i as Number) as Void {
        if (i < _view.size()) {
            pick(i);
        }
    }

    function onNextPage() as Boolean {
        _view.move(1);
        return true;
    }

    function onPreviousPage() as Boolean {
        _view.move(-1);
        return true;
    }

    function onKey(event as KeyEvent) as Boolean {
        if (event.getKey() != WatchUi.KEY_ENTER) {
            return false;
        }
        pickIfAny(_view.selected);
        return true;
    }

    function onTap(event as ClickEvent) as Boolean {
        var y = event.getCoordinates()[1];
        if (y < 146) {
            _view.move(-1);
        } else {
            pickIfAny(_view.selected + (y < 242 ? 0 : (y < 313 ? 1 : 2)));
        }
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
