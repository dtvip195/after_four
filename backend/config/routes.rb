Rails.application.routes.draw do
  devise_for :users,
    class_name: "Identity::Infrastructure::Persistence::UserRecord",
    skip: :all

  get "/health/live", to: "health/live#show"
  get "/health/ready", to: "health/ready#show"

  namespace :api do
    namespace :v1 do
      namespace :auth do
        resource :session, only: %i[create show destroy]
      end

      scope "/branches/:branch_id" do
        get "catalog", to: "catalog#index"
        resources :orders, only: %i[index show]
        get "orders/:order_id/payment", to: "payments#show"
        get "orders/:order_id/preparation", to: "preparation_dispatches#show"
      end

      match "*unmatched", to: "errors#not_found", via: :all
    end
  end
end
