module AccessControl
  module Domain
    module PermissionCatalogue
      Entry = Data.define(:identifier, :domain, :label, :description) do
        def as_json(*) = to_h
      end

      DOMAIN_RULES = [
        [ "pos.catalog.menu.", "POS catalogue menu", 2 ],
        [ "pos.catalog.availability.", "POS catalogue availability", 2 ],
        [ "pos.orders.", "POS orders", 1 ],
        [ "pos.payments.", "POS payments", 1 ],
        [ "pos.cash.", "POS cash management", 1 ],
        [ "pos.preparation.", "POS preparation", 1 ],
        [ "pos.print_jobs.", "POS print jobs", 1 ],
        [ "pos.reporting.", "POS reporting", 1 ],
        [ "pos.inventory.", "POS inventory", 1 ],
        [ "pos.customers.", "POS customers", 1 ],
        [ "pos.loyalty.", "POS loyalty", 1 ],
        [ "workforce.employee.", "Workforce employees", 1 ],
        [ "workforce.assignment.", "Workforce assignments", 1 ],
        [ "workforce.staff.", "Workforce identity administration", 1 ],
        [ "audit.brand.", "Brand audit evidence", 1 ],
        [ "catalog.", "Brand catalogue administration", 0 ]
      ].freeze

      ACTION_LABELS = {
        "read" => "Read",
        "create" => "Create",
        "update" => "Update",
        "confirm" => "Confirm",
        "hold" => "Hold",
        "cancel" => "Cancel",
        "close" => "Close",
        "approve" => "Approve",
        "submit" => "Submit",
        "observe" => "Observe",
        "request" => "Request",
        "execute" => "Execute",
        "open" => "Open",
        "count" => "Count",
        "handover" => "Hand over",
        "force_close" => "Force close",
        "dispose" => "Dispose",
        "authorize" => "Authorize",
        "recover" => "Recover",
        "retry" => "Retry",
        "prepare" => "Prepare",
        "finalize" => "Finalize",
        "record" => "Record",
        "manage" => "Manage",
        "register" => "Register",
        "associate" => "Associate",
        "service" => "Service",
        "redeem" => "Redeem",
        "supersede" => "Supersede",
        "terminate" => "Terminate",
        "export" => "Export",
        "integrity" => "Verify integrity",
        "publish" => "Publish"
      }.freeze

      SPECIAL_LABELS = {
        "workforce.staff.manage" => "Manage workforce identities",
        "audit.brand.read" => "Read audit evidence",
        "audit.brand.export" => "Export audit evidence",
        "audit.brand.integrity" => "Verify audit integrity"
      }.freeze

      RUNTIME_CAPABILITIES = (
        Identity::Domain::ValueObjects::PosCapability.all +
        Identity::Domain::ValueObjects::BrandCapability.all
      ).freeze
      IDENTIFIERS = RUNTIME_CAPABILITIES.map(&:value).freeze
      OPERATIONAL_CAPABILITIES = IDENTIFIERS

      REPORT_CATEGORIES = %w[
        sales cashier_shift preparation staff inventory_cost all
      ].freeze
      PERIOD_SCOPES = %w[daily monthly custom].freeze
      BRANCH_SCOPES = %w[current_branch assigned_branches all_brand_branches].freeze

      module_function

      def identifiers = IDENTIFIERS

      def entries
        @entries ||= IDENTIFIERS.map { |identifier| build_entry(identifier) }.freeze
      end

      def capability?(value)
        IDENTIFIERS.include?(value)
      end

      def grouped
        entries.group_by(&:domain).transform_values do |domain_entries|
          domain_entries.map(&:to_h).freeze
        end.freeze
      end

      def build_entry(identifier)
        prefix, domain, omitted_segments = DOMAIN_RULES.find do |rule|
          identifier.start_with?(rule.first)
        end
        raise KeyError, "missing permission domain metadata" unless prefix

        label = label_for(identifier, omitted_segments)
        Entry.new(
          identifier:,
          domain:,
          label:,
          description: "Allows #{label.downcase} within #{domain.downcase} for the selected Branch membership."
        ).freeze
      end
      private_class_method :build_entry

      def label_for(identifier, omitted_segments)
        return SPECIAL_LABELS.fetch(identifier) if SPECIAL_LABELS.key?(identifier)

        segments = identifier.split(".")
        action = ACTION_LABELS.fetch(segments.last) { segments.last.tr("_", " ").capitalize }
        subject = segments[omitted_segments...-1].join(" ").tr("_", " ")
        "#{action} #{subject}".strip
      end
      private_class_method :label_for
    end
  end
end
