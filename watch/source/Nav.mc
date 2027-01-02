import Toybox.Application;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;

//! A finished answer. `scroll` is where the reader was, counted from the top of this turn.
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
    //! Questions the model thinks may come next.
    var suggestions as Array<String> = [] as Array<String>;
    var scroll as Float = 0.0;
    //! A question still waiting for its answer.
    var pending as Boolean = false;
    //! Height on screen, or 0 until it has been laid out.
    var height as Number = 0;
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
        if (data["suggestions"] instanceof Array) {
            suggestions = data["suggestions"] as Array<String>;
        }
    }

    //! Whether every page is here.
    function complete() as Boolean {
        return !pending && page >= pages;
    }

    //! Turn a waiting question into the finished turn.
    function fill(got as Answer) as Void {
        chat = got.chat;
        title = got.title;
        question = got.question;
        body = got.body;
        page = got.page;
        pages = got.pages;
        turn = got.turn;
        turns = got.turns;
        suggestions = got.suggestions;
        height = 0;
        pending = false;
    }

    //! Take the last turn off the chat.
    function detach() as Void {
        if (previous != null) {
            (previous as Answer).next = null;
        }
        previous = null;
    }

    //! Add the next page.
    function append(more as Answer) as Void {
        body += more.body;
        page = more.page;
        pages = more.pages;
        height = 0;
    }

    //! Join the turn after this one. False if it is not the next turn of the same chat.
    function link(after as Answer) as Boolean {
        if (after.chat.equals(chat) && after.turn == turn + 1) {
            next = after;
            after.previous = self;
            return true;
        }
        return false;
    }

    //! Undo all links in the chat. Objects that point at each other are never freed.
    function unlink() as Void {
        var each = self as Answer?;
        while (each != null && each.previous != null) {
            each = each.previous;
        }
        while (each != null) {
            var after = each.next;
            each.previous = null;
            each.next = null;
            each = after;
        }
    }

    private function field(data as Dictionary, key as String) as String {
        var value = data[key] as Object?;
        return value == null ? "" : value.toString();
    }
}

//! A question sent to the server. Kept until it is answered, so that sending it again does not ask twice.
class Question {
    var text as String;
    var typed as Boolean;
    var request as HaloRequest;
    //! What the bubble shows until the server returns the tidied question.
    var label as String;

    function initialize(text_ as String, typed_ as Boolean, label_ as String, request_ as HaloRequest) {
        text = text_;
        typed = typed_;
        label = label_;
        request = request_;
    }
}

//! Moves between screens. Home stays at the bottom and every other screen replaces the last one,
//! so there is never more than one screen above Home.
module Nav {
    var _atHome as Boolean = true;
    //! The open conversation, or null when not in one.
    var answer as Answer?;
    var _question as Question?;
    var _pending as Answer?;

    function show(view as Views, delegate as InputDelegates, slide as SlideType) as Void {
        if (_atHome) {
            WatchUi.pushView(view, delegate, slide);
        } else {
            WatchUi.switchToView(view, delegate, slide);
        }
        _atHome = false;
    }

    function home() as Void {
        if (answer != null) {
            (answer as Answer).unlink();
        }
        answer = null;
        _question = null;
        _atHome = true;
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
    }

    //! Return to the open conversation, or Home if there is none.
    function back() as Void {
        _question = null;
        if (answer != null) {
            showAnswer(answer as Answer, WatchUi.SLIDE_RIGHT);
        } else {
            home();
        }
    }

    function showAnswer(a as Answer, slide as SlideType) as Void {
        if (answer != null && answer != a) {
            // A new answer goes at the end of the chat, whichever turn was being read.
            var end = answer as Answer;
            while (end.next != null) {
                end = end.next as Answer;
            }
            if (!end.link(a)) {
                end.unlink();
            }
        }
        answer = a;
        Application.Storage.setValue("lastChat", a.title);
        var view = new AnswerView(a, null);
        show(view, new AnswerDelegate(view), slide);
    }

    function keyboard(text as String) as Void {
        var view = new KeyboardView(text);
        show(view, new KeyboardDelegate(view), WatchUi.SLIDE_LEFT);
    }

    //! How long answers should be: "short", "medium" or "long".
    function length() as String {
        var saved = Application.Storage.getValue("length");
        return saved instanceof String ? saved : "medium";
    }

