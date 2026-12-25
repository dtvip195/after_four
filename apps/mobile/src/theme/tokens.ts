const colors = {
  background: "#f2f7fc",
  foreground: "#13233a",
  card: "#ffffff",
  primary: "#0b66c3",
  primaryForeground: "#ffffff",
  secondary: "#dbeafe",
  secondaryForeground: "#123b73",
  muted: "#e8eff7",
  mutedForeground: "#52647a",
  accent: "#e7f0fc",
  accentForeground: "#064a98",
  destructive: "#b42318",
  destructiveForeground: "#ffffff",
  border: "#c8d5e3",
  input: "#73869b",
  ring: "#0b66c3",
  overlay: "rgba(9, 44, 85, 0.42)",
  success: "#e3f0e8",
  successForeground: "#24543e",
  warning: "#fff4d6",
  warningForeground: "#8a5a00",
  error: "#f8e2df",
  errorForeground: "#812e29",
  information: "#e0edf3",
  informationForeground: "#274f65",
} as const

const spacing = {
  xxs: 4,
  xs: 8,
  sm: 12,
  md: 16,
  lg: 24,
  xl: 32,
  xxl: 48,
} as const

const radius = {
  control: 8,
  card: 12,
  overlay: 16,
  pill: 999,
} as const

const typography = {
  meta: { fontSize: 12, lineHeight: 16 },
  label: { fontSize: 14, lineHeight: 20 },
  body: { fontSize: 16, lineHeight: 24 },
  section: { fontSize: 18, lineHeight: 26 },
  page: { fontSize: 24, lineHeight: 32 },
  display: { fontSize: 32, lineHeight: 40 },
} as const

const layout = {
  target: 44,
  touch: 48,
  quantityControlMinWidth: 132,
  quantityControlButtonSize: 36,
  iconOnlyAddButtonSize: 28,
  contentMaxWidth: 1440,
  twoPaneBreakpoint: 760,
  wideBreakpoint: 1080,
} as const

export { colors, layout, radius, spacing, typography }
