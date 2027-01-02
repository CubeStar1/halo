import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Timer;
import Toybox.WatchUi;

//! Touch scrolling in pixels: follows the finger, glides after a flick and springs back at the ends.
class Scroller {
    private const FRAME_MS = 33;
    //! Speed kept after each frame of a glide. Lower stops sooner.
    private const FRICTION = 0.88;
    //! Fastest glide, in pixels per ms. With this friction it covers about one screen.
    private const MAX_SPEED = 1.5;
    //! Slower than this when the finger lifts, and the text stays where it is.
    private const MIN_FLICK = 0.15;
    private const MAX_PULL = 90.0;

    var position as Float = 0.0;
    //! The furthest position. The nearest is 0.
    var limit as Float = 0.0;
    //! Where the current or last drag began.
    var dragStart as Float = 0.0;
    //! Stop only at multiples of this, or anywhere if 0.
    private var _snap as Number;
    private var _speed as Float = 0.0; // pixels per ms
    private var _target as Float?;
    private var _timer as Timer.Timer = new Timer.Timer();
    private var _moving as Boolean = false;
    private var _dragging as Boolean = false;
    private var _lastY as Number = 0;
    private var _lastTime as Number = 0;
    private var _lastEvent as Number = 0;

    function initialize(snap as Number) {
        _snap = snap;
    }

    function stop() as Void {
        _timer.stop();
        _moving = false;
        _dragging = false;
        _target = null;
        _speed = 0.0;
    }

    function jumpTo(to as Float) as Void {
        stop();
        position = to;
    }

    function glideTo(to as Float) as Void {
        _speed = 0.0;
        _target = within(to);
        animate();
    }

    //! Move everything along, without stopping a drag or glide, after content was added above.
    function shift(by as Number) as Void {
        position += by;
        dragStart += by;
        if (_target != null) {
            _target = (_target as Float) + by;
        }
    }

    //! How far it is pulled past an end: negative at the top, positive at the bottom, else 0.
    function pull() as Float {
        return position - within(position);
    }

    //! Returns true when the finger has just been lifted.
    function drag(event as DragEvent) as Boolean {
        var y = event.getCoordinates()[1];
        var now = System.getTimer();
        var type = event.getType();
        _lastEvent = now;
        if (type == WatchUi.DRAG_TYPE_STOP && !_dragging) {
            return false; // already handled as a swipe
        }
        if (type == WatchUi.DRAG_TYPE_START || !_dragging) {
            stop();
            _dragging = true;
            dragStart = position;
            _lastY = y;
            _lastTime = now;
            return false;
        }
        var delta = (_lastY - y).toFloat();
        var elapsed = now - _lastTime;
        if (elapsed > 0 && delta != 0) {
            _speed = 0.4 * _speed + 0.6 * delta / elapsed;
            _lastTime = now;
        } else if (elapsed > 80) {
            _speed = 0.0; // held still before letting go
        }
        _lastY = y;
        // Past an end, move less than the finger does.
        position += pull() * delta > 0 ? delta * 0.45 : delta;
        var over = pull();
        if (over.abs() > MAX_PULL) {
            position += over > 0 ? MAX_PULL - over : -MAX_PULL - over;
        }
        WatchUi.requestUpdate();
        if (type != WatchUi.DRAG_TYPE_STOP) {
            return false;
        }
        _dragging = false;
        return true;
    }

    //! A swipe up (1) or down (-1). Very quick ones can arrive with little or no drag, so act on them here.
    function swipe(direction as Number) as Void {
        var dragged = System.getTimer() - _lastEvent < 400 && (position - dragStart).abs() > 20;
        if (dragged) {
            return;
        }
        _dragging = false;
        dragStart = position - 100 * direction; // counts as dragged if the same swipe is reported twice
        _lastEvent = System.getTimer();
        if (_snap > 0) {
            glideTo((Math.round(position / _snap).toFloat() + direction) * _snap);
        } else {
            _speed = MAX_SPEED * direction;
            _target = null;
            animate();
        }
    }

