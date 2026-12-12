// Terminal-cell geometry, independent of the selected font's bearings/baseline.
const shapes=new Map([
  ['\ue0b0',{path:'M0 0L10 10L0 20Z'}],
  ['\ue0b2',{path:'M10 0L0 10L10 20Z'}],
  ['\ue0b4',{path:'M0 0A10 10 0 0 1 0 20Z'}],
  ['\ue0b6',{path:'M10 0A10 10 0 0 0 10 20Z'}],
  ['\ue0d6',{path:'M0 0H10V20H0ZM10 0V20L0 10Z',fillRule:'evenodd'}],
  ['\ue0d7',{path:'M0 0H10V20H0ZM0 0V20L10 10Z',fillRule:'evenodd'}]
]);
export function powerlineShape(glyph){return shapes.get(glyph);}
