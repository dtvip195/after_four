const colors = {
  background: "#f7f3ec",
  foreground: "#25211e",
  card: "#fffdf9",
  primary: "#5b3a29",
  primaryForeground: "#fffdf9",
  secondary: "#e7d9c7",
  secondaryForeground: "#352b25",
  muted: "#efe8de",
  mutedForeground: "#665d55",
  accent: "#f1e0d5",
  accentForeground: "#5b3a29",
  destructive: "#a33a32",
  destructiveForeground: "#fffdf9",
  border: "#d4c8ba",
  input: "#89796e",
  ring: "#7a4a32",
  overlay: "rgba(37, 33, 30, 0.42)",
  success: "#e3f0e8",
  successForeground: "#24543e",
  warning: "#faedd1",
  warningForeground: "#6f4708",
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
  contentMaxWidth: 1440,
  twoPaneBreakpoint: 760,
  wideBreakpoint: 1080,
} as const

export { colors, layout, radius, spacing, typography }
