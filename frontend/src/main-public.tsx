import { StrictMode } from "react"
import { createRoot } from "react-dom/client"
import { BrowserRouter } from "react-router"

import { PublicApp } from "@/app/public-app"
import { TooltipProvider } from "@/components/ui/tooltip"
import { AuthProvider } from "@/features/auth/auth-provider"
import { OwnerAuthProvider } from "@/features/owner-admin/owner-auth-provider"
import "@/styles/globals.css"

createRoot(document.getElementById("root")!).render(
  <StrictMode>
    <BrowserRouter>
      <AuthProvider>
        <OwnerAuthProvider>
          <TooltipProvider>
            <PublicApp />
          </TooltipProvider>
        </OwnerAuthProvider>
      </AuthProvider>
    </BrowserRouter>
  </StrictMode>,
)
