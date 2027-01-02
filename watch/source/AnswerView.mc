import Toybox.Attention;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Timer;
import Toybox.WatchUi;

//! A chat as one long scroll: each question's bubble and answer, then the reply button. It opens on one
//! turn, and earlier ones are loaded above it before the reader gets there. A new question waits for its
//! answer here too, with the logo turning where the answer will be.
class AnswerView extends WatchUi.View {
    //! Where the reply button rests, at the end of the scroll.
    private const REPLY_Y = 340;
    //! Space between turns, on top of the 48 above each question.
    private const GAP = 4;
    //! Pull needed to try a failed load again.
    private const PULL = 45;
    //! How far a button press scrolls.
    private const STEP = 230;
    //! Load the previous turn when this close to the top.
    private const LOAD_AHEAD = 700;
    //! Keep text laid out this far above and below the screen.
    private const KEEP = 500;
    //! How long the count stays after scrolling stops.
    private const COUNT_MS = 900;
    private const FRAME_MS = 50;

    var scroller as Scroller = new Scroller(0);

    //! Loaded turns in order. Only the last one can have pages still to come.
    private var _blocks as Array<TurnBlock> = [] as Array<TurnBlock>;
    //! The turn to open on, until the first draw.
    private var _start as TurnBlock?;
    private var _turns as Number;
    private var _replyY as Number = REPLY_Y;
    private var _loading as HaloRequest?;
    private var _failed as Boolean = false;
    //! An earlier turn being loaded page by page, and whether it is complete and waiting to be drawn.
    private var _earlier as Answer?;
    private var _earlierReady as Boolean = false;

    //! The question being asked, until it is answered.
    private var _ask as HaloRequest?;
    //! When the waiting began or the answer arrived.
    private var _since as Number = 0;
    private var _appearing as Boolean = false;

    private var _count as Float = 1.0; // brightness
    private var _timer as Timer.Timer = new Timer.Timer();
    private var _movedAt as Number = 0;
    private var _lastShift as Number = -1;

    //! With a request, `answer` is the question waiting for it.
    function initialize(answer as Answer, ask as HaloRequest?) {
        View.initialize();
        _turns = answer.turns;
        var first = answer;
        var before = answer.previous;
        while (before != null && before.complete()) {
            first = before;
            before = first.previous;
        }
        var each = first as Answer?;
        while (each != null) {
            var block = new TurnBlock(each);
            if (each == answer) {
                _start = block;
            }
            _blocks.add(block);
            _turns = each.turns > _turns ? each.turns : _turns;
            each = each.next;
        }
        if (ask != null) {
            _ask = ask;
            _since = System.getTimer();
            ask.start(method(:onAnswer), method(:onAskFailed));
        }
    }

    // Waiting for an answer. This carries on if the system covers the app for a moment.

    function onAnswer(data as Dictionary) as Void {
        _ask = null;
        var end = last();
        var got = new Answer(data);
        var expected = end.turn == got.turn;
        end.fill(got);
        if (!expected && _blocks.size() > 1) {
            // The chat has turns this watch has not seen. Start from this one and load the others again.
            end.detach();
            _blocks[0].answer.unlink();
            scroller.shift(-_blocks[_blocks.size() - 1].top);
            _blocks = [_blocks[_blocks.size() - 1]] as Array<TurnBlock>;
        }
        _blocks[_blocks.size() - 1].drop();
        _turns = end.turns;
        _since = System.getTimer();
        _appearing = true;
        Nav.answered(end);
        if (Attention has :vibrate) {
            Attention.vibrate([new Attention.VibeProfile(50, 150)] as Array<Attention.VibeProfile>);
        }
        WatchUi.requestUpdate();
    }

    function onAskFailed(code as Number, message as String?) as Void {
        _ask = null;
        Nav.error(code, message, method(:askAgain), method(:stopAsking));
    }

    function askAgain() as Void {
        Nav.showQuestion();
    }

    function stopAsking() as Void {
        Nav.cancelQuestion();
    }

    //! Stop waiting, or leave the chat.
    function goBack() as Void {
        if (_ask != null) {
            (_ask as HaloRequest).cancel();
            _ask = null;
            Nav.cancelQuestion();
        } else {
            Nav.home();
        }
    }

    function onHide() as Void {
        scroller.stop();
        _timer.stop();
        if (_loading != null) {
            (_loading as HaloRequest).cancel();
        }
        _loading = null;
        if (!_earlierReady) {
            _earlier = null;
        }
    }

