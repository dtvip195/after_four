# frozen_string_literal: true

root = File.expand_path("..", __dir__)
web_component = File.join(root, "frontend/src/components/ui/icon-only-add-button.tsx")
mobile_component = File.join(root, "apps/mobile/src/components/ui/icon-only-add-button.tsx")

required_web_tokens = [
  "rounded-full",
  "size-[var(--icon-only-add-size)]",
  "shrink-0",
  "aria-label={label}",
  "title={label}",
]
required_web_tokens.each do |token|
  abort "Icon-only add guard failed: web component is missing #{token}" unless File.read(web_component).include?(token)
end

mobile_source = File.read(mobile_component)
abort "Icon-only add guard failed: mobile component is not circular" unless mobile_source.include?("borderRadius: radius.pill")
abort "Icon-only add guard failed: mobile component is not square" unless mobile_source.include?("width: layout.iconOnlyAddButtonSize") && mobile_source.include?("height: layout.iconOnlyAddButtonSize")

source_files = Dir[File.join(root, "frontend/src/**/*.{ts,tsx}"), File.join(root, "apps/mobile/src/**/*.{ts,tsx}")]
source_files.each do |path|
  next if path.end_with?("/icon-only-add-button.tsx", "/quantity-control.tsx")

  source = File.read(path)
  next unless source.match?(/<Plus\b|>\s*\+\s*</)

  source.scan(/<Button\b.*?<\/Button>/m).each do |button|
    next unless button.match?(/<Plus\b|>\s*\+\s*</)
    next if button.match?(/<Plus\b[^>]*\/?>\s*[^\s<]/)

    abort "Icon-only add guard failed: raw icon-only add button in #{path}. Use IconOnlyAddButton or QuantityControl."
  end
end

puts "Icon-only add button guard passed"
