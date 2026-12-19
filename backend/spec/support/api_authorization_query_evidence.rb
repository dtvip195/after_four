require "set"

module ApiAuthorizationQueryEvidence
  module_function

  def executed
    @executed ||= Set.new
  end

  def observe(example, runtime_scope_keys: [])
    description = example.full_description.to_s
    declarations.each do |id, declared|
      expected = declared.fetch("example").to_s.split(" [", 2).first
      next unless description == expected || example.description.to_s == expected
      next unless runtime_scope_keys.include?(declared.fetch("route"))

      executed << id
    end
  end

  def verify!
    missing = declarations.keys - executed.to_a
    return if missing.empty?

    raise "API authorization query evidence did not execute: #{missing.sort.join(", ")}"
  end

  def declarations
    @declarations ||= YAML.safe_load_file(
      Rails.root.join("config/api_authorization_route_evidence.yml")
    ).fetch("route_evidence").fetch("routes").each_with_object({}) do |(route, definition), result|
      query = definition["query_scope"]
      result[query.fetch("id")] = query.merge("route" => route) if query
    end
  end
end
