require "rails_helper"

RSpec.describe "API authorization route coverage", type: :request do
  UUID = "00000000-0000-4000-8000-000000000001"

  def concrete_path(route)
    route.path.spec.to_s
      .sub("(.:format)", "")
      .gsub(%r{\*[^/()]+}, "unmatched")
      .gsub(%r{:[^/()]+}, UUID)
  end

  it "denies an unauthenticated request to every protected API route" do
    protected_routes = Rails.application.routes.routes.filter_map do |route|
      controller = route.defaults[:controller].to_s
      next unless controller.start_with?("api/v1/")
      # This route exists only for the isolated Rails test proof endpoint. It is
      # deliberately outside the production authorization registry and must not
      # be treated as a protected business API route.
      next if controller == "api/v1/platform_root_e2e"

      entry = Api::V1::ApiAuthorizationRegistry.fetch(controller, route.defaults[:action])
      next unless entry.protected?

      [ route, entry ]
    end

    expect(protected_routes.length).to eq(222)
    aggregate_failures do
      protected_routes.each do |route, entry|
        method = route.verb.split("|").first.downcase
        public_send(method, concrete_path(route), as: :json)

        # Session-bound mutations intentionally reject a missing CSRF proof before
        # attempting session authentication; all other protected ingress returns 401.
        expect(response.status).to be_in([ 401, 422 ]),
          "#{route.verb} #{route.path.spec} (#{entry.controller_path}##{entry.action}) " \
          "returned #{response.status}: #{response.body}"
      end
    end
  end
end
