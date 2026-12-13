class WebauthnBrowserError extends Error {
  readonly code = "webauthn_cancelled"

  constructor(message: string) {
    super(message)
    this.name = "WebauthnBrowserError"
  }
}

function credentialJson(credential: PublicKeyCredential) {
  return (credential as PublicKeyCredential & { toJSON: () => unknown }).toJSON()
}

async function getAssertion(publicKeyJson: unknown) {
  const statics = PublicKeyCredential as typeof PublicKeyCredential & {
    parseRequestOptionsFromJSON: (
      options: PublicKeyCredentialRequestOptionsJSON
    ) => PublicKeyCredentialRequestOptions
  }
  const publicKey = statics.parseRequestOptionsFromJSON(
    publicKeyJson as PublicKeyCredentialRequestOptionsJSON
  )
  const credential = await navigator.credentials.get({ publicKey })
  if (!(credential instanceof PublicKeyCredential)) {
    throw new WebauthnBrowserError("Security-key verification was cancelled.")
  }
  return credentialJson(credential)
}

async function createCredential(publicKeyJson: unknown) {
  const statics = PublicKeyCredential as typeof PublicKeyCredential & {
    parseCreationOptionsFromJSON: (
      options: PublicKeyCredentialCreationOptionsJSON
    ) => PublicKeyCredentialCreationOptions
  }
  const publicKey = statics.parseCreationOptionsFromJSON(
    publicKeyJson as PublicKeyCredentialCreationOptionsJSON
  )
  const credential = await navigator.credentials.create({ publicKey })
  if (!(credential instanceof PublicKeyCredential)) {
    throw new WebauthnBrowserError("Passkey registration was cancelled.")
  }
  const response = credential.response as AuthenticatorAttestationResponse
  return {
    credential: credentialJson(credential),
    transports: typeof response.getTransports === "function" ? response.getTransports() : [],
    authenticator_attachment: credential.authenticatorAttachment,
  }
}

export { createCredential, getAssertion, WebauthnBrowserError }
