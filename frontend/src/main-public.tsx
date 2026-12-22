import { StrictMode } from "react"
import { createRoot } from "react-dom/client"
import { BrowserRouter } from "react-router"

import { PublicApp } from "@/app/public-app"
import { PublicPlaneApp } from "@/app/public-plane-app"
import { TooltipProvider } from "@/components/ui/tooltip"
import "@/styles/globals.css"

// Radix portals mount at document.body. Keep public/operational portals on the
// blue/white theme without changing the separate Platform Root entrypoint.
document.body.classList.add("public-theme")

createRoot(document.getElementById("root")!).render(
  <StrictMode>
    <BrowserRouter>
      <TooltipProvider>
        <PublicPlaneApp>
          <PublicApp />
        </PublicPlaneApp>
      </TooltipProvider>
    </BrowserRouter>
  </StrictMode>,
)
