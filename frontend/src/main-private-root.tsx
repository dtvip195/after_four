import { StrictMode } from "react"
import { createRoot } from "react-dom/client"
import { BrowserRouter } from "react-router"

import { PlatformRootApp } from "@/app/platform-root-app"
import { TooltipProvider } from "@/components/ui/tooltip"
import { PlatformAuthProvider } from "@/features/platform-admin/platform-auth-provider"
import "@/styles/globals.css"

createRoot(document.getElementById("root")!).render(
  <StrictMode>
    <BrowserRouter>
      <PlatformAuthProvider>
        <TooltipProvider>
          <PlatformRootApp />
        </TooltipProvider>
      </PlatformAuthProvider>
    </BrowserRouter>
  </StrictMode>,
)
