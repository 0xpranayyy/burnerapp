// Where everything goes and how it moves. Units: 1 is the scene's width. `from` picks which edge y counts from.
// Motions: sway (around the anchor), bob, orbit (faces the way it swims), flutter (wanders and flaps).
const layer = (sprite, x, y, w, more = {}) => ({ sprite, x, y, w, from: 'bottom', anchor: [0.5, 1], ...more });
const top = { from: 'top', anchor: [0.5, 0] };
const sway = (deg, period, phase = 0) => ({ sway: { deg, period, phase } });

const drift = (dx, period, phase = 0) => ({ bob: { dx, dy: 0.004, period, phase } });
const sun = (name, x, y, w) => layer(name, x, y, w, { from: 'top', anchor: [0.5, 0.5], breathe: { amount: 0.06, period: 9 } });
const cloud = (x, y, w, period, phase) => layer('cloud', x, y, w, { from: 'top', anchor: [0.5, 0.5], ...drift(0.05, period, phase) });
const ridge = (tone, y) => layer(`ridge_${tone}`, 0.5, y, 1.14, drift(0.01, 22));

export const themes = [
  {
    id: 'blossom', name: 'Blossom', sky: ['#ffd3df', '#ffdfe6', '#ffeeea', '#fff4e6'], ink: '#4a1f33', accent: '#d64f7f', isDark: false, textY: 0.56,
    layers: [
      sun('sun_rose', 0.24, 0.6, 1.25), ridge('rose', 0.02),
      layer('blossom_branch', 1.02, -0.03, 0.96, { from: 'top', anchor: [1, 0.1], ...sway(1.6, 7) }),
      layer('blossom_branch', -0.04, 0.02, 0.72, { anchor: [1, 0.1], rot: 14, flip: true, up: true, ...sway(1.8, 8, 1) }),
      layer('songbird', 0.4, 0.292, 0.2, { from: 'top', anchor: [0.45, 1], ...sway(3, 3.4) }),
    ],
    particles: [{ sprites: ['petal_pink'], kind: 'fall', count: 16, size: [0.024, 0.05], speed: 0.09 }],
  },
  {
    id: 'meadow', name: 'Meadow', sky: ['#a9d6f8', '#cfe9f7', '#f3f3df', '#ffeab8'], ink: '#23413a', accent: '#d9604c', isDark: false, textY: 0.34,
    layers: [
      sun('sun_pale', 0.82, 0.2, 1.1), cloud(0.24, 0.17, 0.34, 34, 0), cloud(0.86, 0.32, 0.26, 40, 2), ridge('sage', 0.2),
      layer('lavender', 0.1, -0.02, 0.17, sway(3, 5.4)), layer('lavender', 0.66, -0.06, 0.17, sway(3, 5, 2)), layer('cornflower', 0.47, -0.09, 0.19, sway(3, 4.6, 1)),
      layer('poppy_tall', 0.86, -0.05, 0.33, sway(2.6, 5.6, 1.5)), layer('daisy_pair', 0.26, -0.07, 0.31, sway(3, 4.8, 0.6)),
      layer('poppy_small', 0.04, -0.12, 0.25, sway(3, 5, 2.4)), layer('daisy_pair', 0.69, -0.2, 0.28, sway(3, 5.2, 3)),
      layer('cornflower', 0.98, -0.14, 0.19, sway(3, 4.4, 2)),
      layer('grass_tuft', 0.5, -0.03, 1.06, sway(0.8, 6)),
      layer('butterfly_blue', 0.24, 0.3, 0.12, { from: 'top', anchor: [0.5, 0.5], flutter: { dx: 0.13, dy: 0.06, period: 11, flap: 0.5, phase: 0 } }),
      layer('butterfly_gold', 0.8, 0.44, 0.1, { from: 'top', anchor: [0.5, 0.5], flutter: { dx: 0.12, dy: 0.08, period: 9, flap: 0.42, phase: 2 } }),
    ],
    particles: [{ sprites: ['pollen'], kind: 'rise', count: 12, size: [0.01, 0.022], speed: 0.03 }],
  },
  {
    id: 'koi', name: 'Koi', sky: ['#c4efe4', '#9bdcdf', '#7fcbd6', '#a9e2d6'], ink: '#0f3d4a', accent: '#e5603c', isDark: false, textY: 0.33,
    layers: [
      sun('sun_cool', 0.3, 0.26, 1.3), layer('shimmer', 0.36, 0.2, 0.8, { from: 'top', anchor: [0.5, 0.5], ...drift(0.04, 9) }), layer('shimmer', 0.64, 0.66, 0.7, { from: 'top', anchor: [0.5, 0.5], ...drift(0.04, 11, 2) }),
      layer('ripple', 0.72, 0.42, 0.44, { from: 'top', anchor: [0.5, 0.5], pulse: { period: 6, phase: 0 } }), layer('ripple', 0.24, 0.3, 0.36, { anchor: [0.5, 0.5], pulse: { period: 7, phase: 3 } }),
      ...[['koi_pearl', 0.52, 0.32, 0.3, 0.1, 26, 3.4, 0.26, -1], ['koi_gold', 0.46, 0.27, 0.42, 0.12, 32, 0.6, 0.29, 1], ['koi_red', 0.55, 0.26, 0.3, 0.11, 24, 2.2, 0.34, -1]].map(([k, x, y, rx, ry, period, phase, w, turn]) =>
        layer(`${k}_body`, x, y, w, { anchor: [0.62, 0.5], orbit: { rx, ry, period, phase, turn }, tail: { sprite: `${k}_tail`, at: [0.06, 0.5], w: 0.43, anchor: [0.97, 0.5], deg: 20, period: 1.15 } })),
      layer('lilypad', 0.05, 0.1, 0.36, { anchor: [0.5, 0.5], ...sway(5, 9) }), layer('lilypad_small', 0.27, 0.0, 0.21, { anchor: [0.5, 0.5], ...sway(7, 8, 1) }),
      layer('lilypad', 0.95, 0.06, 0.38, { anchor: [0.5, 0.5], rot: 150, ...sway(5, 10, 2) }), layer('lotus', 0.92, 0.04, 0.34, sway(2, 6)),
      layer('lilypad_small', 0.98, 0.2, 0.2, { from: 'top', anchor: [0.5, 0.5], ...sway(8, 9, 3) }), layer('lilypad', 0.01, 0.16, 0.24, { from: 'top', anchor: [0.5, 0.5], rot: 80, ...sway(6, 11, 1) }),
    ],
    particles: [{ sprites: ['pollen'], kind: 'twinkle', count: 14, size: [0.008, 0.018], speed: 0.4 }],
  },
  {
    id: 'grove', name: 'Grove', sky: ['#ffd2bb', '#ffe4cb', '#f8efd9', '#cfe5d3'], ink: '#28443b', accent: '#c96a5c', isDark: false, textY: 0.29,
    layers: [
      sun('sun_warm', 0.34, 0.38, 1.1), cloud(0.78, 0.16, 0.28, 38, 1), ridge('mint', 0.3),
      layer('hills_far', 0.5, 0.24, 1.1, { bob: { dx: 0.008, dy: 0, period: 16, phase: 0 } }), layer('tree_honey', 0.62, 0.29, 0.2, sway(1, 6)), layer('tree_sage', 0.4, 0.29, 0.17, sway(1, 7, 1)), layer('hills_near', 0.5, -0.02, 1.06),
      layer('tree_sage', 0.93, 0.2, 0.34, sway(1.2, 6.5, 2)), layer('birch', 0.07, 0.15, 0.24, sway(1.4, 6, 1)), layer('tree_rose', 0.76, 0.12, 0.42, sway(1.3, 7)), layer('birch', 0.22, 0.12, 0.19, sway(1.5, 5.6, 3)),
      layer('deer', 0.46, 0.1, 0.24, { bob: { dx: 0, dy: 0.003, period: 4, phase: 0 } }),
    ],
    particles: [{ sprites: ['leaf_drift'], kind: 'fall', count: 9, size: [0.024, 0.04], speed: 0.06 }],
  },
  {
    id: 'foxglove', name: 'Foxglove', sky: ['#ffd0a8', '#ffc4bd', '#f4c3dc', '#cbbcf0'], ink: '#472443', accent: '#d2643a', isDark: false, textY: 0.34,
    layers: [
      sun('sun_warm', 0.5, 0.56, 1.2), ridge('lilac', 0.14),
      layer('fern', 0.02, 0.02, 0.52, sway(1.6, 6)), layer('fern', 0.98, 0.0, 0.52, { flip: true, ...sway(1.6, 6.6, 2) }),
      layer('foxglove', 0.87, 0.0, 0.25, sway(2, 5.4)), layer('foxglove', 0.13, -0.04, 0.23, sway(2, 5, 2)), layer('foxglove', 1.0, -0.14, 0.23, sway(2.2, 4.8, 1)),
      layer('fox', 0.52, 0.02, 0.56, { anchor: [0.5, 1], breathe: { amount: 0.016, period: 4.6 } }), layer('mushrooms', 0.21, -0.01, 0.2),
    ],
    particles: [{ sprites: ['glow'], kind: 'rise', count: 12, size: [0.03, 0.07], speed: 0.03 }],
  },
  {
    id: 'tulip', name: 'Tulip', sky: ['#c5c4fa', '#e2d0f8', '#fbdbe8', '#ffeccb'], ink: '#3a2a5c', accent: '#d85f8c', isDark: false, textY: 0.36,
    layers: [
      sun('sun_rose', 0.2, 0.3, 1.1), cloud(0.2, 0.2, 0.3, 36, 0), cloud(0.84, 0.13, 0.22, 42, 2), ridge('lilac', 0.2),
      layer('tulip_lilac', 0.08, -0.05, 0.22, sway(2.4, 5)), layer('tulip_butter', 0.23, -0.02, 0.21, sway(2.6, 5.4, 1)), layer('tulip_pink', 0.8, -0.03, 0.24, sway(2.4, 5.2, 2)), layer('tulip_lilac', 0.95, 0.0, 0.22, sway(2.4, 4.8, 3)),
      layer('bunny_ear', 0.427, 0.243, 0.066, { rot: -11, ...sway(5, 3.1) }), layer('bunny_ear', 0.482, 0.243, 0.066, { rot: 9, ...sway(6, 2.6, 1.2) }),
      layer('bunny', 0.5, 0.0, 0.29, { breathe: { amount: 0.012, period: 3.2 } }),
      layer('tulip_coral', 0.0, -0.15, 0.22, sway(2.8, 4.6, 2)), layer('tulip_coral', 0.7, -0.14, 0.2, sway(2.8, 5, 1)), layer('tulip_butter', 0.9, -0.17, 0.21, sway(2.6, 5.4, 4)), layer('tulip_pink', 0.32, -0.24, 0.2, sway(2.6, 5.1, 3)),
      layer('grass_tuft', 0.5, -0.12, 1.06, sway(0.7, 6)),
      layer('butterfly_gold', 0.72, 0.34, 0.09, { from: 'top', anchor: [0.5, 0.5], flutter: { dx: 0.14, dy: 0.07, period: 10, flap: 0.44, phase: 1 } }),
    ],
    particles: [{ sprites: ['pollen'], kind: 'rise', count: 10, size: [0.01, 0.02], speed: 0.03 }],
  },
  {
    id: 'moonflower', name: 'Moonflower', sky: ['#2f2d68', '#4f4a92', '#8a72bb', '#d6a5c4'], ink: '#ffffff', accent: '#ffe0a8', isDark: true, textY: 0.33,
    layers: [
      sun('sun_moon', 0.52, 0.2, 1.25), ridge('plum', 0.06),
      layer('moon', 0.52, 0.06, 0.26, { from: 'top', anchor: [0.5, 0], bob: { dx: 0, dy: 0.006, period: 8, phase: 0 } }),
      layer('bough', 1.03, 0.36, 0.5, { anchor: [1, 0.4], ...sway(1, 7) }), layer('owl', 0.82, 0.355, 0.19, { anchor: [0.5, 0.98], breathe: { amount: 0.014, period: 3.8 } }),
      layer('moonflower_vine', -0.06, -0.14, 0.5, { anchor: [0, 1], ...sway(1.4, 7, 1) }), layer('moonflower_vine', 1.04, -0.16, 0.42, { anchor: [0, 1], flip: true, ...sway(1.4, 6.4) }),
      layer('moth', 0.46, 0.72, 0.1, { from: 'top', anchor: [0.5, 0.5], flutter: { dx: 0.15, dy: 0.07, period: 12, flap: 0.36, phase: 0 } }),
    ],
    particles: [{ sprites: ['star'], kind: 'twinkle', count: 22, size: [0.012, 0.03], speed: 0.35 }, { sprites: ['glow'], kind: 'rise', count: 7, size: [0.03, 0.05], speed: 0.02 }],
  },
  {
    id: 'wisteria', name: 'Wisteria', sky: ['#ddcfff', '#e3dcfd', '#dce9f7', '#d6f0e4'], ink: '#35285e', accent: '#7f58cf', isDark: false, textY: 0.47,
    layers: [
      sun('sun_cool', 0.52, 0.46, 1.15), ridge('mint', 0.08),
      layer('wisteria_mid', 0.3, 0.0, 0.13, { ...top, ...sway(2.6, 5.2, 1) }), layer('wisteria_pink', 0.72, 0.0, 0.13, { ...top, ...sway(2.8, 5, 3) }), layer('wisteria_long', 0.88, 0.05, 0.2, { ...top, ...sway(2.2, 6.2, 2) }),
      layer('wisteria_long', 0.08, 0.05, 0.2, { ...top, ...sway(2.2, 6, 0) }), layer('wisteria_pink', 0.2, 0.0, 0.13, { ...top, ...sway(3, 4.6, 2) }), layer('wisteria_mid', 0.99, 0.05, 0.17, { ...top, ...sway(2.6, 5.4, 4) }),
      layer('wisteria_canopy', 0.5, -0.05, 1.06, { ...top, ...sway(0.5, 8) }),
      layer('hummingbird_wing', 0.48, 0.23, 0.12, { anchor: [0.92, 0.97], rot: 36, buzz: { deg: 26, period: 0.17 }, bob: { dx: 0.03, dy: 0.018, period: 5, phase: 0 } }),
      layer('hummingbird_body', 0.48, 0.23, 0.22, { anchor: [0.46, 0.4], rot: 16, bob: { dx: 0.03, dy: 0.018, period: 5, phase: 0 } }),
      layer('daisy_pair', 0.14, -0.2, 0.28, sway(3, 5)), layer('lavender', 0.86, -0.12, 0.19, sway(3, 5.4, 1)), layer('grass_tuft', 0.5, -0.12, 1.06, sway(0.7, 6)),
    ],
    particles: [{ sprites: ['petal_lilac'], kind: 'fall', count: 13, size: [0.02, 0.038], speed: 0.07 }],
  },
];
