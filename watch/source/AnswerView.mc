import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

class AnswerView extends WatchUi.View {
    private const VISIBLE = 5;
    private const LINE = 42;

    private var _answer as Answer;
    private var _lines as Array<String>?;
    //! Loads the next page or another turn. Null when idle.
    private var _loading as HaloRequest?;

    function initialize(answer as Answer) {
        View.initialize();
        _answer = answer;
    }

    function onHide() as Void {
        if (_loading != null) {
            (_loading as HaloRequest).cancel();
            _loading = null;
        }
    }

    function onUpdate(dc as Dc) as Void {
        Ui.clear(dc);
        Ui.startMarker(dc);

        if (_loading != null) {
            Ui.text(dc, 208, 24, Rez.Fonts.Regular23, Ui.MUTED, "Loading", Ui.CENTER);
        } else if (_answer.turns > 1) {
            Ui.text(dc, 208, 24, Rez.Fonts.Regular23, Ui.MUTED, _answer.turn + " of " + _answer.turns, Ui.CENTER);
        }
        Ui.pill(dc, 73, 42, 270, 50, 25, Ui.SURFACE);
        Ui.text(dc, 208, 67, Rez.Fonts.Regular23, Ui.BUBBLE_TEXT,
            Ui.fit(dc, _answer.question, Rez.Fonts.Regular23, 238), Ui.CENTER);

        if (_lines == null) {
            _lines = Ui.wrap(dc, _answer.body, Rez.Fonts.Serif35, 322);
        }
        var lines = _lines as Array<String>;
        for (var i = 0; i < VISIBLE && _answer.top + i < lines.size(); i++) {
            Ui.text(dc, 50, 129 + LINE * i, Rez.Fonts.Serif35, Ui.TEXT, lines[_answer.top + i], Ui.LEFT);
        }
        // Count pages not fetched yet as about this much text again.
        Ui.scrollBar(dc, _answer.top, VISIBLE, lines.size() * _answer.pages / _answer.page);

        Ui.pill(dc, 178, 332, 60, 60, 30, Ui.SURFACE);
        Ui.icon(dc, 208, 362, Rez.Drawables.Reply);
    }

    //! Move by almost a screen, keeping one line for context. Past either end, change question.
    function scroll(direction as Number) as Void {
        if (_lines == null) {
            return;
        }
        var last = (_lines as Array<String>).size() - VISIBLE;
        if (last < 0) {
            last = 0;
        }
        var allLoaded = _answer.page >= _answer.pages;
        if (direction < 0 && _answer.top == 0) {
            openTurn(_answer.turn - 1, _answer.previous);
        } else if (direction > 0 && _answer.top >= last && allLoaded) {
            openTurn(_answer.turn + 1, _answer.next);
        } else {
            var top = _answer.top + direction * (VISIBLE - 1);
            _answer.top = top < 0 ? 0 : (top > last ? last : top);
            if (direction > 0 && top >= last && !allLoaded) {
                load(_answer.turn, _answer.page + 1, method(:onMore));
            }
        }
        WatchUi.requestUpdate();
    }

    private function openTurn(turn as Number, loaded as Answer?) as Void {
        if (turn < 1 || turn > _answer.turns) {
            return;
        }
        if (loaded != null) {
            show(loaded);
        } else {
            load(turn, 1, method(:onTurn));
        }
    }

    private function show(answer as Answer) as Void {
        onHide();
        answer.turns = _answer.turns;
        answer.top = 0;
        _answer = answer;
        _lines = null;
        Nav.answer = answer;
        WatchUi.requestUpdate();
    }

    private function load(turn as Number, page as Number, onDone as DoneMethod) as Void {
        if (_loading == null) {
            var request = new HaloRequest("/v1/chats/" + _answer.chat + "?turn=" + turn + "&page=" + page, null);
            _loading = request;
            request.start(onDone, method(:onLoadFailed));
        }
    }

    function onMore(data as Dictionary) as Void {
        _loading = null;
        var more = new Answer(data);
        _answer.body += " " + more.body;
        _answer.page = more.page;
        _answer.pages = more.pages;
        _lines = null;
        WatchUi.requestUpdate();
    }

    function onTurn(data as Dictionary) as Void {
        _loading = null;
        var other = new Answer(data);
        if (other.turn < _answer.turn) {
            other.link(_answer);
        } else {
            _answer.link(other);
        }
        show(other);
    }

    //! Keep the current text: scrolling again retries.
    function onLoadFailed(code as Number, message as String?) as Void {
        _loading = null;
        WatchUi.requestUpdate();
    }
}

class AnswerDelegate extends WatchUi.BehaviorDelegate {
    private var _view as AnswerView;

    function initialize(view as AnswerView) {
        BehaviorDelegate.initialize();
        _view = view;
    }

    function onNextPage() as Boolean {
        _view.scroll(1);
        return true;
    }

    function onPreviousPage() as Boolean {
        _view.scroll(-1);
        return true;
    }

    function onKey(event as KeyEvent) as Boolean {
        if (event.getKey() != WatchUi.KEY_ENTER) {
            return false;
        }
        Nav.followUp();
        return true;
    }

    function onTap(event as ClickEvent) as Boolean {
        if (event.getCoordinates()[1] >= 324) {
            Nav.followUp();
        }
        return true;
    }

    function onBack() as Boolean {
        Nav.home();
        return true;
    }
}
