using Toybox.Lang;
using Toybox.Sensor;
using Toybox.Position;
using Toybox.SensorLogging;
using Toybox.ActivityRecording;
using Toybox.Activity;
using Toybox.FitContributor;
using Toybox.Attention;
using Toybox.Application;
using Toybox.Math;
using Toybox.System;
using Toybox.WatchUi;

// Owns everything that is not drawing: sensors, detector, stats, the FIT recording.
// Recording starts automatically when the app opens (nothing to press, nothing shown).
class KiteModel {
    const KEEP = 10;

    var sens = 1;           // 0 low, 1 medium, 2 high, 3 test (not saved)
    var detector;

    var count = 0;
    var best = 0.0;
    var bestHang = 0.0;
    var sumH = 0.0;
    var lastH = 0.0;
    var lastHang = 0.0;
    var recentH = [];       // newest first
    var recentT = [];
    var recentS = [];       // GPS speed (km/h) around each jump, -1 = unknown

    var lastDataMs = 0;
    var recOn = false;

    // GPS speed (km/h). Used only to ignore "jumps" while you are not moving.
    var speed = 0.0;
    var maxSpeed = 0.0;
    var fixMs = 0;
    var skipped = 0;
    var minSpeed = 10.0;    // km/h needed around a jump; 0 = filter off (Test)
    var _spT = [];
    var _spV = [];
    var _skipField = null;
    var _gpsField = null;
    var _jspdField = null;
    var _pendingSpd = 0.0;
    var marks = 0;          // START presses = "I just did a real jump"
    var _markHold = 0;
    var _markField = null;
    var _marksTotal = null;
    var startMs = 0;

    var _session = null;
    var _logger = null;
    var _jumpField = null;
    var _maxField = null;
    var _countField = null;
    var _avgField = null;
    var _pending = 0.0;

    function initialize() {
        var saved = null;
        try {
            saved = Application.Storage.getValue("sens2");
        } catch (e) {
            saved = null;
        }
        if (saved != null && saved >= 0 && saved <= 2) {
            sens = saved;
        }
        detector = new JumpDetector(sens);
        _applySpeedRule();
    }

    function setSens(value) {
        sens = value;
        detector.configure(sens);
        _applySpeedRule();
        if (sens <= 2) {
            try {
                Application.Storage.setValue("sens2", sens);
            } catch (e) {
            }
        }
    }

    function _applySpeedRule() {
        if (sens == 0) {
            minSpeed = 12.0;
        } else if (sens == 2) {
            minSpeed = 8.0;
        } else if (sens == 3) {
            minSpeed = 0.0;
        } else {
            minSpeed = 10.0;
        }
    }

    function onPosition(info as Position.Info) as Void {
        try {
            if (info == null || info.speed == null || info.accuracy == null) {
                return;
            }
            if (info.accuracy < Position.QUALITY_POOR) {
                return;
            }
            var v = info.speed * 3.6;
            var now = System.getTimer();
            speed = v;
            fixMs = now;
            if (v > maxSpeed && v < 70.0) {
                maxSpeed = v;
            }
            _spT.add(now);
            _spV.add(v);
            if (_spT.size() > 15) {
                _spT = _spT.slice(1, null);
                _spV = _spV.slice(1, null);
            }
        } catch (e) {
        }
    }

    function fixOk() {
        return fixMs > 0 && (System.getTimer() - fixMs) < 10000;
    }

    // best GPS speed (km/h) around a jump, or -1 if there is no usable fix
    function jumpSpeed(hang) {
        if (!fixOk()) {
            return -1.0;
        }
        // speed around TAKEOFF: from 3 s before it to 1 s after it
        var now = System.getTimer();
        var from = now - ((hang + 3.0) * 1000).toNumber();
        var to = now - ((hang - 1.0) * 1000).toNumber();
        var top = 0.0;
        var found = false;
        for (var i = 0; i < _spT.size(); i++) {
            if (_spT[i] >= from && _spT[i] <= to) {
                found = true;
                if (_spV[i] > top) {
                    top = _spV[i];
                }
            }
        }
        return found ? top : -1.0;
    }

    // true if you were moving fast enough around the jump (or GPS can't tell)
    function speedOk(spd) {
        return minSpeed <= 0.0 || spd < 0.0 || spd >= minSpeed;
    }

