# AFTER FOUR POS mobile

**Document status:** ACTIVE

The single Expo/React Native client for Android phones/tablets and iPhone/iPad. Rails remains authoritative for identity, Branch scope, Catalog, Orders, Payment, Cash, Preparation, Customer/Loyalty, Inventory and Print Jobs.

## Requirements

- Node 24
- npm
- a reachable disposable AFTER FOUR backend
- an Expo development build (Expo Go is not the acceptance runtime)

```bash
cp .env.example .env
npm install
npm run typecheck
npm run lint
npm test
npx expo config --type public
```

Create/install a CNG development build with the official Expo agent when a simulator/emulator is available:

```bash
npx @expo/agent-cli dev --ios --detach --wait-ready
npx @expo/agent-cli dev --android --detach --wait-ready
```

Do not commit generated `ios/` or `android/` directories, credentials or `.env` files. Do not use Production data for development.

## Environment

- iOS Simulator API: usually `http://127.0.0.1:3000`
- Android Emulator API: usually `http://10.0.2.2:3000`
- physical devices: an approved reachable HTTPS development origin
- optional `EXPO_PUBLIC_ORGANIZATION_ID`: public convenience identifier, never a credential

Production configuration fails closed until the Owner confirms the app slug, URL scheme and platform identifiers. See `.env.example`.

## Architecture

- `src/app`: thin Expo Router routes
- `src/features`: feature-local presentation plus command-recovery Application policy/use cases
- `src/infrastructure`: Bearer API, strict decoders, SecureStore, SQLite journal and Rails reconciliation gateway
- `src/components`: reusable native UI
- `src/theme`: AFTER FOUR native tokens
- `e2e`: prepared Maestro flow for a controlled backend

Key documents:

- [Mobile architecture](../../docs/architecture/after_four_mobile_architecture.md)
- [API and security contract](../../docs/architecture/after_four_mobile_api_and_security.md)
- [Feature parity](../../docs/architecture/after_four_mobile_feature_parity.md)
- [Hardware/offline policy](../../docs/architecture/after_four_mobile_hardware_and_offline.md)
- [Durable command recovery](../../docs/architecture/after_four_mobile_command_recovery.md)
- [Development/release/acceptance](../../docs/development/after_four_mobile_development_release_and_acceptance.md)

## Security boundaries

- Staff opaque Sessions are stored only in SecureStore.
- A cold process validates any stored Session without renewing server idle evidence, then stays locked until password reauthentication.
- Idempotent mutation identity is written to app-private SQLite before dispatch and survives navigation/restart; raw payloads and credentials are not journaled.
- Production recovery runs only after Session and Branch scope, enumerates unresolved SQLite rows and asks Rails for authoritative receipt evidence.
- Unknown commands are never replayed automatically. Only an explicit exact retry within the still-mounted interaction reuses the retained key. After navigation/restart, the same operation and target stay blocked until recovery review and a one-time acknowledgement permits a separate new intention with a new key.
- Owner/Manager and sensitive actions remain blocked without the existing passkey assurance.
- Platform Root is not a mobile surface.
- No offline financial mutation queue exists.
- The system print dialog never proves physical output; interrupted `submitted_to_browser` jobs must be explicitly marked `unknown` before reprint.
- QR scanning accepts only exact Variant UUIDs because no retail barcode mapping exists.
