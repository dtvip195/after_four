module Workforce
  module Infrastructure
    module Persistence
      class EmployeeRecord < ApplicationRecord
        self.table_name = "employees"

        validates :brand_id, :status, presence: true
        validates :employee_code, format: { with: /\A[A-Za-z0-9][A-Za-z0-9._-]{2,99}\z/ }, allow_nil: true
        validates :employee_code, length: { maximum: 100 }
        validates :display_name, length: { maximum: 120 }
        validates :phone, length: { minimum: 7, maximum: 20 }, allow_nil: true
        validates :national_id, length: { minimum: 6, maximum: 24 }, allow_nil: true
        validates :gender, inclusion: { in: %w[male female other] }, allow_nil: true
        validates :address, length: { maximum: 500 }, allow_nil: true
        validates :province_city, :district, :ward, length: { maximum: 100 }, allow_nil: true
        validates :note, length: { maximum: 500 }, allow_nil: true
        validates :employee_type, inclusion: { in: %w[manager staff] }, allow_nil: true
        validates :status, inclusion: { in: %w[active suspended deactivated] }

        validate :date_of_birth_cannot_be_in_the_future

        private

        def date_of_birth_cannot_be_in_the_future
          return if date_of_birth.blank? || date_of_birth <= Date.current

          errors.add(:date_of_birth, "không thể ở tương lai")
        end
      end
    end
  end
end
