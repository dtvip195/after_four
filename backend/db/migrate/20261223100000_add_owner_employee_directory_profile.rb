class AddOwnerEmployeeDirectoryProfile < ActiveRecord::Migration[8.1]
  def up
    add_column :employees, :employee_code, :string
    add_column :employees, :display_name, :string
    add_column :employees, :phone, :string
    add_column :employees, :national_id, :string
    add_column :employees, :note, :text
    add_column :employees, :employee_type, :string
    add_column :employees, :status, :string, default: "active", null: false

    execute <<~SQL
      UPDATE public.employees AS employees
      SET employee_code = COALESCE(source.username, 'employee-' || replace(employees.id::text, '-', '')::text),
          display_name = COALESCE(source.account_name, 'Nhân viên ' || replace(employees.id::text, '-', '')::text),
          employee_type = COALESCE(source.classification, 'staff'),
          status = CASE source.status
            WHEN 'suspended' THEN 'suspended'
            WHEN 'deactivated' THEN 'deactivated'
            ELSE 'active'
          END
      FROM (
        SELECT DISTINCT ON (links.employee_id)
          links.employee_id,
          users.username,
          users.account_name,
          users.classification,
          users.status
        FROM public.user_employee_links AS links
        JOIN public.users AS users
          ON users.id = links.user_id
         AND users.brand_id = links.brand_id
        WHERE links.terminated_at IS NULL
        ORDER BY links.employee_id, links.effective_from DESC, links.id DESC
      ) AS source
      WHERE employees.id = source.employee_id;

      UPDATE public.employees
      SET employee_code = COALESCE(employee_code, 'employee-' || replace(id::text, '-', '')::text),
          display_name = COALESCE(display_name, 'Nhân viên ' || replace(id::text, '-', '')::text),
          employee_type = COALESCE(employee_type, 'staff'),
          status = COALESCE(status, 'active');
    SQL

    add_index :employees, [ :brand_id, :employee_code ], unique: true,
      name: "uq_employees_brand_employee_code"
    add_index :employees, [ :brand_id, :status ], name: "ix_employees_brand_status"
    add_check_constraint :employees,
      "employee_code ~ '^[A-Za-z0-9][A-Za-z0-9._-]{2,99}$'",
      name: "employees_employee_code_format"
    add_check_constraint :employees,
      "char_length(display_name) BETWEEN 1 AND 120",
      name: "employees_display_name_length"
    add_check_constraint :employees,
      "employee_type IN ('manager', 'staff')",
      name: "employees_employee_type_allowed"
    add_check_constraint :employees,
      "status IN ('active', 'suspended', 'deactivated')",
      name: "employees_status_allowed"
    add_check_constraint :employees,
      "phone IS NULL OR char_length(phone) BETWEEN 7 AND 20",
      name: "employees_phone_length"
    add_check_constraint :employees,
      "national_id IS NULL OR char_length(national_id) BETWEEN 6 AND 24",
      name: "employees_national_id_length"
    add_check_constraint :employees,
      "note IS NULL OR char_length(note) <= 500",
      name: "employees_note_length"
  end

  def down
    remove_check_constraint :employees, name: "employees_note_length"
    remove_check_constraint :employees, name: "employees_national_id_length"
    remove_check_constraint :employees, name: "employees_phone_length"
    remove_check_constraint :employees, name: "employees_status_allowed"
    remove_check_constraint :employees, name: "employees_employee_type_allowed"
    remove_check_constraint :employees, name: "employees_display_name_length"
    remove_check_constraint :employees, name: "employees_employee_code_format"
    remove_index :employees, name: "ix_employees_brand_status"
    remove_index :employees, name: "uq_employees_brand_employee_code"
    remove_columns :employees, :employee_code, :display_name, :phone, :national_id, :note,
      :employee_type, :status
  end
end
