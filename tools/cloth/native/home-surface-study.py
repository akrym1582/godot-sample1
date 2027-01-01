"""Change only the scratch experiment checkout before exporting its second APK."""
from pathlib import Path

boot = Path("motion_lab/boot.gd")
source = boot.read_text()
anchor = "func _ready() -> void:\n"
if source.count(anchor) != 1:
    raise SystemExit("Motion Lab boot entry changed")
boot.write_text(source.replace(anchor, anchor + '''	if OS.has_feature("android") and int(OS.get_version().get_slice(".", 0)) >= 14:
		var android = Engine.get_singleton("AndroidRuntime")
		var activity = android.getActivity()
		activity.runOnUiThread(android.createRunnableFromGodotCallable(_keep_android_surface))
''') + '''

func _keep_android_surface() -> void:
	const FOLLOWS_ATTACHMENT := 2 # android.view.SurfaceView, API 34+
	var activity = Engine.get_singleton("AndroidRuntime").getActivity()
	var view = activity.getGodot().getRenderView().getView()
	view.setSurfaceLifecycle(FOLLOWS_ATTACHMENT)
	print("HOME_SURFACE_STUDY follows attachment")
''')
