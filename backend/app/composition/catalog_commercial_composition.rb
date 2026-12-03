require "json"
require "securerandom"
require "digest"

module CatalogCommercialComposition
  Result = Data.define(:change, :audit_receipt)

  class CancellationAuthorizationResolver
    include Catalog::Application::Ports::AdministrationAuthorizationResolver

    def initialize(context:, correlation_reference:)
      @context = context
      @correlation_reference = correlation_reference
    end

    def resolve(operation:)
      capability = CatalogAdministrationAuthorizationAdapter.capability_for(operation)
      request = Identity::Application::Contracts::OrganizationAuthorizationRequest.new(
        context:,
        capability:,
        correlation_reference:
      )
      result = IdentityComposition.organization_authorization_use_case.call(context:, request:)
      raise Catalog::Application::Errors::AuthorizationDependencyUnavailable if result.dependency_unavailable?
      raise Catalog::Application::Errors::UnauthorizedAdministration unless result.allowed?

      CatalogAdministrationAuthorizationAdapter.new.call(
        identity_authorization: result.authorization,
        operation:
      )
    rescue Identity::Application::Errors::UnexpectedFailure, KeyError, ArgumentError
      raise Catalog::Application::Errors::AuthorizationDependencyUnavailable
    end

    private

    attr_reader :context, :correlation_reference
  end

  module_function

  def scope_for(identity_authorization:, brand_id:, branch_id: nil)
    unless Identity::Application::Contracts::OrganizationAuthorization.trusted?(identity_authorization)
      raise Catalog::Application::Errors::UnauthorizedAdministration
    end

    brand_result = brand_query.call(Organization::Application::Contracts::BrandReference.new(brand_id))
    unless brand_result.resolved? &&
        brand_result.ancestry.organization_id.value == identity_authorization.organization_id
      raise Catalog::Application::Errors::ResourceNotFound
    end

    if branch_id
      branch_result = branch_query.call(Organization::Application::Contracts::BranchReference.new(branch_id))
      unless branch_result.resolved? && branch_result.ancestry.brand_id.value == brand_id &&
          branch_result.ancestry.organization_id.value == identity_authorization.organization_id
        raise Catalog::Application::Errors::ResourceNotFound
      end
    end

    Catalog::Application::Contracts::CatalogScope.new(
      organization_id: identity_authorization.organization_id,
      brand_id:,
      branch_id:
    )
  rescue ArgumentError, Organization::Application::Errors::UnexpectedFailure
    raise Catalog::Application::Errors::ResourceNotFound
  end

  def read(identity_authorization:, scope:)
    authorization = authorization_adapter.call(
      identity_authorization:,
      operation: :catalog_read
    )
    read_query.call(authorization:, scope:)
  end

  def scope_for_context(context:, brand_id:, branch_id: nil)
    unless Identity::Application::Contracts::TrustedAuthorizationContext.trusted?(context)
      raise Catalog::Application::Errors::UnauthorizedAdministration
    end
    brand_result = brand_query.call(Organization::Application::Contracts::BrandReference.new(brand_id))
    unless brand_result.resolved? && brand_result.ancestry.organization_id.value == context.organization_id
      raise Catalog::Application::Errors::ResourceNotFound
    end
    if branch_id
      branch_result = branch_query.call(Organization::Application::Contracts::BranchReference.new(branch_id))
      unless branch_result.resolved? &&
          branch_result.ancestry.organization_id.value == context.organization_id &&
          branch_result.ancestry.brand_id.value == brand_id
        raise Catalog::Application::Errors::ResourceNotFound
      end
    end
    scope = Catalog::Application::Contracts::CatalogScope.new(
      organization_id: context.organization_id,
      brand_id:,
      branch_id:
    )
    scope
  rescue ArgumentError, Organization::Application::Errors::UnexpectedFailure
    raise Catalog::Application::Errors::ResourceNotFound
  end

  def cancel_price(
    context:, brand_id:, branch_id:, arguments:, session_secret:, correlation_reference:,
    transaction: Platform::AuditEvidence::Infrastructure::OwnedTransaction.new,
    registration_registry: Platform::AuditEvidence::Infrastructure::CatalogRegistrationRegistry.new
  )
    scope = scope_for_context(context:, brand_id:, branch_id:)
    resolver = CancellationAuthorizationResolver.new(context:, correlation_reference:)
    change = nil
    authorization = nil
    receipt = nil
    transaction.call do |capability, connection, transaction_object|
      boundary = Catalog::Infrastructure::Persistence::PostgresqlRuntimeMutationBoundary.new
      mutation_context_id = nil
      cancellation = price_use_case.cancel(
        authorization_resolver: resolver,
        before_mutation: lambda do |operation:, authorization:|
          mutation_context_id = boundary.open(
            connection:,
            authorization:,
            scope:,
            operation:,
            target_id: arguments.fetch(:id),
            session_secret:
          )
        end,
        scope:,
        **arguments
      )
      change = cancellation.change
      authorization = cancellation.authorization
      mutation_evidence = boundary.evidence(connection:, context_id: mutation_context_id)
      validate_mutation_evidence!(mutation_evidence, change) if mutation_context_id
      receipt = append_use_case(
        connection:,
        transaction_object:,
        capability:,
        registration_registry:,
        identifier_source: mutation_evidence ? -> { mutation_evidence.attempt_id } : -> { SecureRandom.uuid }
      ).call(
        request: append_request(change:, authorization:, scope:, mutation_evidence:)
      )
      boundary.complete(connection:, context_id: mutation_context_id, audit_receipt: receipt)
    end
    Result.new(change:, audit_receipt: receipt)
  end

  def execute(
    identity_authorization:,
    operation:,
    scope:,
    arguments:,
    session_secret: nil,
    transaction: Platform::AuditEvidence::Infrastructure::OwnedTransaction.new,
    registration_registry: Platform::AuditEvidence::Infrastructure::CatalogRegistrationRegistry.new,
    identifier_source: -> { SecureRandom.uuid }
  )
    authorization = authorization_adapter.call(identity_authorization:, operation:)
    change = nil
    receipt = nil
    transaction.call do |capability, connection, transaction_object|
      boundary = Catalog::Infrastructure::Persistence::PostgresqlRuntimeMutationBoundary.new
      mutation_context_id = unless operation == :price_cancel_published
        boundary.open(
          connection:,
          authorization:,
          scope:,
          operation:,
          target_id: arguments[:id],
          session_secret:,
          replay_key: operation == :price_create ? arguments.dig(:attributes, :creation_request_id) : nil
        )
      end
      change = dispatch(operation, authorization:, scope:, arguments:)
      replay = idempotent_replay?(change)
      mutation_evidence = boundary.evidence(connection:, context_id: mutation_context_id) unless replay
      validate_mutation_evidence!(mutation_evidence, change) if mutation_context_id && !replay
      receipt = if replay
        existing_audit_receipt(change:, authorization:, registration_registry:, connection:)
      else
        append_use_case(
          connection:,
          transaction_object:,
          capability:,
          registration_registry:,
          identifier_source: mutation_evidence ? -> { mutation_evidence.attempt_id } : identifier_source
        ).call(
          request: append_request(change:, authorization:, scope:, mutation_evidence:)
        )
      end
      boundary.complete(connection:, context_id: mutation_context_id, audit_receipt: receipt)
    end
    Result.new(change:, audit_receipt: receipt)
  end

  def dispatch(operation, authorization:, scope:, arguments:)
    case operation
    when :category_create
      master_use_case.create_category(authorization:, scope:, attributes: arguments.fetch(:attributes))
    when :category_update
      master_use_case.update_category(authorization:, scope:, **arguments)
    when :category_transition
      master_use_case.transition_category(authorization:, scope:, **arguments)
    when :product_create
      master_use_case.create_product(authorization:, scope:, attributes: arguments.fetch(:attributes))
    when :product_update
      master_use_case.update_product(authorization:, scope:, **arguments)
    when :variant_create
      master_use_case.create_variant(authorization:, scope:, attributes: arguments.fetch(:attributes))
    when :variant_update
      master_use_case.update_variant(authorization:, scope:, **arguments)
    when :variant_transition
      master_use_case.transition_variant(authorization:, scope:, **arguments)
    when :modifier_group_create
      modifier_use_case.create_group(authorization:, scope:, attributes: arguments.fetch(:attributes))
    when :modifier_group_update
      modifier_use_case.update_group(authorization:, scope:, **arguments)
    when :modifier_group_transition
      modifier_use_case.transition_group(authorization:, scope:, **arguments)
    when :modifier_option_create
      modifier_use_case.create_option(authorization:, scope:, attributes: arguments.fetch(:attributes))
    when :modifier_option_update
      modifier_use_case.update_option(authorization:, scope:, **arguments)
    when :modifier_option_transition
      modifier_use_case.transition_option(authorization:, scope:, **arguments)
    when :modifier_application_upsert
      modifier_use_case.upsert_application(authorization:, scope:, attributes: arguments.fetch(:attributes))
    when :price_create
      price_use_case.create(authorization:, scope:, attributes: arguments.fetch(:attributes))
    when :price_update
      price_use_case.update(authorization:, scope:, **arguments)
    when :price_submit
      price_use_case.submit(authorization:, scope:, **arguments)
    when :price_publish
      price_use_case.publish(authorization:, scope:, **arguments)
    when :assortment_upsert
      branch_menu_use_case.upsert_assortment(
        authorization:,
        scope:,
        attributes: arguments.fetch(:attributes)
      )
    when :menu_publish
      branch_menu_use_case.publish_menu(authorization:, scope:, **arguments)
    else
      raise Catalog::Application::Errors::UnauthorizedAdministration
    end
  end
  private_class_method :dispatch

  def repository
    Catalog::Infrastructure::Persistence::ActiveRecordCatalogAdministration.new
  end
  private_class_method :repository

  def master_use_case
    Catalog::Application::UseCases::ManageMasterData.new(repository:)
  end
  private_class_method :master_use_case

  def modifier_use_case
    Catalog::Application::UseCases::ManageModifiers.new(repository:)
  end
  private_class_method :modifier_use_case

  def price_use_case
    Catalog::Application::UseCases::ManagePrices.new(
      repository:,
      publication_policy: Catalog::Infrastructure::Adapters::UnresolvedPricePublicationPolicy.new
    )
  end
  private_class_method :price_use_case

  def branch_menu_use_case
    Catalog::Application::UseCases::ManageBranchMenu.new(repository:)
  end
  private_class_method :branch_menu_use_case

  def read_query
    Catalog::Application::Queries::ReadAdministration.new(repository:)
  end
  private_class_method :read_query

  def authorization_adapter
    CatalogAdministrationAuthorizationAdapter.new
  end
  private_class_method :authorization_adapter

  def brand_query
    Organization::Application::Queries::ResolveBrandAncestry.new(
      reader: Organization::Infrastructure::Persistence::ActiveRecordBrandAncestryReader.new
    )
  end
  private_class_method :brand_query

  def branch_query
    Organization::Application::Queries::ResolveBranchAncestry.new(
      reader: Organization::Infrastructure::Persistence::ActiveRecordBranchAncestryReader.new
    )
  end
  private_class_method :branch_query

  def append_use_case(connection:, transaction_object:, capability:, registration_registry:, identifier_source:)
    Platform::AuditEvidence::Application::Append.new(
      registration_registry:,
      appender: Platform::AuditEvidence::Infrastructure::PostgresqlAppender.new(
        connection:,
        transaction: transaction_object,
        capability:
      ),
      identifier_source:
    )
  end
  private_class_method :append_use_case

  def idempotent_replay?(change)
    change.operation == Catalog::Application::OperationRegistry.fetch(:price_create).code &&
      change.before_state == change.after_state
  end
  private_class_method :idempotent_replay?

  def existing_audit_receipt(change:, authorization:, registration_registry:, connection:)
    registration_registry.fetch(change.target_type.tr(".", "_").to_sym) ||
      raise(Platform::AuditEvidence::Application::Errors::EventNotApproved)
    stable_attempt_key = stable_attempt_key(change)
    receipt = Platform::AuditEvidence::Application::FindCatalogAppendReceipt.new(
      reader: Platform::AuditEvidence::Infrastructure::PostgresqlCatalogAppendReceiptReader.new(
        connection:
      )
    ).call(
      lookup: Platform::AuditEvidence::Application::Contracts::CatalogAppendReceiptLookup.new(
        organization_id: authorization.organization_id,
        target_type: change.target_type,
        target_id: change.target_id,
        operation: change.operation,
        stable_attempt_key:
      )
    )
    receipt || raise(Platform::AuditEvidence::Application::Errors::StorageUnavailable)
  end
  private_class_method :existing_audit_receipt

  def append_request(change:, authorization:, scope:, mutation_evidence: nil)
    before_state = mutation_evidence&.before_state || canonical_json(change.before_state)
    after_state = mutation_evidence&.after_state || canonical_json(change.after_state)
    Platform::AuditEvidence::Application::Contracts::AppendRequest.new(
      organization_reference: Platform::AuditEvidence::Domain::OrganizationReference.new(
        authorization.organization_id
      ),
      actor_evidence: Platform::AuditEvidence::Domain::HumanActorEvidence.new(
        user_id: authorization.actor_id,
        session_id: authorization.session_id
      ),
      producer_operation: change.target_type.tr(".", "_").to_sym,
      event_draft: Platform::AuditEvidence::Domain::EventDraft.new(
        stable_attempt_key: mutation_evidence&.stable_attempt_key || stable_attempt_key(change),
        occurred_at: authorization.authorized_at,
        target_type: change.target_type,
        target_id: change.target_id,
        correlation_id: authorization.correlation_id,
        causation_id: nil,
        outcome: "succeeded",
        metadata: {
          "operation" => change.operation,
          "brand_reference" => scope.brand_id,
          "branch_reference" => scope.branch_id || "none",
          "capability" => Catalog::Application::OperationRegistry.fetch_code(change.operation).capability,
          "assurance_reference" => authorization.assurance_reference,
          "role_assignment_reference" => authorization.role_assignment_reference,
          "mutation_attempt_id" => mutation_evidence&.attempt_id || authorization.correlation_id,
          "before_state" => before_state,
          "before_state_digest" => mutation_evidence&.before_state_digest || state_digest(before_state),
          "after_state" => after_state,
          "after_state_digest" => mutation_evidence&.after_state_digest || state_digest(after_state),
          "reason" => change.reason || "none"
        }
      )
    )
  end
  private_class_method :append_request

  def validate_mutation_evidence!(evidence, change)
    return if evidence && evidence.operation == change.operation &&
      evidence.target_type == change.target_type && evidence.target_id == change.target_id

    raise Catalog::Application::Errors::RuntimeSecurityControlFailure
  end
  private_class_method :validate_mutation_evidence!

  def stable_attempt_key(change)
    if change.operation == Catalog::Application::OperationRegistry.fetch(:price_create).code
      return "catalog.price.create/#{change.target_id}/#{change.record.fetch(:creation_request_id)}"
    end

    "catalog.#{change.operation}/#{change.target_id}/#{change.after_state.fetch(:lock_version, 0)}"
  end
  private_class_method :stable_attempt_key

  def canonical_json(state)
    return "null" if state.nil?

    JSON.generate(state.sort.to_h.transform_values { |value| value.is_a?(Time) ? value.iso8601(6) : value })
  end
  private_class_method :canonical_json

  def state_digest(state)
    Digest::SHA256.hexdigest(state)
  end
  private_class_method :state_digest
end
