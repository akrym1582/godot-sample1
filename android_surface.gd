extends RefCounted

# Android 14+: do not destroy the GL producer just because HOME hides
# the window. Android still owns detach, format changes and teardown.
static func install() -> void:
	if not OS.has_feature("android") or not Engine.has_singleton("AndroidRuntime"):
		return
	var runtime := Engine.get_singleton("AndroidRuntime")
	var activity: JavaObject = runtime.getActivity()
	if activity != null:
		activity.runOnUiThread(runtime.createRunnableFromGodotCallable(_configure.bind(activity)))

# UI thread only. Never touch SceneTree or wait for the render thread.
static func _configure(activity: JavaObject) -> void:
	if activity.isFinishing() or activity.isDestroyed() or not activity.has_java_method("getGodot"):
		return
	var host: JavaObject = activity.getGodot()
	if host == null or not host.has_java_method("getRenderView"):
		return
	var surface: JavaObject = host.getRenderView()
	if surface == null or not surface.has_java_method("setSurfaceLifecycle"):
		return
	if surface.get_java_class().get_java_class_name() != "org.godotengine.godot.GodotGLRenderView":
		return
	const FOLLOWS_ATTACHMENT := 2 # SurfaceView.SURFACE_LIFECYCLE_FOLLOWS_ATTACHMENT
	surface.setSurfaceLifecycle(FOLLOWS_ATTACHMENT)
	print("IslandLife Surface follows attachment")
