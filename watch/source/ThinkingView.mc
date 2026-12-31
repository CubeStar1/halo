import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Timer;
import Toybox.WatchUi;

//! The ring of light shown while a request runs. Owns the request.
class ThinkingView extends WatchUi.View {
    private const TURN_MS = 1600;
    private const FRAME_MS = 50; // the shortest the system allows

    private var _request as HaloRequest;
    private var _label as String;
    private var _ring as BitmapType;
    private var _turn as AffineTransform = new Graphics.AffineTransform();
    private var _timer as Timer.Timer = new Timer.Timer();

    function initialize(request as HaloRequest, label as String) {
        View.initialize();
        _request = request;
        _label = label;
        _ring = WatchUi.loadResource(Rez.Drawables.Loader) as BitmapType;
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
        // From the clock, so a slow frame makes the ring jump further, not turn slower.
        _turn.initialize();
        _turn.translate(208.0, 208.0);
        _turn.rotate(2 * Math.PI * (System.getTimer() % TURN_MS) / TURN_MS);
        _turn.translate(-208.0, -208.0);
        dc.drawBitmap2(0, 0, _ring, { :transform => _turn, :filterMode => Graphics.FILTER_MODE_BILINEAR });
        Ui.text(dc, 208, 208, Rez.Fonts.Medium38, Ui.TEXT, _label, Ui.CENTER);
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