    private function last() as Answer {
        return _blocks[_blocks.size() - 1].answer;
    }

    //! Put the turns one below the other.
    private function place() as Void {
        var y = 0;
        for (var i = 0; i < _blocks.size(); i++) {
            _blocks[i].top = y;
            y += _blocks[i].answer.height + GAP;
        }
        var end = _blocks[_blocks.size() - 1];
        var fromTop = end.answer.height + 37;
        _replyY = end.top + (fromTop < REPLY_Y ? REPLY_Y : fromTop);
        scroller.limit = (_replyY - REPLY_Y).toFloat();
    }

    private function prepare(dc as Dc) as Void {
        var changed = _start != null;
        for (var i = 0; i < _blocks.size(); i++) {
            if (_blocks[i].answer.height == 0) {
                _blocks[i].prepare(dc);
                changed = true;
            }
        }
        if (changed) {
            place();
        }
        if (_start != null) {
            var start = _start as TurnBlock;
            scroller.jumpTo(start.top + start.answer.scroll);
            scroller.release(); // back in range, if it was past the end
            if (_ask != null && start.top > 0) {
                // Move up from the end of the last answer.
                scroller.jumpTo(start.top > 268 ? start.top - 268.0 : 0.0);
                scroller.glideTo(start.top.toFloat());
            }
            _start = null;
        }
        if (_earlierReady) {
            addEarlier(dc);
        }
        // Lay out what is near the screen and free the rest, so a long chat does not fill the memory.
        for (var i = 0; i < _blocks.size(); i++) {
            var block = _blocks[i];
            if (block.bottom() > scroller.position - KEEP && block.top < scroller.position + 416 + KEEP) {
                block.prepare(dc);
            } else {
                block.drop();
            }
        }
    }

    //! Put the loaded turn on top, keeping the text on screen where it is.
    private function addEarlier(dc as Dc) as Void {
        var block = new TurnBlock(_earlier as Answer);
        block.answer.link(_blocks[0].answer);
        block.prepare(dc);
        var all = [block] as Array<TurnBlock>;
        all.addAll(_blocks);
        _blocks = all;
        place();
        var added = _blocks[1].top;
        scroller.shift(added);
        _lastShift += added;
        _earlier = null;
        _earlierReady = false;
    }

    private function loadMore() as Void {
        if (_loading != null || _failed || _ask != null) {
            return;
        }
        var end = last();
        var first = _blocks[0].answer;
        if (!end.complete()) {
            load(end.turn, end.page + 1, method(:onMore));
        } else if (first.turn > 1 && scroller.position < LOAD_AHEAD) {
            load(first.turn - 1, 1, method(:onEarlier));
        }
    }

    function onUpdate(dc as Dc) as Void {
        Ui.clear(dc);
        prepare(dc);
        loadMore();

        var shift = Math.round(scroller.position).toNumber();
        var wait = updateCount(shift);
        var age = System.getTimer() - _since;
        _appearing = _appearing && age < TurnBlock.FADE_MS;
        for (var i = 0; i < _blocks.size(); i++) {
            var fresh = _appearing && i == _blocks.size() - 1;
            _blocks[i].draw(dc, shift, _count, fresh ? age : TurnBlock.FADE_MS);
        }
        if (_ask != null && age > 200) {
            Ui.spinner(dc, 80, _blocks[_blocks.size() - 1].bottom() + 25 - shift, 52);
        }
        if (_ask != null || _appearing) {
            wait = Ui.SPIN_MS;
        }
        if (wait > 0) {
            _timer.start(method(:onTimer), wait, false);
        }
        drawTop(dc, shift);
        drawEnd(dc, _replyY - shift);
        Ui.startMarker(dc);
        drawBar(dc);
    }

    //! Show the count while scrolling and for a moment after, then fade it out.
    //! Returns the ms until it next changes, or 0.
    private function updateCount(shift as Number) as Number {
        if (_turns < 2) {
            _count = 0.0;
            return 0;
        }
        var now = System.getTimer();
        if (shift != _lastShift) {
            _lastShift = shift;
            _movedAt = now;
        }
        var left = COUNT_MS - (now - _movedAt);
        var wait = FRAME_MS;
        if (left > 0) {
            _count = _count > 0.7 ? 1.0 : _count + 0.3;
            if (_count == 1.0) {
                wait = left > FRAME_MS ? left : FRAME_MS;
            }
        } else {
            _count = _count < 0.15 ? 0.0 : _count - 0.15;
            if (_count == 0.0) {
                return 0;
            }
        }
        return wait;
    }

