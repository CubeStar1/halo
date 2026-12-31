import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.WatchUi;

//! One question and its answer, scrolled as one piece: the question's bubble, the answer, then the reply
//! button. Pulling past the top or bottom opens the previous or next question in the chat.
class AnswerView extends WatchUi.View {
    private const LEFT = 56;
    private const WIDTH = 308;
    private const CODE_PAD = 5;
    //! Where the reply button rests, at the end of the scroll.
    private const REPLY_Y = 340;
    //! Pull needed to change question.
    private const PULL = 45;
    //! How far a button press scrolls.
    private const STEP = 230;
    private const MAX_QUESTION = 7;

    var scroller as Scroller = new Scroller(0);

    private var _answer as Answer;
    private var _question as Array<String> = [] as Array<String>;
    private var _bubbleWidth as Number = 0;
    private var _lines as Array<RichLine>?;
    //! Top of each line and of the reply button's centre, before scrolling.
    private var _tops as Array<Number> = [] as Array<Number>;
    private var _replyY as Number = REPLY_Y;
    //! Loads the rest of a long answer, or another question. Null when idle.
    private var _loading as HaloRequest?;
    private var _changing as Boolean = false;
    private var _failed as Boolean = false;

    function initialize(answer as Answer) {
        View.initialize();
        _answer = answer;
        scroller.position = answer.scroll;
    }

    function onHide() as Void {
        _answer.scroll = scroller.position - scroller.pull();
        scroller.stop();
        cancelLoading();
    }

    private function cancelLoading() as Void {
        if (_loading != null) {
            (_loading as HaloRequest).cancel();
        }
        _loading = null;
        _changing = false;
    }

    private function allLoaded() as Boolean {
        return _answer.page >= _answer.pages;
    }

    private function layout(dc as Dc) as Void {
        _question = Ui.wrap(dc, _answer.question, Rez.Fonts.Regular25, 232);
        if (_question.size() > MAX_QUESTION) {
            _question = _question.slice(0, MAX_QUESTION);
            _question[MAX_QUESTION - 1] += "\u2026";
        }
        _bubbleWidth = 0;
        for (var i = 0; i < _question.size(); i++) {
            var w = dc.getTextWidthInPixels(_question[i], Ui.font(Rez.Fonts.Regular25)) + 44;
            _bubbleWidth = w > _bubbleWidth ? w : _bubbleWidth;
        }

        var lines = Markdown.layout(dc, _answer.body, WIDTH);
        var tops = [] as Array<Number>;
        var y = 48 + bubbleHeight() + 11;
        for (var i = 0; i < lines.size(); i++) {
            y += i > 0 ? lines[i].gap : (lines[i].code != null ? CODE_PAD + 1 : 0);
            tops.add(y);
            y += lines[i].height;
        }
        _lines = lines;
        _tops = tops;
        _replyY = y + 37 < REPLY_Y ? REPLY_Y : y + 37;
        scroller.limit = (_replyY - REPLY_Y).toFloat();
    }

    private function bubbleHeight() as Number {
        return _question.size() * 31 + 22;
    }

    function onUpdate(dc as Dc) as Void {
        Ui.clear(dc);
        if (_lines == null) {
            layout(dc);
        }
        if (!allLoaded() && _loading == null && !_failed) {
            // Fetch the rest straight away, so scrolling does not have to wait for it.
            load(_answer.turn, _answer.page + 1, method(:onMore));
        }

        var shift = Math.round(scroller.position).toNumber();
        drawTop(dc, shift);
        drawLines(dc, shift);
        drawEnd(dc, _replyY - shift);

        Ui.startMarker(dc);
        // Pages not fetched yet count as about this much text again.
        var length = scroller.limit.toNumber() * _answer.pages / _answer.page;
        if (length > 0) {
            var at = (scroller.position - scroller.pull()).toNumber();
            Ui.scrollBar(dc, at, 300, length + 300);
        }
    }

    private function drawTop(dc as Dc, shift as Number) as Void {
        if (_changing) {
            Ui.text(dc, 208, 24, Rez.Fonts.Regular23, Ui.MUTED, "Loading", Ui.CENTER);
        } else if (turnPull() < -10 && _answer.turn > 1) {
            hint(dc, 28, "Previous", turnPull());
        } else if (_answer.turns > 1 && shift < 40) {
            Ui.text(dc, 208, 24 - shift, Rez.Fonts.Regular23, Ui.MUTED, _answer.turn + " of " + _answer.turns, Ui.CENTER);
        }
        var y = 48 - shift;
        if (y + bubbleHeight() > 0) {
            var left = 346 - _bubbleWidth;
            Ui.pill(dc, left, y, _bubbleWidth, bubbleHeight(), 26, Ui.SURFACE);
            for (var i = 0; i < _question.size(); i++) {
                Ui.text(dc, left + 22, y + 27 + 31 * i, Rez.Fonts.Regular25, Ui.TEXT, _question[i], Ui.LEFT);
            }
        }
    }

