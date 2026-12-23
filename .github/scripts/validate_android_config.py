from pathlib import Path
import re
project = Path("project.godot").read_text(encoding="utf-8")
preset = Path("export_presets.cfg").read_text(encoding="utf-8")
project_version = re.search(r'^config/version="([^"]+)"$', project, re.M)
android_version = re.search(r'^version/name="([^"]+)"$', preset, re.M)
assert project_version, "Missing project version"
assert android_version, "Missing Android export version"
assert project_version.group(1) == android_version.group(1), (
    f"Version mismatch: project={project_version.group(1)} Android={android_version.group(1)}"
)
assert 'platform="Android"' in preset, "Android export preset missing"
assert re.search(r"^version/code=\\d+$", preset, re.M), "Android version code missing"\nassert "architectures/arm64-v8a=true" in preset, "64-bit Android architecture disabled"
assert "architectures/armeabi-v7a=true" in preset, "32-bit Android architecture disabled"
print(f"Android export configuration OK: version {project_version.group(1)}")
