const fallbackDevelopmentApiUrl = "http://127.0.0.1:3000"

function resolveApiBaseUrl() {
  const candidate = process.env.EXPO_PUBLIC_API_URL?.trim() || fallbackDevelopmentApiUrl
  let parsed: URL
  try {
    parsed = new URL(candidate)
  } catch {
    throw new Error("EXPO_PUBLIC_API_URL phải là URL HTTP(S) hợp lệ")
  }
  if (!["http:", "https:"].includes(parsed.protocol)) {
    throw new Error("EXPO_PUBLIC_API_URL phải dùng HTTP hoặc HTTPS")
  }
  if (parsed.username || parsed.password || parsed.pathname !== "/" || parsed.search || parsed.hash) {
    throw new Error("EXPO_PUBLIC_API_URL phải là origin không có thông tin đăng nhập, path, query hoặc fragment")
  }
  if (!__DEV__ && parsed.protocol !== "https:") {
    throw new Error("Bản dựng không phát triển yêu cầu API HTTPS")
  }
  return parsed.toString().replace(/\/$/, "")
}

const environment = {
  apiBaseUrl: resolveApiBaseUrl(),
  organizationId: process.env.EXPO_PUBLIC_ORGANIZATION_ID?.trim() ?? "",
  isDevelopment: __DEV__,
} as const

export { environment, resolveApiBaseUrl }
