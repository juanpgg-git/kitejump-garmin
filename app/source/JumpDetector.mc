using Toybox.Lang;

class Jump {
    var hangTime;   // seconds
    var height;     // metres (vertical)
    function initialize(t, h) {
        hangTime = t;
        height = h;
    }
}

// Detector v2, built from a real recording of standing jumps on this watch.
// What the wrist signal looks like for one jump:
//   push-off bump -> falls through ~1 g (takeoff) -> short dip towards 0 g ->
//   climbs back -> big landing spike.
// So: flight = takeoff (last time at/above 1 g before the dip) to the landing spike.
// A long clean unloaded run with no spike (soft water landing) is also accepted.
//   height = g * T^2 / 8   (vertical rise, same takeoff and landing level)
// Sensitivity 0 = low, 1 = medium, 2 = high.
class JumpDetector {
    const SAMPLE_RATE = 26.4;   // measured: the watch really delivers about 26.4 samples/s
    const UP = 1000;        // "back at 1 g"
    const BACK = 14;        // samples to look back for takeoff
    const FWD = 8;          // samples allowed between end of dip and landing spike
    const LONGDIP = 12;     // samples of clean low-g that count with no spike
    const MAX_SAMPLES = 92;     // 3.5 s cap
    const G = 9.81;

    var dipMg = 700;
    var dipMinMg = 350;
    var landMg = 1800;
    var minSamples = 21;

    var _i = 0;
    var _lastAbove = -100;
    var _state = 0;         // 0 idle, 1 in dip, 2 waiting for landing, 3 landed
    var _takeoff = 0;
    var _dipLen = 0;
    var _min = 99999.0;
    var _deadline = 0;

    function initialize(sens) {
        configure(sens);
    }

    function configure(sens) {
        // Tuned on three real kite sessions (Dec 20). dip = "falling" line,
        // dipMin = how deep the drop must get, land = landing-hit line, minSamples = shortest flight.
        if (sens == 0) {            // Low: big jumps only (1.0 s+)
            dipMg = 700;
            dipMinMg = 300;
            landMg = 2000;
            minSamples = 27;
        } else if (sens == 2) {     // High: 0.7 s+
            dipMg = 700;
            dipMinMg = 400;
            landMg = 1800;
            minSamples = 19;
        } else if (sens == 3) {     // Test (dry land only): short hops count
            dipMg = 650;
            dipMinMg = 400;
            landMg = 1800;
            minSamples = 10;
        } else {                    // Medium: 0.8 s+
            dipMg = 700;
            dipMinMg = 350;
            landMg = 1800;
            minSamples = 21;
        }
        _state = 0;
        _lastAbove = -100;
    }

    function _make(a, b) {
        var samples = b - a;
        if (samples >= minSamples && samples <= MAX_SAMPLES) {
            var t = samples.toFloat() / SAMPLE_RATE;
            return new Jump(t, G * t * t / 8.0);
        }
        return null;
    }

    function feed(mag) {
        var i = _i;
        _i = i + 1;
        var result = null;

        if (_state == 0) {
            if (mag < dipMg) {
                _takeoff = (i - _lastAbove <= BACK) ? _lastAbove + 1 : i;
                _state = 1;
                _dipLen = 1;
                _min = mag;
            }
            if (mag >= UP) {
                _lastAbove = i;
            }
        } else if (_state == 1) {
            if (mag < dipMg) {
                _dipLen++;
                if (mag < _min) {
                    _min = mag;
                }
            } else {
                _state = 2;
                _deadline = i + FWD;
                if (mag > landMg) {
                    _state = 3;
                }
                if (mag >= UP) {
                    _lastAbove = i;
                }
            }
        }

        if (_state == 2) {
            if (mag > landMg) {
                _state = 3;
            } else if (mag < dipMg) {
                _state = 1;
                _dipLen++;
                if (mag < _min) {
                    _min = mag;
                }
            } else if (i >= _deadline) {
                // no landing spike: accept only a long, clean unloaded run
                if (_dipLen >= LONGDIP && _min <= dipMinMg) {
                    result = _make(_takeoff, i - FWD);
                }
                _state = 0;
            }
        }

        if (_state == 3) {
            if (_min <= dipMinMg) {
                result = _make(_takeoff, i);
            }
            _state = 0;
            _lastAbove = -100;
        }
        return result;
    }
}
