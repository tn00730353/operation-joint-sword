"""Patch Godot's Android activity so the game asks the phone for its highest refresh rate (120/144/165Hz)."""
import pathlib, re, sys

root = pathlib.Path(sys.argv[1])
hits = list(root.rglob("GodotApp.java"))
if not hits:
    print("GodotApp.java not found under", root)
    for p in root.rglob("GodotApp.*"):
        print("  found", p)
    sys.exit(0)
p = hits[0]
s = p.read_text()
if "applyHighRefresh" in s:
    print("already patched", p)
    sys.exit(0)

method = """
	private void applyHighRefresh() {
		try {
			android.view.Window w = getWindow();
			android.view.Display d = android.os.Build.VERSION.SDK_INT >= 30 ? getDisplay() : getWindowManager().getDefaultDisplay();
			if (w == null || d == null) return;
			android.view.Display.Mode cur = d.getMode();
			android.view.Display.Mode best = cur;
			for (android.view.Display.Mode m : d.getSupportedModes()) {
				if (m.getPhysicalWidth() == cur.getPhysicalWidth() && m.getPhysicalHeight() == cur.getPhysicalHeight()
						&& m.getRefreshRate() > best.getRefreshRate()) {
					best = m;
				}
			}
			android.view.WindowManager.LayoutParams lp = w.getAttributes();
			lp.preferredDisplayModeId = best.getModeId();
			lp.preferredRefreshRate = best.getRefreshRate();
			w.setAttributes(lp);
			android.util.Log.i("JointSword", "refresh rate " + best.getRefreshRate());
		} catch (Throwable t) {
			android.util.Log.w("JointSword", "refresh rate request failed", t);
		}
	}
"""
resume = """
	@Override
	public void onResume() {
		super.onResume();
		applyHighRefresh();
	}
"""
if re.search(r"super\.onCreate\([^)]*\);", s):
    s = re.sub(r"(super\.onCreate\([^)]*\);)", r"\1\n\t\tapplyHighRefresh();", s, count=1)
else:
    if "import android.os.Bundle;" not in s:
        s = s.replace(";\n", ";\n\nimport android.os.Bundle;\n", 1)
    method += """
	@Override
	public void onCreate(Bundle savedInstanceState) {
		super.onCreate(savedInstanceState);
		applyHighRefresh();
	}
"""
if not re.search(r"void\s+onResume\s*\(", s):
    method += resume
i = s.rstrip().rfind("}")
s = s[:i] + method + "}\n"
p.write_text(s)
print("patched", p)
print(s)
