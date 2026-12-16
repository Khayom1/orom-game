// J4-014 • pure data model shared by the preview and its regression suite.
export const SCALES = Object.freeze([100, 125, 150, 200]);
export const WIDTHS = Object.freeze([0, 320, 360, 800, 1080]);
export const PALETTES = Object.freeze({
  paper: Object.freeze({ fg: '#17312e', bg: '#fffdf6', action: '#145340', onAction: '#ffffff' }),
  night: Object.freeze({ fg: '#f4f7f3', bg: '#172b2c', action: '#b4efd9', onAction: '#13312a' }),
  strong: Object.freeze({ fg: '#ffffff', bg: '#000000', action: '#ffdd66', onAction: '#000000' })
});
export const DEFAULTS = Object.freeze({
  scale: 100, palette: 'paper', spacious: false, captions: true, largeTargets: false
});
function valid(key, value) {
  if (key === 'scale') return SCALES.includes(value);
  if (key === 'palette') return typeof value === 'string' && Object.hasOwn(PALETTES, value);
  return Object.hasOwn(DEFAULTS, key) && typeof value === 'boolean';
}
export function initial() {
  return { applied: DEFAULTS, draft: DEFAULTS, width: 0 };
}
export function dirty(state) {
  return Object.keys(DEFAULTS).some(k => state.draft[k] !== state.applied[k]);
}
export function change(state, event, key, value) {
  switch (event) {
    case 'edit':
      if (typeof key !== 'string' || !valid(key, value) || state.draft[key] === value) return state;
      return { ...state, draft: Object.freeze({ ...state.draft, [key]: value }) };
    case 'width':
      return WIDTHS.includes(value) ? { ...state, width: value } : state;
    case 'apply':
      return { ...state, applied: state.draft };
    case 'undo':
      return { ...state, draft: state.applied };
    case 'defaults':
      return { ...state, draft: DEFAULTS };
    default: return state;
  }
}
function luminance(hex) {
  if (typeof hex !== 'string' || !/^#[a-fA-F0-9]{6}$/.test(hex)) throw TypeError('Expected #RRGGBB');
  const [r,g,b] = hex.slice(1).match(/../g).map(x => {
    const c = parseInt(x, 16) / 255;
    return c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4;
  });
  return r * 0.2126 + g * 0.7152 + b * 0.0722;
}
export function contrast(a, b) {
  const x = luminance(a), y = luminance(b);
  return (Math.max(x, y) + 0.05) / (Math.min(x, y) + 0.05);
}
export function metrics(draft) {
  const { fg, bg, action, onAction } = PALETTES[draft.palette];
  return {
    text: contrast(fg, bg), action: contrast(onAction, action),
    lineHeight: draft.spacious ? 1.85 : 1.55,
    touchHeight: draft.largeTargets ? 64 : 48
  };
}
// 0 = fluid, other values cap the preview. Never simulate extra space by
// scaling the screenshot or letting the client overflow its allotted width.
export function widthFor(requested, available) {
  if (!WIDTHS.includes(requested) || !Number.isFinite(available) || available < 0) {
    throw RangeError('Invalid preview width');
  }
  return Math.min(requested || available, available);
}
