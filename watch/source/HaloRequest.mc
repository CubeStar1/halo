import Toybox.Communications;
import Toybox.Lang;
import Toybox.PersistedContent;
import Toybox.Timer;

typedef DoneMethod as Method(data as Dictionary) as Void;
typedef FailMethod as Method(code as Number, message as String?) as Void;

//! One call to the server. If the server answers with a job, polls until it is finished.
//! Starting it again after a failure sends the same request id, so the model is not asked twice.
class HaloRequest {
    private const POLL_MS = 2000;
    private const MAX_POLLS = 15;

    //! Send a DELETE.
    var deletes as Boolean = false;
    private var _path as String;
    private var _params as Dictionary<Object, Object>?;
    private var _onDone as DoneMethod?;
    private var _onFail as FailMethod?;
    private var _timer as Timer.Timer = new Timer.Timer();
    private var _job as String = "";
    private var _polls as Number = 0;
    // Goes up on every start and cancel, so late replies to an earlier attempt are ignored.
    private var _attempt as Number = 0;

    //! Sends a POST when there are params, else a GET.
    function initialize(path as String, params as Dictionary<Object, Object>?) {
        _path = path;
        _params = params;
    }

    function start(onDone as DoneMethod, onFail as FailMethod) as Void {
        cancel();
        _onDone = onDone;
        _onFail = onFail;
        _polls = 0;
        send(_path, _params);
    }

    function cancel() as Void {
        _attempt++;
        _timer.stop();
        _onDone = null;
        _onFail = null;
    }

    private function send(path as String, params as Dictionary<Object, Object>?) as Void {
        var method = params == null ? Communications.HTTP_REQUEST_METHOD_GET : Communications.HTTP_REQUEST_METHOD_POST;
        Communications.makeWebRequest(ServerUrl.BASE + path, params, {
            :method => deletes ? Communications.HTTP_REQUEST_METHOD_DELETE : method,
            :headers => {
                "Authorization" => "Bearer " + Secrets.WATCH_TOKEN,
                "Content-Type" => Communications.REQUEST_CONTENT_TYPE_JSON,
                // Without this, ngrok can answer with a warning page meant for browsers.
                "ngrok-skip-browser-warning" => "1"
            },
            :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON,
            :context => _attempt
        }, method(:onResponse));
    }

    function onResponse(code as Number, data as Dictionary or String or PersistedContent.Iterator or Null,
            context as Object) as Void {
        if (!context.equals(_attempt)) {
            return;
        }
        var message = null;
        if (data instanceof Dictionary) {
            var job = data["job"];
            if (job instanceof String) {
                _job = job;
                _polls++;
                if (_polls > MAX_POLLS) {
                    fail(code, "That took too long");
                } else {
                    _timer.start(method(:poll), POLL_MS, false);
                }
                return;
            }
            if (code == 200) {
                var done = _onDone;
                cancel();
                if (done != null) {
                    done.invoke(data);
                }
                return;
            }
            if (data["message"] instanceof String) {
                message = data["message"] as String;
            }
        }
        fail(code, message);
    }

    function poll() as Void {
        send("/v1/jobs/" + _job, null);
    }

    private function fail(code as Number, message as String?) as Void {
        var handler = _onFail;
        cancel();
        if (handler != null) {
            handler.invoke(code, message);
        }
    }
}
