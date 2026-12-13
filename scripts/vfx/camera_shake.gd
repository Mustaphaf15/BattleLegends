extends Node
## Tremblement de caméra borné (#12). Nœud enfant « CameraShake » de la Camera3D, créé à
## la demande par CameraShake.shake(). Il ne touche que `h_offset` et `v_offset` (pas la
## transformation de la caméra, pas le cadrage de l'arène) et les remet à leur valeur
## de départ à la fin. Déroulé en ticks physiques (60 Hz), motif déterministe.

## Amplitude maximale (m) : la caméra orthographique de l'arène couvre 15 m de haut,
## 0,12 m reste sous 1 % de l'écran.
const MAX_AMPLITUDE := 0.12
const MAX_TICKS := 20

var amplitude := 0.0
var ticks_left := 0
var duration := 1
var _base := Vector2.ZERO
var _tick := 0

## Lance (ou relance, la plus forte l'emporte) un tremblement sur `camera`.
## Renvoie l'amplitude réellement appliquée (bornée), 0 sans caméra.
static func shake(camera: Camera3D, wanted_amplitude: float, ticks: int) -> float:
    if camera == null or not camera.is_inside_tree() or ticks <= 0 or wanted_amplitude <= 0.0:
        return 0.0
    var shaker: Node = camera.get_node_or_null(^"CameraShake")
    if shaker == null:
        shaker = load("res://scripts/vfx/camera_shake.gd").new()
        shaker.name = "CameraShake"
        camera.add_child(shaker)
    return shaker.start(wanted_amplitude, ticks)

func start(wanted_amplitude: float, ticks: int) -> float:
    var camera := get_parent() as Camera3D
    if ticks_left <= 0:
        _base = Vector2(camera.h_offset, camera.v_offset)
        _tick = 0
    amplitude = maxf(amplitude if ticks_left > 0 else 0.0, minf(wanted_amplitude, MAX_AMPLITUDE))
    ticks_left = clampi(maxi(ticks, ticks_left), 1, MAX_TICKS)
    duration = ticks_left
    return amplitude

func _physics_process(_delta: float) -> void:
    if ticks_left <= 0:
        return
    var camera := get_parent() as Camera3D
    ticks_left -= 1
    _tick += 1
    if ticks_left <= 0:
        camera.h_offset = _base.x
        camera.v_offset = _base.y
        amplitude = 0.0
        return
    var falloff := float(ticks_left) / duration
    var offset := Vector2(sin(_tick * 2.3), cos(_tick * 3.1)) * amplitude * falloff
    camera.h_offset = _base.x + offset.x
    camera.v_offset = _base.y + offset.y

## Arrêt immédiat (réglage « effets réduits », fin de test).
func stop() -> void:
    if ticks_left > 0:
        var camera := get_parent() as Camera3D
        camera.h_offset = _base.x
        camera.v_offset = _base.y
    ticks_left = 0
    amplitude = 0.0
