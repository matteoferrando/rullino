import Foundation

/// Sorgente Metal del motore, compilata all'avvio. Tutti i passaggi lavorano in luce
/// lineare riferita alla scena; solo l'ultimo (pellicola) produce valori per lo schermo.
enum Shaders {
    static var source: String {
        let lutMin = String(format: "%.4f", FilmModel.lutMin)
        let lutRange = String(format: "%.4f", FilmModel.lutMax - FilmModel.lutMin)
        let n = Double(FilmModel.lutSize)
        let lutScale = String(format: "%.6f", (n - 1) / n)
        let lutBias = String(format: "%.6f", 0.5 / n)
        return """
#include <metal_stdlib>
using namespace metal;

struct VOut {
    float4 pos [[position]];
    float2 uv;
};

// Triangolo a tutto schermo; uv con origine in alto a sinistra.
vertex VOut vs_full(uint vid [[vertex_id]]) {
    float2 p = float2(float((vid << 1) & 2), float(vid & 2));
    VOut o;
    o.pos = float4(p * 2.0 - 1.0, 0.0, 1.0);
    o.uv = float2(p.x, 1.0 - p.y);
    return o;
}

// ───────────── OTTICA ─────────────
// Ritaglio/focale, distorsione, aberrazioni, morbidezza, vignettatura, filtri, esposizione.
struct LensU {
    float4 crop;        // xy = centro nel sorgente (uv), zw = semi-estensione
    float4 aspectFlip;  // xy = fattori che portano l'angolo del fotogramma a raggio 1, zw = specchiature del mirino
    float4 optics;      // distorsione, aberrazione cromatica, vortice, vignettatura (stop)
    float4 soft;        // raggio di base, aggiunta agli angoli, numero di campioni, recupero alte luci
    float4 gain;        // filtri × esposizione × dominante dell'ottica
    float4 grad;        // filtro digradante: rgb = trasmissione in alto, a = intensità (0 = assente)
    float4 gradGeom;    // xy = direzione del cielo nel fotogramma, z = morbidezza del passaggio
    float4 aid;         // fuoco a mano nel mirino: x = aiuto (1 stigmometro e microprismi, 2 telemetro), y = scarto, z = sfocatura del vetro
    float4 aidGeom;     // stigmometro: x = raggio del cerchio spezzato, y = della corona; telemetro: xy = semilati del riquadro; zw = com'è girato (1,0 dritto)
    float4 source;      // x = quanto rendere allo scatto prima di tutto (tempi veri), y = livello oltre il quale le alte luci non si riaprono più
    float4 win;         // ristampa: la parte del fotogramma che si stampa (xy = centro, zw = lati; tutto = 0.5, 0.5, 1, 1)
};

// ex: x = quanto riaprire le alte luci, y = luce da rendere allo scatto, z = livello oltre il quale non si riapre più
static inline float3 srcAt(texture2d<float> src, sampler s, float4 crop, float3 expand, float2 p) {
    float2 uv = crop.xy + float2(p.x, -p.y) * crop.zw;
    // tempi veri: quello che è mancato allo scatto si rende qui, prima di ogni altro conto
    float3 lin = src.sample(s, uv).rgb * expand.y;
    // il telefono comprime le alte luci: qui si riaprono, così la spalla della pellicola ha materia su cui lavorare
    // (sul livello complessivo, non per canale: i colori saturi non devono cambiare tinta).
    // Uno scatto che porta già la sua luce oltre il bianco si riapre solo nei mezzi toni: il resto ce l'ha di suo.
    float w = min(0.75 * dot(lin, float3(0.2126, 0.7152, 0.0722)) + 0.25 * max(lin.r, max(lin.g, lin.b)), expand.z);
    return lin * mix(1.0, 1.0 / (1.02 - 0.72 * w), expand.x);
}

static inline float3 srcCA(texture2d<float> src, sampler s, float4 crop, float3 expand, float ca, float2 p) {
    if (ca <= 0.0) return srcAt(src, s, crop, expand, p);
    return float3(srcAt(src, s, crop, expand, p * (1.0 + ca)).r,
                  srcAt(src, s, crop, expand, p).g,
                  srcAt(src, s, crop, expand, p * (1.0 - ca)).b);
}

fragment float4 fs_lens(VOut in [[stage_in]],
                        texture2d<float> src [[texture(0)]],
                        sampler s [[sampler(0)]],
                        constant LensU &u [[buffer(0)]]) {
    // sotto l'ingranditore si può stampare solo una parte del negativo: l'ottica resta quella di tutto il fotogramma
    float2 fuv = u.win.xy + (in.uv - 0.5) * u.win.zw;
    float2 p = float2(fuv.x * 2.0 - 1.0, 1.0 - fuv.y * 2.0) * u.aspectFlip.zw;
    float2 asp = u.aspectFlip.xy;
    float2 pa = p * asp;
    float r2 = dot(pa, pa);
    float k = u.optics.x;
    float2 pd = p * (1.0 + k * r2) / (1.0 + max(k, 0.0));
    // fuoco a mano: fuori fuoco il vetro smerigliato sfoca, ma dentro l'aiuto l'immagine resta nitida e si sposta
    float view = u.aid.z;
    float ghost = 0.0;
    if (u.aid.x > 0.5) {
        // senza le specchiature del mirino: l'aiuto sta fermo al centro
        float2 q0 = float2(fuv.x * 2.0 - 1.0, 1.0 - fuv.y * 2.0) * asp;
        // a telefono girato l'aiuto resta dritto per chi guarda: «destra» e «alto» della macchina, sullo schermo
        float2 right = float2(u.aidGeom.z, -u.aidGeom.w);
        float2 up = float2(u.aidGeom.w, u.aidGeom.z);
        float2 q = float2(dot(q0, right), dot(q0, up));
        if (u.aid.x < 1.5) {
            float rq = length(q);
            if (rq < u.aidGeom.x) {
                // stigmometro: le due metà scorrono in versi opposti
                pd += right * (q.y > 0.0 ? u.aid.y : -u.aid.y) / asp * u.aspectFlip.zw;
                view = 0.0;
            } else if (rq < u.aidGeom.y) {
                // microprismi: ogni piccolo prisma sposta il suo pezzetto d'immagine per conto suo
                float2 cell = floor(q / (u.aidGeom.y * 0.07));
                float odd = fmod(abs(cell.x + cell.y), 2.0) < 0.5 ? 1.0 : -1.0;
                float2 dir = fmod(abs(cell.x), 2.0) < 0.5 ? float2(0.7071, 0.7071) : float2(0.7071, -0.7071);
                pd += odd * dir * u.aid.y * 0.9 / asp * u.aspectFlip.zw;
                view = 0.0;
            }
        } else {
            // telemetro: nel riquadro una seconda immagine, dorata, si somma a quella del mirino
            float edge = min(u.aidGeom.x, u.aidGeom.y) * 0.12;
            ghost = smoothstep(0.0, edge, u.aidGeom.x - abs(q.x)) * smoothstep(0.0, edge, u.aidGeom.y - abs(q.y));
        }
    }
    int taps = int(u.soft.z);
    float3 acc = float3(0.0);
    if (taps <= 1) {
        acc = srcCA(src, s, u.crop, float3(u.soft.w, u.source.x, u.source.y), u.optics.y, pd);
    } else {
        float rad = u.soft.x + u.soft.y * r2 * r2;
        rad = sqrt(rad * rad + view * view);
        float2 tang = float2(-pa.y, pa.x) / max(sqrt(r2), 1e-4);
        float sw = u.optics.z * r2;
        float n = float(taps);
        for (int i = 0; i < taps; i++) {
            float fi = float(i);
            float rr = sqrt((fi + 0.5) / n);
            float th = fi * 2.39996323;
            float2 d = rr * float2(cos(th), sin(th));
            float2 off = d * rad + tang * d.x * sw;
            acc += srcCA(src, s, u.crop, float3(u.soft.w, u.source.x, u.source.y), u.optics.y, pd + off / asp);
        }
        acc /= n;
    }
    if (ghost > 0.0) {
        float2 pg = pd + float2(u.aidGeom.z, -u.aidGeom.w) * u.aid.y / asp * u.aspectFlip.zw;
        float3 second = srcAt(src, s, u.crop, float3(u.soft.w, u.source.x, u.source.y), pg);
        acc = mix(acc, acc * 0.80 + second * float3(0.62, 0.52, 0.24), ghost);
    }
    float vig = exp2(-u.optics.w * (0.6 * r2 + 0.4 * r2 * r2));
    float3 gain = u.gain.rgb;
    if (u.grad.a > 0.0) {
        float2 p0 = float2(fuv.x * 2.0 - 1.0, 1.0 - fuv.y * 2.0);
        float t = dot(p0, u.gradGeom.xy);
        float w = smoothstep(-u.gradGeom.z, u.gradGeom.z, t - 0.05) * u.grad.a;
        gain *= mix(float3(1.0), u.grad.rgb, w);
    }
    return float4(min(acc * vig * gain, float3(64.0)), 1.0);
}

// ───────────── RIDUZIONE E SFOCATURA ─────────────
struct DownU {
    float4 p;   // x = soglia (< 0: nessuna), y = scala (1 / fotogrammi accumulati)
};

fragment float4 fs_down(VOut in [[stage_in]],
                        texture2d<float> tex [[texture(0)]],
                        sampler s [[sampler(0)]],
                        constant DownU &u [[buffer(0)]]) {
    float3 c = tex.sample(s, in.uv).rgb * u.p.y;
    if (u.p.x >= 0.0) c = max(c - u.p.x, float3(0.0));
    return float4(c, 1.0);
}

struct BlurU {
    float4 p;   // xy = direzione × passo in uv, z = sigma in campioni
};

fragment float4 fs_blur(VOut in [[stage_in]],
                        texture2d<float> tex [[texture(0)]],
                        sampler s [[sampler(0)]],
                        constant BlurU &u [[buffer(0)]]) {
    float3 acc = float3(0.0);
    float ws = 0.0;
    for (int i = -4; i <= 4; i++) {
        float x = float(i);
        float w = exp(-x * x / (2.0 * u.p.z * u.p.z));
        acc += tex.sample(s, in.uv + u.p.xy * x, level(0.0)).rgb * w;
        ws += w;
    }
    return float4(acc / ws, 1.0);
}

// ───────────── CROSS SCREEN ─────────────
// Filtro a stella: ogni alta luce si allunga in raggi sottili lungo le incisioni del vetro.
struct StarU {
    float4 p;   // x = soglia, y = lunghezza (frazione del lato lungo), z = numero di direzioni, w = angolo
    float4 q;   // xy = lato lungo / (larghezza, altezza), z = livello mip della scena, w = guadagno
};

fragment float4 fs_star(VOut in [[stage_in]],
                        texture2d<float> scene [[texture(0)]],
                        sampler s [[sampler(0)]],
                        constant StarU &u [[buffer(0)]]) {
    int dirs = int(u.p.z);
    float3 acc = float3(0.0);
    for (int d = 0; d < dirs; d++) {
        float a = u.p.w + float(d) * 3.14159265 / float(dirs);
        float2 dir = float2(cos(a), sin(a)) * u.q.xy * u.p.y;
        for (int i = 1; i <= 56; i++) {
            float t = float(i) / 56.0;
            float w = exp(-t * 4.5);
            float3 c1 = scene.sample(s, in.uv + dir * t, level(u.q.z)).rgb;
            float3 c2 = scene.sample(s, in.uv - dir * t, level(u.q.z)).rgb;
            // solo le luci vere (sorgenti, riflessi speculari) accendono un raggio
            float k1 = smoothstep(u.p.x, u.p.x + 0.55, max(c1.r, max(c1.g, c1.b)));
            float k2 = smoothstep(u.p.x, u.p.x + 0.55, max(c2.r, max(c2.g, c2.b)));
            acc += (c1 * k1 + c2 * k2) * w;
        }
    }
    acc *= u.q.w / 56.0;
    acc = mix(float3(dot(acc, float3(0.3333))), acc, 0.6);
    return float4(acc / (1.0 + 0.3 * acc), 1.0);
}

// ───────────── PELLICOLA ─────────────
// Diffusione, alone, infiltrazioni di luce, sensibilità spettrale, latitudine, grana, LUT.
struct FilmU {
    float4 mix;        // diffusione, velatura, scala della scena, 1 = mirino ottico (nessuna pellicola)
    float4 halo;       // rgb = colore dell'alone, a = intensità
    float4 pre0;       // matrice di sensibilità, riga 1
    float4 pre1;
    float4 pre2;
    float4 latUnder;
    float4 latOver;
    float4 grain;      // ampiezza, passo in pixel, cromaticità, peso della grana grossa
    float4 seed;
    float4 misc;       // x = normalizzazione di stampa (stop), y = stop a fondo scala delle mascherature (0 = nessuna)
    float4 leakA0;     // origine xy, direzione xy
    float4 leakB0;     // profondità, larghezza, intensità, calore
    float4 leakA1;
    float4 leakB1;
    float4 star;       // x = intensità dei raggi del cross screen
    float4 win;        // ristampa: la parte del fotogramma che si stampa (xy = centro, zw = lati)
};

static inline float3 hn3(float3 t) {
    return t / pow(1.0 + t * t * t, float3(1.0 / 3.0));
}

static inline float3 toSRGB(float3 c) {
    c = saturate(c);
    return mix(c * 12.92, 1.055 * pow(c, float3(1.0 / 2.4)) - 0.055, step(float3(0.0031308), c));
}

static inline float3 leak(float2 uv, float4 a, float4 b, float4 seed) {
    if (b.z <= 0.0) return float3(0.0);
    float2 d = uv - a.xy;
    float along = max(dot(d, a.zw), 0.0);
    float across = dot(d, float2(-a.w, a.z));
    float wob = 1.0 + 0.35 * sin(across * 23.0 + seed.z * 40.0) * sin(along * 9.0 + seed.w * 17.0);
    float fall = exp(-along / (b.x * wob)) * exp(-across * across / (2.0 * b.y * b.y));
    float3 hot = mix(float3(1.0, 0.16, 0.02), float3(1.0, 0.72, 0.22), saturate(fall * b.w));
    return hot * fall * b.z;
}

fragment float4 fs_film(VOut in [[stage_in]],
                        texture2d<float> scene [[texture(0)]],
                        texture2d<float> softTex [[texture(1)]],
                        texture2d<float> haloTex [[texture(2)]],
                        texture3d<float> lut [[texture(3)]],
                        texture2d<float> grainTex [[texture(4)]],
                        texture2d<float> starTex [[texture(5)]],
                        texture2d<float> maskTex [[texture(6)]],
                        sampler sLin [[sampler(0)]],
                        sampler sRep [[sampler(1)]],
                        constant FilmU &u [[buffer(0)]]) {
    float3 s = scene.sample(sLin, in.uv, level(0.0)).rgb * u.mix.z;
    float3 soft = softTex.sample(sLin, in.uv, level(0.0)).rgb;
    s = mix(s, soft, u.mix.x);
    s += softTex.sample(sLin, float2(0.5), level(16.0)).rgb * u.mix.y;
    if (u.star.x > 0.0) s += starTex.sample(sLin, in.uv).rgb * u.star.x;

    if (u.mix.w > 0.5) {
        float w = 0.75 * dot(s, float3(0.2126, 0.7152, 0.0722)) + 0.25 * max(s.r, max(s.g, s.b));
        return float4(toSRGB(s * (1.02 / (1.0 + 0.72 * w))), 1.0);
    }

    float3 halo = haloTex.sample(sLin, in.uv).rgb;
    s += u.halo.rgb * dot(halo, float3(0.45, 0.45, 0.10)) * u.halo.a;
    // infiltrazioni e mascherature stanno sul fotogramma intero, anche quando se ne stampa una parte
    float2 fuv = u.win.xy + (in.uv - 0.5) * u.win.zw;
    s += leak(fuv, u.leakA0, u.leakB0, u.seed) + leak(fuv, u.leakA1, u.leakB1, u.seed);

    float3 e = float3(dot(u.pre0.rgb, s), dot(u.pre1.rgb, s), dot(u.pre2.rgb, s));
    e = max(e, float3(1e-6));
    float3 x = log2(e / 0.18);

    // latitudine: oltre questi limiti il negativo non registra più differenze
    float3 lo = u.latOver.rgb, lu = u.latUnder.rgb;
    x = lo * hn3(max(x, float3(0.0)) / lo) - lu * hn3(max(-x, float3(0.0)) / lu);

    // grana: rumore nel dominio della densità, a due scale
    float2 gp = in.pos.xy / (512.0 * u.grain.y);
    float4 g1 = grainTex.sample(sRep, gp + u.seed.xy) - 0.5;
    float4 g2 = grainTex.sample(sRep, gp * 0.37 + u.seed.yx + 0.31) - 0.5;
    float3 fine = mix(float3(g1.a), g1.rgb, u.grain.z);
    float3 coarse = mix(float3(g2.a), g2.rgb, u.grain.z * 0.7);
    x += (fine + coarse * u.grain.w) * u.grain.x;

    x -= u.misc.x;
    // mascherature e bruciature: la luce data in più o in meno al foglio, zona per zona (128 = niente)
    if (u.misc.y > 0.0) x += (maskTex.sample(sLin, fuv).r * 255.0 - 128.0) / 127.0 * u.misc.y;
    float3 t = saturate((x - (\(lutMin))) / \(lutRange));
    float3 col = lut.sample(sLin, t * \(lutScale) + \(lutBias)).rgb;
    return float4(col, 1.0);
}
"""
    }
}
