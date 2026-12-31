import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

//! One question and its answer. The question sits in a bubble above the first lines and scrolls away
//! with them. The reply button follows the last line.
class AnswerView extends WatchUi.View {
    private const LEFT = 56;
    private const WIDTH = 308;
    //! Where the first line's box starts once the question has scrolled away.
    private const TOP = 71;
    //! Lowest edge of a line that stays inside the round screen, and the lowest that leaves room for the button.
    private const BOTTOM = 351;
    private const BOTTOM_WITH_REPLY = 303;
    //! Code blocks are wider than text, so they start lower and end higher.
    private const CODE_TOP_SHIFT = 11;
    private const CODE_BOTTOM_SHIFT = 15;
    private const CODE_PAD = 5;
    private const REPLY_Y = 340;
    //! Question lines, so that at least one line of the answer always fits below.
    private const MAX_QUESTION = 7;

    private var _answer as Answer;
    private var _lines as Array<RichLine>?;
    private var _question as Array<String> = [] as Array<String>;
    //! Where the first line starts while the question is showing.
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
            _lines = Markdown.layout(dc, _answer.body, WIDTH);
            _question = Ui.wrap(dc, _answer.question, Rez.Fonts.Regular25, 232);
            if (_question.size() > MAX_QUESTION) {
                _question = _question.slice(0, MAX_QUESTION);
                _question[MAX_QUESTION - 1] += "\u2026";
            }
            _firstY = 48 + bubbleHeight() + 11;
        }
        if (_answer.top == 0) {
            drawQuestion(dc);
        }
        var shown = fitting(_answer.top, BOTTOM);
        drawLines(dc, _answer.top, shown);
        if (atEnd()) {
            Ui.pill(dc, 178, REPLY_Y - 30, 60, 60, 30, Ui.SURFACE);
            Ui.icon(dc, 208, REPLY_Y, Rez.Drawables.Reply);
        }
        if (_answer.top > 0 || !atEnd()) {
            // Pages not fetched yet count as about this much text again. The button counts as two lines.
            var total = (_lines as Array<RichLine>).size() * _answer.pages / _answer.page + 2;
            Ui.scrollBar(dc, _answer.top, atEnd() ? total - _answer.top : shown, total);
        }
    }

    private function startY(top as Number) as Number {
        var y = top == 0 ? _firstY : TOP;
        var lines = _lines as Array<RichLine>;
        if (top < lines.size() && lines[top].code != null) {
            y += top == 0 ? CODE_PAD + 1 : CODE_TOP_SHIFT;
        }
        return y;
    }

    //! How many lines fit from a first line down to a lowest edge.
    private function fitting(top as Number, bottom as Number) as Number {
        var lines = _lines as Array<RichLine>;
        var y = startY(top);
        var i = top;
        while (i < lines.size()) {
            y += lines[i].height + (i > top ? lines[i].gap : 0);
            if (y > bottom - (lines[i].code != null ? CODE_BOTTOM_SHIFT : 0)) {
                break;
            }
            i++;
        }
        return i - top;
    }

    private function drawLines(dc as Dc, top as Number, count as Number) as Void {
        var lines = _lines as Array<RichLine>;
        // Backgrounds first: one for each code block, or the part of it on screen.
        var y = startY(top);
        var blockTop = -1;
        for (var i = top; i <= top + count; i++) {
            var gap = i > top && i < lines.size() ? lines[i].gap : 0;
            var inBlock = i < top + count && lines[i].code != null;
            if (blockTop >= 0 && (!inBlock || gap > 0)) {
                Ui.pill(dc, 47, blockTop - CODE_PAD, 313, y - blockTop + 2 * CODE_PAD, 14, Ui.SURFACE);
                blockTop = -1;
            }
            if (i < top + count) {
                y += gap;
                if (inBlock && blockTop < 0) {
                    blockTop = y;
                }
                y += lines[i].height;
            }
        }
        y = startY(top);
        for (var i = top; i < top + count; i++) {
            y += i > top ? lines[i].gap : 0;
            Markdown.draw(dc, lines[i], LEFT, y);
            y += lines[i].height;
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

    private function allLoaded() as Boolean {
        return _answer.page >= _answer.pages;
    }

    //! Whether the last line is showing with room for the reply button.
    function atEnd() as Boolean {
        if (_lines == null || !allLoaded()) {
            return false;
        }
        return _answer.top + fitting(_answer.top, BOTTOM_WITH_REPLY) >= (_lines as Array<RichLine>).size();
    }

    //! The first line to show so that a line further down is the last one on screen.
    private function screenBefore(line as Number) as Number {
        if (fitting(0, BOTTOM) > line) {
            return 0;
        }
        var top = line;
        while (top > 1 && top - 1 + fitting(top - 1, BOTTOM) > line) {
            top--;
        }
        return top == line ? line - 1 : top;
    }

    //! The furthest it is useful to scroll.
    private function lastTop() as Number {
        var size = (_lines as Array<RichLine>).size();
        var bottom = allLoaded() ? BOTTOM_WITH_REPLY : BOTTOM;
        var top = size - 1;
        while (top > 1 && top - 1 + fitting(top - 1, bottom) >= size) {
            top--;
        }
        return top < 1 ? 1 : top;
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
                _answer.top = screenBefore(top);
            }
        } else if (atEnd()) {
            openTurn(_answer.turn + 1, _answer.next);
        } else {
            var last = lastTop();
            var step = fitting(top, BOTTOM) - 1;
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
        _answer.body += more.body;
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
