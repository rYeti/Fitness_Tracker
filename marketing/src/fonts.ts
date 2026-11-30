import { continueRender, delayRender, staticFile } from 'remotion';

// The app's own fonts, self-hosted from fittnes_tracker/assets/fonts. Rendering waits
// for them, or the first frames would be drawn in a fallback face.
const faces: [string, string, string][] = [
  ['Montserrat', 'Montserrat-Bold.ttf', '700'],
  ['Montserrat', 'Montserrat-SemiBold.ttf', '600'],
  ['Exo 2', 'Exo2-Medium.ttf', '500'],
  ['Exo 2', 'Exo2-SemiBold.ttf', '600'],
  ['Exo 2', 'Exo2-Bold.ttf', '700'],
  ['Anton', 'Anton-Regular.woff2', '400'], // the reels' condensed headline face (OFL, via @fontsource/anton 5.2.7)
  ['Inter', 'Inter-Medium.otf', '500'], // the info reels: the face of a phone's notes and captions (OFL, rsms.me/inter)
  ['Inter', 'Inter-SemiBold.otf', '600'],
  ['Inter', 'Inter-Bold.otf', '700'],
  ['Inter', 'Inter-ExtraBold.otf', '800'],
];

if (typeof document !== 'undefined') {
  const handle = delayRender('Loading fonts');
  Promise.all(
    faces.map(([family, file, weight]) => {
      const face = new FontFace(family, `url(${staticFile(`fonts/${file}`)})`, { weight });
      document.fonts.add(face);
      return face.load();
    }),
  ).then(() => continueRender(handle), (e) => { console.error(e); continueRender(handle); });
}
