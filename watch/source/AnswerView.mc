import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

//! One question and its answer. The question sits in a bubble above the first lines and scrolls away
//! with them. The reply button follows the last line.
class AnswerView extends WatchUi.View {
    private const LINE = 39;
    //! Centre of the first line once the question has scrolled away.
    private const TOP = 90;
    //! Lowest line centre that stays inside the round edge, and the lowest that leaves room for the button.
    private const BOTTOM = 332;
    private const BOTTOM_WITH_REPLY = 284;
    private const REPLY_Y = 340;
    //! Lines that fit after the question has gone, without and with the reply button.
    private const FULL = 7;
    private const FULL_WITH_REPLY = 5;
    //! Question lines, so that at least one line of the answer always fits below.
    private const MAX_QUESTION = 7;

    private var _answer as Answer;
    private var _lines as Array<String>?;
    private var _question as Array<String> = [] as Array<String>;
    //! Centre of the first line while the question is showing.
    private var _firstY as Number = TOP;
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
        if (_lines == null) {
            _lines = Ui.wrap(dc, _answer.body, Rez.Fonts.Serif32, 308);
            _question = Ui.wrap(dc, _answer.question, Rez.Fonts.Regular25, 232);
            if (_question.size() > MAX_QUESTION) {
                _question = _question.slice(0, MAX_QUESTION);
                _question[MAX_QUESTION - 1] += "\u2026";
            }
            _firstY = 48 + bubbleHeight() + 30;
        }
        var lines = _lines as Array<String>;
        var y = TOP;
        if (_answer.top == 0) {
            drawQuestion(dc);
            y = _firstY;
        }
        var shown = linesOnScreen();
        for (var i = 0; i < shown && _answer.top + i < lines.size(); i++) {
            Ui.text(dc, 56, y + LINE * i, Rez.Fonts.Serif32, Ui.TEXT, lines[_answer.top + i], Ui.LEFT);
        }
        if (atEnd()) {
            Ui.pill(dc, 178, REPLY_Y - 30, 60, 60, 30, Ui.SURFACE);
            Ui.icon(dc, 208, REPLY_Y, Rez.Drawables.Reply);
        }
        if (_answer.top > 0 || !atEnd()) {
            // Pages not fetched yet count as about this much text again. The button counts as two lines.
            Ui.scrollBar(dc, _answer.top, _answer.top == 0 ? shown : FULL,
                lines.size() * _answer.pages / _answer.page + 2);
        }
    }

    private function bubbleHeight() as Number {
        return _question.size() * 31 + 22;
    }

    private function drawQuestion(dc as Dc) as Void {
        var width = 0;
        for (var i = 0; i < _question.size(); i++) {
            var w = dc.getTextWidthInPixels(_question[i], Ui.font(Rez.Fonts.Regular25));
            width = w > width ? w : width;
        }
        var left = 346 - width - 44;
        Ui.pill(dc, left, 48, width + 44, bubbleHeight(), 26, Ui.SURFACE);
        for (var i = 0; i < _question.size(); i++) {
            Ui.text(dc, left + 22, 75 + 31 * i, Rez.Fonts.Regular25, Ui.TEXT, _question[i], Ui.LEFT);
        }
    }

    private function linesOnScreen() as Number {
        return _answer.top > 0 ? FULL : linesAbove(BOTTOM);
    }

    //! How many lines fit between the question and a lowest line centre.
    private function linesAbove(bottom as Number) as Number {
        return bottom < _firstY ? 0 : (bottom - _firstY) / LINE + 1;
    }

    private function allLoaded() as Boolean {
        return _answer.page >= _answer.pages;
    }

    //! Whether the last line is showing with room for the reply button.
    function atEnd() as Boolean {
        if (_lines == null || !allLoaded()) {
            return false;
        }
        var room = _answer.top > 0 ? FULL_WITH_REPLY : linesAbove(BOTTOM_WITH_REPLY);
        return (_lines as Array<String>).size() - _answer.top <= room;
    }

    //! Move by almost a screen, keeping one line for context. Past either end, change question.
    function scroll(direction as Number) as Void {
        if (_lines == null) {
            return;
        }
        var top = _answer.top;
        if (direction < 0) {
            if (top == 0) {
                openTurn(_answer.turn - 1, _answer.previous);
            } else {
                _answer.top = top < FULL ? 0 : top - (FULL - 1);
            }
        } else if (atEnd()) {
            openTurn(_answer.turn + 1, _answer.next);
        } else {
            var last = (_lines as Array<String>).size() - (allLoaded() ? FULL_WITH_REPLY : FULL);
            last = last < 1 ? 1 : last;
            var step = linesOnScreen() - 1;
            top += step < 1 ? 1 : step;
            _answer.top = top > last ? last : top;
            if (top >= last && !allLoaded()) {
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
        if (_view.atEnd() && event.getCoordinates()[1] >= 300) {
            Nav.followUp();
        }
        return true;
    }

    function onBack() as Boolean {
        Nav.home();
        return true;
    }
}