    function onTimer() as Void {
        WatchUi.requestUpdate();
    }

    private function drawTop(dc as Dc, shift as Number) as Void {
        var more = _blocks[0].answer.turn > 1;
        if (more && shift < 40 && _failed && last().complete()) {
            Ui.text(dc, 208, 24 - shift, Rez.Fonts.Regular23, Ui.MUTED, "Pull to retry", Ui.CENTER);
        } else if (more && shift < -10) {
            Ui.text(dc, 208, 24, Rez.Fonts.Regular23, Ui.MUTED, "Loading", Ui.CENTER);
        } else if (_count > 0) {
            var label = reading().answer.turn + " of " + _turns;
            Ui.text(dc, 208, 24, Rez.Fonts.Regular23, Ui.dim(Ui.MUTED, _count), label, Ui.CENTER);
        }
    }

    private function drawEnd(dc as Dc, y as Number) as Void {
        if (y >= 450 || _ask != null || _appearing) {
            return;
        }
        if (last().complete()) {
            Ui.pill(dc, 178, y - 30, 60, 60, 30, Ui.SURFACE);
            Ui.icon(dc, 208, y, Rez.Drawables.Reply);
        } else {
            Ui.text(dc, 208, y, Rez.Fonts.Regular23, Ui.MUTED, _failed ? "Pull to retry" : "Loading", Ui.CENTER);
        }
    }

    //! Turns and pages not loaded yet are counted at the size of the ones that are.
    private function drawBar(dc as Dc) as Void {
        var end = _blocks[_blocks.size() - 1];
        var above = (_blocks[0].answer.turn - 1) * (end.bottom() / _blocks.size());
        var below = end.answer.height * (end.answer.pages - end.answer.page) / end.answer.page;
        var at = (scroller.position - scroller.pull()).toNumber();
        var length = above + scroller.limit.toNumber() + below;
        if (length > 0) {
            Ui.scrollBar(dc, above + at, 300, length + 300);
        }
    }

    //! The turn being read: the last one whose question has reached the upper part of the screen.
    private function reading() as TurnBlock {
        var found = _blocks[0];
        for (var i = 1; i < _blocks.size(); i++) {
            if (_blocks[i].top <= scroller.position + 112) {
                found = _blocks[i];
            }
        }
        return found;
    }

    //! Open Follow up about the turn being read, and come back to the same place.
    function followUp() as Void {
        if (_start != null || _ask != null) {
            return; // not drawn or not answered yet
        }
        var block = reading();
        block.answer.scroll = scroller.position - scroller.pull() - block.top;
        Nav.answer = block.answer;
        Nav.followUp();
    }

    //! The finger was lifted.
    function release() as Void {
        if (scroller.pull().abs() >= PULL) {
            _failed = false;
        }
        scroller.release();
    }

    //! Scroll with the buttons.
    function step(direction as Number) as Void {
        var at = scroller.position;
        if (direction < 0 ? at <= 0 : at >= scroller.limit) {
            _failed = false;
        }
        scroller.glideTo(at + direction * STEP);
    }

    function replyAt(y as Number) as Boolean {
        return last().complete() && (y - (_replyY - scroller.position)).abs() < 42;
    }

    private function load(turn as Number, page as Number, onDone as DoneMethod) as Void {
        var request = new HaloRequest("/v1/chats/" + last().chat + "?turn=" + turn + "&page=" + page, null);
        _loading = request;
        request.start(onDone, method(:onLoadFailed));
    }

    //! The next page of the last answer.
    function onMore(data as Dictionary) as Void {
        _loading = null;
        last().append(new Answer(data));
        _blocks[_blocks.size() - 1].drop();
        WatchUi.requestUpdate();
    }

    //! A page of an earlier turn. It is shown once complete, since its end is read first.
    function onEarlier(data as Dictionary) as Void {
        _loading = null;
        var got = new Answer(data);
        if (_earlier == null) {
            _earlier = got;
        } else {
            (_earlier as Answer).append(got);
        }
        var earlier = _earlier as Answer;
        if (earlier.complete()) {
            _earlierReady = true;
            WatchUi.requestUpdate();
        } else {
            load(earlier.turn, earlier.page + 1, method(:onEarlier));
        }
    }

    function onLoadFailed(code as Number, message as String?) as Void {
        _loading = null;
        _earlier = null;
        _failed = true;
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
                _view.followUp();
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
            _view.followUp();
        }
        return true;
    }

    function onBack() as Boolean {
        _view.goBack();
        return true;
    }
}
