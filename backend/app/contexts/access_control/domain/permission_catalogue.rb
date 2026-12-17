module AccessControl
  module Domain
    module PermissionCatalogue
      Entry = Data.define(:identifier, :domain, :label, :description) do
        def as_json(*) = to_h
      end

      DOMAIN_RULES = [
        [ "pos.catalog.menu.", "Thực đơn tại POS", 2 ],
        [ "pos.catalog.availability.", "Tình trạng bán tại POS", 2 ],
        [ "pos.orders.", "Đơn hàng tại POS", 1 ],
        [ "pos.payments.", "Thanh toán tại POS", 1 ],
        [ "pos.cash.", "Quản lý tiền mặt tại POS", 1 ],
        [ "pos.preparation.", "Chuẩn bị món tại POS", 1 ],
        [ "pos.print_jobs.", "In chứng từ tại POS", 1 ],
        [ "pos.reporting.", "Báo cáo tại POS", 1 ],
        [ "pos.inventory.", "Kho tại POS", 1 ],
        [ "pos.customers.", "Khách hàng tại POS", 1 ],
        [ "pos.loyalty.", "Khách hàng thân thiết tại POS", 1 ],
        [ "workforce.employee.", "Hồ sơ nhân sự", 1 ],
        [ "workforce.assignment.", "Phân công nhân sự", 1 ],
        [ "workforce.staff.", "Quản trị tài khoản nhân sự", 1 ],
        [ "audit.brand.", "Bằng chứng kiểm toán Thương hiệu", 1 ],
        [ "catalog.", "Quản trị danh mục Thương hiệu", 0 ]
      ].freeze

      ACTION_LABELS = {
        "read" => "Xem",
        "create" => "Tạo",
        "update" => "Cập nhật",
        "confirm" => "Xác nhận",
        "hold" => "Tạm giữ",
        "cancel" => "Hủy",
        "close" => "Đóng",
        "approve" => "Phê duyệt",
        "submit" => "Gửi",
        "observe" => "Theo dõi",
        "request" => "Yêu cầu",
        "execute" => "Thực hiện",
        "open" => "Mở",
        "count" => "Kiểm đếm",
        "handover" => "Bàn giao",
        "force_close" => "Buộc đóng",
        "dispose" => "Xử lý",
        "authorize" => "Cho phép",
        "recover" => "Khôi phục",
        "retry" => "Thử lại",
        "prepare" => "Chuẩn bị",
        "finalize" => "Hoàn tất",
        "record" => "Ghi nhận",
        "manage" => "Quản lý",
        "register" => "Đăng ký",
        "associate" => "Liên kết",
        "service" => "Chăm sóc",
        "redeem" => "Đổi",
        "supersede" => "Thay thế",
        "terminate" => "Kết thúc",
        "export" => "Xuất",
        "integrity" => "Kiểm tra tính toàn vẹn",
        "publish" => "Xuất bản"
      }.freeze

      SUBJECT_LABELS = {
        "pos.catalog.menu" => "thực đơn",
        "pos.catalog.availability" => "tình trạng bán",
        "pos.orders" => "đơn hàng",
        "pos.orders.history" => "lịch sử đơn hàng",
        "pos.orders.exceptions" => "ngoại lệ đơn hàng",
        "pos.orders.cancel" => "việc hủy đơn hàng",
        "pos.payments" => "thanh toán",
        "pos.payments.cash" => "thanh toán tiền mặt",
        "pos.payments.evidence" => "bằng chứng thanh toán",
        "pos.payments.bank" => "giao dịch ngân hàng",
        "pos.payments.review" => "việc rà soát thanh toán",
        "pos.payments.reconciliation" => "việc đối soát thanh toán",
        "pos.payments.refund" => "việc hoàn tiền",
        "pos.cash.sessions" => "ca tiền mặt",
        "pos.cash.discrepancies" => "chênh lệch tiền mặt",
        "pos.cash.movements" => "giao dịch tiền mặt",
        "pos.preparation.dispatch" => "việc chuyển món đến khu vực chuẩn bị",
        "pos.preparation.work" => "công việc chuẩn bị món",
        "pos.preparation.handoff" => "việc bàn giao món",
        "pos.print_jobs" => "tác vụ in",
        "pos.preparation.remakes" => "việc làm lại món",
        "pos.reporting.daily_close" => "báo cáo chốt ngày",
        "pos.inventory" => "kho",
        "pos.inventory.cost" => "giá vốn kho",
        "pos.customers" => "khách hàng",
        "pos.loyalty" => "chương trình khách hàng thân thiết",
        "pos.loyalty.adjust" => "việc điều chỉnh điểm thân thiết",
        "workforce.employee" => "hồ sơ nhân sự",
        "workforce.assignment" => "phân công nhân sự",
        "workforce.staff" => "tài khoản nhân sự",
        "audit.brand" => "bằng chứng kiểm toán Thương hiệu",
        "catalog" => "danh mục",
        "catalog.category" => "nhóm sản phẩm",
        "catalog.product" => "sản phẩm",
        "catalog.variant" => "biến thể sản phẩm",
        "catalog.modifier" => "tùy chọn sản phẩm",
        "catalog.price" => "giá bán",
        "catalog.branch_assortment" => "danh mục bán theo Chi nhánh",
        "catalog.branch_menu" => "thực đơn theo Chi nhánh"
      }.freeze

      # AccessControl owns the canonical permission identifiers. Identity's
      # transitional value objects are compatibility inputs at the Application
      # boundary; AccessControl Domain must not import another context's Domain.
      IDENTIFIERS = %w[
        pos.catalog.menu.read
        pos.catalog.availability.read
        pos.catalog.availability.manage
        pos.orders.read
        pos.orders.history.read
        pos.orders.create
        pos.orders.update
        pos.orders.confirm
        pos.orders.hold
        pos.orders.exceptions.read
        pos.orders.cancel
        pos.orders.cancel.approve
        pos.orders.exceptions.close
        pos.payments.read
        pos.payments.cash.confirm
        pos.payments.evidence.submit
        pos.payments.bank.observe
        pos.payments.review.read
        pos.payments.reconciliation.approve
        pos.payments.refund.request
        pos.payments.refund.approve
        pos.payments.refund.execute
        pos.cash.sessions.read
        pos.cash.sessions.open
        pos.cash.sessions.count
        pos.cash.sessions.handover
        pos.cash.sessions.close
        pos.cash.sessions.force_close
        pos.cash.discrepancies.dispose
        pos.cash.movements.authorize
        pos.cash.movements.execute
        pos.preparation.dispatch.read
        pos.preparation.dispatch.recover
        pos.preparation.dispatch.retry
        pos.preparation.work.read
        pos.preparation.work.execute
        pos.preparation.handoff.read
        pos.preparation.handoff.execute
        pos.print_jobs.read
        pos.print_jobs.execute
        pos.preparation.remakes.read
        pos.preparation.remakes.request
        pos.preparation.remakes.approve
        pos.preparation.remakes.execute
        pos.reporting.daily_close.read
        pos.reporting.daily_close.prepare
        pos.reporting.daily_close.finalize
        pos.inventory.read
        pos.inventory.record
        pos.inventory.manage
        pos.inventory.approve
        pos.inventory.cost.read
        pos.customers.read
        pos.customers.register
        pos.customers.associate
        pos.customers.service
        pos.customers.manage
        pos.loyalty.read
        pos.loyalty.redeem
        pos.loyalty.adjust.request
        pos.loyalty.adjust.approve
        workforce.employee.create
        workforce.assignment.create
        workforce.assignment.terminate
        workforce.assignment.supersede
        workforce.staff.manage
        audit.brand.read
        audit.brand.export
        audit.brand.integrity
        catalog.read
        catalog.category.manage
        catalog.product.manage
        catalog.variant.manage
        catalog.modifier.manage
        catalog.price.manage
        catalog.price.publish
        catalog.branch_assortment.manage
        catalog.branch_menu.publish
      ].freeze
      POS_IDENTIFIERS = IDENTIFIERS.grep(/\Apos\./).freeze
      BRAND_IDENTIFIERS = (IDENTIFIERS - POS_IDENTIFIERS).freeze
      DEPRECATED_IDENTIFIERS = {}.freeze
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
          description: "Cho phép #{label.downcase} trong phạm vi Thương hiệu hoặc Chi nhánh đã được máy chủ xác thực."
        ).freeze
      end
      private_class_method :build_entry

      def label_for(identifier, omitted_segments)
        segments = identifier.split(".")
        action = ACTION_LABELS.fetch(segments.last) { segments.last.tr("_", " ").capitalize }
        subject_key = segments[0...-1].join(".")
        subject = SUBJECT_LABELS.fetch(subject_key) do
          segments[omitted_segments...-1].join(" ").tr("_", " ")
        end
        "#{action} #{subject}".strip
      end
      private_class_method :label_for
    end
  end
end
