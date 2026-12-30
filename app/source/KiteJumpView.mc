using Toybox.Lang;
using Toybox.WatchUi;
using Toybox.Graphics;
using Toybox.Timer;
using Toybox.System;

// Which screen is showing, sensitivity editing state, and the "press back again" notice.
class UiState {
    var screen = 0;          // 0 main, 1 summary, 2 last jumps, 3 status
    var editing = false;
    var editValue = 1;
    var notice = null;
    var noticeUntil = 0;
    var lastBack = -10000;

    function say(text) {
        notice = text;
        noticeUntil = System.getTimer() + 3000;
    }
}

class KiteJumpView extends WatchUi.View {
    var _m;
    var _ui;
    var _refresh = null;

    function initialize(model, ui) {
        View.initialize();
        _m = model;
        _ui = ui;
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

    function _clock() {
        var t = System.getClockTime();
        if (System.getDeviceSettings().is24Hour) {
            return t.hour.format("%02d") + ":" + t.min.format("%02d");
        }
        var h = t.hour % 12;
        if (h == 0) {
            h = 12;
        }
        return h.format("%d") + ":" + t.min.format("%02d");
    }

    function _oneDec(v) {
        return v.format("%.1f");
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);

        if (_ui.editing) {
            _drawSensitivity(dc, w, h);
        } else {
            // clock, top left of centre (the upper right of the display is kept free)
            dc.drawText(w * 0.33, h * 0.06, Graphics.FONT_SMALL, _clock(), Graphics.TEXT_JUSTIFY_CENTER);
            // highest jump of the day, in the upper right circle
            if (_ui.screen != 0 || true) {
                _drawBestCircle(dc, w, h);
            }
            if (_ui.screen == 0) {
                _drawMain(dc, w, h);
            } else if (_ui.screen == 1) {
                _drawSummary(dc, w, h);
            } else if (_ui.screen == 2) {
                _drawLast(dc, w, h);
            } else {
                _drawStatus(dc, w, h);
            }
        }

        if (_ui.notice != null && System.getTimer() < _ui.noticeUntil) {
            dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_WHITE);
            dc.fillRectangle(w * 0.18, h * 0.80, w * 0.64, h * 0.10);
            dc.drawText(w / 2, h * 0.805, Graphics.FONT_XTINY, _ui.notice, Graphics.TEXT_JUSTIFY_CENTER);
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        }
    }

    function _drawBestCircle(dc, w, h) {
        // the ring on the glass is centred about 85% across and 16% down
        var cx = w * 0.85;
        var j = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        dc.drawText(cx, h * 0.15, Graphics.FONT_SMALL, _oneDec(_m.best), j);
        dc.drawText(cx, h * 0.25, Graphics.FONT_XTINY, "best", j);
    }

    function _drawMain(dc, w, h) {
        var cx = w / 2;
        var numFont = Graphics.FONT_NUMBER_HOT;
        var s = _oneDec(_m.lastH);
        var tw = dc.getTextWidthInPixels(s, numFont);
        var uw = dc.getTextWidthInPixels(" m", Graphics.FONT_SMALL);
        var x0 = cx - (tw + uw) / 2;
        var th = dc.getFontHeight(numFont);
        dc.drawText(x0, h * 0.40 - th / 2, numFont, s, Graphics.TEXT_JUSTIFY_LEFT);
        dc.drawText(x0 + tw, h * 0.40 - dc.getFontHeight(Graphics.FONT_SMALL) / 2 + th * 0.18,
            Graphics.FONT_SMALL, " m", Graphics.TEXT_JUSTIFY_LEFT);

        var j = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        var nowTxt = _m.fixOk() ? _m.speed.format("%.0f") : "--";
        var maxTxt = _m.maxSpeed > 0.0 ? _m.maxSpeed.format("%.0f") : "--";
        dc.drawText(w * 0.32, h * 0.62, Graphics.FONT_MEDIUM, nowTxt, j);
        dc.drawText(w * 0.32, h * 0.74, Graphics.FONT_XTINY, "km/h", j);
        dc.drawText(w * 0.68, h * 0.62, Graphics.FONT_MEDIUM, maxTxt, j);
        dc.drawText(w * 0.68, h * 0.74, Graphics.FONT_XTINY, "max", j);
        dc.drawText(cx, h * 0.83, Graphics.FONT_XTINY,
            _m.count + (_m.count == 1 ? " jump" : " jumps"), Graphics.TEXT_JUSTIFY_CENTER);
    }

    function _row(dc, w, h, y, label, value) {
        dc.drawText(w * 0.17, h * y, Graphics.FONT_XTINY, label, Graphics.TEXT_JUSTIFY_LEFT);
        dc.drawText(w * 0.83, h * y, Graphics.FONT_XTINY, value, Graphics.TEXT_JUSTIFY_RIGHT);
    }

    function _drawSummary(dc, w, h) {
        dc.drawText(w * 0.33, h * 0.30, Graphics.FONT_XTINY, "SESSION", Graphics.TEXT_JUSTIFY_CENTER);
        _row(dc, w, h, 0.42, "Jumps", _m.count.toString());
        _row(dc, w, h, 0.53, "Best", _oneDec(_m.best) + " m");
        _row(dc, w, h, 0.64, "Best hang", _oneDec(_m.bestHang) + " s");
        _row(dc, w, h, 0.75, "Average", _oneDec(_m.average()) + " m");
    }

    function _drawLast(dc, w, h) {
        dc.drawText(w * 0.33, h * 0.30, Graphics.FONT_XTINY, "LAST JUMPS", Graphics.TEXT_JUSTIFY_CENTER);
        var n = _m.recentH.size();
        for (var i = 0; i < 4; i++) {
            var y = 0.42 + i * 0.11;
            if (i < n) {
                var idx = n - 1 - i;
                var num = _m.count - i;
                var sp = _m.recentS[idx];
                dc.drawText(w * 0.13, h * y, Graphics.FONT_XTINY, num.toString(), Graphics.TEXT_JUSTIFY_LEFT);
                dc.drawText(w * 0.43, h * y, Graphics.FONT_XTINY,
                    _oneDec(_m.recentH[idx]) + " m", Graphics.TEXT_JUSTIFY_RIGHT);
                dc.drawText(w * 0.62, h * y, Graphics.FONT_XTINY,
                    _oneDec(_m.recentT[idx]) + " s", Graphics.TEXT_JUSTIFY_RIGHT);
                dc.drawText(w * 0.88, h * y, Graphics.FONT_XTINY,
                    sp < 0.0 ? "--" : (sp.format("%.0f") + " km/h"), Graphics.TEXT_JUSTIFY_RIGHT);
            }
        }
    }

    function _sensName(v) {
        return v == 0 ? "Low" : (v == 2 ? "High" : (v == 3 ? "Test" : "Medium"));
    }

    function _drawStatus(dc, w, h) {
        dc.drawText(w * 0.33, h * 0.30, Graphics.FONT_XTINY, "STATUS v" + WatchUi.loadResource(Rez.Strings.Version), Graphics.TEXT_JUSTIFY_CENTER);
        var sensTxt = !_m.sensorsOk() ? "NO DATA" : (_m.recOn ? "OK" : "OK, NOT REC");
        var gpsTxt = _m.fixOk() ? (_m.speed.format("%.0f") + " km/h") : "NO FIX";
        _row(dc, w, h, 0.40, "Sensors", sensTxt);
        _row(dc, w, h, 0.50, "GPS", gpsTxt);
        _row(dc, w, h, 0.60, "Battery", System.getSystemStats().battery.toNumber() + "%");
        _row(dc, w, h, 0.70, "Sens.", _sensName(_m.sens));
        _row(dc, w, h, 0.80, "Skipped", _m.skipped.toString());
    }

    function _drawSensitivity(dc, w, h) {
        dc.drawText(w / 2, h * 0.12, Graphics.FONT_XTINY, "SENSITIVITY", Graphics.TEXT_JUSTIFY_CENTER);
        for (var i = 0; i < 4; i++) {
            var y = h * (0.22 + i * 0.145);
            var name = _sensName(i);
            if (i == _ui.editValue) {
                dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_WHITE);
                dc.fillRoundedRectangle(w * 0.28, y, w * 0.44, h * 0.125, 4);
                dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
            } else {
                dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            }
            dc.drawText(w / 2, y + h * 0.005, Graphics.FONT_SMALL, name, Graphics.TEXT_JUSTIFY_CENTER);
        }
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, h * 0.80, Graphics.FONT_XTINY, "UP/DOWN  START ok", Graphics.TEXT_JUSTIFY_CENTER);
    }
}

