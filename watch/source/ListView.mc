import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Timer;
import Toybox.WatchUi;

//! Items slide through a fixed highlight and stop with one inside it. The title sits above the first item.
class ListView extends WatchUi.View {
    //! Finger travel for one item.
    private const PITCH = 80;
    //! Where rows sit, from two above the highlight to three below. The outermost are faded out.
    private const SLOTS = [30, 107, 196, 279, 344, 392] as Array<Number>;
    //! How long a tapped item stays lit, and how long to wait before showing the logo.
    private const PRESS_MS = 200;
    private const SPIN_AFTER_MS = 500;
    private const COLORS = [0x000000, Ui.SECONDARY, Ui.TEXT, Ui.SECONDARY, Ui.FAINT, 0x000000] as Array<Number>;

    var scroller as Scroller = new Scroller(PITCH);

    private var _title as String;
    private var _items as Array<String>;
    private var _note as String?;
    private var _loading as Boolean = false;
    private var _checked as Number = -1;
    //! The item being opened, and since when.
    private var _busy as Number = -1;
    private var _busySince as Number = 0;
    private var _timer as Timer.Timer = new Timer.Timer();

    function initialize(title as String, items as Array<String>) {
        View.initialize();
        _title = title;
        _items = items;
        setLimit();
    }

    function onHide() as Void {
        _timer.stop();
        select(selected());
    }

    private function setLimit() as Void {
        scroller.limit = _items.size() > 1 ? ((_items.size() - 1) * PITCH).toFloat() : 0.0;
    }

    function setItems(items as Array<String>) as Void {
        _items = items;
        _note = null;
        _loading = false;
        setLimit();
        WatchUi.requestUpdate();
    }

    //! Put the highlight on an item without moving there.
    function select(i as Number) as Void {
        var last = _items.size() - 1;
        i = i > last ? last : i;
        scroller.jumpTo(i < 0 ? 0.0 : (i * PITCH).toFloat());
    }

    //! Show that an item is being opened. -1 for none.
    function setBusy(i as Number) as Void {
        _busy = i;
        _busySince = System.getTimer();
        if (i >= 0) {
            scroller.glideTo((i * PITCH).toFloat());
        }
        WatchUi.requestUpdate();
    }

    function busy() as Boolean {
        return _busy >= 0;
    }

    //! Mark an item as the current choice.
    function check(i as Number) as Void {
        _checked = i;
        select(i);
    }

    //! Show the list's shape until the items arrive.
    function setLoading() as Void {
        _note = null;
        _loading = true;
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
            var pressed = _busy >= 0 && System.getTimer() - _busySince < PRESS_MS;
            Ui.pill(dc, 36, 154, 344, 84, 42, pressed ? Ui.PRESSED : Ui.SURFACE);
        }
        if (_loading) {
            Ui.pill(dc, 36, 154, 344, 84, 42, Ui.SURFACE);
            Ui.spinner(dc, 208, 196, 52);
            Ui.pill(dc, 118, 270, 180, 18, 9, Ui.SURFACE);
            Ui.pill(dc, 143, 336, 130, 16, 8, Ui.SURFACE);
            _timer.start(method(:onTimer), Ui.SPIN_MS, false);
        }
        if (_busy >= 0) {
            if (spinning() && selected() == _busy) {
                Ui.spinner(dc, 342, 196, 44);
            }
            _timer.start(method(:onTimer), Ui.SPIN_MS, false);
        }
        var first = scroller.position / PITCH;
        row(dc, -1 - first, _title, true);
        for (var i = 0; i < _items.size(); i++) {
            row(dc, i - first, _items[i], false);
            if (i == _checked && (i - first).abs() < 0.3) {
                Ui.icon(dc, 328, 196, Rez.Drawables.Check);
            }
        }
        if (_items.size() > 3) {
            Ui.scrollBar(dc, selected(), 3, _items.size() + 2);
        }
    }

    private function spinning() as Boolean {
        return _busy >= 0 && System.getTimer() - _busySince > SPIN_AFTER_MS;
    }

    function onTimer() as Void {
        WatchUi.requestUpdate();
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
            width = spinning() ? 220 : 296; // room for the logo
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
        pickIfAny(itemAt(event));
        return true;
    }

    protected function itemAt(event as ClickEvent) as Number {
        var y = event.getCoordinates()[1];
        return _view.selected() + (y < 146 ? -1 : (y < 242 ? 0 : (y < 313 ? 1 : 2)));
    }

    function onBack() as Boolean {
        Nav.back();
        return true;
    }
}

class LengthDelegate extends ListDelegate {
    private const LENGTHS = ["short", "medium", "long"] as Array<String>;

    function initialize(view as ListView) {
        ListDelegate.initialize(view);
        view.check(LENGTHS.indexOf(Nav.length()));
    }

    function pick(i as Number) as Void {
        Application.Storage.setValue("length", LENGTHS[i]);
        Nav.home();
    }
}

class FollowUpDelegate extends ListDelegate {
    private var _suggestions as Array<String>;

