import { PlatformRootApp } from "@/app/platform-root-app"
import { PublicApp } from "@/app/public-app"

function App() {
  return window.location.pathname.startsWith("/platform") ? <PlatformRootApp /> : <PublicApp />
}

export default App
