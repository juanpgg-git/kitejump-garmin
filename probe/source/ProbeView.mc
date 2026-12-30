using Toybox.Lang;
using Toybox.WatchUi;
using Toybox.Graphics;
using Toybox.Timer;

class ProbeView extends WatchUi.View {
    var _p;
    var _refresh = null;

    function initialize(probe) {
        View.initialize();
        _p = probe;
    }

    function onShow() {
        _refresh = new Timer.Timer();
        _refresh.start(method(:tick), 1000, true);
    }

    function onHide() {
        if (_refresh != null) {
            _refresh.stop();
        }
    }

    function tick() as Void {
        WatchUi.requestUpdate();
    }

    function onUpdate(dc) {
        var w = dc.getWidth();
        var h = dc.getHeight();
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);

        var title = "KiteProbe";
        if (_p.running) {
            title = "KEEP STILL...";
        } else if (_p.done) {
            title = "Result";
        }
        dc.drawText(w / 2, 12, Graphics.FONT_SMALL, title, Graphics.TEXT_JUSTIFY_CENTER);

        if (_p.lines.size() == 0) {
            dc.drawText(w / 2, h / 2, Graphics.FONT_XTINY,
                "Put watch flat and\nstill, press START", Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            return;
        }

        var y = 42;
        for (var i = 0; i < _p.lines.size(); i++) {
            dc.drawText(24, y, Graphics.FONT_XTINY, _p.lines[i], Graphics.TEXT_JUSTIFY_LEFT);
            y += 17;
        }
    }
}

class ProbeDelegate extends WatchUi.BehaviorDelegate {
    var _p;

    function initialize(probe) {
        BehaviorDelegate.initialize();
        _p = probe;
    }

    function onSelect() {
        _p.start();
        return true;
    }
}
