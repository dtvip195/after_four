require "rails_helper"

RSpec.describe "Platform Root managed-device policy", type: :request do
  it "rejects every Root ceremony and session action before dispatch when device proof is missing" do
    verifier = instance_double(
      Identity::Infrastructure::Security::PlatformRootManagedDeviceIngress,
      enforced?: true,
      verify: nil
    )
    allow(PlatformRootIdentityComposition).to receive(:managed_device_ingress).and_return(verifier)
    routes = Rails.application.routes.routes.select do |route|
      route.defaults[:controller] == "api/v1/platform_root_authentication"
    end

    expect(routes.length).to eq(28)
    aggregate_failures do
      routes.each do |route|
        method = route.verb.split("|").first.downcase
        path = route.path.spec.to_s.sub("(.:format)", "").gsub(/:[^\/()]+/, SecureRandom.uuid)
        public_send(method, path, as: :json)
        expect(response).to have_http_status(:not_found),
          "#{route.defaults[:action]} dispatched without a managed-device proof"
      end
    end
  end

  it "passes the verified managed-device binding into isolated Root session authentication" do
    device = Identity::Infrastructure::Security::PlatformRootManagedDeviceIngress::DeviceContext.new(
      id: SecureRandom.uuid,
      label: "Windows Server được chỉ định",
      platform: "windows_server"
    )
    verifier = instance_double(
      Identity::Infrastructure::Security::PlatformRootManagedDeviceIngress,
      enforced?: true,
      verify: device
    )
    authentication = instance_double(Identity::Application::UseCases::PlatformRootAuthentication)
    allow(PlatformRootIdentityComposition).to receive(:managed_device_ingress).and_return(verifier)
    allow(PlatformRootIdentityComposition).to receive(:authentication_use_case).and_return(authentication)
    expect(authentication).to receive(:call).with(
      operation: :authenticate_session,
      cookie_value: nil,
      managed_device_id: device.id
    ).and_return(Identity::Application::Contracts::PrivilegedAuthenticationResult.failure)

    get "/api/v1/platform/root/session", as: :json

    expect(response).to have_http_status(:unauthorized)
  end
end
