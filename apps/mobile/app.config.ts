import type { ConfigContext, ExpoConfig } from "expo/config"

function requiredEnvironment(name: string) {
  const value = process.env[name]?.trim()
  if (!value) throw new Error(`${name} must be confirmed before a production build`)
  return value
}

function requireNonDevelopmentApiUrl() {
  const value = requiredEnvironment("EXPO_PUBLIC_API_URL")
  let parsed: URL
  try {
    parsed = new URL(value)
  } catch {
    throw new Error("EXPO_PUBLIC_API_URL must be a valid HTTPS URL outside development")
  }
  if (parsed.protocol !== "https:") {
    throw new Error("EXPO_PUBLIC_API_URL must use HTTPS outside development")
  }
  if (parsed.username || parsed.password || parsed.pathname !== "/" || parsed.search || parsed.hash) {
    throw new Error("EXPO_PUBLIC_API_URL must be an HTTPS origin without credentials, path, query, or fragment")
  }
}

export default ({ config }: ConfigContext): ExpoConfig => {
  const buildVariant = process.env.APP_VARIANT ?? "development"
  const production = buildVariant === "production"
  const plugins = [...(config.plugins ?? []), "expo-sqlite"]
  if (buildVariant !== "development") requireNonDevelopmentApiUrl()
  if (!production) {
    return {
      ...config,
      name: "AFTER FOUR POS",
      slug: "after-four-pos-development",
      extra: { ...config.extra, buildVariant },
      plugins,
    }
  }

  return {
    ...config,
    name: "AFTER FOUR POS",
    slug: requiredEnvironment("AFTER_FOUR_EXPO_SLUG"),
    scheme: requiredEnvironment("AFTER_FOUR_URL_SCHEME"),
    ios: {
      ...config.ios,
      supportsTablet: true,
      requireFullScreen: false,
      bundleIdentifier: requiredEnvironment("AFTER_FOUR_IOS_BUNDLE_IDENTIFIER"),
    },
    android: {
      ...config.android,
      package: requiredEnvironment("AFTER_FOUR_ANDROID_PACKAGE"),
    },
    extra: { ...config.extra, buildVariant: "production" },
    plugins,
  }
}