    function begin() {
        startMs = System.getTimer();

        try {
            _logger = new SensorLogging.SensorLogger({
                :accelerometer => { :enabled => true },
                :gyroscope => { :enabled => true }
            });
        } catch (e) {
            try {
                _logger = new SensorLogging.SensorLogger({ :accelerometer => { :enabled => true } });
            } catch (e2) {
                _logger = null;
            }
        }

        try {
            var opts = { :name => "KiteJump", :sport => Activity.SPORT_GENERIC };
            if (_logger != null) {
                opts[:sensorLogger] = _logger;
            }
            _session = ActivityRecording.createSession(opts);
            try {
                _jumpField = _session.createField("jump_height", 0, FitContributor.DATA_TYPE_FLOAT,
                    { :mesgType => FitContributor.MESG_TYPE_RECORD, :units => "m" });
                _maxField = _session.createField("max_jump", 1, FitContributor.DATA_TYPE_FLOAT,
                    { :mesgType => FitContributor.MESG_TYPE_SESSION, :units => "m" });
                _countField = _session.createField("jump_count", 2, FitContributor.DATA_TYPE_UINT16,
                    { :mesgType => FitContributor.MESG_TYPE_SESSION });
                _avgField = _session.createField("avg_jump", 3, FitContributor.DATA_TYPE_FLOAT,
                    { :mesgType => FitContributor.MESG_TYPE_SESSION, :units => "m" });
                try {
                    _gpsField = _session.createField("gps_speed", 5, FitContributor.DATA_TYPE_FLOAT,
                        { :mesgType => FitContributor.MESG_TYPE_RECORD, :units => "km/h" });
                    _jspdField = _session.createField("jump_speed", 6, FitContributor.DATA_TYPE_FLOAT,
                        { :mesgType => FitContributor.MESG_TYPE_RECORD, :units => "km/h" });
                } catch (e9) {
                    _gpsField = null;
                    _jspdField = null;
                }
                try {
                    _markField = _session.createField("jump_mark", 7, FitContributor.DATA_TYPE_UINT8,
                        { :mesgType => FitContributor.MESG_TYPE_RECORD });
                    _marksTotal = _session.createField("jump_marks", 8, FitContributor.DATA_TYPE_UINT16,
                        { :mesgType => FitContributor.MESG_TYPE_SESSION });
                } catch (e11) {
                    _markField = null;
                    _marksTotal = null;
                }
                try {
                    _skipField = _session.createField("skipped_jumps", 4, FitContributor.DATA_TYPE_UINT16,
                        { :mesgType => FitContributor.MESG_TYPE_SESSION });
                } catch (e6) {
                    _skipField = null;
                }
            } catch (e3) {
                _jumpField = null;
            }
            _session.start();
            recOn = true;
        } catch (e4) {
            recOn = false;
            _session = null;
        }

        try {
            Position.enableLocationEvents(Position.LOCATION_CONTINUOUS, method(:onPosition));
        } catch (e7) {
        }

        try {
            Sensor.registerSensorDataListener(method(:onSensor), {
                :period => 1,
                :accelerometer => { :enabled => true, :sampleRate => 25 }
            });
        } catch (e5) {
        }

        buzz(150);
    }

    function finish() {
        try {
            Sensor.unregisterSensorDataListener();
        } catch (e) {
        }
        try {
            Position.enableLocationEvents(Position.LOCATION_DISABLE, method(:onPosition));
        } catch (e8) {
        }
        if (_session != null && recOn) {
            try {
                if (_maxField != null) {
                    _maxField.setData(best);
                    _countField.setData(count);
                    _avgField.setData(average());
                    if (_skipField != null) {
                        _skipField.setData(skipped);
                    }
                    if (_marksTotal != null) {
                        _marksTotal.setData(marks);
                    }
                }
                _session.stop();
                _session.save();
            } catch (e2) {
            }
            recOn = false;
            _session = null;
            buzz(300);
        }
    }

    // START on the main screen: "I just did a real jump". Saved in the file for tuning.
    function mark() {
        marks++;
        _markHold = 3;
        if (Attention has :vibrate) {
            Attention.vibrate([new Attention.VibeProfile(60, 70), new Attention.VibeProfile(0, 90),
                new Attention.VibeProfile(60, 70)]);
        }
    }

    function buzz(ms) {
        if (Attention has :vibrate) {
            Attention.vibrate([new Attention.VibeProfile(70, ms)]);
        }
    }

    function sensorsOk() {
        return lastDataMs > 0 && (System.getTimer() - lastDataMs) < 4000;
    }

    function onSensor(data as Sensor.SensorData) as Void {
        lastDataMs = System.getTimer();
        if (_jumpField != null) {
            try {
                _jumpField.setData(_pending);
            } catch (e) {
            }
        }
        _pending = 0.0;
        if (_gpsField != null) {
            try {
                _gpsField.setData(fixOk() ? speed : -1.0);
                _jspdField.setData(_pendingSpd);
            } catch (e10) {
            }
        }
        _pendingSpd = 0.0;
        if (_markField != null) {
            try {
                _markField.setData(_markHold > 0 ? 1 : 0);
            } catch (e12) {
            }
        }
        if (_markHold > 0) {
            _markHold--;
        }

        try {
            var acc = data.accelerometerData;
            if (acc == null || acc.x == null || acc.y == null || acc.z == null) {
                return;
            }
            var n = acc.x.size();
            for (var k = 0; k < n; k++) {
                var ax = acc.x[k];
                var ay = acc.y[k];
                var az = acc.z[k];
                if (ax == null || ay == null || az == null) {
                    continue;
                }
                var fx = ax.toFloat();
                var fy = ay.toFloat();
                var fz = az.toFloat();
                var mag = Math.sqrt(fx * fx + fy * fy + fz * fz);
                var jump = detector.feed(mag);
                if (jump != null) {
                    var spd = jumpSpeed(jump.hangTime);
                    if (speedOk(spd)) {
                        onJump(jump, spd);
                    } else {
                        skipped++;
                    }
                }
            }
        } catch (e2) {
        }
        WatchUi.requestUpdate();
    }

    function onJump(jump, spd) {
        count++;
        lastH = jump.height;
        lastHang = jump.hangTime;
        sumH += jump.height;
        var newBest = false;
        if (jump.height > best) {
            best = jump.height;
            newBest = true;
        }
        if (jump.hangTime > bestHang) {
            bestHang = jump.hangTime;
        }
        recentH.add(jump.height);
        recentT.add(jump.hangTime);
        recentS.add(spd);
        // keep newest at the end; trim oldest
        while (recentH.size() > KEEP) {
            recentH = recentH.slice(1, null);
            recentT = recentT.slice(1, null);
            recentS = recentS.slice(1, null);
        }
        _pending = jump.height;
        _pendingSpd = spd;
        if (_session != null && recOn) {
            try {
                _session.addLap();
            } catch (e) {
            }
        }
        buzz(newBest ? 500 : 120);
    }

    function average() {
        return count > 0 ? sumH / count : 0.0;
    }

    function elapsedMin() {
        return (System.getTimer() - startMs) / 60000;
    }
}