    function lengths() as Void {
        var view = new ListView("Length", ["Short", "Medium", "Long"]);
        show(view, new LengthDelegate(view), WatchUi.SLIDE_LEFT);
    }

    function followUp() as Void {
        var suggestions = answer != null ? (answer as Answer).suggestions : [] as Array<String>;
        var items = ["Type a reply"] as Array<String>;
        items.addAll(suggestions);
        items.addAll(["Tell me more", "Shorter"] as Array<String>);
        var view = new ListView("Follow up", items);
        show(view, new FollowUpDelegate(view, suggestions), WatchUi.SLIDE_LEFT);
    }

    function chats() as Void {
        var view = new ListView("Chats", [] as Array<String>);
        show(view, new ChatsDelegate(view), WatchUi.SLIDE_LEFT);
    }

    //! Ask something typed on the keyboard.
    function askTyped(text as String) as Void {
        var last = _question;
        if (last == null || !last.text.equals(text)) {
            _question = new Question(text, true, text, askRequest(text, null));
        }
        showQuestion();
    }

    //! Ask a suggested question, or for "more" or "shorter".
    function ask(text as String, mode as String?) as Void {
        var label = mode == null ? text : (mode.equals("more") ? "Tell me more" : "Shorter");
        _question = new Question(text, false, label, askRequest(text, mode));
        showQuestion();
    }

    //! In the open conversation, or to start a new one.
    function askRequest(text as String, mode as String?) as HaloRequest {
        var id = "w-" + Time.now().value().format("%x") + "-" + (Math.rand() & 0xffffff).format("%06x");
        var params = { "id" => id, "text" => text, "length" => length(), "time" => localTime() } as Dictionary<Object, Object>;
        if (mode != null) {
            params["mode"] = mode;
        }
        if (answer != null) {
            params["chat"] = (answer as Answer).chat;
            params["turn"] = (answer as Answer).turn;
        }
        return new HaloRequest("/v1/ask", params);
    }

    //! Such as "Sat 2 Jan 2027, 14:05, UTC+05:30".
    function localTime() as String {
        var now = Gregorian.info(Time.now(), Time.FORMAT_MEDIUM);
        var offset = System.getClockTime().timeZoneOffset / 60;
        var minutes = offset.abs();
        return now.day_of_week + " " + now.day + " " + now.month + " " + now.year + ", "
            + now.hour.format("%02d") + ":" + now.min.format("%02d") + ", UTC" + (offset < 0 ? "-" : "+")
            + (minutes / 60).format("%02d") + ":" + (minutes % 60).format("%02d");
    }

    //! Show the question at the end of the chat and wait there for its answer.
    function showQuestion() as Void {
        var question = _question as Question;
        dropPending();
        var end = answer;
        while (end != null && end.next != null) {
            end = end.next;
        }
        var turn = end == null ? 1 : end.turn + 1;
        var waiting = new Answer({
            "chat" => end == null ? "" : end.chat, "title" => "", "q" => question.label, "body" => "",
            "page" => 1, "pages" => 1, "turn" => turn, "turns" => turn
        });
        waiting.pending = true;
        if (end != null) {
            end.link(waiting);
        }
        _pending = waiting;
        var view = new AnswerView(waiting, question.request);
        show(view, new AnswerDelegate(view), end == null ? WatchUi.SLIDE_LEFT : WatchUi.SLIDE_IMMEDIATE);
    }

    function dropPending() as Void {
        if (_pending != null) {
            (_pending as Answer).detach();
        }
        _pending = null;
    }

    //! The waiting question has its answer.
    function answered(a as Answer) as Void {
        _question = null;
        _pending = null;
        answer = a;
        Application.Storage.setValue("lastChat", a.title);
    }

    //! Stop waiting. Something typed goes back on the keyboard, so it is not lost.
    function cancelQuestion() as Void {
        var question = _question;
        dropPending();
        if (question != null && question.typed) {
            keyboard(question.text);
        } else {
            back();
        }
    }

    function error(code as Number, message as String?, retry as Method() as Void, back as Method() as Void) as Void {
        show(new ErrorView(code, message), new ErrorDelegate(retry, back), WatchUi.SLIDE_IMMEDIATE);
    }
}