    private function drawEnd(dc as Dc, y as Number) as Void {
        if (y < 450) {
            if (allLoaded()) {
                Ui.pill(dc, 178, y - 30, 60, 60, 30, Ui.SURFACE);
                Ui.icon(dc, 208, y, Rez.Drawables.Reply);
            } else {
                Ui.text(dc, 208, y, Rez.Fonts.Regular23, Ui.MUTED, _failed ? "Pull to retry" : "Loading", Ui.CENTER);
            }
        }
        var pull = turnPull();
        if (pull > 10 && allLoaded() && _answer.turn < _answer.turns) {
            hint(dc, 374, "Next", pull);
        }
    }

    //! Says what letting go will do, brighter once pulled far enough.
    private function hint(dc as Dc, y as Number, label as String, pull as Number) as Void {
        Ui.text(dc, 208, y, Rez.Fonts.Regular23, pull.abs() >= PULL ? Ui.TEXT : Ui.FAINT, label, Ui.CENTER);
    }

    private function drawLines(dc as Dc, shift as Number) as Void {
        var lines = _lines as Array<RichLine>;
        // The background of a code block goes behind all of its lines, on or off screen.
        var i = 0;
        while (i < lines.size()) {
            if (lines[i].code == null) {
                i++;
                continue;
            }
            var top = _tops[i];
            do {
                i++;
            } while (i < lines.size() && lines[i].code != null && lines[i].gap == 0);
            var bottom = _tops[i - 1] + lines[i - 1].height;
            if (bottom + CODE_PAD > shift && top - CODE_PAD < shift + 416) {
                Ui.pill(dc, 47, top - CODE_PAD - shift, 313, bottom - top + 2 * CODE_PAD, 14, Ui.SURFACE);
            }
        }
        for (i = 0; i < lines.size(); i++) {
            var y = _tops[i] - shift;
            if (y >= 416) {
                break;
            }
            if (y + lines[i].height > 0) {
                Markdown.draw(dc, lines[i], LEFT, y);
            }
        }
    }

    //! The pull past an end, counted only if the drag began there. Scrolling to an end never changes question.
    private function turnPull() as Number {
        var pull = scroller.pull().toNumber();
        var fromEnd = pull < 0 ? scroller.dragStart <= 2 : scroller.dragStart >= scroller.limit - 2;
        return fromEnd ? pull : 0;
    }

    //! The finger was lifted. Far enough past an end, change question.
    function release() as Void {
        var pull = turnPull();
        if (pull <= -PULL) {
            openTurn(-1);
        } else if (pull >= PULL && !allLoaded()) {
            _failed = false;
        } else if (pull >= PULL) {
            openTurn(1);
        }
        scroller.release();
    }

    //! Scroll with the buttons.
    function step(direction as Number) as Void {
        var at = scroller.position;
        if (direction < 0 && at <= 0) {
            openTurn(-1);
        } else if (direction > 0 && at >= scroller.limit && allLoaded()) {
            openTurn(1);
        } else {
            scroller.glideTo(at + direction * STEP);
        }
    }

    function replyAt(y as Number) as Boolean {
        return allLoaded() && (y - (_replyY - scroller.position)).abs() < 42;
    }

    private function openTurn(direction as Number) as Void {
        var turn = _answer.turn + direction;
        if (turn < 1 || turn > _answer.turns || _changing) {
            return;
        }
        var loaded = direction < 0 ? _answer.previous : _answer.next;
        if (loaded != null) {
            show(loaded);
            return;
        }
        cancelLoading();
        _changing = true;
        load(turn, 1, method(:onTurn));
        WatchUi.requestUpdate();
    }

    private function show(answer as Answer) as Void {
        cancelLoading();
        answer.turns = _answer.turns;
        _answer = answer;
        _lines = null;
        _failed = false;
        scroller.jumpTo(0.0);
        Nav.answer = answer;
        WatchUi.requestUpdate();
    }

    private function load(turn as Number, page as Number, onDone as DoneMethod) as Void {
        var request = new HaloRequest("/v1/chats/" + _answer.chat + "?turn=" + turn + "&page=" + page, null);
        _loading = request;
        request.start(onDone, method(:onLoadFailed));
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
        var other = new Answer(data);
        if (other.turn < _answer.turn) {
            other.link(_answer);
        } else {
            _answer.link(other);
        }
        show(other);
    }

    function onLoadFailed(code as Number, message as String?) as Void {
        _failed = !_changing;
        _loading = null;
        _changing = false;
        WatchUi.requestUpdate();
    }
}

class AnswerDelegate extends ScrollDelegate {
    private var _view as AnswerView;

    function initialize(view as AnswerView) {
        ScrollDelegate.initialize();
        _view = view;
    }

    protected function scroller() as Scroller? {
        return _view.scroller;
    }

    protected function onLifted() as Void {
        _view.release();
    }

    function onKey(event as KeyEvent) as Boolean {
        switch (event.getKey()) {
            case WatchUi.KEY_ENTER:
                Nav.followUp();
                return true;
            case WatchUi.KEY_UP:
                _view.step(-1);
                return true;
            case WatchUi.KEY_DOWN:
                _view.step(1);
                return true;
        }
        return false;
    }

    function onTap(event as ClickEvent) as Boolean {
        if (_view.replyAt(event.getCoordinates()[1])) {
            Nav.followUp();
        }
        return true;
    }

    function onBack() as Boolean {
        Nav.home();
        return true;
    }
}
