import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

//! Asks before deleting a chat.
class DeleteView extends WatchUi.View {
    private var _title as String;

    function initialize(title as String) {
        View.initialize();
        _title = title;
    }

    function onUpdate(dc as Dc) as Void {
        Ui.clear(dc);
        Ui.startMarker(dc);
        Ui.text(dc, 208, 108, Rez.Fonts.Serif44, Ui.TEXT, "Delete chat?", Ui.CENTER);
        Ui.text(dc, 208, 164, Rez.Fonts.Regular25, Ui.MUTED, Ui.fit(dc, _title, Rez.Fonts.Regular25, 320), Ui.CENTER);
        Ui.pill(dc, 103, 204, 210, 76, 38, Ui.TEXT);
        Ui.text(dc, 208, 242, Rez.Fonts.Medium30, Ui.ON_LIGHT, "Delete", Ui.CENTER);
        Ui.text(dc, 208, 326, Rez.Fonts.Regular28, Ui.SECONDARY, "Cancel", Ui.CENTER);
    }
}

class DeleteDelegate extends WatchUi.BehaviorDelegate {
    private var _chats as ChatsDelegate;
    private var _id as String;

    function initialize(chats as ChatsDelegate, id as String) {
        BehaviorDelegate.initialize();
        _chats = chats;
        _id = id;
    }

    private function confirm() as Void {
        _chats.reopen();
        _chats.remove(_id);
    }

    function onKey(event as KeyEvent) as Boolean {
        if (event.getKey() != WatchUi.KEY_ENTER) {
            return false;
        }
        confirm();
        return true;
    }

    function onTap(event as ClickEvent) as Boolean {
        var y = event.getCoordinates()[1];
        if (y >= 290) {
            _chats.reopen();
        } else if (y >= 196) {
            confirm();
        }
        return true;
    }

    function onBack() as Boolean {
        _chats.reopen();
        return true;
    }
}

//! A chat already gone from the list, while the server deletes it.
class Deletion {
    var id as String;
    var title as String;
    var row as Number;
    private var _chats as ChatsDelegate;

    function initialize(chats as ChatsDelegate, id_ as String, title_ as String, row_ as Number) {
        _chats = chats;
        id = id_;
        title = title_;
        row = row_;
    }

    function start() as Void {
        var request = new HaloRequest("/v1/chats/" + id, null);
        request.deletes = true;
        request.start(method(:onDone), method(:onFail));
    }

    function onDone(data as Dictionary) as Void {
        // The glance shows the last chat's title.
        if (title.equals(Application.Storage.getValue("lastChat"))) {
            Application.Storage.deleteValue("lastChat");
        }
    }

    function onFail(code as Number, message as String?) as Void {
        _chats.restore(self, code, message);
    }
}
