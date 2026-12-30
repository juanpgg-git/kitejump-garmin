using Toybox.Lang;
using Toybox.Application;
using Toybox.WatchUi;
using Toybox.Sensor;
using Toybox.Timer;
using Toybox.System;
using Toybox.Math;

// Probe: finds out what this watch really offers to apps.
//   - maximum accelerometer sample rate (tries 100, 50, 25 Hz)
//   - whether the gyroscope delivers data
//   - how noisy the accelerometer is at rest (mean should be ~1000 mg)
// Press START, keep the watch still on a table for ~15 s.
class ProbeApp extends Application.AppBase {
    var probe;

    function initialize() {
        AppBase.initialize();
        probe = new Probe();
    }

    function onStop(state) {
        probe.abort();
    }

    function getInitialView() {
        return [ new ProbeView(probe), new ProbeDelegate(probe) ];
    }
}

class Probe {
    const STAGE_MS = 4000;

    var lines = [];
    var running = false;
    var done = false;

    var _rates = [100, 50, 25];
    var _idx = 0;
    var _gyroStage = false;
    var _timer = null;

    var _samples = 0;
    var _callbacks = 0;
    var _n = 0;
    var _sum = 0.0;
    var _sumSq = 0.0;
    var _gyroSamples = 0;
    var _nulls = 0;
    var _err = null;

    function start() {
        if (running) {
            return;
        }
        lines = [];
        done = false;
        running = true;
        _idx = 0;
        _gyroStage = false;

        var maxRate = "n/a";
        try {
            if (Sensor has :getMaxSampleRate) {
                maxRate = Sensor.getMaxSampleRate().toString();
            }
        } catch (e) {
            maxRate = "error";
        }
        lines.add("System max rate: " + maxRate);
        lines.add("CIQ: " + System.getDeviceSettings().monkeyVersion.toString());
        WatchUi.requestUpdate();
        _runStage();
    }

    function abort() {
        _stopListening();
        if (_timer != null) {
            _timer.stop();
        }
        running = false;
    }

    function _resetCounters() {
        _samples = 0;
        _callbacks = 0;
        _n = 0;
        _sum = 0.0;
        _sumSq = 0.0;
        _gyroSamples = 0;
        _nulls = 0;
        _err = null;
    }

    function _stopListening() {
        try {
            Sensor.unregisterSensorDataListener();
        } catch (e) {
        }
    }

    function _runStage() {
        _resetCounters();
        var options;
        if (_gyroStage) {
            options = {
                :period => 1,
                :accelerometer => { :enabled => true, :sampleRate => 25 },
                :gyroscope => { :enabled => true, :sampleRate => 25 }
            };
        } else {
            options = {
                :period => 1,
                :accelerometer => { :enabled => true, :sampleRate => _rates[_idx] }
            };
        }

        try {
            Sensor.registerSensorDataListener(method(:onSensor), options);
        } catch (e) {
            var label = _gyroStage ? "Gyro" : ("Accel " + _rates[_idx] + "Hz");
            lines.add(label + ": refused");
            _nextStage();
            return;
        }

        if (_timer == null) {
            _timer = new Timer.Timer();
        }
        _timer.start(method(:onStageEnd), STAGE_MS, false);
        WatchUi.requestUpdate();
    }

    function onSensor(data as Sensor.SensorData) as Void {
        _callbacks++;
        try {
            var acc = data.accelerometerData;
            if (acc != null && acc.x != null && acc.y != null && acc.z != null) {
                var count = acc.x.size();
                _samples += count;
                for (var k = 0; k < count; k++) {
                    var ax = acc.x[k];
                    var ay = acc.y[k];
                    var az = acc.z[k];
                    if (ax == null || ay == null || az == null) {
                        _nulls++;
                        continue;
                    }
                    var fx = ax.toFloat();
                    var fy = ay.toFloat();
                    var fz = az.toFloat();
                    var mag = Math.sqrt(fx * fx + fy * fy + fz * fz);
                    _n++;
                    _sum += mag;
                    _sumSq += mag * mag;
                }
            }
            if (_gyroStage) {
                var gyro = data.gyroscopeData;
                if (gyro != null && gyro.x != null) {
                    _gyroSamples += gyro.x.size();
                }
            }
        } catch (e) {
            _err = e.getErrorMessage();
        }
    }

    function onStageEnd() as Void {
        _stopListening();

        var perSec = 0;
        if (_callbacks > 0) {
            perSec = _samples / _callbacks;
        }
        var mean = 0.0;
        var sd = 0.0;
        if (_n > 0) {
            mean = _sum / _n;
            var variance = _sumSq / _n - mean * mean;
            sd = variance > 0 ? Math.sqrt(variance) : 0.0;
        }

        if (_gyroStage) {
            if (_gyroSamples > 0 && _callbacks > 0) {
                lines.add("Gyro: " + (_gyroSamples / _callbacks) + "/s OK");
            } else {
                lines.add("Gyro: no data");
            }
        } else {
            var rate = _rates[_idx];
            if (perSec > 0) {
                lines.add("A" + rate + ": " + perSec + "/s " + mean.toNumber().toString() + "+-" + sd.format("%.0f"));
            } else {
                lines.add("A" + rate + ": no data");
            }
        }
        if (_err != null) {
            lines.add("Err: " + _err);
        }
        if (_nulls > 0) {
            lines.add("nulls: " + _nulls);
        }
        _nextStage();
    }

    function _nextStage() {
        if (_gyroStage) {
            _finish();
            return;
        }
        _idx++;
        if (_idx >= _rates.size()) {
            _gyroStage = true;
        }
        _runStage();
    }

    function _finish() {
        running = false;
        done = true;
        lines.add("Done");
        for (var i = 0; i < lines.size(); i++) {
            System.println(lines[i]);
        }
        WatchUi.requestUpdate();
    }
}
