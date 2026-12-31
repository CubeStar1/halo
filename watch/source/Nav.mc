import Toybox.Application;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Time;
import Toybox.WatchUi;

//! A finished answer, plus where the reader has scrolled to.
class Answer {
    var chat as String;
    var title as String;
    var question as String;
    var body as String;
    var page as Number;
    var pages as Number;
    //! Which question in the chat this is, from 1, and how many there are.
    var turn as Number;
    var turns as Number;
    //! First line on screen. At 0 the question is shown above it.
    var top as Number = 0;
    //! Neighbouring turns already loaded.
    var previous as Answer?;
    var next as Answer?;

    function initialize(data as Dictionary) {
        chat = field(data, "chat");
        title = field(data, "title");
        question = field(data, "q");
        body = field(data, "body");
        page = data["page"] as Number;
        pages = data["pages"] as Number;
        turn = data["turn"] as Number;
        turns = data["turns"] as Number;
    }

    //! Remember the turn after this one, so moving between them needs no request.
    function link(after as Answer) as Void {
        if (after.chat.equals(chat) && after.turn == turn + 1) {
            next = after;
            after.previous = self;
        }
    }

    private function field(data as Dictionary, key as String) as String {
        var value = data[key] as Object?;
        return value == null ? "" : value.toString();
    }
}

//! Moves between screens. Home stays at the bottom and every other screen replaces the last one,
//! so there is never more than one screen above Home.
module Nav {
    var _atHome as Boolean = true;
    //! The open conversation, or null when not in one.
    var answer as Answer?;

    function show(view as Views, delegate as InputDelegates, slide as SlideType) as Void {
        if (_atHome) {
            WatchUi.pushView(view, delegate, slide);
        } else {
            WatchUi.switchToView(view, delegate, slide);
        }
        _atHome = false;
    }

    function home() as Void {
        answer = null;
        _atHome = true;
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
    }

    //! Return to the open conversation, or Home if there is none.
    function back() as Void {
        if (answer != null) {
            showAnswer(answer as Answer, WatchUi.SLIDE_RIGHT);
        } else {
            home();
        }
    }

    function showAnswer(a as Answer, slide as SlideType) as Void {
        if (answer != null) {
            (answer as Answer).link(a);
        }
        answer = a;
        Application.Storage.setValue("lastChat", a.title);
        var view = new AnswerView(a);
        show(view, new AnswerDelegate(view), slide);
    }

    function keyboard(mode as String?) as Void {
        var view = new KeyboardView();
        show(view, new KeyboardDelegate(view, mode), WatchUi.SLIDE_LEFT);
    }

    function quickAsks(slide as SlideType) as Void {
        var view = new ListView("Quick asks", ["Explain simply", "Define a word"]);
        show(view, new QuickAsksDelegate(view), slide);
    }

    function followUp() as Void {
        var view = new ListView("Follow up", ["Type a reply", "Tell me more", "Shorter"]);
        show(view, new FollowUpDelegate(view), WatchUi.SLIDE_LEFT);
    }

    function chats() as Void {
        var view = new ListView("Chats", [] as Array<String>);
        show(view, new ChatsDelegate(view), WatchUi.SLIDE_LEFT);
    }

    //! Ask in the open conversation, or start a new one.
    function ask(text as String, mode as String?) as Void {
        var id = "w-" + Time.now().value().format("%x") + "-" + (Math.rand() & 0xffffff).format("%06x");
        var params = { "id" => id, "text" => text } as Dictionary<Object, Object>;
        if (mode != null) {
            params["mode"] = mode;
        }
        if (answer != null) {
            params["chat"] = (answer as Answer).chat;
            params["turn"] = (answer as Answer).turn;
        }
        wait(new HaloRequest("/v1/ask", params), "Thinking");
    }

    //! Show the turning ring until the request brings back an answer.
    function wait(request as HaloRequest, label as String) as Void {
        var view = new ThinkingView(request, label);
        show(view, new ThinkingDelegate(view), WatchUi.SLIDE_LEFT);
    }

    function error(code as Number, message as String?, retry as Method() as Void) as Void {
        show(new ErrorView(code, message), new ErrorDelegate(retry), WatchUi.SLIDE_IMMEDIATE);
    }
}
