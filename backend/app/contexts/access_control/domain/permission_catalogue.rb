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
