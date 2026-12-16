class_name Sfx
## Short UI sounds that any screen can play without holding a Sound reference.

static func click() -> void:
	if Sound.inst:
		Sound.inst.play2d("ui_click", -6.0, "SFX")

static func radio() -> void:
	if Sound.inst:
		Sound.inst.play2d("ui_click", -10.0, "SFX", 0.55)
		Sound.inst.play2d("gate_beep", -22.0, "SFX", 1.8)
