require "json"
require "digest"
require "rotp"
require "securerandom"

abort "Platform Administration E2E support requires the test environment" unless Rails.env.test?

E2E_DEVICE_IDENTITY = ENV.fetch("AFTER_FOUR_E2E_DEVICE_IDENTITY", "after-four-platform-e2e-device")

case ARGV.fetch(0, "seed")
when "seed"
  if Identity::Infrastructure::Persistence::PlatformRootIdentityRecord.exists?
    abort "Platform Root already exists; use a fresh disposable E2E database"
  end

  result = PlatformRootIdentityComposition.authentication_use_case.call(
    operation: :issue_bootstrap,
    email: "root-e2e@example.test",
    display_name: "Platform Root E2E"
  )
  abort "Platform Root bootstrap seed failed" unless result.success?

  now = Time.current
  Identity::Infrastructure::Persistence::PlatformRootManagedDeviceRecord.find_or_initialize_by(
    identity_digest: Digest::SHA256.hexdigest(E2E_DEVICE_IDENTITY)
  ).tap do |device|
    device.assign_attributes(
      label: "Disposable Platform E2E device",
      platform: "other_managed",
      status: "active",
      registered_at: now,
      approved_at: now,
      registered_by_platform_root_identity_id: result.payload.fetch(:root_identity_id),
      approved_by_platform_root_identity_id: SecureRandom.uuid,
      approval_reason: "Disposable E2E fixture",
      revoked_at: nil,
      revocation_reason: nil
    )
    device.save!
  end

  puts "E2E_PLATFORM_FIXTURE=#{JSON.generate({
    bootstrap_token: result.payload.fetch(:bootstrap_token),
    device_identity: E2E_DEVICE_IDENTITY
  })}"
when "totp-code"
  input = JSON.parse($stdin.read)
  code = ROTP::TOTP.new(
    input.fetch("secret"),
    issuer: Identity::Infrastructure::Adapters::PinTotpPlatformRootAuthentication::TOTP_ISSUER,
    digits: 6,
    interval: 30
  ).now
  puts "E2E_TOTP=#{JSON.generate({ code: })}"
when "fresh-root-totp"
  root = Identity::Infrastructure::Persistence::PlatformRootIdentityRecord.find_by!(
    singleton_key: 1,
    status: "active"
  )
  # Focused specs prove replay protection. This test-only reset lets one browser
  # journey exercise several separate step-up commands without 30-second sleeps.
  root.update_columns(totp_last_consumed_step: nil, updated_at: Time.current)
  code = ROTP::TOTP.new(
    root.totp_secret,
    issuer: Identity::Infrastructure::Adapters::PinTotpPlatformRootAuthentication::TOTP_ISSUER,
    digits: 6,
    interval: 30
  ).now
  puts "E2E_TOTP=#{JSON.generate({ code: })}"
when "device-proof"
  input = JSON.parse($stdin.read)
  signing_key = ENV.fetch("PLATFORM_ROOT_INGRESS_SIGNING_KEY")
  method = input.fetch("method").to_s.upcase
  path = input.fetch("path").to_s
  device_identity = input.fetch("device_identity").to_s
  timestamp = Time.now.to_i
  nonce = SecureRandom.urlsafe_base64(18)
  proof = Identity::Infrastructure::Security::PlatformRootManagedDeviceIngress.proof(
    signing_key:, method:, path:, device_identity:, timestamp:, nonce:
  )
  puts "E2E_DEVICE_PROOF=#{JSON.generate({
    timestamp: timestamp.to_s,
    nonce:,
    proof:,
    plane: "private-root"
  })}"
when "seed-branch-readiness"
  input = JSON.parse($stdin.read)
  brand = BrandManagement::Infrastructure::Persistence::BrandRecord.find_by!(
    slug: input.fetch("brand_slug")
  )
  branch = BrandManagement::Infrastructure::Persistence::BranchRecord.find_by!(
    brand_id: brand.id,
    name: input.fetch("branch_name")
  )
  category = Catalog::Infrastructure::Persistence::CategoryRecord.find_or_create_by!(
    brand_id: brand.id,
    code: "E2E_READY"
  ) do |record|
    record.name = "E2E Readiness"
    record.position = 0
    record.lifecycle_status = "draft"
  end
  category.update!(lifecycle_status: "active") unless category.lifecycle_status == "active"
  product = Catalog::Infrastructure::Persistence::ProductRecord.find_or_create_by!(
    brand_id: brand.id,
    code: "E2E_READY_PRODUCT"
  ) do |record|
    record.category_id = category.id
    record.name = "E2E Readiness Product"
    record.lifecycle_status = "draft"
  end
  variant = Catalog::Infrastructure::Persistence::ProductVariantRecord.find_or_create_by!(
    brand_id: brand.id,
    code: "E2E_READY_VARIANT"
  ) do |record|
    record.product_id = product.id
    record.name = "E2E Readiness Variant"
    record.position = 0
    record.lifecycle_status = "draft"
    record.is_default = false
    record.customer_visible = true
  end
  unless variant.lifecycle_status == "active" && variant.is_default
    variant.update!(lifecycle_status: "active", is_default: true, customer_visible: true)
  end
  product.update!(lifecycle_status: "active") unless product.lifecycle_status == "active"
  Catalog::Infrastructure::Persistence::BranchAssortmentRecord.find_or_create_by!(
    branch_id: branch.id,
    variant_id: variant.id
  ) do |record|
    record.brand_id = brand.id
    record.included = true
    record.available = true
    record.position = 0
  end
  Catalog::Infrastructure::Persistence::BranchMenuRecord.find_or_initialize_by(
    branch_id: branch.id
  ).tap do |menu|
    menu.assign_attributes(
      brand_id: brand.id,
      publication_status: "published",
      published_at: Time.current,
      publication_revision: [ menu.publication_revision.to_i, 1 ].max
    )
    menu.save!
  end
  puts "E2E_BRANCH_READINESS=#{JSON.generate({ brand_id: brand.id, branch_id: branch.id })}"
else
  abort "Unknown Platform Administration E2E operation"
end
