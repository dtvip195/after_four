module Api
  module V1
    class PermissionCataloguePresenter
      DOMAIN_RULES = [
        [ "pos.catalog.menu.", "Thực đơn POS", 2 ],
        [ "pos.catalog.availability.", "Khả dụng món tại POS", 2 ],
        [ "pos.orders.", "Đơn hàng POS", 1 ],
        [ "pos.payments.", "Thanh toán POS", 1 ],
        [ "pos.cash.", "Quản lý tiền mặt POS", 1 ],
        [ "pos.preparation.", "Pha chế POS", 1 ],
        [ "pos.print_jobs.", "In chứng từ POS", 1 ],
        [ "pos.reporting.", "Báo cáo POS", 1 ],
        [ "pos.inventory.", "Kho POS", 1 ],
        [ "pos.customers.", "Khách hàng POS", 1 ],
        [ "pos.loyalty.", "Khách hàng thân thiết POS", 1 ],
        [ "workforce.employee.", "Nhân viên", 1 ],
        [ "workforce.assignment.", "Phân công nhân sự", 1 ],
        [ "workforce.staff.", "Quản trị danh tính nhân sự", 1 ],
        [ "audit.brand.", "Bằng chứng kiểm toán thương hiệu", 1 ],
        [ "catalog.", "Quản trị danh mục thương hiệu", 1 ]
      ].freeze

      ACTION_LABELS = {
        "read" => "Xem", "create" => "Tạo", "update" => "Cập nhật", "confirm" => "Xác nhận",
        "hold" => "Tạm giữ", "cancel" => "Hủy", "close" => "Đóng", "approve" => "Phê duyệt",
        "submit" => "Gửi", "observe" => "Quan sát", "request" => "Yêu cầu", "execute" => "Thực hiện",
        "open" => "Mở", "count" => "Kiểm đếm", "handover" => "Bàn giao", "force_close" => "Buộc đóng",
        "dispose" => "Xử lý", "authorize" => "Cho phép", "recover" => "Khôi phục", "retry" => "Thử lại",
        "prepare" => "Chuẩn bị", "finalize" => "Hoàn tất", "record" => "Ghi nhận", "manage" => "Quản lý",
        "register" => "Đăng ký", "associate" => "Liên kết", "service" => "Phục vụ", "redeem" => "Đổi",
        "supersede" => "Thay thế", "terminate" => "Kết thúc", "export" => "Xuất",
        "integrity" => "Xác minh tính toàn vẹn", "publish" => "Xuất bản"
      }.freeze

      SUBJECT_LABELS = {
        "menu" => "thực đơn", "availability" => "khả dụng món", "orders" => "đơn hàng",
        "orders history" => "lịch sử đơn hàng",
        "orders exceptions" => "ngoại lệ đơn hàng", "orders cancel" => "hủy đơn hàng",
        "payments" => "thanh toán", "payments cash" => "thanh toán tiền mặt",
        "payments evidence" => "bằng chứng thanh toán", "payments bank" => "thanh toán ngân hàng",
        "payments review" => "rà soát thanh toán", "payments reconciliation" => "đối soát thanh toán",
        "payments refund" => "hoàn tiền", "cash sessions" => "ca tiền mặt",
        "cash discrepancies" => "chênh lệch tiền mặt", "cash movements" => "giao dịch tiền mặt",
        "preparation dispatch" => "điều phối pha chế", "preparation work" => "công việc pha chế",
        "preparation handoff" => "bàn giao pha chế", "preparation remakes" => "làm lại món",
        "print jobs" => "lệnh in", "reporting daily close" => "chốt ngày", "inventory" => "kho",
        "inventory cost" => "giá vốn kho", "customers" => "khách hàng", "loyalty" => "khách hàng thân thiết",
        "loyalty adjust" => "điều chỉnh điểm", "employee" => "nhân viên", "assignment" => "phân công",
        "staff" => "danh tính nhân sự", "brand" => "bằng chứng kiểm toán thương hiệu",
        "category" => "nhóm sản phẩm", "product" => "sản phẩm", "variant" => "biến thể",
        "modifier" => "tùy chọn món", "price" => "giá", "branch assortment" => "phạm vi bán tại chi nhánh",
        "branch menu" => "thực đơn chi nhánh", "catalog" => "danh mục"
      }.freeze

      def self.render(payload)
        capabilities = payload.fetch(:capabilities).transform_values do |entries|
          entries.map { |entry| present_entry(entry.fetch(:identifier)) }
        end
        {
          capabilities:,
          report_categories: payload.fetch(:report_categories),
          period_scopes: payload.fetch(:period_scopes),
          branch_scopes: payload.fetch(:branch_scopes)
        }
      end

      def self.present_entry(identifier)
        prefix, domain, omitted_segments = DOMAIN_RULES.find { |rule| identifier.start_with?(rule.first) }
        raise KeyError, "missing permission presentation metadata" unless prefix

        segments = identifier.split(".")
        action = ACTION_LABELS.fetch(segments.last)
        subject_key = identifier == "catalog.read" ? "catalog" : segments[omitted_segments...-1].join(" ").tr("_", " ")
        subject = SUBJECT_LABELS.fetch(subject_key)
        label = "#{action} #{subject}"
        { identifier:, domain:, label:, description: "#{label} trong phạm vi thành viên chi nhánh đã chọn." }
      end
      private_class_method :present_entry
    end
  end
end
