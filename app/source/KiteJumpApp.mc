using Toybox.Lang;
using Toybox.Application;
using Toybox.WatchUi;

class KiteJumpApp extends Application.AppBase {
    var model;

    function initialize() {
        AppBase.initialize();
        model = new KiteModel();
    }

    function onStart(state as Lang.Dictionary or Null) as Void {
        model.begin();
    }

    function onStop(state as Lang.Dictionary or Null) as Void {
        model.finish();
    }

    function getInitialView() {
        var ui = new UiState();
        return [ new KiteJumpView(model, ui), new KiteJumpDelegate(model, ui) ];
    }
}
