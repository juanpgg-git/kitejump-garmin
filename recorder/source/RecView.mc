using Toybox.Lang;
using Toybox.WatchUi;
using Toybox.Graphics;
using Toybox.Timer;

class RecView extends WatchUi.View {
    var _r;
    var _refresh = null;

    function initialize(rec) {
        View.initialize();
        _r = rec;
    }

    function onShow() as Void {
        _refresh = new Timer.Timer();
        _refresh.start(method(:tick), 1000, true);
    }

    function onHide() as Void {
        if (_refresh != null) {
            _refresh.stop();
        }
    }

    function tick() as Void {
        WatchUi.requestUpdate();
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        var w = dc.getWidth();
        var cx = w / 2;
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);

        var title = _r.recording ? "REC" : "KiteRec";
        dc.drawText(cx, 22, Graphics.FONT_SMALL, title + "  " + _r.status, Graphics.TEXT_JUSTIFY_CENTER);

        var t = _r.elapsedSec();
        var mm = t / 60;
        var ss = t % 60;
        dc.drawText(cx, 48, Graphics.FONT_NUMBER_MEDIUM,
            mm.format("%02d") + ":" + ss.format("%02d"), Graphics.TEXT_JUSTIFY_CENTER);

        dc.drawText(cx, 96, Graphics.FONT_SMALL, "Marks: " + _r.marks, Graphics.TEXT_JUSTIFY_CENTER);

        dc.drawText(cx, 122, Graphics.FONT_XTINY,
            _r.lastMag + "mg n" + _r.samples + " null" + _r.nulls, Graphics.TEXT_JUSTIFY_CENTER);

        var hint = _r.recording ? "UP/DOWN = mark jump" : "START = record";
        if (_r.errText != null) {
            hint = "ERR " + _r.errText;
        }
        dc.drawText(cx, 142, Graphics.FONT_XTINY, hint, Graphics.TEXT_JUSTIFY_CENTER);
    }
}

class RecDelegate extends WatchUi.BehaviorDelegate {
    var _r;

    function initialize(rec) {
        BehaviorDelegate.initialize();
        _r = rec;
    }

    function onSelect() as Lang.Boolean {
        if (_r.recording) {
            _r.stop(true);
        } else {
            _r.start();
        }
        WatchUi.requestUpdate();
        return true;
    }

    function onNextPage() as Lang.Boolean {
        _r.mark();
        return true;
    }

    function onPreviousPage() as Lang.Boolean {
        _r.mark();
        return true;
    }

    function onBack() as Lang.Boolean {
        _r.stop(true);
        return false;
    }
}