    //! Let go: spring back, glide on or settle on the nearest stop.
    function release() as Void {
        if (pull() != 0) {
            glideTo(position);
        } else if (_snap > 0) {
            // A flick carries on by up to two stops.
            var carry = _speed * 180;
            var most = 2.0 * _snap;
            carry = carry > most ? most : (carry < -most ? -most : carry);
            glideTo(Math.round((position + carry) / _snap).toFloat() * _snap);
        } else if (_speed.abs() > MIN_FLICK) {
            _speed = _speed > MAX_SPEED ? MAX_SPEED : (_speed < -MAX_SPEED ? -MAX_SPEED : _speed);
            _target = null;
            animate();
        }
    }

    private function within(p as Float) as Float {
        return p < 0 ? 0.0 : (p > limit ? limit : p);
    }

    private function animate() as Void {
        _lastTime = System.getTimer();
        if (!_moving) {
            _moving = true;
            _timer.start(method(:onFrame), FRAME_MS, true);
        }
    }

    function onFrame() as Void {
        // Timed, so that slow frames change the smoothness but not the distance.
        var now = System.getTimer();
        var elapsed = now - _lastTime;
        var frames = elapsed / FRAME_MS.toFloat();
        _lastTime = now;
        var target = _target;
        if (target != null) {
            position += (target - position) * (1 - Math.pow(0.7, frames)).toFloat();
            if ((target - position).abs() < 0.7) {
                jumpTo(target);
            }
        } else {
            position += _speed * elapsed;
            _speed *= Math.pow(FRICTION, frames).toFloat();
            if (pull() != 0) {
                jumpTo(within(position));
            } else if (_speed.abs() < 0.03) {
                stop();
            }
        }
        WatchUi.requestUpdate();
    }
}

//! Sends drags to a view's scroller. Swipes matter only when the drag was too quick to be reported.
class ScrollDelegate extends WatchUi.BehaviorDelegate {
    private var _startX as Number = 0;
    private var _startY as Number = 0;
    private var _sideways as Boolean = false;

    function initialize() {
        BehaviorDelegate.initialize();
    }

    protected function scroller() as Scroller? {
        return null;
    }

    //! The finger was lifted after a drag.
    protected function onLifted() as Void {
        var s = scroller();
        if (s != null) {
            s.release();
        }
    }

    function onDrag(event as DragEvent) as Boolean {
        var s = scroller();
        if (s == null) {
            return false;
        }
        var at = event.getCoordinates();
        if (event.getType() == WatchUi.DRAG_TYPE_START) {
            _startX = at[0];
            _startY = at[1];
            _sideways = false;
        } else if (!_sideways && s.pull() == 0) {
            // Leave sideways swipes to the system, for going back.
            var dx = (at[0] - _startX).abs();
            _sideways = dx > 30 && dx > 2 * (at[1] - _startY).abs();
        }
        if (_sideways) {
            if (event.getType() == WatchUi.DRAG_TYPE_STOP) {
                s.stop();
                s.release();
            }
            return false;
        }
        if (s.drag(event)) {
            onLifted();
        }
        return true;
    }

    function onFlick(event as FlickEvent) as Boolean {
        // 0 is up, 90 right, 180 down, 270 left.
        var angle = event.getDirection();
        if (angle <= 45 || angle >= 315) {
            return swiped(1);
        }
        return angle >= 135 && angle <= 225 ? swiped(-1) : false;
    }

    private function swiped(direction as Number) as Boolean {
        var s = scroller();
        if (s != null) {
            s.swipe(direction);
        }
        return true;
    }

    function onSwipe(event as SwipeEvent) as Boolean {
        var direction = event.getDirection();
        if (direction == WatchUi.SWIPE_UP) {
            return swiped(1);
        }
        return direction == WatchUi.SWIPE_DOWN ? swiped(-1) : false;
    }
}
