using Toybox.Lang;
using Toybox.Application;
using Toybox.WatchUi;
using Toybox.Sensor;
using Toybox.SensorLogging;
using Toybox.ActivityRecording;
using Toybox.Activity;
using Toybox.Attention;
using Toybox.Math;
using Toybox.System;

// KiteRec: records raw accelerometer + gyroscope (25 Hz) into the activity FIT file,
// and drops a lap marker each time you press UP or DOWN (use it right after a jump).
// The FIT file ends up in GARMIN/Activity on the watch.
class RecApp extends Application.AppBase {
    var rec;

    function initialize() {
        AppBase.initialize();
        rec = new Recorder();
    }

    function onStop(state as Lang.Dictionary or Null) as Void {
        rec.stop(true);
    }

    function getInitialView() {
        return [ new RecView(rec), new RecDelegate(rec) ];
    }
}

class Recorder {
    var recording = false;
    var marks = 0;
    var startMs = 0;
    var status = "Ready";

    // live diagnostics from the sensor callback
    var samples = 0;
    var nulls = 0;
    var lastMag = 0;
    var errText = null;

    var _session = null;
    var _logger = null;
    var _listening = false;

    function start() {
        if (recording) {
            return;
        }
        marks = 0;
        samples = 0;
        nulls = 0;
        lastMag = 0;
        errText = null;

        _logger = null;
        try {
            _logger = new SensorLogging.SensorLogger({
                :accelerometer => { :enabled => true },
                :gyroscope => { :enabled => true }
            });
            status = "Accel+Gyro";
        } catch (e) {
            try {
                _logger = new SensorLogging.SensorLogger({ :accelerometer => { :enabled => true } });
                status = "Accel only";
            } catch (e2) {
                _logger = null;
                status = "NO LOGGER";
            }
        }

        var opts = { :name => "KiteRec", :sport => Activity.SPORT_GENERIC };
        if (_logger != null) {
            opts[:sensorLogger] = _logger;
        }
        _session = ActivityRecording.createSession(opts);

        try {
            Sensor.registerSensorDataListener(method(:onSensor), {
                :period => 1,
                :accelerometer => { :enabled => true, :sampleRate => 25 }
            });
            _listening = true;
        } catch (e) {
            _listening = false;
            errText = "listener";
        }

        _session.start();
        startMs = System.getTimer();
        recording = true;
    }

    function stop(save as Lang.Boolean) as Void {
        if (!recording) {
            return;
        }
        if (_listening) {
            try {
                Sensor.unregisterSensorDataListener();
            } catch (e) {
            }
            _listening = false;
        }
        _session.stop();
        if (save) {
            _session.save();
            status = "Saved";
        } else {
            _session.discard();
            status = "Discarded";
        }
        _session = null;
        _logger = null;
        recording = false;
    }

    function mark() {
        if (!recording) {
            return;
        }
        _session.addLap();
        marks++;
        if (Attention has :vibrate) {
            Attention.vibrate([new Attention.VibeProfile(60, 120)]);
        }
        WatchUi.requestUpdate();
    }

    function elapsedSec() {
        if (!recording) {
            return 0;
        }
        return (System.getTimer() - startMs) / 1000;
    }

    function onSensor(data as Sensor.SensorData) as Void {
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
                    nulls++;
                    continue;
                }
                samples++;
                var fx = ax.toFloat();
                var fy = ay.toFloat();
                var fz = az.toFloat();
                lastMag = Math.sqrt(fx * fx + fy * fy + fz * fz).toNumber();
            }
        } catch (e) {
            errText = e.getErrorMessage();
        }
    }
}