    function initialize(view as ListView, suggestions as Array<String>) {
        ListDelegate.initialize(view);
        _suggestions = suggestions;
    }

    function pick(i as Number) as Void {
        var count = _suggestions.size();
        if (i == 0) {
            Nav.keyboard("");
        } else if (i <= count) {
            Nav.ask(_suggestions[i - 1], null);
        } else {
            Nav.ask("", ["more", "shorter"][i - 1 - count]);
        }
    }
}

class ChatsDelegate extends ListDelegate {
    private var _request as HaloRequest = new HaloRequest("/v1/chats", null);
    private var _ids as Array<String> = [] as Array<String>;
    private var _titles as Array<String> = [] as Array<String>;
    //! The row being opened, kept for trying again.
    private var _opening as Number = 0;
    private var _failedDeletion as Deletion?;
    //! Whether the list is on screen, so a late error does not interrupt something else.
    private var _open as Boolean = true;

    function initialize(view as ListView) {
        ListDelegate.initialize(view);
        load();
    }

    function load() as Void {
        _view.setLoading();
        _request.start(method(:onChats), method(:onFail));
    }

    function onChats(data as Dictionary) as Void {
        var chats = data["chats"] as Array<Dictionary>;
        _ids = [] as Array<String>;
        _titles = [] as Array<String>;
        for (var i = 0; i < chats.size(); i++) {
            _ids.add(chats[i]["id"] as String);
            _titles.add(chats[i]["title"] as String);
        }
        showChats(0);
    }

    private function showChats(row as Number) as Void {
        _view.setItems(_titles);
        _view.select(row);
        if (_titles.size() == 0) {
            _view.setNote("No chats yet");
        }
    }

    function onFail(code as Number, message as String?) as Void {
        fail(code, message, method(:retry), method(:leave));
    }

    private function fail(code as Number, message as String?, retry as Method() as Void,
            back as Method() as Void) as Void {
        _open = false;
        Nav.error(code, message, retry, back);
    }

    function retry() as Void {
        reopen();
        load();
    }

    function leave() as Void {
        _open = false;
        Nav.home();
    }

    //! Come back to this list. A chat may have been put back on it meanwhile.
    function reopen() as Void {
        _open = true;
        Nav.show(_view, self, WatchUi.SLIDE_IMMEDIATE);
        showChats(_view.selected());
    }

    // Opening

    function pick(i as Number) as Void {
        if (_view.busy()) {
            return;
        }
        _opening = i;
        _view.setBusy(i);
        _request = new HaloRequest("/v1/chats/" + _ids[i], null);
        _request.start(method(:onOpened), method(:onOpenFailed));
    }

    function onOpened(data as Dictionary) as Void {
        _open = false;
        Nav.showAnswer(new Answer(data), WatchUi.SLIDE_LEFT);
    }

    function onOpenFailed(code as Number, message as String?) as Void {
        _view.setBusy(-1);
        fail(code, message, method(:retryOpen), method(:reopen));
    }

    function retryOpen() as Void {
        reopen();
        pick(_opening);
    }

    // Deleting

    private function askToDelete(i as Number) as Void {
        if (i >= 0 && i < _ids.size() && !_view.busy()) {
            _open = false;
            Nav.show(new DeleteView(_titles[i]), new DeleteDelegate(self, _ids[i]), WatchUi.SLIDE_IMMEDIATE);
        }
    }

    //! Take a chat off the list at once, then tell the server.
    function remove(id as String) as Void {
        var row = _ids.indexOf(id);
        if (row < 0) {
            return;
        }
        var deletion = new Deletion(self, id, _titles[row], row);
        _ids = without(_ids, row);
        _titles = without(_titles, row);
        showChats(row);
        deletion.start();
    }

    //! Put a chat back, because the server could not delete it.
    function restore(deletion as Deletion, code as Number, message as String?) as Void {
        var row = deletion.row > _ids.size() ? _ids.size() : deletion.row;
        _ids = with(_ids, row, deletion.id);
        _titles = with(_titles, row, deletion.title);
        if (_open && !_view.busy()) {
            showChats(row);
            _failedDeletion = deletion;
            fail(code, message, method(:retryDelete), method(:reopen));
        }
    }

    function retryDelete() as Void {
        reopen();
        remove((_failedDeletion as Deletion).id);
    }

    private function without(all as Array<String>, row as Number) as Array<String> {
        var result = all.slice(0, row) as Array<String>;
        result.addAll(all.slice(row + 1, null) as Array<String>);
        return result;
    }

    private function with(all as Array<String>, row as Number, item as String) as Array<String> {
        var result = all.slice(0, row) as Array<String>;
        result.add(item);
        result.addAll(all.slice(row, null) as Array<String>);
        return result;
    }

    function onHold(event as ClickEvent) as Boolean {
        askToDelete(itemAt(event));
        return true;
    }

    //! UP was held.
    function onMenu() as Boolean {
        askToDelete(_view.selected());
        return true;
    }

    function onBack() as Boolean {
        _request.cancel();
        leave();
        return true;
    }
}
