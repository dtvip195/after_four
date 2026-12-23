class AddOwnerEmployeeDirectoryPersonalProfile < ActiveRecord::Migration[8.1]
  def up
    add_column :employees, :date_of_birth, :date
    add_column :employees, :gender, :string
    add_column :employees, :address, :text
    add_column :employees, :province_city, :string
    add_column :employees, :district, :string
    add_column :employees, :ward, :string

    add_check_constraint :employees,
      "gender IS NULL OR gender IN ('male', 'female', 'other')",
      name: "employees_gender_allowed"
    add_check_constraint :employees,
      "address IS NULL OR char_length(address) <= 500",
      name: "employees_address_length"
    add_check_constraint :employees,
      "province_city IS NULL OR char_length(province_city) <= 100",
      name: "employees_province_city_length"
    add_check_constraint :employees,
      "district IS NULL OR char_length(district) <= 100",
      name: "employees_district_length"
    add_check_constraint :employees,
      "ward IS NULL OR char_length(ward) <= 100",
      name: "employees_ward_length"
  end

  def down
    remove_check_constraint :employees, name: "employees_ward_length"
    remove_check_constraint :employees, name: "employees_district_length"
    remove_check_constraint :employees, name: "employees_province_city_length"
    remove_check_constraint :employees, name: "employees_address_length"
    remove_check_constraint :employees, name: "employees_gender_allowed"
    remove_columns :employees, :date_of_birth, :gender, :address, :province_city, :district, :ward
  end
end
