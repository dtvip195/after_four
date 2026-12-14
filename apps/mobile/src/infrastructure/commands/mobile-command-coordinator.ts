import { CommandCoordinator } from "@/infrastructure/commands/command-coordinator"
import { SQLiteCommandIntentStore } from "@/infrastructure/commands/sqlite-command-intent-store"

const mobileCommandCoordinator = new CommandCoordinator(new SQLiteCommandIntentStore())

export { mobileCommandCoordinator }
