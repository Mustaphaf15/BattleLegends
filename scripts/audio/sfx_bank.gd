extends RefCounted
## Banque de sons de combat (#12) synthétisés par code : aucun fichier téléchargé, aucun
## import. Chaque son est un AudioStreamWAV mono 16 bits à 22 050 Hz, généré une fois
## (cache statique) à partir d'oscillateurs simples et d'un bruit pseudo-aléatoire à
## graine fixe : le résultat est identique à chaque lancement.
##
## Sons (PROPOSITION, à remplacer par un vrai sound design plus tard) :
##   hit_light  coup léger : claquement court et bruit bref ;
##   hit_heavy  coup lourd : impact grave plus long (X3, finisher, spécial) ;
##   guard      garde : choc métallique (partiels inharmoniques) ;
##   parry      parade : tintement cristallin brillant ;
##   jump       saut : souffle montant discret ;
##   land       atterrissage : bruit sourd bref ;
##   ko         KO : glissando descendant et grondement.
## Niveau crête ≈ −6 dBFS ; le volume final passe par le bus « SFX ».

const MIX_RATE := 22050
const PEAK := 0.5
const NAMES: Array[StringName] = [&"hit_light", &"hit_heavy", &"guard", &"parry", &"jump", &"land", &"ko"]

static var _cache := {}

## Flux du son `id` (généré au premier appel). null si l'identifiant est inconnu.
static func stream(id: StringName) -> AudioStreamWAV:
    if _cache.has(id):
        return _cache[id]
    var samples := _synth(id)
    if samples.is_empty():
        return null
    var wav := AudioStreamWAV.new()
    wav.format = AudioStreamWAV.FORMAT_16_BITS
    wav.mix_rate = MIX_RATE
    wav.stereo = false
    var data := PackedByteArray()
    data.resize(samples.size() * 2)
    for index in samples.size():
        data.encode_s16(index * 2, int(clampf(samples[index], -1.0, 1.0) * 32767.0))
    wav.data = data
    _cache[id] = wav
    return wav

## Vide le cache (dernier CombatVfx sorti de l'arbre) : pas de ressource retenue à la
## fermeture du moteur.
static func clear_cache() -> void:
    _cache.clear()

## Durée (s) d'un son généré.
static func length(id: StringName) -> float:
    var wav := stream(id)
    return 0.0 if wav == null else wav.data.size() / 2.0 / MIX_RATE

static func _synth(id: StringName) -> PackedFloat32Array:
    match id:
        &"hit_light":
            return _render(0.11, 11, func(t: float, n: float) -> float:
                return _env(t, 0.002, 0.07) * (0.55 * sin(TAU * _sweep(t, 220.0, 90.0, 0.08)) + 0.6 * n))
        &"hit_heavy":
            return _render(0.30, 23, func(t: float, n: float) -> float:
                var body := sin(TAU * _sweep(t, 140.0, 42.0, 0.25))
                return _env(t, 0.003, 0.20) * (0.8 * body + 0.45 * n * _env(t, 0.0, 0.06)))
        &"guard":
            return _render(0.18, 37, func(t: float, n: float) -> float:
                var ring := 0.5 * sin(TAU * 620.0 * t) + 0.35 * sin(TAU * 1135.0 * t) + 0.2 * sin(TAU * 1710.0 * t)
                return _env(t, 0.001, 0.12) * (0.7 * ring + 0.35 * n * _env(t, 0.0, 0.02)))
        &"parry":
            return _render(0.42, 41, func(t: float, _n: float) -> float:
                var shimmer := 1.0 + 0.15 * sin(TAU * 9.0 * t)
                var chime := 0.5 * sin(TAU * 1320.0 * t) + 0.35 * sin(TAU * 1980.0 * t) + 0.2 * sin(TAU * 2640.0 * t)
                return _env(t, 0.002, 0.30) * chime * shimmer)
        &"jump":
            return _render(0.14, 53, func(t: float, n: float) -> float:
                return 0.45 * _env(t, 0.02, 0.10) * (0.5 * sin(TAU * _sweep(t, 260.0, 620.0, 0.14)) + 0.5 * n))
        &"land":
            return _render(0.12, 59, func(t: float, n: float) -> float:
                return 0.7 * _env(t, 0.002, 0.07) * (0.6 * sin(TAU * _sweep(t, 120.0, 55.0, 0.1)) + 0.5 * n))
        &"ko":
            return _render(0.75, 67, func(t: float, n: float) -> float:
                var fall := sin(TAU * _sweep(t, 440.0, 90.0, 0.7))
                var rumble := sin(TAU * 48.0 * t) * _env(t, 0.01, 0.5)
                return _env(t, 0.005, 0.55) * (0.45 * fall + 0.5 * rumble + 0.15 * n))
    return PackedFloat32Array()

## Échantillons de `seconds` secondes : f(t, bruit) normalisé à PEAK.
static func _render(seconds: float, seed_value: int, voice: Callable) -> PackedFloat32Array:
    var rng := RandomNumberGenerator.new()
    rng.seed = seed_value
    var count := int(seconds * MIX_RATE)
    var out := PackedFloat32Array()
    out.resize(count)
    var peak := 0.0001
    var smooth := 0.0
    for index in count:
        # Bruit légèrement filtré (passe-bas à un pôle) : moins agressif sur un haut-parleur de téléphone.
        smooth = lerpf(smooth, rng.randf_range(-1.0, 1.0), 0.45)
        var value: float = voice.call(index / float(MIX_RATE), smooth)
        out[index] = value
        peak = maxf(peak, absf(value))
    # Fondu de sortie de 4 ms : pas de clic en fin de son.
    var fade := mini(int(0.004 * MIX_RATE), count)
    for index in count:
        var gain := PEAK / peak
        if index >= count - fade:
            gain *= float(count - index) / fade
        out[index] *= gain
    return out

## Enveloppe attaque linéaire puis décroissance exponentielle (constante `decay` s).
static func _env(t: float, attack: float, decay: float) -> float:
    if t < attack:
        return t / attack
    return exp(-(t - attack) / decay)

## Phase (en tours) d'un glissando exponentiel de f0 à f1 sur `span` secondes.
static func _sweep(t: float, f0: float, f1: float, span: float) -> float:
    var k := log(f1 / f0) / span
    var tt := minf(t, span)
    var phase := f0 * (exp(k * tt) - 1.0) / k
    if t > span:
        phase += f1 * (t - span)
    return phase
