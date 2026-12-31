import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Timer;
import Toybox.WatchUi;

//! The turning ring shown while a request runs. Owns the request.
class ThinkingView extends WatchUi.View {
    private const TURN_MS = 1600;
    private const FRAME_MS = 66;

    private var _request as HaloRequest;
    private var _label as String;
    private var _timer as Timer.Timer = new Timer.Timer();

    function initialize(request as HaloRequest, label as String) {
        View.initialize();
        _request = request;
        _label = label;
        _request.start(method(:onDone), method(:onFail));
    }

    function onShow() as Void {
        _timer.start(method(:onFrame), FRAME_MS, true);
    }

    function onHide() as Void {
        _timer.stop();
    }

    function onFrame() as Void {
        WatchUi.requestUpdate();
    }

    function onUpdate(dc as Dc) as Void {
        Ui.clear(dc);
        Ui.ring(dc, 208, 175, 104, System.getTimer() % TURN_MS * 360 / TURN_MS);
        Ui.text(dc, 208, 275, Rez.Fonts.Regular28, Ui.MUTED, _label, Ui.CENTER);
    }

    function onDone(data as Dictionary) as Void {
        Nav.showAnswer(new Answer(data), WatchUi.SLIDE_LEFT);
    }

    function onFail(code as Number, message as String?) as Void {
        Nav.error(code, message, method(:retry));
    }

    function retry() as Void {
        Nav.wait(_request, _label);
    }

    function cancel() as Void {
        _request.cancel();
    }
}

class ThinkingDelegate extends WatchUi.BehaviorDelegate {
    private var _view as ThinkingView;

    function initialize(view as ThinkingView) {
        BehaviorDelegate.initialize();
        _view = view;
    }

    function onBack() as Boolean {
        _view.cancel();
        Nav.back();
        return true;
    }
}
