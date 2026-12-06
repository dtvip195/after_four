import { StrictMode } from "react"
import { createRoot } from "react-dom/client"
import { BrowserRouter } from "react-router"

import App from "./App.tsx"
import { TooltipProvider } from "@/components/ui/tooltip"
import { AuthProvider } from "@/features/auth/auth-provider"
import { PlatformAuthProvider } from "@/features/platform-admin/platform-auth-provider"
import { OwnerAuthProvider } from "@/features/owner-admin/owner-auth-provider"
import "@/styles/globals.css"

createRoot(document.getElementById("root")!).render(
  <StrictMode>
    <BrowserRouter>
      <AuthProvider>
        <PlatformAuthProvider>
          <OwnerAuthProvider>
            <TooltipProvider>
              <App />
            </TooltipProvider>
          </OwnerAuthProvider>
        </PlatformAuthProvider>
      </AuthProvider>
    </BrowserRouter>
  </StrictMode>,
)
