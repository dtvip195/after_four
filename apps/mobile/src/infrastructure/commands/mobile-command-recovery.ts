import { CommandRecoveryService } from "@/features/command-recovery/application/command-recovery"
import { MobileCommandReconciliationApi } from "@/infrastructure/commands/mobile-command-reconciliation-api"
import { mobileCommandJournal } from "@/infrastructure/commands/mobile-command-coordinator"

const mobileCommandRecovery = new CommandRecoveryService(
  mobileCommandJournal,
  new MobileCommandReconciliationApi(),
)

export { mobileCommandRecovery }