class KiteJumpDelegate extends WatchUi.BehaviorDelegate {
    var _m;
    var _ui;

    function initialize(model, ui) {
        BehaviorDelegate.initialize();
        _m = model;
        _ui = ui;
    }

    function onNextPage() as Lang.Boolean {
        if (_ui.editing) {
            _ui.editValue = (_ui.editValue + 1) % 4;
        } else {
            _ui.screen = (_ui.screen + 1) % 4;
        }
        WatchUi.requestUpdate();
        return true;
    }

    function onPreviousPage() as Lang.Boolean {
        if (_ui.editing) {
            _ui.editValue = (_ui.editValue + 3) % 4;
        } else {
            _ui.screen = (_ui.screen + 3) % 4;
        }
        WatchUi.requestUpdate();
        return true;
    }

    function onSelect() as Lang.Boolean {
        if (_ui.editing) {
            _m.setSens(_ui.editValue);
            _ui.editing = false;
            _ui.say(_ui.editValue == 3 ? "TEST: land only" : "Saved");
        } else if (_ui.screen == 3) {
            _ui.editValue = _m.sens;
            _ui.editing = true;
        } else {
            _m.mark();
            _ui.say("Marked " + _m.marks);
        }
        WatchUi.requestUpdate();
        return true;
    }

    // BACK: leaves the editor; otherwise needs two presses within 3 s to save and exit.
    function onBack() as Lang.Boolean {
        if (_ui.editing) {
            _ui.editing = false;
            WatchUi.requestUpdate();
            return true;
        }
        var now = System.getTimer();
        if (now - _ui.lastBack < 3000) {
            return false;
        }
        _ui.lastBack = now;
        _ui.say("BACK again to exit");
        WatchUi.requestUpdate();
        return true;
    }
}
